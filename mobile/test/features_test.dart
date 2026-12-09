// New features: booking wizard with extras, favourites, reviews, extension,
// language and night theme, workshop log, CSV report, customer reminders.
import 'package:autorent_mobile/data/api_client.dart';
import 'package:autorent_mobile/data/models.dart';
import 'package:autorent_mobile/logic/report.dart';
import 'package:autorent_mobile/logic/session.dart';
import 'package:autorent_mobile/logic/snapshot.dart';
import 'package:autorent_mobile/logic/strings.dart';
import 'package:autorent_mobile/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_backend.dart';

String iso(DateTime d) => ApiClient.isoDate(d);
DateTime inDays(int n) => today().add(Duration(days: n));

void main() {
  late FakeBackend backend;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    backend = FakeBackend();
  });

  Future<void> start(WidgetTester tester, String username) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(AutoRentApp(session: Session(httpClient: backend.client)));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('login_username')), username);
    await tester.enterText(find.byKey(const Key('login_password')), FakeBackend.password);
    await tester.tap(find.byKey(const Key('login_button')));
    await tester.pumpAndSettle();
  }

  Future<void> tapKey(WidgetTester tester, Key key) async {
    await tester.ensureVisible(find.byKey(key));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(key));
    await tester.pumpAndSettle();
  }

  Future<void> finish(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  }

  Key dayKey(DateTime d) => Key('cal_${d.year}_${d.month}_${d.day}');

  testWidgets('TC: брондау шебері — күнтізбе, қосымша қызмет, жиыны', (tester) async {
    await start(tester, 'aru');
    await tapKey(tester, const Key('catalog_car_2')); // Hyundai Accent, 15 000 ₸
    await tapKey(tester, const Key('customer_book'));

    await tapKey(tester, const Key('wizard_next')); // no dates yet
    expect(find.byKey(const Key('wizard_date_error')), findsOneWidget);

    await tapKey(tester, dayKey(inDays(2)));
    await tapKey(tester, dayKey(inDays(4)));
    await tapKey(tester, const Key('wizard_next'));
    await tapKey(tester, const Key('extra_1')); // child seat, 2 000 ₸ / day
    await tapKey(tester, const Key('wizard_next'));
    expect(find.text('34 000 ₸'), findsWidgets); // 2 × (15 000 + 2 000)

    await tapKey(tester, const Key('wizard_book'));
    final booked = backend.rentals.single;
    expect(booked['start_date'], iso(inDays(2)));
    expect(booked['extras_daily'], 2000);
    expect(backend.rentalExtras[booked['id']], [1]);
    await finish(tester);
  });

  testWidgets('TC: бос емес күн алу күні бола алмайды', (tester) async {
    backend.addRental(carId: 2, start: iso(inDays(3)), end: iso(inDays(6)));
    await start(tester, 'aru');
    await tapKey(tester, const Key('catalog_car_2'));
    await tapKey(tester, const Key('customer_book'));
    await tapKey(tester, dayKey(inDays(2)));
    await tapKey(tester, dayKey(inDays(5))); // crosses someone else's booking
    await tapKey(tester, const Key('wizard_next'));
    expect(find.byKey(const Key('wizard_date_error')), findsOneWidget);
    expect(find.byKey(const Key('wizard_book')), findsNothing);
  });

  testWidgets('TC: таңдаулылар — жүрекше және сүзгі', (tester) async {
    await start(tester, 'aru');
    await tapKey(tester, const Key('fav_1'));
    await tapKey(tester, const Key('only_favorites'));
    expect(find.text('Toyota Camry'), findsOneWidget);
    expect(find.text('Hyundai Accent'), findsNothing);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList('favorites'), ['1']);
  });

  test('TC: күн бойынша бос көлік іздеу — жөндеудегі көлік шықпайды', () async {
    backend.maintenance.add({'id': 1, 'car_id': 1, 'start_date': iso(inDays(-1)), 'end_date': iso(inDays(30)),
      'reason': 'Майды ауыстыру', 'cost': 20000});
    final api = ApiClient(baseUrl: 'http://test', username: 'aru', password: FakeBackend.password, client: backend.client);
    expect(await api.availableCarIds(inDays(1), inDays(3)), {2});
    await expectLater(api.book(1, inDays(1), inDays(3)),
        throwsA(isA<ApiException>().having((e) => e.status, 'status', 409)));
  });

  testWidgets('TC: қайтарылған бронь бойынша пікір қалдыру', (tester) async {
    final r = backend.addRental(clientId: 1, start: iso(inDays(-5)), end: iso(inDays(-2)));
    r['picked_up_at'] = '${iso(inDays(-5))}T10:00:00+05:00';
    r['returned_at'] = '${iso(inDays(-2))}T18:00:00+05:00';
    await start(tester, 'aru');
    await tester.tap(find.text('Брондарым'));
    await tester.pumpAndSettle();
    await tapKey(tester, Key('my_rental_${r['id']}'));
    await tapKey(tester, const Key('ticket_review'));
    await tapKey(tester, const Key('review_send')); // no stars
    expect(find.text('Жұлдызша санын таңдаңыз'), findsOneWidget);
    await tapKey(tester, const Key('star_4'));
    await tester.enterText(find.byKey(const Key('review_comment')), 'Таза көлік');
    await tapKey(tester, const Key('review_send'));
    expect(backend.reviews.single['rating'], 4);
    expect(find.byKey(const Key('ticket_review')), findsNothing);
    await finish(tester);
  });

  test('TC: мерзімді ұзарту — келесі бронь болса 409', () async {
    final r = backend.addRental(clientId: 1, carId: 2, start: iso(inDays(5)), end: iso(inDays(7)));
    final api = ApiClient(baseUrl: 'http://test', username: 'aru', password: FakeBackend.password, client: backend.client);
    expect((await api.extendMyRental(r['id'] as int, inDays(9))).endDate, inDays(9));
    backend.addRental(clientId: 1, carId: 2, start: iso(inDays(10)), end: iso(inDays(12)));
    await expectLater(api.extendMyRental(r['id'] as int, inDays(11)),
        throwsA(isA<ApiException>().having((e) => e.status, 'status', 409)));
  });

  testWidgets('TC: еске салу — ертең алу күні', (tester) async {
    backend.addRental(clientId: 1, start: iso(inDays(1)), end: iso(inDays(3)));
    await start(tester, 'aru');
    await tester.tap(find.text('Брондарым'));
    await tester.pumpAndSettle();
    expect(find.text('Ертең көлікті алу күні'), findsOneWidget);
  });

  testWidgets('TC: орыс тілі және түнгі тақырып профильде ауысады', (tester) async {
    await start(tester, 'aru');
    await tester.tap(find.text('Профиль'));
    await tester.pumpAndSettle();
    await tapKey(tester, const Key('dark_switch'));
    expect(Theme.of(tester.element(find.byType(Scaffold).first)).brightness, Brightness.dark);
    await tapKey(tester, const Key('lang_ru'));
    expect(find.text('Мои брони'), findsOneWidget);
    expect(find.text('Тёмная тема'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('language'), 'ru');
    expect(prefs.getBool('dark'), isTrue);
  });

  testWidgets('TC: әкімші техникалық қызмет журналын көреді', (tester) async {
    backend.maintenance.add({'id': 1, 'car_id': 1, 'start_date': iso(inDays(-1)), 'end_date': iso(inDays(2)),
      'reason': 'Тежегіш колодкалары', 'cost': 35000});
    await start(tester, 'admin');
    await tester.tap(find.text('Профиль'));
    await tester.pumpAndSettle();
    await tapKey(tester, const Key('open_maintenance'));
    expect(find.byKey(const Key('maintenance_1')), findsOneWidget);
    expect(find.textContaining('Тежегіш колодкалары'), findsOneWidget);
    expect(find.byKey(const Key('add_maintenance')), findsOneWidget);
  });

  testWidgets('TC: әкімші пікірлерді көреді, орташа баға', (tester) async {
    backend.reviews.addAll([
      {'id': 1, 'rental_id': 1, 'car_id': 1, 'client_id': 1, 'rating': 5, 'comment': 'Керемет', 'created_at': '2026-12-01T10:00:00+05:00'},
      {'id': 2, 'rental_id': 2, 'car_id': 1, 'client_id': 1, 'rating': 4, 'comment': '', 'created_at': '2026-12-02T10:00:00+05:00'},
    ]);
    await start(tester, 'admin');
    await tester.tap(find.text('Профиль'));
    await tester.pumpAndSettle();
    await tapKey(tester, const Key('open_reviews'));
    expect(find.text('4.5'), findsOneWidget);
    expect(find.text('Керемет\nАру Нұрлан · 01.12.2026'), findsOneWidget);
  });

  test('CSV есебі: бағандар нүктелі үтірмен, мәндер дұрыс', () {
    final csv = reportCsv({
      'cars_total': 9, 'cars_on_road': 4, 'clients_total': 9, 'rentals_total': 23, 'revenue_total': 1660000,
      'late_fees_total': 33000, 'statuses': {'booked': 3}, 'revenue_by_category': {'Бизнес; VIP': 770000},
      'top_cars': [{'car': 'Kia K5', 'revenue': 455000}], 'rentals_per_day': [{'date': '2026-12-07', 'count': 2}],
    }, 30, now: DateTime(2026, 12, 8));
    expect(csv.split('\n').first, 'AutoRent есебі;соңғы 30 күн;08.12.2026');
    expect(csv, contains('Табыс, ₸;1660000'));
    expect(csv, contains('Айыппұлдар, ₸;33000'));
    expect(csv, contains('"Бизнес; VIP";770000')); // separator inside a value is quoted
    expect(csv, contains('2026-12-07;2'));
  });

  test('Еске салулар: мерзімі өткен жалдау бірінші, шұғыл', () {
    final d = DateTime(2026, 12, 8);
    Rental r(int id, DateTime s, DateTime e, {bool out = false}) => Rental(
        id: id, carId: 1, clientId: 1, startDate: s, endDate: e, dailyRate: 1000, pickedUpAt: out ? s : null);
    final list = customerReminders([
      r(1, DateTime(2026, 12, 9), DateTime(2026, 12, 11)), // pick up tomorrow
      r(2, DateTime(2026, 12, 1), DateTime(2026, 12, 5), out: true), // overdue
      r(3, DateTime(2026, 12, 20), DateTime(2026, 12, 22)), // far away
    ], d);
    expect(list.map((x) => x.rental.id), [2, 1]);
    expect(list.first.urgent, isTrue);
  });

  test('Брондағы қосымша қызмет пен айыппұл жиынға кіреді', () {
    final r = Rental(id: 1, carId: 1, clientId: 1, startDate: DateTime(2026, 12, 1), endDate: DateTime(2026, 12, 4),
        dailyRate: 15000, extrasDaily: 3500, lateFee: 27750);
    expect(r.total, 3 * 18500 + 27750);
    expect(translate('ru', 'Брондарым'), 'Мои брони');
    expect(translate('kk', 'Брондарым'), 'Брондарым');
    expect(translate('ru', 'жоқ сөз'), 'жоқ сөз'); // missing entry falls back to Kazakh
  });
}
