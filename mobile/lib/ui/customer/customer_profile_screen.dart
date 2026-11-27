import 'package:material_ui/material_ui.dart';

import '../../data/api_client.dart';
import '../../data/models.dart';
import '../../main.dart';
import '../common.dart';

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
      appBar: AppBar(title: const Text('Профиль')),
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
        const Center(child: Chip(avatar: Icon(Icons.verified_user_outlined, size: 18), label: Text('Клиент'))),
        if (_error != null) Text(_error!, style: TextStyle(color: scheme.error)),
        const SizedBox(height: 8),
        Card(
          margin: EdgeInsets.zero,
          child: Column(children: [
            InfoRow(Icons.alternate_email, 'Логин', session.user!.username),
            InfoRow(Icons.badge_outlined, 'Жүргізуші куәлігі', _client?.licenseNumber ?? '…'),
            InfoRow(Icons.dns_outlined, 'Сервер', session.api!.baseUrl),
          ]),
        ),
        const SizedBox(height: 16),
        const Card(
          margin: EdgeInsets.zero,
          child: ExpansionTile(
            leading: Icon(Icons.help_outline),
            title: Text('Жалға алу шарттары'),
            childrenPadding: EdgeInsets.fromLTRB(16, 0, 16, 16),
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('• Құны = тәулік саны × санат тарифі.\n'
                  '• Қайтару күні келесі клиент сол көлікті ала алады.\n'
                  '• Басталмаған броньнан қосымшада бас тартуға болады.\n'
                  '• Басталған жалдауды өзгерту үшін менеджерге хабарласыңыз.\n'
                  '• Ең ұзақ мерзім — 90 тәулік.'),
            ],
          ),
        ),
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
