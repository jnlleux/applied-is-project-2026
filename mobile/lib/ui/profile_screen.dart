import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../main.dart';
import 'analytics_screen.dart';
import 'categories_screen.dart';
import 'common.dart';
import 'maintenance_screen.dart';
import 'reviews_screen.dart';
import 'settings_card.dart';
import 'notifications_screen.dart';
import 'qr_scan_screen.dart';

/// Staff profile: role, permissions, reference screens, cache, logout.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  Future<void> _clearCache(BuildContext context) async {
    final p = await SharedPreferences.getInstance();
    for (final k in p.getKeys().where((k) => k.startsWith('cache:')).toList()) {
      await p.remove(k);
    }
    if (context.mounted) notify(context, 'Офлайн кэш тазартылды');
  }

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final user = session.user!;
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Профиль')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Center(
          child: CircleAvatar(
            radius: 44,
            backgroundColor: scheme.primaryContainer,
            child: Text(user.username[0].toUpperCase(), style: Theme.of(context).textTheme.headlineLarge),
          ),
        ),
        const SizedBox(height: 12),
        Center(child: Text(user.username, style: Theme.of(context).textTheme.titleLarge)),
        Center(
          child: Chip(
            avatar: Icon(user.isAdmin ? Icons.admin_panel_settings : Icons.visibility, size: 18),
            label: Text(user.isAdmin ? 'Әкімші (admin)' : 'Қараушы (viewer)'),
          ),
        ),
        const SizedBox(height: 16),
        Card(
          margin: EdgeInsets.zero,
          child: Column(children: [
            InfoRow(Icons.dns_outlined, 'Сервер', session.api!.baseUrl),
            const InfoRow(Icons.lock_outline, 'Құпия сөз', 'Құрылғыда сақталмайды, тек жадта'),
            InfoRow(
                Icons.rule,
                'Рұқсаттар',
                user.isAdmin
                    ? 'Қарау, қосу, өңдеу, өшіру, брондау'
                    : 'Көліктерді, клиенттерді және брондарды тек қарау'),
          ]),
        ),
        const SizedBox(height: 16),
        Card(
          margin: EdgeInsets.zero,
          child: Column(children: [
            ListTile(
              leading: const Icon(Icons.sell_outlined),
              title: const Text('Санаттар мен тарифтер'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => openDetails(context, const CategoriesScreen()),
            ),
            ListTile(
              leading: const Icon(Icons.qr_code_scanner),
              title: const Text('QR-талонды тексеру'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => openDetails(context, const QrScanScreen()),
            ),
            ListTile(
              leading: const Icon(Icons.insights),
              title: const Text('Есептер мен талдау'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => openDetails(context, const AnalyticsScreen()),
            ),
            ListTile(
              key: const Key('open_maintenance'),
              leading: const Icon(Icons.build_outlined),
              title: const Text('Техникалық қызмет'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => openDetails(context, const MaintenanceScreen()),
            ),
            ListTile(
              key: const Key('open_reviews'),
              leading: const Icon(Icons.rate_review_outlined),
              title: const Text('Клиент пікірлері'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => openDetails(context, const ReviewsScreen()),
            ),
            ListTile(
              leading: const Icon(Icons.notifications_outlined),
              title: const Text('Хабарламалар'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => openDetails(context, const NotificationsScreen()),
            ),
            ListTile(
              leading: const Icon(Icons.cleaning_services_outlined),
              title: const Text('Офлайн кэшті тазарту'),
              onTap: () => _clearCache(context),
            ),
            ListTile(
              leading: const Icon(Icons.info_outline),
              title: const Text('Қосымша туралы'),
              onTap: () => showAboutDialog(
                context: context,
                applicationName: 'AutoRent Mobile',
                applicationVersion: '1.0.0',
                applicationLegalese: 'Достанова Жанелла, ИС/24А, 2026',
                children: const [Text('\nЗертханалық жұмыстар 9–11: №8 жобаның мобильді нұсқасы.')],
              ),
            ),
          ]),
        ),
        const SizedBox(height: 16),
        const SettingsCard(),
        const SizedBox(height: 24),
        OutlinedButton.icon(
          key: const Key('logout'),
          onPressed: session.logout,
          icon: const Icon(Icons.logout),
          label: const Text('Шығу'),
        ),
      ]),
    );
  }
}
