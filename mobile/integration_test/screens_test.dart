// Walks through the app on the emulator against the real server and saves a
// screenshot of every important screen into docs/report/screens/mobile/.
// Run: ./make_screens.command  (passwords come from data/DEMO_LOGINS.txt via --dart-define)
import 'package:autorent_mobile/data/api_client.dart';
import 'package:autorent_mobile/logic/session.dart';
import 'package:autorent_mobile/logic/settings.dart';
import 'package:autorent_mobile/logic/snapshot.dart' show today;
import 'package:autorent_mobile/main.dart';
import 'package:autorent_mobile/ui/common.dart' show RentalTile;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';

const server = String.fromEnvironment('SERVER', defaultValue: 'http://10.0.2.2:8000');
const adminPass = String.fromEnvironment('ADMIN_PASS');
const clientUser = String.fromEnvironment('CLIENT_USER', defaultValue: 'dana');
const clientPass = String.fromEnvironment('CLIENT_PASS');

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  var counter = 0;

  Future<void> wait(WidgetTester t, [int ms = 1500]) async {
    final end = DateTime.now().add(Duration(milliseconds: ms));
    while (DateTime.now().isBefore(end)) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
      await t.pump();
    }
  }

  Future<void> shot(WidgetTester t, String name) async {
    await wait(t, 900);
    counter++;
    await binding.takeScreenshot('${counter.toString().padLeft(2, '0')}_$name');
  }

  Future<void> tap(WidgetTester t, Finder f, [int ms = 1500]) async {
    await t.ensureVisible(f.first);
    await wait(t, 300);
    await t.tap(f.first);
    await wait(t, ms);
  }

  Future<void> back(WidgetTester t) async {
    await t.pageBack();
    await wait(t, 1200);
  }

  Finder keyStart(String prefix) => find.byWidgetPredicate(
      (w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith(prefix));
  Finder nav(String label) => find.descendant(of: find.byType(NavigationBar), matching: find.text(label));

  /// Closes dialogs and pushed screens until the tab shell is on top.
  Future<void> home(WidgetTester t) async {
    for (var i = 0; i < 6; i++) {
      final navigators = find.byType(Navigator);
      if (navigators.evaluate().isEmpty) return;
      final nav = t.state<NavigatorState>(navigators.first);
      if (!nav.canPop()) return;
      nav.pop();
      await wait(t, 700);
    }
  }

  /// One screen failing must not stop the rest of the tour: log it, keep a
  /// picture of the failing state and go back to the main tabs.
  Future<void> step(WidgetTester t, String name, Future<void> Function() body) async {
    try {
      await body();
    } catch (e) {
      debugPrint('AUTORENT-TOUR-ERROR $name: ${'$e'.split('\n').first}');
      try {
        await binding.takeScreenshot('zz_error_${name.replaceAll(' ', '_')}');
      } catch (_) {}
    }
    await home(t);
  }

  Future<void> login(WidgetTester t, String user, String pass, {String? shotName}) async {
    await t.enterText(find.byKey(const Key('login_server')), server);
    await t.enterText(find.byKey(const Key('login_username')), user);
    await t.enterText(find.byKey(const Key('login_password')), pass);
    FocusManager.instance.primaryFocus?.unfocus();
    if (shotName != null) await shot(t, shotName);
    await tap(t, find.byKey(const Key('login_button')), 3500);
  }

  testWidgets('AutoRent: screenshots for the coursework report', (t) async {
    final settings = AppSettings();
    await settings.load();
    await settings.setDark(false);
    await settings.setLanguage('kk');
    await t.pumpWidget(AutoRentApp(session: Session(), settings: settings));
    await binding.convertFlutterSurfaceToImage();
    await wait(t, 2500);

    // ---------------------------------------------------------------- customer
    await login(t, clientUser, clientPass, shotName: 'login');
    await shot(t, 'client_catalog');
    await step(t, 'favorites', () async {
      await tap(t, keyStart('fav_'));
      await tap(t, find.byKey(const Key('only_favorites')));
      await shot(t, 'client_favorites');
      await tap(t, find.byKey(const Key('only_favorites')));
    });
    await step(t, 'car page', () async {
      await tap(t, keyStart('catalog_car_'), 3000);
      await shot(t, 'client_car_calendar');
      await t.ensureVisible(find.text('Пікірлер').last);
      await shot(t, 'client_car_reviews');
    });
    await step(t, 'wizard', () async {
      await tap(t, find.byKey(const Key('customer_book')), 2500);
      final d1 = today().add(const Duration(days: 21));
      final d2 = today().add(const Duration(days: 24));
      await tap(t, find.byKey(Key('cal_${d1.year}_${d1.month}_${d1.day}')), 500);
      await tap(t, find.byKey(Key('cal_${d2.year}_${d2.month}_${d2.day}')), 500);
      await shot(t, 'client_wizard_dates');
      await tap(t, find.byKey(const Key('wizard_next')));
      await tap(t, keyStart('extra_'), 400);
      await tap(t, keyStart('extra_').last, 400);
      await shot(t, 'client_wizard_extras');
      await tap(t, find.byKey(const Key('wizard_next')));
      await shot(t, 'client_wizard_confirm');
      await back(t); // the tour does not create a booking
      await back(t);
    });
    await step(t, 'my bookings', () async {
      await tap(t, nav('Брондарым'), 2500);
      await shot(t, 'client_my_rentals');
      await tap(t, find.widgetWithText(ChoiceChip, 'Күтілуде'));
      await tap(t, keyStart('my_rental_'), 2500);
      await shot(t, 'client_ticket_qr');
      await back(t);
      await tap(t, find.widgetWithText(ChoiceChip, 'Қайтарылды'));
      await tap(t, keyStart('my_rental_'), 2500);
      await shot(t, 'client_ticket_returned');
      if (find.byKey(const Key('ticket_review')).evaluate().isNotEmpty) {
        await tap(t, find.byKey(const Key('ticket_review')));
        await tap(t, find.byKey(const Key('star_5')), 300);
        await t.enterText(find.byKey(const Key('review_comment')), 'Көлік таза, QR арқылы тез алдым.');
        FocusManager.instance.primaryFocus?.unfocus();
        await shot(t, 'client_review_dialog');
        await tap(t, find.text('Болдырмау'));
      }
      await back(t);
      await tap(t, find.widgetWithText(ChoiceChip, 'Барлығы'));
    });
    await step(t, 'profile, dark, russian', () async {
      await tap(t, nav('Профиль'));
      await shot(t, 'client_profile');
      await tap(t, find.byKey(const Key('dark_switch')));
      await tap(t, nav('Каталог'), 2000);
      await shot(t, 'client_catalog_dark');
      await tap(t, nav('Профиль'));
      await tap(t, find.byKey(const Key('dark_switch')));
      await tap(t, find.byKey(const Key('lang_ru')));
      await tap(t, nav('Мои брони'), 2000);
      await shot(t, 'client_my_rentals_ru');
      await tap(t, nav('Профиль'));
      await tap(t, find.byKey(const Key('lang_kk')));
    });
    await step(t, 'client logout', () async {
      await tap(t, nav('Профиль'));
      await tap(t, find.byKey(const Key('logout')), 2500);
    });

    // ---------------------------------------------------------------- staff
    await login(t, 'admin', adminPass);
    await shot(t, 'admin_dashboard');
    await step(t, 'qr desk', () async {
      final api = ApiClient(baseUrl: server, username: 'admin', password: adminPass);
      final rentals = await api.rentals();
      final booked = rentals.where((r) => r.pickedUpAt == null && r.qrData != null && r.endDate.isAfter(today())).toList();
      await tap(t, find.byKey(const Key('quick_qr')));
      await shot(t, 'admin_qr_scan');
      if (booked.isNotEmpty) {
        await t.enterText(find.byKey(const Key('qr_code_input')), booked.first.qrData!);
        FocusManager.instance.primaryFocus?.unfocus();
        await tap(t, find.byKey(const Key('qr_find')), 2500);
        await shot(t, 'admin_qr_found');
      }
      await back(t);
    });
    await step(t, 'analytics', () async {
      await tap(t, find.byKey(const Key('quick_reports')), 3000);
      await shot(t, 'admin_analytics');
      await t.drag(find.byType(Scrollable).first, const Offset(0, -900));
      await shot(t, 'admin_analytics_charts');
      await back(t);
    });
    await step(t, 'new booking form', () async {
      await tap(t, find.byKey(const Key('quick_booking')), 2500);
      await shot(t, 'admin_booking_form');
      await back(t);
    });
    await step(t, 'cars', () async {
      await tap(t, nav('Көліктер'), 2500);
      await shot(t, 'admin_cars');
      await tap(t, find.descendant(of: find.byType(Card), matching: find.byType(ListTile)), 2500);
      await shot(t, 'admin_car_details');
      await back(t);
    });
    await step(t, 'bookings', () async {
      await tap(t, nav('Брондар'), 2500);
      await shot(t, 'admin_rentals');
      await tap(t, find.byType(RentalTile), 2500);
      await shot(t, 'admin_rental_details');
      await back(t);
    });
    await step(t, 'clients', () async {
      await tap(t, nav('Клиенттер'), 2500);
      await shot(t, 'admin_clients');
      await tap(t, find.descendant(of: find.byType(Card), matching: find.byType(ListTile)), 2500);
      await shot(t, 'admin_client_details');
      await back(t);
    });
    await step(t, 'profile pages', () async {
      await tap(t, nav('Профиль'));
      await shot(t, 'admin_profile');
      await tap(t, find.byKey(const Key('open_maintenance')), 2500);
      await shot(t, 'admin_maintenance');
      await back(t);
      await tap(t, find.byKey(const Key('open_reviews')), 2500);
      await shot(t, 'admin_reviews');
      await back(t);
      await tap(t, find.byKey(const Key('open_notifications')), 2500);
      await shot(t, 'admin_notifications');
      await back(t);
    });
  });
}
