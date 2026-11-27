import 'package:material_ui/material_ui.dart';

import '../data/api_client.dart';
import '../logic/snapshot.dart';
import '../main.dart';
import 'common.dart';
import 'rental_details_screen.dart';

/// Reminders computed from bookings: pick-ups and returns today and tomorrow.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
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

  @override
  Widget build(BuildContext context) {
    final data = _data;
    final scheme = Theme.of(context).colorScheme;
    final notices = data == null ? <Notice>[] : noticesFor(data.rentals, today());
    return Scaffold(
      appBar: AppBar(title: const Text('Хабарламалар')),
      body: _error != null
          ? ErrorView(message: _error!, onRetry: _load)
          : data == null
              ? const Center(child: CircularProgressIndicator())
              : notices.isEmpty
                  ? const EmptyView(Icons.notifications_none, 'Бүгін және ертең беру немесе қайтару жоқ')
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView(padding: const EdgeInsets.symmetric(vertical: 8), children: [
                        for (final n in notices)
                          Card(
                            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                            color: n.urgent ? scheme.tertiaryContainer : null,
                            child: ListTile(
                              leading: Icon(
                                n.kind == NoticeKind.pickupToday || n.kind == NoticeKind.pickupTomorrow
                                    ? Icons.login
                                    : Icons.logout,
                              ),
                              title: Text(n.title),
                              subtitle: Text('${data.carName(n.rental.carId)} · ${data.clientName(n.rental.clientId)}\n'
                                  '${day(n.rental.startDate)} — ${day(n.rental.endDate)}'),
                              isThreeLine: true,
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () => openDetails(context, RentalDetailsScreen(rentalId: n.rental.id))
                                  .then((_) => _load()),
                            ),
                          ),
                      ]),
                    ),
    );
  }
}
