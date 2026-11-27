import 'package:autorent_mobile/logic/session.dart';
import 'package:autorent_mobile/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> openRegister(WidgetTester tester) async {
    // Tall phone-like surface so the whole form is built (no lazy off-screen fields).
    tester.view.physicalSize = const Size(1080, 2600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(AutoRentApp(session: Session()));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('open_register')));
    await tester.pumpAndSettle();
  }

  testWidgets('Тіркелу: бос форма жіберілмейді, әр өріс астында қате', (tester) async {
    await openRegister(tester);
    await tester.tap(find.byKey(const Key('reg_submit')));
    await tester.pumpAndSettle();

    expect(find.text('Аты-жөні толтырылуы керек'), findsOneWidget);
    expect(find.text('Куәлік нөмірі толтырылуы керек'), findsOneWidget);
    expect(find.text('Логин толтырылуы керек'), findsOneWidget);
    expect(find.text('Құпия сөз толтырылуы керек'), findsOneWidget);
  });

  testWidgets('Тіркелу: қысқа құпия сөз және сәйкес келмейтін қайталау', (tester) async {
    await openRegister(tester);
    await tester.enterText(find.byKey(const Key('reg_name')), 'Ару Нұрлан');
    await tester.enterText(find.byKey(const Key('reg_license')), 'KZ-111');
    await tester.enterText(find.byKey(const Key('reg_username')), 'aru_n');
    await tester.enterText(find.byKey(const Key('reg_password')), 'short1');
    await tester.enterText(find.byKey(const Key('reg_repeat')), 'other1');
    await tester.tap(find.byKey(const Key('reg_submit')));
    await tester.pumpAndSettle();

    expect(find.text('Кемінде 12 таңба'), findsOneWidget);
    expect(find.text('Құпия сөздер сәйкес емес'), findsOneWidget);
    expect(find.text('Аты-жөні толтырылуы керек'), findsNothing);
  });

  testWidgets('Тіркелу: келісімсіз сұраныс жіберілмейді', (tester) async {
    await openRegister(tester);
    await tester.enterText(find.byKey(const Key('reg_name')), 'Ару Нұрлан');
    await tester.enterText(find.byKey(const Key('reg_license')), 'KZ-111');
    await tester.enterText(find.byKey(const Key('reg_username')), 'aru_n');
    await tester.enterText(find.byKey(const Key('reg_password')), 'AruRent2026x');
    await tester.enterText(find.byKey(const Key('reg_repeat')), 'AruRent2026x');
    await tester.tap(find.byKey(const Key('reg_submit')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('reg_error')), findsOneWidget);
    expect(find.text('Деректерді өңдеуге келісім беріңіз'), findsOneWidget);
  });
}
