import 'package:shared_preferences/shared_preferences.dart';

/// Removes only unscoped legacy Game World progress during ordinary sign-out.
/// Account-owned activity, workout, recording and migration data must survive.
const legacyGameWorldPreferenceKeys = <String>[
  'territory_hex_cells',
  'territory_coins',
  'territory_king_xp',
  'territory_coin_carry_m',
];

Future<void> clearLegacyGameWorldPreferences(SharedPreferences prefs) async {
  for (final key in legacyGameWorldPreferenceKeys) {
    await prefs.remove(key);
  }
}
