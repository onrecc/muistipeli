import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:muistipeli/game.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The picture card [index] is showing, or null while it's face down.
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

  testWidgets('starting a new game never shows the new pictures',
      (tester) async {
    const count = 8;
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(402, 874);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      const MaterialApp(home: CardMatchingGame(rows: 4, cols: 2)),
    );
    await tester.pump(const Duration(seconds: 1)); // deal in

    // Win the game, remembering each picture once seen.
    final seen = <int, String>{};
    final cleared = <int>{};
    Future<String> flip(int i) async {
      await tester.tap(find.byKey(ValueKey('card-$i')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      return seen[i] = faceUpImage(tester, i)!;
    }

    while (cleared.length < count) {
      final a = List.generate(count, (i) => i)
          .firstWhere((i) => !cleared.contains(i));
      final picture = await flip(a);
      final knownPair = seen.entries
          .where((e) => e.key != a && e.value == picture && !cleared.contains(e.key))
          .map((e) => e.key);
      final b = knownPair.isNotEmpty
          ? knownPair.first
          : List.generate(count, (i) => i).firstWhere(
              (i) => i != a && !cleared.contains(i) && !seen.containsKey(i));
      if (await flip(b) == picture) {
        cleared.addAll([a, b]);
        await tester.pump(const Duration(milliseconds: 800));
      } else {
        await tester.pump(const Duration(milliseconds: 1600));
      }
    }

    // Play again from the win dialog.
    await tester.pump(const Duration(seconds: 3));
    await tester.tap(find.byIcon(Icons.refresh));

    // Every frame while the new cards appear: all face down.
    for (var t = 0; t < 1000; t += 16) {
      await tester.pump(const Duration(milliseconds: 16));
      for (var i = 0; i < count; i++) {
        expect(faceUpImage(tester, i), isNull, reason: 'card $i at ${t}ms');
      }
    }

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  });
}
