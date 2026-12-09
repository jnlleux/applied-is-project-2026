// Integration-style tests: the whole app (UI -> logic -> ApiClient) against an
// in-memory fake server, so complete user scenarios run without a real backend.
import 'package:autorent_mobile/data/api_client.dart';
import 'package:autorent_mobile/logic/session.dart';
import 'package:autorent_mobile/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_backend.dart';

void main() {
  late FakeBackend backend;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    backend = FakeBackend();
  });

  Future<void> start(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(AutoRentApp(session: Session(httpClient: backend.client)));
    await tester.pumpAndSettle();
  }

  Future<void> login(WidgetTester tester, String username, [String password = FakeBackend.password]) async {
    await tester.enterText(find.byKey(const Key('login_username')), username);
    await tester.enterText(find.byKey(const Key('login_password')), password);
    await tester.tap(find.byKey(const Key('login_button')));
    await tester.pumpAndSettle();
  }

  /// Lets SnackBar timers finish so the test ends without pending timers.
  Future<void> finish(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  }

  testWidgets('TC: қате құпия сөз — 401 түсінікті хабарламаға айналады', (tester) async {
    await start(tester);
    await login(tester, 'admin', 'WrongPassword1');
    expect(find.text('Логин немесе құпия сөз қате'), findsOneWidget);
    expect(find.text('Сәлем, admin!'), findsNothing);
  });

  testWidgets('TC: әкімші кіреді, басты экран және көліктер тізімі', (tester) async {
    await start(tester);
    await login(tester, 'admin');
    expect(find.text('Сәлем, admin!'), findsOneWidget);
    expect(find.text('Рөл: әкімші'), findsOneWidget);
    expect(find.byKey(const Key('quick_booking')), findsOneWidget);

    await tester.tap(find.byIcon(Icons.directions_car_outlined));
    await tester.pumpAndSettle();
    expect(find.text('Toyota Camry'), findsOneWidget);
    expect(find.text('Hyundai Accent'), findsOneWidget);
    expect(find.byKey(const Key('add_car')), findsOneWidget);
  });

  testWidgets('TC: көлік қосу — бос форма тексеріледі, сосын POST /cars', (tester) async {
    await start(tester);
    await login(tester, 'admin');
    await tester.tap(find.byIcon(Icons.directions_car_outlined));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('add_car')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('car_save')));
    await tester.pumpAndSettle();
    expect(find.text('Марка толтырылуы керек'), findsOneWidget);
    expect(find.text('Санатты таңдаңыз'), findsOneWidget);
    expect(backend.requests.where((r) => r == 'POST /cars'), isEmpty);

    await tester.enterText(find.byKey(const Key('car_brand')), 'Kia');
    await tester.enterText(find.byKey(const Key('car_model')), 'Rio');
    await tester.enterText(find.byKey(const Key('car_plate')), '777 abc 02');
    await tester.tap(find.byKey(const Key('car_category_2')));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Эконом').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('car_save')));
    await tester.pumpAndSettle();

    expect(backend.cars.any((c) => c['plate'] == '777ABC02' && c['category_id'] == 1), isTrue);
    expect(find.text('Kia Rio'), findsOneWidget); // back on the refreshed list
    await finish(tester);
  });

  testWidgets('TC: қараушы (viewer) өзгерте алмайды — батырмалар жасырын', (tester) async {
    await start(tester);
    await login(tester, 'reader');
    expect(find.text('Рөл: тек қарау'), findsOneWidget);
    expect(find.byKey(const Key('quick_booking')), findsNothing);
    await tester.tap(find.byIcon(Icons.directions_car_outlined));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('add_car')), findsNothing);
  });

  testWidgets('TC: интернет жоқ — соңғы сақталған деректер және офлайн белгісі', (tester) async {
    await start(tester);
    await login(tester, 'admin');
    expect(find.text('Сәлем, admin!'), findsOneWidget);

    backend.offline = true;
    await tester.tap(find.byTooltip('Жаңарту'));
    await tester.pumpAndSettle();
    expect(find.text('Офлайн: соңғы сақталған деректер көрсетілуде'), findsOneWidget);
    expect(find.text('Сәлем, admin!'), findsOneWidget); // data from cache, no crash
  });

  testWidgets('TC: клиент кіреді — клиент интерфейсі, бөтен деректер жоқ', (tester) async {
    await start(tester);
    await login(tester, 'aru');
    expect(find.text('Сәлем, aru!'), findsOneWidget);
    expect(find.text('Hyundai Accent'), findsOneWidget);
    expect(find.text('Каталог'), findsOneWidget);
    expect(find.text('Клиенттер'), findsNothing); // staff-only tab is absent
    expect(backend.requests.contains('GET /clients'), isFalse);

    await tester.tap(find.text('Брондарым'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Сізде әлі бронь жоқ'), findsOneWidget);
  });

  testWidgets('TC: әкімші QR-кодты енгізіп, көлікті береді және қайтарып алады', (tester) async {
    final rental = backend.addRental();
    await start(tester);
    await login(tester, 'admin');
    await tester.tap(find.byKey(const Key('quick_qr')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('qr_find')));
    await tester.pumpAndSettle();
    expect(find.text('QR-кодты сканерлеңіз немесе кодты енгізіңіз'), findsOneWidget); // empty input

    await tester.enterText(find.byKey(const Key('qr_code_input')), 'AR1:does-not-exist');
    await tester.tap(find.byKey(const Key('qr_find')));
    await tester.pumpAndSettle();
    expect(find.text('Бұл QR-талон табылмады'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('qr_code_input')), 'AR1:${rental['qr_token']}');
    await tester.tap(find.byKey(const Key('qr_find')));
    await tester.pumpAndSettle();
    expect(find.text('Бронь №${rental['id']}'), findsOneWidget);
    expect(find.text('Ару Нұрлан · KZ-111'), findsOneWidget);

    await tester.tap(find.byKey(const Key('qr_pickup')));
    await tester.pumpAndSettle();
    expect(backend.rentals.first['picked_up_at'], isNotNull);
    expect(tester.widget<FilledButton>(find.byKey(const Key('qr_pickup'))).onPressed, isNull); // no second hand-over

    await tester.tap(find.byKey(const Key('qr_return')));
    await tester.pumpAndSettle();
    expect(backend.rentals.first['returned_at'], isNotNull);
    await finish(tester);
  });

  testWidgets('TC: клиент брондарынан бірегей QR-талонды ашады', (tester) async {
    final rental = backend.addRental(clientId: 1, start: '2027-01-10', end: '2027-01-12');
    backend.addRental(clientId: 1, carId: 2, start: '2027-02-01', end: '2027-02-03');
    await start(tester);
    await login(tester, 'aru');
    await tester.tap(find.text('Брондарым'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('my_rental_${rental['id']}')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('booking_qr')), findsOneWidget);
    expect(find.text('AR1:${rental['qr_token']}'), findsOneWidget);
    expect(backend.rentals[0]['qr_token'], isNot(backend.rentals[1]['qr_token'])); // every QR is different
    expect(find.byKey(const Key('ticket_cancel')), findsOneWidget);
  });

  testWidgets('TC: әкімші есептер мен талдау экранын ашады', (tester) async {
    backend.addRental();
    await start(tester);
    await login(tester, 'admin');
    await tester.tap(find.byKey(const Key('quick_reports')));
    await tester.pumpAndSettle();
    expect(find.text('Есептер мен талдау'), findsOneWidget);
    expect(find.text('Санаттар бойынша табыс'), findsOneWidget);
    expect(find.text('44 000 ₸'), findsWidgets);
  });

  test('API: бос емес күндерге бронь — 409, түсінікті хабарлама', () async {
    final api = ApiClient(
        baseUrl: 'http://test', username: 'admin', password: FakeBackend.password, client: backend.client);
    final start = DateTime(2026, 12, 1), end = DateTime(2026, 12, 4);
    await api.createRental(carId: 1, clientId: 1, start: start, end: end, dailyRate: 22000);
    await expectLater(
      api.createRental(carId: 1, clientId: 1, start: DateTime(2026, 12, 3), end: DateTime(2026, 12, 5), dailyRate: 22000),
      throwsA(isA<ApiException>().having((e) => e.status, 'status', 409)),
    );
    // Back-to-back booking (return day = next pick-up day) is allowed.
    await api.createRental(carId: 1, clientId: 1, start: end, end: DateTime(2026, 12, 6), dailyRate: 22000);
    expect(backend.rentals, hasLength(2));
  });

  test('API: клиент өзіне бронь жасайды, баға серверден алынады', () async {
    final api =
        ApiClient(baseUrl: 'http://test', username: 'aru', password: FakeBackend.password, client: backend.client);
    final r = await api.book(2, DateTime(2026, 12, 10), DateTime(2026, 12, 12));
    expect(r.dailyRate, 15000);
    expect(r.total, 30000);
    expect((await api.myRentals()).single.id, r.id);
    await expectLater(api.clients(), throwsA(isA<ApiException>().having((e) => e.status, 'status', 403)));
  });

  test('API: тіркелу — қайталанған логин 409', () async {
    await ApiClient.register('http://test',
        username: 'new_user', password: 'Aaaaaaaa1234', fullName: 'Жаңа Клиент', license: 'NEW-1', client: backend.client);
    expect(backend.users['new_user']?['role'], 'client');
    await expectLater(
      ApiClient.register('http://test',
          username: 'new_user', password: 'Aaaaaaaa1234', fullName: 'X Y', license: 'NEW-2', client: backend.client),
      throwsA(isA<ApiException>().having((e) => e.status, 'status', 409)),
    );
  });
}
