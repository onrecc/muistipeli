import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:in_app_review/in_app_review.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:math';
import 'dart:async';

import 'build_config.dart';
import 'confetti.dart';
import 'effects.dart';
import 'sound.dart';
import 'sound_button.dart';

// A widget that flips between front and back with a 3D rotation.
class FlipCard extends StatefulWidget {
  final Widget front;
  final Widget back;
  final bool flipOn;
  final Duration duration;

  const FlipCard({
    super.key,
    required this.front,
    required this.back,
    required this.flipOn,
    this.duration = const Duration(milliseconds: 500),
  });

  @override
  _FlipCardState createState() => _FlipCardState();
}

class _FlipCardState extends State<FlipCard>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: widget.duration);
    if (widget.flipOn) {
      _controller.value = 1.0;
    }
  }

  @override
  void didUpdateWidget(covariant FlipCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.flipOn != oldWidget.flipOn) {
      if (widget.flipOn) {
        _controller.forward();
      } else {
        _controller.reverse();
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final angle = _controller.value * pi;
        final transform = Matrix4.identity()
          ..setEntry(3, 2, 0.001)
          ..rotateY(angle);
        // Show back until halfway, then show front flipped 180°
        Widget displayChild = _controller.value <= 0.5
            ? widget.back
            : Transform(
                alignment: Alignment.center,
                transform: Matrix4.rotationY(pi),
                child: widget.front,
              );
        return Transform(
          transform: transform,
          alignment: Alignment.center,
          child: displayChild,
        );
      },
    );
  }
}

class CardMatchingGame extends StatefulWidget {
  final int rows;
  final int cols;

  const CardMatchingGame({super.key, required this.rows, required this.cols});

  @override
  State<CardMatchingGame> createState() => _CardMatchingGameState();
}

class _CardMatchingGameState extends State<CardMatchingGame> {
  late List<CardModel> cards;
  int? selectedIndex;
  int? previouslySelectedIndex;
  int matchedPairs = 0;
  int moves = 0;
  bool isProcessing = false;
  late Stopwatch _stopwatch;
  late Timer _timer;
  Duration _elapsedTime = Duration.zero;
  SharedPreferences? _prefs;
  int? _bestTimeSeconds;
  Timer? _flipBackTimer;
  // Mismatched cards shake once both are face up; bumping the serial
  // replays the shake even for the same cards.
  Timer? _wiggleTimer;
  int _wiggleSerial = 0;
  Set<int> _wigglingCards = const {};
  // Bumped for every new deal. Keying the cards on it gives each game fresh,
  // face-down card widgets, so cards left face up by the last game don't
  // flip back over and reveal the new pictures.
  int _gameSerial = 0;

  static const String _threeStarStreakKey = 'review_three_star_streak';
  static const String _twoPlusStarCountKey = 'review_two_plus_star_count';
  static const String _reviewSnoozeUntilMsKey = 'review_snooze_until_ms';

  void _initializeGame() {
    setState(() {
      _stopwatch.reset();
      _elapsedTime = Duration.zero;
      final totalPairs = (widget.rows * widget.cols) ~/ 2;

      // Create a list of all available image IDs (1-35)
      final List<int> availableImages = List.generate(35, (index) => index);
      
      // Shuffle and pick random images for this game
      availableImages.shuffle(Random());
      final List<int> selectedImages = availableImages.take(totalPairs).toList();
      
      // Create card pairs with the randomly selected images
      cards = [
        ...selectedImages,
        ...selectedImages,
      ].map((value) => CardModel(value: value)).toList()..shuffle(Random());
      
      selectedIndex = null;
      previouslySelectedIndex = null;
      matchedPairs = 0;
      moves = 0;
      isProcessing = false;
      _gameSerial++;
      _wiggleTimer?.cancel();
      _flipBackTimer?.cancel();
      _wigglingCards = const {};
    });
    _stopwatch.start();
    SoundEffects.instance.play(Sfx.shuffle);
  }

  @override
  void initState() {
    super.initState();
    _stopwatch = Stopwatch();
    _initializeGame();
    _startTimer();
    _loadBestTime();
  }

