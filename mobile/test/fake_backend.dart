// In-memory imitation of the AutoRent FastAPI server for integration-style
// widget tests: same routes, roles and status codes (401/403/404/409/422).
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class FakeBackend {
  static const password = 'TestPassword2026';

  final users = <String, Map<String, Object?>>{
    'admin': {'role': 'admin'},
    'reader': {'role': 'viewer'},
    'aru': {'role': 'client', 'client_id': 1},
  };
  final categories = <Map<String, Object?>>[
    {'id': 1, 'name': 'Эконом', 'daily_rate': 15000},
    {'id': 2, 'name': 'Комфорт', 'daily_rate': 22000},
  ];
  final cars = <Map<String, Object?>>[
    {'id': 1, 'brand': 'Toyota', 'model': 'Camry', 'plate': 'DEMO-002', 'category_id': 2},
    {'id': 2, 'brand': 'Hyundai', 'model': 'Accent', 'plate': 'DEMO-001', 'category_id': 1},
  ];
  final clients = <Map<String, Object?>>[
    {'id': 1, 'full_name': 'Ару Нұрлан', 'license_number': 'KZ-111'},
  ];
  final rentals = <Map<String, Object?>>[];

  /// When true every request fails like a lost connection.
  bool offline = false;
  final requests = <String>[];

  late final http.Client client = MockClient(_handle);

  Map<String, Object?>? _user(http.Request r) {
    final h = r.headers['authorization'] ?? r.headers['Authorization'];
    if (h == null || !h.startsWith('Basic ')) return null;
    final parts = utf8.decode(base64Decode(h.substring(6))).split(':');
    if (parts.length != 2 || parts[1] != password) return null;
    final u = users[parts[0]];
    return u == null ? null : {...u, 'username': parts[0]};
  }

  http.Response _json(Object? body, [int status = 200]) => http.Response.bytes(
      utf8.encode(jsonEncode(body)), status,
      headers: {'content-type': 'application/json; charset=utf-8'});

  http.Response _err(int status) => _json({'detail': 'error'}, status);

  int _nextId(List<Map<String, Object?>> list) =>
      list.fold<int>(0, (m, e) => (e['id'] as int) > m ? e['id'] as int : m) + 1;

  bool _overlaps(int carId, String start, String end) => rentals.any((r) =>
      r['car_id'] == carId &&
      (r['start_date'] as String).compareTo(end) < 0 &&
      (r['end_date'] as String).compareTo(start) > 0);

  Future<http.Response> _handle(http.Request r) async {
    if (offline) throw http.ClientException('network is unreachable');
    final path = r.url.path;
    requests.add('${r.method} $path');
    final body = r.body.isEmpty ? null : jsonDecode(r.body) as Map<String, dynamic>;

    if (r.method == 'POST' && path == '/auth/register') {
      if (users.containsKey(body!['username'])) return _err(409);
      final id = _nextId(clients);
      clients.add({'id': id, 'full_name': body['full_name'], 'license_number': body['license_number']});
      users[body['username'] as String] = {'role': 'client', 'client_id': id};
      return _json({'username': body['username'], 'role': 'client', 'client_id': id}, 201);
    }
    if (r.method == 'GET' && path == '/categories') return _json(categories);
    if (r.method == 'GET' && path == '/cars') {
      final q = (r.url.queryParameters['search'] ?? '').toLowerCase();
      return _json(cars.where((c) => '${c['brand']} ${c['model']} ${c['plate']}'.toLowerCase().contains(q)).toList());
    }

    final user = _user(r);
    if (user == null) return _err(401);
    final role = user['role'];
    final staff = role == 'admin' || role == 'viewer';

    if (path == '/auth/me') return _json(user);

    if (r.method == 'GET' && path == '/clients') return staff ? _json(clients) : _err(403);
    if (r.method == 'GET' && path == '/rentals') return staff ? _json(rentals) : _err(403);

    if (r.method == 'POST' && path == '/cars') {
      if (role != 'admin') return _err(403);
      if (cars.any((c) => c['plate'] == body!['plate'])) return _err(409);
      final car = {'id': _nextId(cars), ...body!};
      cars.add(car);
      return _json(car, 201);
    }
    if (r.method == 'POST' && path == '/rentals') {
      if (role != 'admin') return _err(403);
      if (_overlaps(body!['car_id'] as int, body['start_date'] as String, body['end_date'] as String)) {
        return _err(409);
      }
      final rental = {'id': _nextId(rentals), ...body};
      rentals.add(rental);
      return _json(rental, 201);
    }

    final busy = RegExp(r'^/cars/(\d+)/busy$').firstMatch(path);
    if (busy != null) {
      final id = int.parse(busy.group(1)!);
      return _json([
        for (final r in rentals.where((r) => r['car_id'] == id))
          {'start_date': r['start_date'], 'end_date': r['end_date']}
      ]);
    }
    if (path == '/me/client') {
      if (role != 'client') return _err(403);
      return _json(clients.firstWhere((c) => c['id'] == user['client_id']));
    }
    if (path == '/me/rentals') {
      if (role != 'client') return _err(403);
      if (r.method == 'GET') return _json(rentals.where((x) => x['client_id'] == user['client_id']).toList());
      if (r.method == 'POST') {
        final carId = body!['car_id'] as int;
        if (_overlaps(carId, body['start_date'] as String, body['end_date'] as String)) return _err(409);
        final car = cars.firstWhere((c) => c['id'] == carId);
        final rate = categories.firstWhere((c) => c['id'] == car['category_id'])['daily_rate'];
        final rental = {
          'id': _nextId(rentals),
          'car_id': carId,
          'client_id': user['client_id'],
          'start_date': body['start_date'],
          'end_date': body['end_date'],
          'daily_rate': rate,
        };
        rentals.add(rental);
        return _json(rental, 201);
      }
    }
    return _err(404);
  }
}
