import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppState extends ChangeNotifier {
  ThemeMode themeMode = ThemeMode.light;
  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    final index = p.getInt('theme') ?? ThemeMode.light.index;
    themeMode = index >= 0 && index < ThemeMode.values.length
        ? ThemeMode.values[index]
        : ThemeMode.light;
    notifyListeners();
  }

  Future<void> setTheme(ThemeMode mode) async {
    themeMode = mode;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setInt('theme', mode.index);
  }
}
