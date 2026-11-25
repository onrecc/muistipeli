import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:muistipeli/game.dart';
import 'package:muistipeli/sound.dart';
import 'package:muistipeli/sound_button.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    GoogleFonts.config.allowRuntimeFetching = false;
    SoundEffects.instance.muted.value = true;
  });

  for (final (name, size) in [
    ('portrait', const Size(402, 874)),
    ('landscape', const Size(874, 402)),
  ]) {
    testWidgets('game screen has a sound toggle in $name', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        const MaterialApp(home: CardMatchingGame(rows: 4, cols: 2)),
      );
      await tester.pump(const Duration(seconds: 1));

      expect(find.byType(SoundButton), findsOneWidget);
      expect(find.byIcon(Icons.volume_off_rounded), findsOneWidget);

      await tester.tap(find.byType(SoundButton));
      await tester.pump();
      expect(SoundEffects.instance.muted.value, isFalse);
      expect(find.byIcon(Icons.volume_up_rounded), findsOneWidget);
    });
  }
}
