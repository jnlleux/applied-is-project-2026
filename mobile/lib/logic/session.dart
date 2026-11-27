// Business Logic Layer: login state. Only the server address and username are
// stored on the device (SharedPreferences); the password is kept in memory only.
import 'package:flutter/foundation.dart' show ChangeNotifier, TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../data/api_client.dart';
import '../data/models.dart';

class Session extends ChangeNotifier {
  /// Optional HTTP client: tests pass a fake server here; the app uses the default.
  final http.Client? httpClient;

  Session({this.httpClient});

  ApiClient? api;
  UserInfo? user;

  bool get isLoggedIn => api != null && user != null;
  bool get isAdmin => user?.isAdmin ?? false;
  bool get isClient => user?.isClient ?? false;

  static String get defaultServer {
    // Android emulator reaches the host computer via 10.0.2.2.
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) return 'http://10.0.2.2:8000';
    return 'http://127.0.0.1:8000';
  }

  Future<(String, String)> lastLogin() async {
    final p = await SharedPreferences.getInstance();
    return (p.getString('server') ?? defaultServer, p.getString('username') ?? '');
  }

  Future<void> login(String server, String username, String password) async {
    final client =
        ApiClient(baseUrl: server.trim(), username: username.trim(), password: password, client: httpClient);
    final info = await client.me(); // throws ApiException(401) for wrong credentials
    api = client;
    user = info;
    final p = await SharedPreferences.getInstance();
    await p.setString('server', server.trim());
    await p.setString('username', username.trim());
    notifyListeners();
  }

  /// Customer sign-up, then normal login with the same credentials.
  Future<void> register(String server, String username, String password, String fullName, String license) async {
    await ApiClient.register(server.trim(),
        username: username.trim(),
        password: password,
        fullName: fullName.trim(),
        license: license.trim(),
        client: httpClient);
    await login(server, username, password);
  }

  void logout() {
    api = null;
    user = null;
    notifyListeners();
  }
}
