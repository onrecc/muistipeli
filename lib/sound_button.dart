import 'package:material_ui/material_ui.dart';

import 'sound.dart';

/// Round speaker button that turns the game's sounds on and off.
///
/// Drawn to match lib/icons/Q-mark.png at the same [size]: its circle fills
/// 83 of 85 px from the top-left corner, and the speaker is sized so it
/// looks as heavy as the "?". Turning sound back on plays a card flip as
/// confirmation.
class SoundButton extends StatelessWidget {
  const SoundButton({super.key, this.size = 40});

  final double size;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: SoundEffects.instance.muted,
      builder: (context, muted, _) {
        return Semantics(
          button: true,
          label: muted ? 'Sound off' : 'Sound on',
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () async {
              await SoundEffects.instance.setMuted(!muted);
              if (muted) SoundEffects.instance.play(Sfx.flip);
            },
            child: SizedBox.square(
              dimension: size,
              child: Align(
                alignment: Alignment.topLeft,
                child: Container(
                  width: size * 83 / 85,
                  height: size * 83 / 85,
                  decoration: const BoxDecoration(
                    color: Color(0xFFE7EAF6),
                    shape: BoxShape.circle,
                  ),
                  // The speaker shape fills about 70% of the icon box; this
                  // makes it a little shorter than the "?" because it's much
                  // wider, so the two look equally heavy.
                  child: Icon(
                    muted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                    color: const Color(0xFF4E4A73),
                    size: size * 0.54 / 0.7,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
