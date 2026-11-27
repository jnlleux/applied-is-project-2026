// Presentation Layer entry point. Layers: ui/ (screens) -> logic/ (session,
// validation, calculation) -> data/ (REST client, models) -> FastAPI + SQLite.
import 'package:material_ui/material_ui.dart';

import 'logic/session.dart';
import 'ui/customer/customer_shell.dart';
import 'ui/home_shell.dart';
import 'ui/login_screen.dart';

void main() => runApp(AutoRentApp(session: Session()));

/// Gives every screen access to the shared [Session] and rebuilds on login/logout.
class SessionScope extends InheritedNotifier<Session> {
  const SessionScope({super.key, required Session session, required super.child})
      : super(notifier: session);

  static Session of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SessionScope>()!.notifier!;

  /// For callbacks (button presses, async work): reads without subscribing.
  static Session read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<SessionScope>()!.notifier!;
}

class AutoRentApp extends StatelessWidget {
  final Session session;

  const AutoRentApp({super.key, required this.session});

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFF4F46E5); // indigo, shared by all screens
    return SessionScope(
      session: session,
      child: MaterialApp(
        title: 'AutoRent Mobile',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          colorSchemeSeed: seed,
          useMaterial3: true,
          inputDecorationTheme: const InputDecorationTheme(border: OutlineInputBorder()),
        ),
        home: const _Root(),
      ),
    );
  }
}

class _Root extends StatelessWidget {
  const _Root();

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    if (!session.isLoggedIn) return const LoginScreen();
    // Two interfaces: customers book for themselves, staff manage everything.
    return session.isClient ? const CustomerShell() : const HomeShell();
  }
}
