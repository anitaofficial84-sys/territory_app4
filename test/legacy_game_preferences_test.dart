import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:territory_app/legacy_game_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('sign-out cleanup removes only legacy Game World preferences', () async {
    SharedPreferences.setMockInitialValues({
      'territory_hex_cells': <String>['cell-a'],
      'territory_coins': 120,
      'territory_king_xp': 340,
      'territory_coin_carry_m': 45.0,
      'territory_activities_v2': '[legacy activity migration]',
      'territory_sync_uid': 'previous-owner-marker',
      'unrelated_setting': true,
    });
    final prefs = await SharedPreferences.getInstance();
    await clearLegacyGameWorldPreferences(prefs);
    for (final key in legacyGameWorldPreferenceKeys) {
      expect(prefs.containsKey(key), isFalse, reason: '$key should be cleared');
    }
    expect(prefs.getString('territory_activities_v2'), '[legacy activity migration]');
    expect(prefs.getString('territory_sync_uid'), 'previous-owner-marker');
    expect(prefs.getBool('unrelated_setting'), isTrue);
  });
}
