// Business Logic Layer: device preferences — theme (light/dark), language
// (Kazakh/Russian) and favourite cars. Stored in SharedPreferences.
import 'package:flutter/foundation.dart' show ChangeNotifier;
import 'package:shared_preferences/shared_preferences.dart';

class AppSettings extends ChangeNotifier {
  bool dark = false;
  String language = 'kk'; // kk | ru
  final Set<int> favorites = {};

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    dark = p.getBool('dark') ?? false;
    language = p.getString('language') ?? 'kk';
    favorites
      ..clear()
      ..addAll((p.getStringList('favorites') ?? const []).map(int.tryParse).whereType<int>());
    notifyListeners();
  }

  Future<void> setDark(bool value) async {
    dark = value;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setBool('dark', value);
  }

  Future<void> setLanguage(String value) async {
    language = value;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setString('language', value);
  }

  bool isFavorite(int carId) => favorites.contains(carId);

  Future<void> toggleFavorite(int carId) async {
    if (!favorites.remove(carId)) favorites.add(carId);
    notifyListeners();
    await (await SharedPreferences.getInstance())
        .setStringList('favorites', favorites.map((e) => '$e').toList());
  }
}
