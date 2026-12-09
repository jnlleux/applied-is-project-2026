import 'package:material_ui/material_ui.dart';

import '../../data/api_client.dart';
import '../../data/models.dart';
import '../../main.dart';
import '../../logic/strings.dart' show rulesText;
import '../common.dart';
import '../settings_card.dart';
import '../tr.dart';

class CustomerProfileScreen extends StatefulWidget {
  const CustomerProfileScreen({super.key});

  @override
  State<CustomerProfileScreen> createState() => _CustomerProfileScreenState();
}

class _CustomerProfileScreenState extends State<CustomerProfileScreen> {
  Client? _client;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        final c = await SessionScope.read(context).api!.myClient();
        if (mounted) setState(() => _client = c);
      } on ApiException catch (e) {
        if (mounted) setState(() => _error = e.message);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final name = _client?.fullName ?? session.user!.username;
    return Scaffold(
      appBar: AppBar(title: Text(tr(context, 'Профиль'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Center(
          child: CircleAvatar(
            radius: 44,
            backgroundColor: scheme.primaryContainer,
            child: Text(name.isEmpty ? '?' : name[0].toUpperCase(), style: Theme.of(context).textTheme.headlineLarge),
          ),
        ),
        const SizedBox(height: 12),
        Center(child: Text(name, style: Theme.of(context).textTheme.titleLarge)),
        Center(child: Chip(avatar: const Icon(Icons.verified_user_outlined, size: 18), label: Text(tr(context, 'Клиент')))),
        if (_error != null) Text(_error!, style: TextStyle(color: scheme.error)),
        const SizedBox(height: 8),
        Card(
          margin: EdgeInsets.zero,
          child: Column(children: [
            InfoRow(Icons.alternate_email, tr(context, 'Логин'), session.user!.username),
            InfoRow(Icons.badge_outlined, tr(context, 'Жүргізуші куәлігі'), _client?.licenseNumber ?? '…'),
            InfoRow(Icons.favorite_border, tr(context, 'Таңдаулылар'),
                '${SettingsScope.of(context).favorites.length} ${tr(context, 'көлік')}'),
            InfoRow(Icons.dns_outlined, tr(context, 'Сервер'), session.api!.baseUrl),
          ]),
        ),
        const SizedBox(height: 16),
        const SettingsCard(),
        const SizedBox(height: 16),
        Card(
          margin: EdgeInsets.zero,
          child: ExpansionTile(
            leading: const Icon(Icons.help_outline),
            title: Text(tr(context, 'Жалға алу шарттары')),
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(tr(context, rulesText)),
            ],
          ),
        ),
        const SizedBox(height: 24),
        OutlinedButton.icon(
          key: const Key('logout'),
          onPressed: session.logout,
          icon: const Icon(Icons.logout),
          label: Text(tr(context, 'Шығу')),
        ),
      ]),
    );
  }
}

