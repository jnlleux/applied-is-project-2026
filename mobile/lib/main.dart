// Presentation Layer entry point. Layers: ui/ (screens) -> logic/ (session,
// validation, calculation) -> data/ (REST client, models) -> FastAPI + SQLite.
import 'package:material_ui/material_ui.dart';

import 'logic/session.dart';
import 'logic/settings.dart';
import 'ui/customer/customer_shell.dart';
import 'ui/home_shell.dart';
import 'ui/login_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final settings = AppSettings();
  await settings.load(); // theme, language and favourites saved on the device
  runApp(AutoRentApp(session: Session(), settings: settings));
}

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

/// Theme, language and favourite cars for every screen; rebuilds when they change.
class SettingsScope extends InheritedNotifier<AppSettings> {
  const SettingsScope({super.key, required AppSettings settings, required super.child}) : super(notifier: settings);

  static AppSettings of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SettingsScope>()!.notifier!;

  static AppSettings read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<SettingsScope>()!.notifier!;
}

// Palette of the AutoRent 3D showroom (app/static/showroom/style.css): web admin,
// showroom and mobile app share one look.
const kGreen = Color(0xFF348B76);
const kDark = Color(0xFF203B3A);
const kPaper = Color(0xFFF4F4EE);
const kMint = Color(0xFFDCECE3);
const kBorder = Color(0xFFBDCDC4);
const kLine = Color(0xFFD5DDD6);
const kMuted = Color(0xFF607872);
const kError = Color(0xFFA83922);

ThemeData autoRentTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: kGreen,
    primary: kGreen,
    onPrimary: Colors.white,
    primaryContainer: kMint,
    onPrimaryContainer: kDark,
    secondaryContainer: const Color(0xFFE4ECE4),
    surface: kPaper,
    onSurface: kDark,
    onSurfaceVariant: kMuted,
    outline: kBorder,
    outlineVariant: kLine,
    error: kError,
  );
  final rounded10 = RoundedRectangleBorder(borderRadius: BorderRadius.circular(10));
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: kPaper,
    appBarTheme: const AppBarTheme(
      backgroundColor: kPaper,
      foregroundColor: kDark,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: TextStyle(color: kDark, fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: -0.5),
    ),
    cardTheme: CardThemeData(
      color: Colors.white,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: const BorderSide(color: kLine)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
      enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFFBACBC0))),
    ),
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(shape: rounded10)),
    outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
            shape: rounded10, foregroundColor: const Color(0xFF234F44), side: const BorderSide(color: kBorder))),
    navigationBarTheme: const NavigationBarThemeData(backgroundColor: Colors.white, indicatorColor: kMint),
    chipTheme: const ChipThemeData(side: BorderSide(color: kBorder)),
    dividerTheme: const DividerThemeData(color: kLine),
  );
}

/// Night version of the same palette.
ThemeData autoRentDarkTheme() {
  const night = Color(0xFF132322);
  const card = Color(0xFF1C302E);
  final scheme = ColorScheme.fromSeed(
    seedColor: kGreen,
    brightness: Brightness.dark,
    primary: const Color(0xFF6CC3A8),
    onPrimary: const Color(0xFF0B2620),
    primaryContainer: const Color(0xFF24463F),
    onPrimaryContainer: const Color(0xFFDCECE3),
    secondaryContainer: const Color(0xFF223936),
    surface: night,
    onSurface: const Color(0xFFE4ECE4),
    onSurfaceVariant: const Color(0xFFA9BDB6),
    outline: const Color(0xFF4B625C),
    outlineVariant: const Color(0xFF2E4440),
    error: const Color(0xFFFF8A75),
  );
  final rounded10 = RoundedRectangleBorder(borderRadius: BorderRadius.circular(10));
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: night,
    appBarTheme: const AppBarTheme(
      backgroundColor: night,
      foregroundColor: Color(0xFFE4ECE4),
      surfaceTintColor: Colors.transparent,
      titleTextStyle: TextStyle(color: Color(0xFFE4ECE4), fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: -0.5),
    ),
    cardTheme: CardThemeData(
      color: card,
      elevation: 0,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20), side: const BorderSide(color: Color(0xFF2E4440))),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: card,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
    ),
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(shape: rounded10)),
    outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(shape: rounded10)),
    navigationBarTheme: const NavigationBarThemeData(backgroundColor: card, indicatorColor: Color(0xFF24463F)),
    dividerTheme: const DividerThemeData(color: Color(0xFF2E4440)),
  );
}

/// "AutoRent <b>Mobile</b>" logo, like "AutoRent <b>3D</b>" in the showroom header.
class AutoRentLogo extends StatelessWidget {
  final String accent;
  final double size;

  const AutoRentLogo({super.key, this.accent = 'Mobile', this.size = 25});

  @override
  Widget build(BuildContext context) => Text.rich(
        TextSpan(children: [
          const TextSpan(text: 'AutoRent '),
          TextSpan(text: accent, style: TextStyle(color: Theme.of(context).colorScheme.primary)),
        ]),
        style: TextStyle(
            fontSize: size,
            fontWeight: FontWeight.w800,
            color: Theme.of(context).colorScheme.onSurface,
            letterSpacing: -0.5),
      );
}

class AutoRentApp extends StatelessWidget {
  final Session session;
  final AppSettings settings;

  AutoRentApp({super.key, required this.session, AppSettings? settings}) : settings = settings ?? AppSettings();

  @override
  Widget build(BuildContext context) {
    return SettingsScope(
      settings: settings,
      child: SessionScope(
        session: session,
        child: ListenableBuilder(
          listenable: settings,
          builder: (context, _) => MaterialApp(
            title: 'AutoRent Mobile',
            debugShowCheckedModeBanner: false,
            theme: autoRentTheme(),
            darkTheme: autoRentDarkTheme(),
            themeMode: settings.dark ? ThemeMode.dark : ThemeMode.light,
            home: const _Root(),
          ),
        ),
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
