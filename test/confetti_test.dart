import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:muistipeli/confetti.dart';

void main() {
  testWidgets('confetti falls off screen and stops animating', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: ConfettiBurst()));
    expect(tester.binding.hasScheduledFrame, isTrue);

    // Every piece is gone well within six seconds.
    for (var i = 0; i < 6 * 60; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('a later volley keeps it going, then it stops', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: ConfettiBurst(volleys: [Duration.zero, Duration(seconds: 3)]),
    ));

    Future<void> runFor(Duration duration) async {
      for (var t = 0; t < duration.inMilliseconds; t += 16) {
        await tester.pump(const Duration(milliseconds: 16));
      }
    }

    // The first volley alone would be finishing; the second is mid-air.
    await runFor(const Duration(seconds: 5));
    expect(tester.binding.hasScheduledFrame, isTrue);

    await runFor(const Duration(seconds: 5));
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('no confetti when reduced motion is on', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: true),
        child: ConfettiBurst(),
      ),
    ));
    // Let the app's own first-frame work settle.
    await tester.pump(const Duration(milliseconds: 16));
    expect(tester.binding.hasScheduledFrame, isFalse);
  });
}
