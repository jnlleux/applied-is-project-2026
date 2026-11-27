import 'package:material_ui/material_ui.dart';

import '../data/api_client.dart';
import '../logic/snapshot.dart';
import '../main.dart';
import 'booking_screen.dart';
import 'client_form_screen.dart';
import 'common.dart';
import 'rental_details_screen.dart';

/// Client card: licence, statistics, booking history; edit/delete/book for admin.
class ClientDetailsScreen extends StatefulWidget {
  final int clientId;

  const ClientDetailsScreen({super.key, required this.clientId});

  @override
  State<ClientDetailsScreen> createState() => _ClientDetailsScreenState();
}

class _ClientDetailsScreenState extends State<ClientDetailsScreen> {
  Snapshot? _data;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() => _error = null);
    try {
      final d = await Snapshot.load(SessionScope.read(context).api!);
      if (mounted) setState(() => _data = d);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _open(Widget screen) async {
    if (await openScreen(context, screen)) _load();
  }

  Future<void> _delete() async {
    final c = _data!.clientById[widget.clientId]!;
    if (!await confirm(context, 'Клиентті өшіру', '${c.fullName} өшірілсін бе?')) return;
    if (!mounted) return;
    try {
      await SessionScope.read(context).api!.deleteClient(c.id);
      if (!mounted) return;
      notify(context, 'Клиент өшірілді');
      Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (!mounted) return;
      notify(context, e.status == 409 ? 'Клиенттің брондары бар, алдымен оларды өшіріңіз' : e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin = SessionScope.of(context).isAdmin;
    final data = _data;
    final client = data?.clientById[widget.clientId];
    return Scaffold(
      appBar: AppBar(
        title: Text(client?.fullName ?? 'Клиент'),
        actions: [
          if (isAdmin && client != null) ...[
            IconButton(
                tooltip: 'Өңдеу',
                onPressed: () => _open(ClientFormScreen(client: client)),
                icon: const Icon(Icons.edit_outlined)),
            IconButton(tooltip: 'Өшіру', onPressed: _delete, icon: const Icon(Icons.delete_outline)),
          ],
        ],
      ),
      floatingActionButton: isAdmin && client != null
          ? FloatingActionButton.extended(
              onPressed: () => _open(BookingScreen(clientId: client.id)),
              icon: const Icon(Icons.event_available),
              label: const Text('Брондау'),
            )
          : null,
      body: _error != null
          ? ErrorView(message: _error!, onRetry: _load)
          : data == null
              ? const Center(child: CircularProgressIndicator())
              : client == null
                  ? const EmptyView(Icons.search_off, 'Клиент табылмады (өшірілген болуы мүмкін)')
                  : _content(data),
    );
  }

  Widget _content(Snapshot data) {
    final client = data.clientById[widget.clientId]!;
    final history = data.rentalsOfClient(client.id);
    final spent = history.fold(0, (s, r) => s + r.total);
    final days = history.fold(0, (s, r) => s + r.days);
    final scheme = Theme.of(context).colorScheme;
    return ListView(padding: const EdgeInsets.only(bottom: 96), children: [
      const SizedBox(height: 16),
      Center(
        child: CircleAvatar(
          radius: 40,
          backgroundColor: scheme.primaryContainer,
          child: Text(client.fullName.isEmpty ? '?' : client.fullName[0].toUpperCase(),
              style: Theme.of(context).textTheme.headlineMedium),
        ),
      ),
      const SizedBox(height: 8),
      InfoRow(Icons.badge_outlined, 'Жүргізуші куәлігі', client.licenseNumber),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(children: [
          _stat('${history.length}', 'бронь', scheme.secondaryContainer),
          const SizedBox(width: 8),
          _stat('$days', 'тәулік', scheme.tertiaryContainer),
          const SizedBox(width: 8),
          _stat(money(spent), 'төленген', scheme.primaryContainer),
        ]),
      ),
      SectionTitle('Брондар тарихы (${history.length})'),
      if (history.isEmpty) const Padding(padding: EdgeInsets.all(16), child: Text('Бронь әлі жоқ')),
      for (final r in history)
        RentalTile(
          rental: r,
          title: data.carName(r.carId),
          subtitle: 'Бронь №${r.id}',
          onTap: () => openDetails(context, RentalDetailsScreen(rentalId: r.id)).then((_) => _load()),
        ),
    ]);
  }

  Widget _stat(String value, String label, Color color) => Expanded(
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(12)),
          child: Column(children: [
            FittedBox(child: Text(value, style: Theme.of(context).textTheme.titleLarge)),
            Text(label),
          ]),
        ),
      );
}
