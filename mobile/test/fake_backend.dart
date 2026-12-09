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
  final extras = <Map<String, Object?>>[
    {'id': 1, 'name': 'Балалар орындығы', 'daily_price': 2000, 'description': '0–7 жас'},
    {'id': 2, 'name': 'GPS-навигатор', 'daily_price': 1500, 'description': ''},
  ];
  final rentalExtras = <int, List<int>>{};
  final reviews = <Map<String, Object?>>[];
  final maintenance = <Map<String, Object?>>[];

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

  /// Test helper: a booking created "by someone else" before the UI test starts.
  Map<String, Object?> addRental({int carId = 1, int clientId = 1, String start = '2026-12-07', String end = '2026-12-09'}) {
    final rental = {
      'id': _nextId(rentals), 'car_id': carId, 'client_id': clientId, 'start_date': start, 'end_date': end,
      'daily_rate': 22000, 'qr_token': _token(), 'picked_up_at': null, 'returned_at': null,
      'extras_daily': 0, 'late_fee': 0,
    };
    rentals.add(rental);
    return rental;
  }

  int _tokens = 0;
  String _token() => 'tok${++_tokens}abcdefghijkl'; // unique per booking, like secrets.token_urlsafe

  Map<String, Object?> _ticket(Map<String, Object?> r) => {
        'rental': r,
        'qr': 'AR1:${r['qr_token']}',
        'status': r['returned_at'] != null ? 'returned' : (r['picked_up_at'] != null ? 'active' : 'booked'),
        'car': cars.firstWhere((c) => c['id'] == r['car_id']),
        'client': clients.firstWhere((c) => c['id'] == r['client_id']),
      };

  bool _overlaps(int carId, String start, String end, {int? except}) =>
      rentals.any((r) =>
          r['id'] != except &&
          r['car_id'] == carId &&
          r['returned_at'] == null &&
          (r['start_date'] as String).compareTo(end) < 0 &&
          (r['end_date'] as String).compareTo(start) > 0) ||
      maintenance.any((m) =>
          m['car_id'] == carId &&
          (m['start_date'] as String).compareTo(end) < 0 &&
          (m['end_date'] as String).compareTo(start) > 0);

  List<Map<String, Object?>> _extrasOf(int rentalId) => [
        for (final id in rentalExtras[rentalId] ?? const <int>[]) extras.firstWhere((e) => e['id'] == id)
      ];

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
    if (r.method == 'GET' && path == '/extras') return _json(extras);
    if (r.method == 'GET' && path == '/cars/ratings') {
      final out = <String, Object?>{};
      for (final c in cars) {
        final mine = reviews.where((x) => x['car_id'] == c['id']).toList();
        if (mine.isEmpty) continue;
        final avg = mine.fold<int>(0, (s, x) => s + (x['rating'] as int)) / mine.length;
        out['${c['id']}'] = {'avg': avg, 'count': mine.length};
      }
      return _json(out);
    }
    if (r.method == 'GET' && path == '/cars/available') {
      final q = r.url.queryParameters;
      return _json(cars.where((c) => !_overlaps(c['id'] as int, q['start_date']!, q['end_date']!)).toList());
    }
    final carReviews = RegExp(r'^/cars/(\d+)/reviews$').firstMatch(path);
    if (carReviews != null) {
      final id = int.parse(carReviews.group(1)!);
      return _json([
        for (final x in reviews.where((x) => x['car_id'] == id)) {...x, 'author': 'Ару'}
      ]);
    }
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
    if (path == '/reviews') {
      if (!staff) return _err(403);
      return _json([
        for (final x in reviews) {...x, 'client': 'Ару Нұрлан', 'car': 'Toyota Camry', 'plate': 'DEMO-002'}
      ]);
    }
    final reviewId = RegExp(r'^/reviews/(\d+)$').firstMatch(path);
    if (reviewId != null && r.method == 'DELETE') {
      if (role != 'admin') return _err(403);
      reviews.removeWhere((x) => x['id'] == int.parse(reviewId.group(1)!));
      return http.Response('', 204);
    }
    if (path == '/maintenance') {
      if (!staff) return _err(403);
      if (r.method == 'GET') return _json(maintenance);
      if (role != 'admin') return _err(403);
      final carId = body!['car_id'] as int;
      if (_overlaps(carId, body['start_date'] as String, body['end_date'] as String)) return _err(409);
      final m = {'id': _nextId(maintenance), ...body};
      maintenance.add(m);
      return _json(m, 201);
    }
    final mId = RegExp(r'^/maintenance/(\d+)$').firstMatch(path);
    if (mId != null && r.method == 'DELETE') {
      if (role != 'admin') return _err(403);
      maintenance.removeWhere((x) => x['id'] == int.parse(mId.group(1)!));
      return http.Response('', 204);
    }
    final rExtras = RegExp(r'^/rentals/(\d+)/extras$').firstMatch(path);
    if (rExtras != null) return _json(_extrasOf(int.parse(rExtras.group(1)!)));
    if (path == '/me/reviews') {
      if (role != 'client') return _err(403);
      return _json(reviews.where((x) => x['client_id'] == user['client_id']).toList());
    }
    final mine = RegExp(r'^/me/rentals/(\d+)/(extend|review)$').firstMatch(path);
    if (mine != null && r.method == 'POST') {
      if (role != 'client') return _err(403);
      final rental = rentals.where((x) => x['id'] == int.parse(mine.group(1)!) && x['client_id'] == user['client_id']);
      if (rental.isEmpty) return _err(404);
      final x = rental.first;
      if (mine.group(2) == 'extend') {
        final end = body!['end_date'] as String;
        if (end.compareTo(x['end_date'] as String) <= 0) return _err(422);
        if (_overlaps(x['car_id'] as int, x['end_date'] as String, end, except: x['id'] as int)) return _err(409);
        x['end_date'] = end;
        return _json(x);
      }
      if (x['returned_at'] == null) return _err(409);
      if (reviews.any((v) => v['rental_id'] == x['id'])) return _err(409);
      final review = {
        'id': _nextId(reviews), 'rental_id': x['id'], 'car_id': x['car_id'], 'client_id': x['client_id'],
        'rating': body!['rating'], 'comment': body['comment'] ?? '', 'created_at': '2026-12-08T12:00:00+05:00',
      };
      reviews.add(review);
      return _json(review, 201);
    }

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
      final rental = {'id': _nextId(rentals), ...body, 'qr_token': _token(), 'picked_up_at': null, 'returned_at': null};
      rentals.add(rental);
      return _json(rental, 201);
    }

    final qr = RegExp(r'^/rentals/qr/(.+)$').firstMatch(path);
    if (qr != null) {
      if (!staff) return _err(403);
      var code = Uri.decodeComponent(qr.group(1)!);
      if (code.startsWith('AR1:')) code = code.substring(4);
      final found = rentals.where((r) => r['qr_token'] == code);
      return found.isEmpty ? _err(404) : _json(_ticket(found.first));
    }
    final act = RegExp(r'^/rentals/(\d+)/(pickup|return)$').firstMatch(path);
    if (act != null && r.method == 'POST') {
      if (role != 'admin') return _err(403);
      final rental = rentals.firstWhere((x) => x['id'] == int.parse(act.group(1)!));
      if (act.group(2) == 'pickup') {
        if (rental['picked_up_at'] != null) return _err(409);
        rental['picked_up_at'] = '2026-12-07T10:00:00+05:00';
      } else {
        if (rental['picked_up_at'] == null || rental['returned_at'] != null) return _err(409);
        rental['returned_at'] = '2026-12-09T18:00:00+05:00';
      }
      return _json(_ticket(rental));
    }
    if (path == '/stats') {
      if (!staff) return _err(403);
      final days = int.tryParse(r.url.queryParameters['days'] ?? '30') ?? 30;
      final total = rentals.fold<int>(0, (sum, x) {
        final d = DateTime.parse(x['end_date'] as String).difference(DateTime.parse(x['start_date'] as String));
        return sum + d.inDays * (x['daily_rate'] as int);
      });
      return _json({
        'cars_total': cars.length,
        'cars_on_road': rentals.where((x) => x['picked_up_at'] != null && x['returned_at'] == null).length,
        'clients_total': clients.length,
        'rentals_total': rentals.length,
        'revenue_total': total,
        'statuses': {'booked': rentals.where((x) => x['picked_up_at'] == null).length, 'active': 0, 'overdue': 0,
          'returned': 0, 'expired': 0},
        'revenue_by_category': {'Комфорт': total},
        'top_cars': [if (total > 0) {'car': 'Toyota Camry', 'revenue': total}],
        'rentals_per_day': [for (var i = 0; i < days; i++) {'date': '2026-12-${(i % 28 + 1).toString().padLeft(2, '0')}', 'count': i % 3 == 0 ? 1 : 0}],
        'pickups_today': 1,
        'returns_today': 0,
      });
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
        final chosen = ((body['extra_ids'] as List?) ?? const []).cast<int>();
        if (chosen.any((id) => !extras.any((e) => e['id'] == id))) return _err(422);
        final rental = {
          'id': _nextId(rentals),
          'car_id': carId,
          'client_id': user['client_id'],
          'start_date': body['start_date'],
          'end_date': body['end_date'],
          'daily_rate': rate,
          'qr_token': _token(),
          'picked_up_at': null,
          'returned_at': null,
          'extras_daily': [for (final id in chosen) extras.firstWhere((e) => e['id'] == id)['daily_price'] as int]
              .fold<int>(0, (s, v) => s + v),
          'late_fee': 0,
        };
        rentals.add(rental);
        rentalExtras[rental['id'] as int] = chosen;
        return _json(rental, 201);
      }
    }
    return _err(404);
  }
}
