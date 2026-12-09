import 'package:autorent_mobile/logic/session.dart';
import 'package:autorent_mobile/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('Кіру экраны көрінеді, бос өрістер тексеріледі', (tester) async {
    await tester.pumpWidget(AutoRentApp(session: Session()));
    await tester.pumpAndSettle();

    expect(find.text('AutoRent Mobile', findRichText: true), findsOneWidget);
    expect(find.byKey(const Key('login_button')), findsOneWidget);

    await tester.tap(find.byKey(const Key('login_button')));
    await tester.pumpAndSettle();

    expect(find.text('Логин толтырылуы керек'), findsOneWidget);
    expect(find.text('Құпия сөз толтырылуы керек'), findsOneWidget);
  });

  testWidgets('Құпия сөз жасырын, көз белгішесімен ашылады', (tester) async {
    await tester.pumpWidget(AutoRentApp(session: Session()));
    await tester.pumpAndSettle();

    EditableText field() => tester.widget<EditableText>(
        find.descendant(of: find.byKey(const Key('login_password')), matching: find.byType(EditableText)));
    expect(field().obscureText, isTrue);
    await tester.tap(find.byIcon(Icons.visibility));
    await tester.pump();
    expect(field().obscureText, isFalse);
  });
}
