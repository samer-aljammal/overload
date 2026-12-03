import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Small preferences that aren't training data.
class SettingsRepository extends ChangeNotifier {
  SettingsRepository(SharedPreferences prefs) : _prefs = prefs;

  final SharedPreferences _prefs;

  static const _incrementKey = 'increment_kg';
  static const _onboardedKey = 'onboarded';

  /// The smallest jump the app will suggest. 2.5 kg is a pair of 1.25 kg
  /// plates, the most common smallest step in a commercial gym.
  double get increment => _prefs.getDouble(_incrementKey) ?? 2.5;

  Future<void> setIncrement(double value) async {
    await _prefs.setDouble(_incrementKey, value);
    notifyListeners();
  }

  static const _themeKey = 'theme_mode';

  /// System by default; the gym is often dim, so dark is one tap away.
  ThemeMode get themeMode => ThemeMode.values.firstWhere(
    (m) => m.name == _prefs.getString(_themeKey),
    orElse: () => ThemeMode.system,
  );

  Future<void> setThemeMode(ThemeMode mode) async {
    await _prefs.setString(_themeKey, mode.name);
    notifyListeners();
  }

  static const _proteinKey = 'protein_target_g';
  static const _kcalKey = 'kcal_target';

  /// Daily targets; null until set.
  int? get proteinTarget => _prefs.getInt(_proteinKey);
  int? get calorieTarget => _prefs.getInt(_kcalKey);

  Future<void> setTargets({int? protein, int? calories}) async {
    if (protein == null) {
      await _prefs.remove(_proteinKey);
    } else {
      await _prefs.setInt(_proteinKey, protein);
    }
    if (calories == null) {
      await _prefs.remove(_kcalKey);
    } else {
      await _prefs.setInt(_kcalKey, calories);
    }
    notifyListeners();
  }

  static const _inviteKey = 'photo_invite_code';

  /// The code that unlocks the photo estimate on the shared server.
  String get inviteCode => _prefs.getString(_inviteKey) ?? '';

  Future<void> setInviteCode(String code) async {
    await _prefs.setString(_inviteKey, code.trim());
    notifyListeners();
  }

  bool get onboarded => _prefs.getBool(_onboardedKey) ?? false;

  Future<void> setOnboarded() async {
    await _prefs.setBool(_onboardedKey, true);
    notifyListeners();
  }
}
