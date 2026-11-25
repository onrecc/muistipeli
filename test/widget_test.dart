import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:muistipeli/game.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  // Grid (row, column) of each card, keyed by card index.
  Map<int, (int, int)> cardCells(WidgetTester tester, int count) {
    final centers = {
      for (var i = 0; i < count; i++)
        i: tester.getCenter(find.byKey(ValueKey('card-$i'))),
    };
    final xs = centers.values.map((c) => c.dx.round()).toSet().toList()..sort();
    final ys = centers.values.map((c) => c.dy.round()).toSet().toList()..sort();
    return centers.map((i, c) =>
        MapEntry(i, (ys.indexOf(c.dy.round()), xs.indexOf(c.dx.round()))));
  }

  testWidgets('rotating to landscape transposes the card grid',
      (WidgetTester tester) async {
    const rows = 4, cols = 3;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    tester.view.physicalSize = const Size(400, 800);
    await tester.pumpWidget(
      const MaterialApp(home: CardMatchingGame(rows: rows, cols: cols)),
    );
    final portrait = cardCells(tester, rows * cols);

    tester.view.physicalSize = const Size(800, 400);
    await tester.pump();
    final landscape = cardCells(tester, rows * cols);

    for (var i = 0; i < rows * cols; i++) {
      final (r, c) = portrait[i]!;
      expect(portrait[i], (i ~/ cols, i % cols));
      expect(landscape[i], (c, r), reason: 'card $i');
    }

    // Dispose the game so its timers stop.
    await tester.pumpWidget(const SizedBox());
  });
}
