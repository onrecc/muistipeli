import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:muistipeli/game.dart';
import 'package:muistipeli/help.dart';
import 'package:muistipeli/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

// iPhone 17 in landscape, with its equal left/right safe-area insets.
void useLandscapePhone(WidgetTester tester) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(874, 402);
  tester.view.padding = const FakeViewPadding(left: 62, right: 62, bottom: 21);
  tester.view.viewPadding = const FakeViewPadding(left: 62, right: 62, bottom: 21);
  addTearDown(tester.view.reset);
}

String? faceUpImage(WidgetTester tester, int index) {
  final images = find.descendant(
    of: find.byKey(ValueKey('card-$index')),
    matching: find.byType(Image),
  );
  for (final element in images.evaluate()) {
    final image = (element.widget as Image).image;
    if (image is AssetImage && image.assetName != 'lib/images/star.png') {
      return image.assetName;
    }
  }
  return null;
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets('tapping a card in landscape flips that card', (tester) async {
    useLandscapePhone(tester);
    const rows = 6, cols = 4;

    for (var i = 0; i < rows * cols; i++) {
      await tester.pumpWidget(MaterialApp(
        key: UniqueKey(),
        home: const CardMatchingGame(rows: rows, cols: cols),
      ));
      // Let the cards finish dealing in.
      await tester.pump(const Duration(seconds: 1));
      final rect = tester.getRect(find.byKey(ValueKey('card-$i')));
      // Off-center (cards have rounded corners), so a neighbour's hitbox
      // overlapping this card would show up.
      await tester.tapAt(rect.topLeft + Offset(rect.width * 0.2, rect.height * 0.2));
      await tester.pump(); // starts the flip animation
      await tester.pump(const Duration(milliseconds: 600));

      expect(faceUpImage(tester, i), isNotNull, reason: 'card $i');
      for (var j = 0; j < rows * cols; j++) {
        if (j != i) expect(faceUpImage(tester, j), isNull, reason: 'card $j after tapping $i');
      }
    }
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('landscape home screen: level cards and help button are tappable',
      (tester) async {
    useLandscapePhone(tester);
    // The size tag deliberately overlaps the preview grid by a few pixels.
    final originalOnError = FlutterError.onError;
    FlutterError.onError = (details) {
      if (!details.exceptionAsString().contains('overflowed')) {
        originalOnError?.call(details);
      }
    };

    for (final (label, rows, cols) in [('2×4', 4, 2), ('3×4', 4, 3)]) {
      await tester.pumpWidget(MyApp(key: UniqueKey()));
      await tester.pumpAndSettle();

      final card = find.ancestor(
        of: find.text(label),
        matching: find.byType(GestureDetector),
      ).last;
      final rect = tester.getRect(card);
      // Top of the preview grid, well away from the size tag.
      await tester.tapAt(Offset(rect.center.dx, rect.top + rect.height * 0.25));
      await tester.pumpAndSettle();

      final game = tester.widget<CardMatchingGame>(find.byType(CardMatchingGame));
      expect((game.rows, game.cols), (rows, cols), reason: label);
      await tester.pumpWidget(const SizedBox());
    }

    await tester.pumpWidget(MyApp(key: UniqueKey()));
    await tester.pumpAndSettle();
    await tester.tap(find.image(const AssetImage('lib/icons/Q-mark.png')));
    await tester.pumpAndSettle();
    expect(find.byType(HelpPage), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    FlutterError.onError = originalOnError;
  });
}
