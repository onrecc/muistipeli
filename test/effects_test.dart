import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:muistipeli/effects.dart';

void main() {
  double wiggleOffset(WidgetTester tester) => tester
      .widget<FractionalTranslation>(find.descendant(
        of: find.byType(Wiggle),
        matching: find.byType(FractionalTranslation),
      ))
      .translation
      .dx;

  Widget wiggle(Object? trigger) => MaterialApp(
        home: Wiggle(trigger: trigger, child: const SizedBox(key: Key('card'))),
      );

  testWidgets('wiggles once per new trigger and keeps its child',
      (tester) async {
    await tester.pumpWidget(wiggle(null));
    final child = tester.element(find.byKey(const Key('card')));
    expect(wiggleOffset(tester), 0);

    await tester.pumpWidget(wiggle(1));
    await tester.pump(const Duration(milliseconds: 60));
    expect(wiggleOffset(tester), isNot(0));
    expect(tester.element(find.byKey(const Key('card'))), same(child));

    await tester.pump(const Duration(milliseconds: 500));
    expect(wiggleOffset(tester), 0);

    // Same trigger again does nothing; a new one wiggles again.
    await tester.pumpWidget(wiggle(1));
    await tester.pump(const Duration(milliseconds: 60));
    expect(wiggleOffset(tester), 0);
    await tester.pumpWidget(wiggle(2));
    await tester.pump(const Duration(milliseconds: 60));
    expect(wiggleOffset(tester), isNot(0));
  });

  group('MatchPop', () {
    Widget pop(bool matched) => MaterialApp(
          home: MatchPop(
            matched: matched,
            child: const SizedBox(key: Key('card'), width: 80, height: 80),
          ),
        );
    double scale(WidgetTester tester) => tester
        .widget<Transform>(find.descendant(
          of: find.byType(MatchPop),
          matching: find.byType(Transform),
        ))
        .transform
        .storage[0]; // x scale
    double opacity(WidgetTester tester) => tester
        .widget<Opacity>(find.descendant(
          of: find.byType(MatchPop),
          matching: find.byType(Opacity),
        ))
        .opacity;

    testWidgets('pops up, then shrinks away keeping its child',
        (tester) async {
      await tester.pumpWidget(pop(false));
      final child = tester.element(find.byKey(const Key('card')));
      expect((scale(tester), opacity(tester)), (1.0, 1.0));

      await tester.pumpWidget(pop(true));
      await tester.pump(const Duration(milliseconds: 200));
      expect(scale(tester), greaterThan(1.0));
      // Already fading while it pops.
      expect(opacity(tester), allOf(lessThan(1.0), greaterThan(0.5)));
      expect(tester.element(find.byKey(const Key('card'))), same(child));

      await tester.pump(const Duration(milliseconds: 500));
      expect((scale(tester), opacity(tester)), (0.0, 0.0));
    });

    testWidgets('starts gone when built already matched', (tester) async {
      await tester.pumpWidget(pop(true));
      expect(opacity(tester), 0.0);
      // Nothing animates once the app's own first-frame work settles.
      await tester.pump(const Duration(milliseconds: 16));
      expect(tester.binding.hasScheduledFrame, isFalse);
    });
  });

  group('Shine', () {
    Widget shine(bool active) => MaterialApp(
          home: Shine(
            active: active,
            delay: const Duration(milliseconds: 100),
            child: const Icon(Icons.emoji_events_rounded),
          ),
        );

    testWidgets('does nothing when inactive', (tester) async {
      await tester.pumpWidget(shine(false));
      await tester.pump(const Duration(milliseconds: 16));
      expect(find.byType(ShaderMask), findsNothing);
      expect(tester.binding.hasScheduledFrame, isFalse);
    });

    testWidgets('pops after the delay, then keeps gleaming', (tester) async {
      await tester.pumpWidget(shine(true));
      double scale() => tester
          .widget<Transform>(find.descendant(
            of: find.byType(Shine),
            matching: find.byType(Transform),
          ))
          .transform
          .storage[0];

      await tester.pump(const Duration(milliseconds: 50));
      expect(scale(), 1.0);
      await tester.pump(const Duration(milliseconds: 100)); // delay passes
      await tester.pump(const Duration(milliseconds: 150));
      expect(scale(), greaterThan(1.0));

      await tester.pump(const Duration(seconds: 3));
      expect(tester.binding.hasScheduledFrame, isTrue); // gleam repeats
      await tester.pumpWidget(const SizedBox());
    });
  });
}
