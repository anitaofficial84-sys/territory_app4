import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'strength_models.dart';

/// The weight unit shown in the Strength screens. Stored data is always kg.
class UnitPrefs {
  UnitPrefs._();

  static const _key = 'weight_unit_v1';

  static final ValueNotifier<WeightUnit> unit = ValueNotifier<WeightUnit>(WeightUnit.kg);

  static Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      unit.value = prefs.getString(_key) == 'lb' ? WeightUnit.lb : WeightUnit.kg;
    } catch (_) {}
  }

  static Future<void> set(WeightUnit u) async {
    unit.value = u;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, u == WeightUnit.lb ? 'lb' : 'kg');
    } catch (_) {}
  }
}