  void _startTimer() {
    _stopwatch.start();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      setState(() {
        _elapsedTime = _stopwatch.elapsed;
      });
    });
  }

  void _restartGame() {
    // Reset state and restart the same level
    _timer.cancel();
    _stopwatch.stop();
    _initializeGame();
    _startTimer();
  }

  void _forceFlipBackIfPending() {
    if (!(_flipBackTimer?.isActive ?? false)) return;

    _flipBackTimer?.cancel();
    _flipBackTimer = null;
    _wiggleTimer?.cancel();

    setState(() {
      if (previouslySelectedIndex != null && selectedIndex != null) {
        cards[previouslySelectedIndex!] = cards[previouslySelectedIndex!]
            .copyWith(isFaceUp: false);
        cards[selectedIndex!] = cards[selectedIndex!].copyWith(isFaceUp: false);
      }
      selectedIndex = null;
      previouslySelectedIndex = null;
      isProcessing = false;
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    _stopwatch.stop();
    _flipBackTimer?.cancel();
    _wiggleTimer?.cancel();
    super.dispose();
  }

  String _formatTime(Duration duration) {
    String twoDigits(int n) => n.toString().padLeft(2, '0');
    final minutes = twoDigits(duration.inMinutes.remainder(60));
    final seconds = twoDigits(duration.inSeconds.remainder(60));
    return '$minutes:$seconds';
  }

  Future<void> _loadBestTime() async {
    final prefs = _prefs ??= await SharedPreferences.getInstance();
    final best = prefs.getInt(_difficultyKey());
    if (mounted) {
      setState(() {
        _bestTimeSeconds = best;
      });
    }
  }

  Future<void> _updateBestTime(int secs) async {
    final prefs = _prefs ??= await SharedPreferences.getInstance();
    final current = prefs.getInt(_difficultyKey());

    if (current != null && current <= secs) {
      _bestTimeSeconds = current;
      return;
    }

    await prefs.setInt(_difficultyKey(), secs);
    _bestTimeSeconds = secs;
  }

  String _difficultyKey() => 'best_time_${widget.rows}x${widget.cols}';

  Future<bool> _updateReviewPromptProgress(int stars) async {
    final prefs = _prefs ??= await SharedPreferences.getInstance();

    final int nowMs = DateTime.now().millisecondsSinceEpoch;
    final int snoozeUntilMs = prefs.getInt(_reviewSnoozeUntilMsKey) ?? 0;
    final bool isSnoozed = nowMs < snoozeUntilMs;

    int threeStarStreak = prefs.getInt(_threeStarStreakKey) ?? 0;
    int twoPlusStarCount = prefs.getInt(_twoPlusStarCountKey) ?? 0;

    if (stars >= 3) {
      threeStarStreak++;
      twoPlusStarCount++;
    } else if (stars >= 2) {
      threeStarStreak = 0;
      twoPlusStarCount++;
    } else {
      threeStarStreak = 0;
    }

    final bool reachedThreshold = threeStarStreak >= 3 || twoPlusStarCount >= 6;
    final bool shouldPrompt = reachedThreshold && !isSnoozed;

    if (shouldPrompt) {
      threeStarStreak = 0;
      twoPlusStarCount = 0;
    }

    await prefs.setInt(_threeStarStreakKey, threeStarStreak);
    await prefs.setInt(_twoPlusStarCountKey, twoPlusStarCount);

    return shouldPrompt;
  }

  Future<void> _snoozeReviewPrompt() async {
    final prefs = _prefs ??= await SharedPreferences.getInstance();
    final DateTime snoozeUntil = DateTime.now().add(const Duration(days: 45));

    await prefs.setInt(
      _reviewSnoozeUntilMsKey,
      snoozeUntil.millisecondsSinceEpoch,
    );
    await prefs.setInt(_threeStarStreakKey, 0);
    await prefs.setInt(_twoPlusStarCountKey, 0);
  }

  Future<void> _requestReview() async {
    final InAppReview inAppReview = InAppReview.instance;

    try {
      if (await inAppReview.isAvailable()) {
        await inAppReview.requestReview();
      } else {
        await inAppReview.openStoreListing();
      }
    } catch (_) {
      await inAppReview.openStoreListing();
    }
  }

  List<int> _starThresholds() {
    final int totalCards = widget.rows * widget.cols;

    // Allow more time for larger grids
    if (totalCards <= 8) {
      return [12, 30];
    } else if (totalCards <= 12) {
      return [25, 50];
    } else if (totalCards <= 18) {
      return [40, 80];
    } else {
      return [75, 150];
    }
  }

  void _onCardTap(int index) {
    _forceFlipBackIfPending();

    if (isProcessing || cards[index].isMatched || cards[index].isFaceUp) {
      return;
    }

    SoundEffects.instance.play(Sfx.flip);
    setState(() {
      cards[index] = cards[index].copyWith(isFaceUp: true);

      if (selectedIndex == null) {
        // First card selected
        selectedIndex = index;
      } else {
        // Second card selected
        isProcessing = true;
        moves++;

        if (cards[selectedIndex!].value == cards[index].value) {
          // Match found - let players see the match briefly before disappearing
          Future.delayed(const Duration(milliseconds: 600), () {
            if (mounted) {
              setState(() {
                cards[selectedIndex!] = cards[selectedIndex!].copyWith(
                  isMatched: true,
                );
                cards[index] = cards[index].copyWith(isMatched: true);
                matchedPairs++;
                SoundEffects.instance.play(Sfx.match);

                // Check if game is won
                if (matchedPairs == (widget.rows * widget.cols) ~/ 2) {
                  _showGameWonDialog();
                }

                selectedIndex = null;
                isProcessing = false;
              });
            }
          });
        } else {
          // No match
          previouslySelectedIndex = selectedIndex;
          selectedIndex = index;

          // Flip cards back after a short delay; if player taps early, we cancel this timer
          _flipBackTimer?.cancel();
          _flipBackTimer = Timer(const Duration(milliseconds: 1500), () {
            if (mounted) {
              setState(() {
                cards[previouslySelectedIndex!] =
                    cards[previouslySelectedIndex!].copyWith(isFaceUp: false);
                cards[selectedIndex!] = cards[selectedIndex!].copyWith(
                  isFaceUp: false,
                );
                selectedIndex = null;
                previouslySelectedIndex = null;
                isProcessing = false;
              });
            }
          });

          // Once both cards have turned over (the flip takes 500ms), shake
          // them to show they don't match.
          final mismatched = {previouslySelectedIndex!, index};
          _wiggleTimer?.cancel();
          _wiggleTimer = Timer(const Duration(milliseconds: 500), () {
            if (mounted) {
              SoundEffects.instance.play(Sfx.mismatch);
              setState(() {
                _wiggleSerial++;
                _wigglingCards = mismatched;
              });
            }
          });

          // Allow immediate selection of the next card
          isProcessing = false;
        }
      }
    });
  }

  Future<void> _showGameWonDialog() async {
    // Stop the stopwatch and timer so they don’t keep running
    _stopwatch.stop();
    _timer.cancel();

    // Calculate how many stars to award
    final int secs = _stopwatch.elapsed.inSeconds;
    // Read before _updateBestTime overwrites it. The first finish on a level
    // sets a best time but isn't celebrated as beating one.
    final int? previousBest = _bestTimeSeconds;
    final bool isNewBest = previousBest != null && secs < previousBest;
    _updateBestTime(secs);
    final int bestTimeForDialog = _bestTimeSeconds == null
        ? secs
        : min(_bestTimeSeconds!, secs);
    final thresholds = _starThresholds();
    final int threeStarThreshold = thresholds[0];
    final int twoStarThreshold = thresholds[1];
    final int stars = (secs <= threeStarThreshold)
        ? 3
        : (secs <= twoStarThreshold)
        ? 2
        : 1;
    final bool showReviewPrompt =
        !kInternalBuild && await _updateReviewPromptProgress(stars);
    if (!mounted) return;

    SoundEffects.instance.play(Sfx.confettiPop);
    showGeneralDialog(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.black54, // dim background
      transitionDuration: const Duration(milliseconds: 300),
      pageBuilder: (ctx, anim1, anim2) {
        final size = MediaQuery.of(ctx).size;
        return Container(
          width: size.width * 0.9, // 90% of screen width
          height: size.height * 0.7, // 70% of screen height
          alignment: Alignment.center,
          child: Container(
            padding: const EdgeInsets.all(32), // Increased padding
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24), // Larger border radius
            ),
            child: _GameWonDialogContent(
              stars: stars,
              elapsed: _elapsedTime,
              bestTimeSeconds: bestTimeForDialog,
              isNewBest: isNewBest,
              showReviewPrompt: showReviewPrompt,
              formatTime: _formatTime,
              onReviewPressed: _requestReview,
              onNoThanksPressed: _snoozeReviewPrompt,
              onPlayAgain: () {
                Navigator.of(context).pop();
                _restartGame();
              },
              onGoHome: () {
                Navigator.of(context).pop();
                Navigator.of(context).pop();
              },
            ),
          ),
        );
      },
      transitionBuilder: (ctx, anim1, anim2, child) {
        return Stack(
          fit: StackFit.expand,
          children: [
            FadeTransition(
              opacity: anim1,
              child: ScaleTransition(scale: anim1, child: child),
            ),
            // Outside the scale transition so it covers the whole screen
            // from the first frame. Bigger wins get more; three-star wins
            // fire a second volley as the third star lands.
            ConfettiBurst(
              piecesPerSide: switch (stars) {
                3 => 105,
                2 => 70,
                _ => 40,
              },
              volleys: [
                Duration.zero,
                if (stars == 3) _GameWonDialogContent.starPopTime(2, stars),
              ],
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return OrientationBuilder(
      builder: (context, orientation) {
        bool isLandscape = orientation == Orientation.landscape;
        
        if (isLandscape) {
          // Landscape layout: clock on left, game on right, no AppBar
          return Scaffold(
            backgroundColor: const Color(0xFFe7eaf6), // Set scaffold background
            body: Container(
              color: const Color(0xFFe7eaf6), // Ensure full background coverage
              child: SafeArea(
                child: Row(
                  children: [
                    // Left side: Clock and back button
                    Container(
                      width: 120,
                      color: const Color(0xFFe7eaf6),
                      child: Stack(
                        children: [
                          // Back button in top left
                          Positioned(
                            top: 16,
                            left: 16,
                            child: GestureDetector(
                              onTap: () => Navigator.of(context).pop(),
                              child: const Image(
                                image: AssetImage('lib/icons/back.png'),
                                width: 56,
                                height: 56,
                              ),
                            ),
                          ),
                          // Sound toggle in bottom left, under the back
                          // button
                          const Positioned(
                            bottom: 16,
                            left: 16,
                            child: SoundButton(size: 56),
                          ),
                          // Clock in center
                          Center(
                            child: Text(
                              _formatTime(_elapsedTime),
                              style: GoogleFonts.poppins(
                                color: Colors.black54,
                                fontSize: 32,
                                fontWeight: FontWeight.bold,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.visible, 
                            ),
                          ),
                        ],
                      ),
                    ),
                    // Right side: Game area
                    Expanded(
                      child: _buildGameArea(true), // true for landscape
                    ),
                  ],
                ),
              ),
            ),
          );
        } else {
          // Portrait layout: Keep original AppBar design
          return Scaffold(
            appBar: AppBar(
              backgroundColor: const Color(0xFFe7eaf6),
              elevation: 0,
              centerTitle: true,
              toolbarHeight: 60,
              title: Text(
                _formatTime(_elapsedTime),
                style: GoogleFonts.poppins(
                  color: Colors.black54,
                  fontSize: 48,
                  fontWeight: FontWeight.bold,
                ),
              ),
              actions: const [
                Padding(
                  padding: EdgeInsets.only(right: 12),
                  child: SoundButton(size: 44),
                ),
              ],
            ),
            body: _buildGameArea(false), // false for portrait
          );
        }
      },
    );
  }

  Widget _buildGameArea(bool isLandscape) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final double padding = 4.0; // Even smaller padding
        final double availableWidth = constraints.maxWidth - (padding * 2);
        final double availableHeight = constraints.maxHeight - (padding * 2);

        int displayCols = isLandscape ? widget.rows : widget.cols;
        int displayRows = isLandscape ? widget.cols : widget.rows;

        double cardWidth, cardHeight;
        final double aspectRatio = 1.0;

        final double spacing = 3.0;

        // Calculate card size based on available space
        cardWidth =
            (availableWidth - (spacing * (displayCols - 1))) / displayCols;
        cardHeight = cardWidth / aspectRatio;

        // If cards are too tall, adjust based on height
        if ((cardHeight * displayRows) + (spacing * (displayRows - 1)) >
            availableHeight) {
          cardHeight =
              (availableHeight - (spacing * (displayRows - 1))) / displayRows;
          cardWidth = cardHeight * aspectRatio;
        }

        // Calculate total grid dimensions
        final gridWidth =
            (cardWidth * displayCols) + (spacing * (displayCols - 1));
        final gridHeight =
            (cardHeight * displayRows) + (spacing * (displayRows - 1));

        return Container(
          color: const Color(0xFFe7eaf6),
          padding: EdgeInsets.zero, // Remove all padding
          child: Center(
            child: SizedBox(
              width: gridWidth,
              height: gridHeight,
              child: GridView.count(
                physics: const NeverScrollableScrollPhysics(),
                crossAxisCount: displayCols,
                crossAxisSpacing: spacing, // Use dynamic spacing
                mainAxisSpacing: spacing, // Use dynamic spacing
                childAspectRatio: cardWidth / cardHeight,
                children: isLandscape
                    ? _getLandscapeCardOrder()
                    : List.generate(
                        cards.length,
                        (index) => _buildCard(index),
                      ),
              ),
            ),
          ),
        );
      },
    );
  }

  // Landscape shows the portrait grid transposed: portrait rows become
  // landscape columns, so cards keep their places relative to each other
  // when the device is rotated mid-game.
  List<Widget> _getLandscapeCardOrder() {
    List<Widget> reorderedCards = [];

    // GridView fills row by row; landscape row r is portrait column r.
    for (int col = 0; col < widget.cols; col++) {
      for (int row = 0; row < widget.rows; row++) {
        reorderedCards.add(_buildCard(row * widget.cols + col));
      }
    }

    return reorderedCards;
  }

  Widget _buildCard(int index) {
    final card = cards[index];
    final isFaceUp = card.isFaceUp || card.isMatched;

    return GestureDetector(
      key: ValueKey('card-$index'),
      onTap: () => _onCardTap(index),
      // New per game (see _gameSerial); cards deal in one after another,
      // in step with the shuffle sound.
      child: DealIn(
        key: ValueKey(_gameSerial),
        delay: Duration(milliseconds: 400 * index ~/ cards.length),
        // Matched cards pop and shrink away face up, leaving an empty slot.
        child: MatchPop(
          matched: card.isMatched,
          child: Wiggle(
            trigger: _wigglingCards.contains(index) ? _wiggleSerial : null,
            child: FlipCard(
              front: _buildCardFront(card),
              back: _buildCardBack(),
              flipOn: isFaceUp,
              duration: const Duration(milliseconds: 500),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCardFront(CardModel card) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFffe684),
        borderRadius: BorderRadius.circular(19),
        border: Border.all(color: const Color(0xFF4e5180), width: 6),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.2),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Center(
        child: LayoutBuilder(
          builder: (context, constraints) {
            // For square cards, use the smaller dimension as reference
            final double cardSize = min(constraints.maxWidth, constraints.maxHeight);
            final double imageSize = cardSize * 0.7; // Use 70% of card size for image
            
            return Image.asset(
              'lib/images/${card.value + 1}.png',
              width: imageSize,
              height: imageSize,
              fit: BoxFit.contain,
            );
          },
        ),
      ),
    );
  }

  Widget _buildCardBack() {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF9da2cd),
        borderRadius: BorderRadius.circular(19),
        border: Border.all(color: const Color(0xFF4e5180), width: 6),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.2),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Center(
        child: LayoutBuilder(
          builder: (context, constraints) {
            // Scale icon size based on card size - much larger calculation
            final double iconSize = (constraints.maxWidth + constraints.maxHeight) * 0.25; // Much larger multiplier
            return Image(
              image: AssetImage('lib/images/star.png'),
              width: iconSize.clamp(10.0, 40.0),
              height: iconSize.clamp(10.0, 40.0),
              color: const Color(0xFFfecc4f),
            );
          },
        ),
      ),
    );
  }
}

class _GameWonDialogContent extends StatefulWidget {
  final int stars;
  final Duration elapsed;
  final int? bestTimeSeconds;
  final bool isNewBest;
  final bool showReviewPrompt;
  final String Function(Duration) formatTime;
  final Future<void> Function() onReviewPressed;
  final Future<void> Function() onNoThanksPressed;
  final VoidCallback onPlayAgain;
  final VoidCallback onGoHome;

  _GameWonDialogContent({
    this.stars = 0,
    this.elapsed = Duration.zero,
    this.bestTimeSeconds,
    this.isNewBest = false,
    this.showReviewPrompt = false,
    String Function(Duration)? formatTime,
    Future<void> Function()? onReviewPressed,
    Future<void> Function()? onNoThanksPressed,
    VoidCallback? onPlayAgain,
    VoidCallback? onGoHome,
  }) : formatTime = formatTime ?? _defaultFormatTime,
       onReviewPressed = onReviewPressed ?? _noopAsync,
       onNoThanksPressed = onNoThanksPressed ?? _noopAsync,
       onPlayAgain = onPlayAgain ?? _noop,
       onGoHome = onGoHome ?? _noop;

  static String _defaultFormatTime(Duration duration) {
    String twoDigits(int n) => n.toString().padLeft(2, '0');
    final minutes = twoDigits(duration.inMinutes.remainder(60));
    final seconds = twoDigits(duration.inSeconds.remainder(60));
    return '$minutes:$seconds';
  }

  static Future<void> _noopAsync() async {}

  // Star i animates over [_starStart(i), _starEnd(i)] of the dialog animation.
  static double _starStart(int index) => 0.45 + index * 0.16;
  static double _starEnd(int index) => min(_starStart(index) + 0.32, 1.0);

  // Three-star wins run longer so the bigger spins have room.
  static Duration animationDuration(int stars) =>
      Duration(milliseconds: stars == 3 ? 2800 : 2200);

  /// When star [index] is at its biggest, measured from when the dialog
  /// appears.
  static Duration starPopTime(int index, int stars) {
    final start = _starStart(index);
    // The pop peaks 60% of the way through the star's animation.
    final peak = start + (_starEnd(index) - start) * 0.6;
    return animationDuration(stars) * peak;
  }

  static void _noop() {}

  @override
  State<_GameWonDialogContent> createState() => _GameWonDialogContentState();
}

class _GameWonDialogContentState extends State<_GameWonDialogContent>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _timeProgress;
  late final List<Animation<double>> _starFills;
  late final List<Animation<double>> _starScales;
  late final List<Animation<double>> _starRotations;
  late final Animation<double> _sunburstIn;
  late bool _showReviewPrompt;
  // Haptics and sounds timed to the animation.
  final List<Timer> _effectTimers = [];

  @override
  void initState() {
    super.initState();
    _showReviewPrompt = widget.showReviewPrompt;
    final bool perfect = widget.stars == 3;
    _controller = AnimationController(
      vsync: this,
      duration: _GameWonDialogContent.animationDuration(widget.stars),
    );

    _timeProgress = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.0, 0.45, curve: Curves.easeOutCubic),
    );

    _starFills = List.generate(3, (index) {
      final start = _GameWonDialogContent._starStart(index);
      final end = (start + 0.24).clamp(0.0, 1.0);
      return CurvedAnimation(
        parent: _controller,
        curve: Interval(start, end, curve: Curves.easeOut),
      );
    });

    _starScales = List.generate(3, (index) {
      final start = _GameWonDialogContent._starStart(index);
      final end = _GameWonDialogContent._starEnd(index);
      // Three-star wins pop bigger, the third star most of all.
      final double peak = perfect ? (index == 2 ? 1.7 : 1.4) : 1.28;
      return TweenSequence<double>([
        TweenSequenceItem(
          tween: Tween<double>(
            begin: 0.8,
            end: peak,
          ).chain(CurveTween(curve: Curves.easeOutBack)),
          weight: 60,
        ),
        TweenSequenceItem(
          tween: Tween<double>(
            begin: peak,
            end: 1.0,
          ).chain(CurveTween(curve: Curves.easeInOut)),
          weight: 40,
        ),
      ]).animate(
        CurvedAnimation(
          parent: _controller,
          curve: Interval(start, end, curve: Curves.linear),
        ),
      );
    });

    _starRotations = List.generate(3, (index) {
      final start = _GameWonDialogContent._starStart(index);
      final end = _GameWonDialogContent._starEnd(index);
      final spinDirection = index.isEven ? 1.0 : -1.0;
      // Three-star wins spin each star a full turn, and the third twice.
      final double extraTurns = perfect ? (index == 2 ? 2 : 1) : 0;
      final double spin = 0.35 + extraTurns * 2 * pi;
      return Tween<double>(begin: spin * spinDirection, end: 0.0).animate(
        CurvedAnimation(
          parent: _controller,
          curve: Interval(start, end, curve: Curves.easeOutBack),
        ),
      );
    });

    // Rays fade in as the third star lands on a three-star win.
    _sunburstIn = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.85, 1.0, curve: Curves.easeOut),
    );

    // A very light tick and a rising ding as each earned star lands.
    for (var index = 0; index < widget.stars; index++) {
      _effectTimers.add(
        Timer(_GameWonDialogContent.starPopTime(index, widget.stars), () {
          HapticFeedback.selectionClick();
          SoundEffects.instance.play(SoundEffects.star(index));
        }),
      );
    }
    // A fanfare just after the third star on a three-star win.
    if (perfect) {
      _effectTimers.add(
        Timer(
          _GameWonDialogContent.starPopTime(2, widget.stars) +
              const Duration(milliseconds: 150),
          () => SoundEffects.instance.play(Sfx.fanfare),
        ),
      );
    }
    // A sparkle as the trophy starts to shine on a new best time.
    if (widget.isNewBest) {
      _effectTimers.add(
        Timer(
          _GameWonDialogContent.animationDuration(widget.stars) * 0.45,
          () => SoundEffects.instance.play(Sfx.sparkle),
        ),
      );
    }

    _controller.forward();
  }

  @override
  void dispose() {
    for (final timer in _effectTimers) {
      timer.cancel();
    }
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final displayedSeconds =
            (widget.elapsed.inSeconds * _timeProgress.value).round();

        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // The review bubble and stars share a layer with the sunburst
            // drawn first, so the rays stay behind both.
            Stack(
              clipBehavior: Clip.none,
              children: [
                if (widget.stars == 3)
                  Positioned(
                    left: 0,
                    right: 0,
                    // 300pt square centered on the 60pt star row at the bottom
                    bottom: 30 - 150,
                    height: 300,
                    child: OverflowBox(
                      minWidth: 300,
                      maxWidth: 300,
                      child: Transform.translate(
                        // Centered on the raised middle star
                        offset: const Offset(0, -10),
                        child: Sunburst(progress: _sunburstIn.value),
                      ),
                    ),
                  ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_showReviewPrompt) ...[
                      TweenAnimationBuilder<Offset>(
                        tween: Tween(
                          begin: const Offset(0, -0.30),
                          end: const Offset(0, -0.33),
                        ),
                        duration: const Duration(milliseconds: 500),
                        curve: Curves.easeOutBack,
                        builder: (context, offset, child) {
                          return Transform.translate(
                            offset: Offset(0, offset.dy * 100),
                            child: child,
                          );
                        },
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFfff1ba),
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: const Color(0xFF9da2cd),
                              width: 4,
                            ),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Text(
                                'Like our game? Leave a review!',
                                textAlign: TextAlign.center,
                                style: GoogleFonts.poppins(
                                  color: const Color(0xFF4E5180),
                                  fontWeight: FontWeight.w600,
                                  fontSize: 14,
                                ),
                              ),
                              const SizedBox(height: 5),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  ElevatedButton(
                                    onPressed: widget.onReviewPressed,
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFF4e5180),
                                      foregroundColor: Colors.white,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(30),
                                      ),
                                      minimumSize: const Size(88, 34),
                                    ),
                                    child: Text(
                                      'Review',
                                      style: GoogleFonts.poppins(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 14,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  TextButton(
                                    onPressed: () async {
                                      setState(() {
                                        _showReviewPrompt = false;
                                      });
                                      await widget.onNoThanksPressed();
                                    },
                                    child: Text(
                                      'No thanks',
                                      style: GoogleFonts.poppins(
                                        color: Color(0xFF4E5180),
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                    ],
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: List.generate(3, (index) {
                        final earned = index < widget.stars;
                        final fillAmount = earned ? _starFills[index].value : 0.0;
                        final starColor = Color.lerp(
                          Colors.grey[400],
                          Colors.amber,
                          fillAmount,
                        );

                        return Transform.translate(
                          offset: index == 1 ? const Offset(0, -20) : Offset.zero,
                          child: Transform.rotate(
                            angle:
                                (index - 1) * 0.2 +
                                (earned ? _starRotations[index].value : 0),
                            child: Transform.scale(
                              scale: earned ? _starScales[index].value : 1.0,
                              child: Image(
                                image: const AssetImage('lib/images/star.png'),
                                width: 60,
                                height: 60,
                                color: starColor,
                              ),
                            ),
                          ),
                        );
                      }),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 24),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: const Color(0xFFfff1ba),
                borderRadius: BorderRadius.circular(100),
                border: Border.all(color: const Color(0xFF9da2cd), width: 6),
              ),
              child: Text(
                widget.formatTime(Duration(seconds: displayedSeconds)),
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: const Color(0xFF4E5180),
                  fontSize: 48,
                ),
              ),
            ),
            if (widget.bestTimeSeconds != null) ...[
              const SizedBox(height: 12),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // A trophy instead of a "Best" label; it shines on a new
                  // record once the time has counted up.
                  Shine(
                    active: widget.isNewBest,
                    delay: _GameWonDialogContent.animationDuration(widget.stars) * 0.45,
                    child: const Icon(
                      Icons.emoji_events_rounded,
                      color: Color(0xFFfecc4f),
                      size: 30,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    widget.formatTime(Duration(seconds: widget.bestTimeSeconds!)),
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      color: const Color.fromARGB(255, 206, 206, 206),
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 32),
            Column(
              children: [
                ElevatedButton(
                  onPressed: widget.onPlayAgain,
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.all(20),
                    shape: const CircleBorder(),
                    backgroundColor: const Color(0xFF4e5180),
                    foregroundColor: const Color(0xFFFFFFFF),
                    elevation: 3,
                  ),
                  child: const Icon(Icons.refresh, size: 48, weight: 900),
                ),
                SizedBox(height: 16),
                IconButton(
                  onPressed: widget.onGoHome,
                  style: IconButton.styleFrom(
                    padding: const EdgeInsets.all(12),
                    elevation: 3,
                    shape: const CircleBorder(),
                    backgroundColor: const Color(0xFF4e5180),
                    foregroundColor: const Color(0xFFFFFFFF),
                  ),
                  icon: const Icon(Icons.arrow_back, size: 32, weight: 900),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

@immutable
class CardModel {
  final int value;
  final bool isFaceUp;
  final bool isMatched;

  const CardModel({
    required this.value,
    this.isFaceUp = false,
    this.isMatched = false,
  });

  CardModel copyWith({bool? isFaceUp, bool? isMatched}) {
    return CardModel(
      value: value,
      isFaceUp: isFaceUp ?? this.isFaceUp,
      isMatched: isMatched ?? this.isMatched,
    );
  }
}
