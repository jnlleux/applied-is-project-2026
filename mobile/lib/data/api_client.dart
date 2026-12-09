// Data Layer: REST client for the AutoRent FastAPI backend (HTTP Basic, JSON).
// Successful list responses are cached on the device, so the last loaded data
// can still be viewed when the server or the internet is unavailable.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';

/// Error shown to the user. The message never contains the password.
class ApiException implements Exception {
  final int? status;
  final String message;

  const ApiException(this.message, {this.status});

  bool get isNetwork => status == null;

  @override
  String toString() => message;
}

class ApiClient {
  final String baseUrl;
  final String _auth;
  final String _user;
  final http.Client _http;

  /// true while the data on screen comes from the offline cache.
  final ValueNotifier<bool> offline = ValueNotifier(false);

  ApiClient({required String baseUrl, required String username, required String password, http.Client? client})
      : baseUrl = baseUrl.endsWith('/') ? baseUrl.substring(0, baseUrl.length - 1) : baseUrl,
        _auth = 'Basic ${base64Encode(utf8.encode('$username:$password'))}',
        _user = username,
        _http = client ?? http.Client();

  Map<String, String> get _headers => {'Authorization': _auth, 'Content-Type': 'application/json'};

  Future<http.Response> _raw(String method, String path, [Object? body]) async {
    final req = http.Request(method, Uri.parse('$baseUrl$path'))..headers.addAll(_headers);
    if (body != null) req.body = jsonEncode(body);
    try {
      // Timeout covers both connecting and reading the body.
      return await _http.send(req).then(http.Response.fromStream).timeout(const Duration(seconds: 10));
    } on TimeoutException {
      throw const ApiException('Сервер жауап бермеді. Интернетті тексеріңіз.');
    } catch (_) {
      throw const ApiException('Серверге қосылу мүмкін емес. Мекенжай мен желіні тексеріңіз.');
    }
  }

  Future<dynamic> _send(String method, String path, [Object? body]) async {
    final res = await _raw(method, path, body);
    if (res.statusCode >= 200 && res.statusCode < 300) {
      offline.value = false;
      return res.body.isEmpty ? null : jsonDecode(utf8.decode(res.bodyBytes));
    }
    throw ApiException(messageFor(res.statusCode), status: res.statusCode);
  }

  /// GET a list; on network failure fall back to the copy saved last time.
  Future<List<dynamic>> _list(String path, {bool cache = true}) async {
    // Per server and per user: one customer must never see another's cached bookings.
    final key = 'cache:$baseUrl|$_user$path';
    try {
      final data = await _send('GET', path) as List<dynamic>;
      if (cache) {
        final p = await SharedPreferences.getInstance();
        await p.setString(key, jsonEncode(data));
      }
      return data;
    } on ApiException catch (e) {
      if (!e.isNetwork || !cache) rethrow;
      final saved = (await SharedPreferences.getInstance()).getString(key);
      if (saved == null) rethrow;
      offline.value = true;
      return jsonDecode(saved) as List<dynamic>;
    }
  }

  static String messageFor(int status) {
    switch (status) {
      case 401:
        return 'Логин немесе құпия сөз қате';
      case 403:
        return 'Бұл әрекет тек әкімшіге рұқсат етілген';
      case 404:
        return 'Жазба табылмады (басқа қолданушы өшірген болуы мүмкін)';
      case 409:
        return 'Қақтығыс: жазба қайталанады, бос емес немесе басқа жазбаларда қолданылады';
      case 422:
        return 'Деректер дұрыс емес (бос өріс немесе қате мән)';
    }
    return 'Сервер қатесі ($status)';
  }

  // ---------- Auth ----------
  Future<UserInfo> me() async {
    final j = await _send('GET', '/auth/me') as Map<String, dynamic>;
    return UserInfo(username: j['username'] as String, role: j['role'] as String, clientId: j['client_id'] as int?);
  }

