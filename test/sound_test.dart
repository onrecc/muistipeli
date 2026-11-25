import 'package:flutter_test/flutter_test.dart';
import 'package:muistipeli/sound.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('sound is off until the player turns it on', () async {
    SharedPreferences.setMockInitialValues({});
    final sounds = SoundEffects.instance;
    sounds.muted.value = false;
    await sounds.preload();
    expect(sounds.muted.value, isTrue);
  });

  test('mute is saved and restored on the next launch', () async {
    SharedPreferences.setMockInitialValues({});
    final sounds = SoundEffects.instance;

    await sounds.setMuted(true);
    expect(sounds.muted.value, isTrue);

    // Simulate a fresh launch reading the saved setting.
    sounds.muted.value = false;
    await sounds.preload();
    expect(sounds.muted.value, isTrue);

    await sounds.setMuted(false);
    await sounds.preload();
    expect(sounds.muted.value, isFalse);
  });
}