  /// Public self-registration of a customer (role client). No auth header needed.
  static Future<void> register(String baseUrl,
      {required String username,
      required String password,
      required String fullName,
      required String license,
      http.Client? client}) async {
    final api = ApiClient(baseUrl: baseUrl, username: '', password: '', client: client);
    try {
      await api._send('POST', '/auth/register',
          {'username': username, 'password': password, 'full_name': fullName, 'license_number': license});
    } on ApiException catch (e) {
      if (e.status == 409) throw const ApiException('Бұл логин немесе куәлік нөмірі тіркелген', status: 409);
      if (e.status == 422) {
        throw const ApiException('Құпия сөз: кемінде 12 таңба, әріп пен сан. Логин: 3+ латын әрпі/сан', status: 422);
      }
      rethrow;
    }
  }

  // ---------- Customer self-service (role client) ----------
  Future<Client> myClient() async => Client.fromJson(await _send('GET', '/me/client'));
  Future<List<Rental>> myRentals() async => (await _list('/me/rentals')).map((e) => Rental.fromJson(e)).toList();
  Future<List<BusyPeriod>> busy(int carId) async =>
      (await _send('GET', '/cars/$carId/busy') as List).map((e) => BusyPeriod.fromJson(e)).toList();
  Future<Rental> book(int carId, DateTime start, DateTime end, {List<int> extraIds = const []}) async =>
      Rental.fromJson(await _send('POST', '/me/rentals', {
        'car_id': carId,
        'start_date': isoDate(start),
        'end_date': isoDate(end),
        if (extraIds.isNotEmpty) 'extra_ids': extraIds,
      }));
  Future<void> cancelMyRental(int id) => _send('DELETE', '/me/rentals/$id');

  /// Moves the return date later (409 when the next booking or a workshop visit is in the way).
  Future<Rental> extendMyRental(int id, DateTime newEnd) async =>
      Rental.fromJson(await _send('POST', '/me/rentals/$id/extend', {'end_date': isoDate(newEnd)}));
  Future<Review> leaveReview(int rentalId, int rating, String comment) async => Review.fromJson(
      await _send('POST', '/me/rentals/$rentalId/review', {'rating': rating, 'comment': comment}));
  Future<List<Review>> myReviews() async =>
      (await _send('GET', '/me/reviews') as List).map((e) => Review.fromJson(e)).toList();

  // ---------- Extras, reviews, availability (public) ----------
  Future<List<Extra>> extras() async => (await _list('/extras')).map((e) => Extra.fromJson(e)).toList();
  Future<List<Extra>> rentalExtras(int rentalId) async =>
      (await _send('GET', '/rentals/$rentalId/extras') as List).map((e) => Extra.fromJson(e)).toList();
  Future<List<Review>> carReviews(int carId) async =>
      (await _send('GET', '/cars/$carId/reviews') as List).map((e) => Review.fromJson(e)).toList();
  Future<Map<int, CarRating>> ratings() async {
    final j = await _send('GET', '/cars/ratings') as Map<String, dynamic>;
    return {
      for (final e in j.entries)
        int.parse(e.key): CarRating(((e.value as Map)['avg'] as num).toDouble(), (e.value as Map)['count'] as int)
    };
  }

  /// Ids of cars free for the whole period (no booking, no workshop visit).
  Future<Set<int>> availableCarIds(DateTime start, DateTime end) async =>
      (await _send('GET', '/cars/available?start_date=${isoDate(start)}&end_date=${isoDate(end)}') as List)
          .map((e) => (e as Map<String, dynamic>)['id'] as int)
          .toSet();

  // ---------- Staff: reviews and workshop log ----------
  Future<List<Review>> allReviews() async =>
      (await _send('GET', '/reviews') as List).map((e) => Review.fromJson(e)).toList();
  Future<void> deleteReview(int id) => _send('DELETE', '/reviews/$id');
  Future<List<Maintenance>> maintenance() async =>
      (await _list('/maintenance')).map((e) => Maintenance.fromJson(e)).toList();
  Future<Maintenance> createMaintenance(
          {required int carId, required DateTime start, required DateTime end, required String reason, int cost = 0}) async =>
      Maintenance.fromJson(await _send('POST', '/maintenance', {
        'car_id': carId,
        'start_date': isoDate(start),
        'end_date': isoDate(end),
        'reason': reason,
        'cost': cost,
      }));
  Future<void> deleteMaintenance(int id) => _send('DELETE', '/maintenance/$id');

  // ---------- Categories (tariffs) ----------
  Future<List<Category>> categories() async => (await _list('/categories')).map((e) => Category.fromJson(e)).toList();
  Future<Category> createCategory(String name, int rate) async =>
      Category.fromJson(await _send('POST', '/categories', {'name': name, 'daily_rate': rate}));
  Future<Category> updateCategory(int id, String name, int rate) async =>
      Category.fromJson(await _send('PUT', '/categories/$id', {'name': name, 'daily_rate': rate}));
  Future<void> deleteCategory(int id) => _send('DELETE', '/categories/$id');

  // ---------- Cars ----------
  Future<List<Car>> cars({String search = ''}) async {
    final path = search.isEmpty ? '/cars' : '/cars?search=${Uri.encodeQueryComponent(search)}';
    return (await _list(path, cache: search.isEmpty)).map((e) => Car.fromJson(e)).toList();
  }

  // Writes are never queued offline: only the server can check overlaps and roles.
  Future<Car> createCar(Map<String, dynamic> data) async => Car.fromJson(await _send('POST', '/cars', data));

  Future<Car> updateCar(int id, Map<String, dynamic> data) async =>
      Car.fromJson(await _send('PUT', '/cars/$id', data));
  Future<void> deleteCar(int id) => _send('DELETE', '/cars/$id');

  // ---------- Clients ----------
  Future<List<Client>> clients({String search = ''}) async {
    final path = search.isEmpty ? '/clients' : '/clients?search=${Uri.encodeQueryComponent(search)}';
    return (await _list(path, cache: search.isEmpty)).map((e) => Client.fromJson(e)).toList();
  }

  Future<Client> createClient(String fullName, String license) async => Client.fromJson(
      await _send('POST', '/clients', {'full_name': fullName, 'license_number': license}));
  Future<Client> updateClient(int id, String fullName, String license) async => Client.fromJson(
      await _send('PUT', '/clients/$id', {'full_name': fullName, 'license_number': license}));
  Future<void> deleteClient(int id) => _send('DELETE', '/clients/$id');

  // ---------- Rentals (bookings) ----------
  Future<List<Rental>> rentals() async => (await _list('/rentals')).map((e) => Rental.fromJson(e)).toList();

  Map<String, dynamic> _rentalBody(int carId, int clientId, DateTime start, DateTime end, int rate) => {
        'car_id': carId,
        'client_id': clientId,
        'start_date': isoDate(start),
        'end_date': isoDate(end),
        'daily_rate': rate,
      };

  Future<Rental> createRental(
          {required int carId,
          required int clientId,
          required DateTime start,
          required DateTime end,
          required int dailyRate}) async =>
      Rental.fromJson(await _send('POST', '/rentals', _rentalBody(carId, clientId, start, end, dailyRate)));

  Future<Rental> updateRental(int id,
          {required int carId,
          required int clientId,
          required DateTime start,
          required DateTime end,
          required int dailyRate}) async =>
      Rental.fromJson(await _send('PUT', '/rentals/$id', _rentalBody(carId, clientId, start, end, dailyRate)));

  Future<void> deleteRental(int id) => _send('DELETE', '/rentals/$id');

  // ---------- QR ticket, hand-over and return (staff) ----------
  /// [code] is the scanned text "AR1:<token>" or the bare token typed by hand.
  Future<Ticket> findByQr(String code) async =>
      Ticket.fromJson(await _send('GET', '/rentals/qr/${Uri.encodeComponent(code.trim())}'));
  Future<Ticket> pickup(int rentalId) async => Ticket.fromJson(await _send('POST', '/rentals/$rentalId/pickup'));
  Future<Ticket> returnCar(int rentalId) async => Ticket.fromJson(await _send('POST', '/rentals/$rentalId/return'));

  /// Dashboard numbers computed on the server (see app/routers/qr.py).
  Future<Map<String, dynamic>> stats({int days = 30}) async =>
      await _send('GET', '/stats?days=$days') as Map<String, dynamic>;

  static String isoDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}
