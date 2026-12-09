import 'package:material_ui/material_ui.dart';

import '../logic/snapshot.dart';
import '../main.dart';
import 'analytics_screen.dart';
import 'booking_screen.dart';
import 'car_form_screen.dart';
import 'categories_screen.dart';
import 'client_form_screen.dart';
import 'common.dart';
import 'notifications_screen.dart';
import 'qr_scan_screen.dart';
import 'rental_details_screen.dart';

class DashboardScreen extends StatefulWidget {
  final ValueChanged<int> onOpenTab;

  const DashboardScreen({super.key, required this.onOpenTab});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  Future<Snapshot>? _future;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= Snapshot.load(SessionScope.read(context).api!);
  }

  void _reload() {
    if (!mounted) return;
    // Block body: a setState callback must not return the Future it assigns.
    setState(() {
      _future = Snapshot.load(SessionScope.read(context).api!);
    });
  }

  Future<void> _open(Widget screen) async {
    if (await openScreen(context, screen)) _reload();
  }

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    return FutureBuilder<Snapshot>(
      future: _future,
      builder: (context, snap) {
        final data = snap.data;
        final notices = data == null ? <Notice>[] : noticesFor(data.rentals, today());
        return Scaffold(
          appBar: AppBar(title: const AutoRentLogo(size: 22), actions: [
            IconButton(
              key: const Key('open_notifications'),
              tooltip: 'Хабарламалар',
              onPressed: () => openDetails(context, const NotificationsScreen()).then((_) => _reload()),
              icon: Badge(
                isLabelVisible: notices.isNotEmpty,
                label: Text('${notices.length}'),
                child: const Icon(Icons.notifications_outlined),
              ),
            ),
            IconButton(tooltip: 'Жаңарту', onPressed: _reload, icon: const Icon(Icons.refresh)),
          ]),
          body: snap.hasError
              ? ErrorView(message: '${snap.error}', onRetry: _reload)
              : data == null
                  ? const Center(child: CircularProgressIndicator())
                  : RefreshIndicator(
                      onRefresh: () async => _reload(),
                      child: ListView(padding: const EdgeInsets.all(16), children: [
                        Text('Сәлем, ${session.user!.username}!', style: Theme.of(context).textTheme.headlineSmall),
                        Text(session.isAdmin ? 'Рөл: әкімші' : 'Рөл: тек қарау',
                            style: TextStyle(color: scheme.onSurfaceVariant)),
                        const SizedBox(height: 16),
                        _grid(data, scheme),
                        if (notices.isNotEmpty) ...[
                          const SizedBox(height: 16),
                          Card(
                            margin: EdgeInsets.zero,
                            color: scheme.secondaryContainer,
                            child: ListTile(
                              leading: const Icon(Icons.notifications_active),
                              title: Text(notices.first.title),
                              subtitle: Text('${data.carName(notices.first.rental.carId)} · '
                                  '${data.clientName(notices.first.rental.clientId)}'),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () => openDetails(context, RentalDetailsScreen(rentalId: notices.first.rental.id))
                                  .then((_) => _reload()),
                            ),
                          ),
                        ],
                        const SizedBox(height: 24),
                        Text('Жылдам әрекеттер', style: Theme.of(context).textTheme.titleMedium),
                        const SizedBox(height: 8),
                        Row(children: [
                          Expanded(
                            child: FilledButton.tonalIcon(
                              key: const Key('quick_qr'),
                              onPressed: () => _open(const QrScanScreen()),
                              icon: const Icon(Icons.qr_code_scanner),
                              label: const Text('QR-талон'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: FilledButton.tonalIcon(
                              key: const Key('quick_reports'),
                              onPressed: () => openDetails(context, const AnalyticsScreen()),
                              icon: const Icon(Icons.insights),
                              label: const Text('Есептер'),
                            ),
                          ),
                        ]),
                        const SizedBox(height: 8),
                        if (session.isAdmin) ...[
                          FilledButton.icon(
                            key: const Key('quick_booking'),
                            onPressed: () => _open(const BookingScreen()),
                            icon: const Icon(Icons.event_available),
                            label: const Text('Жаңа бронь'),
                          ),
                          const SizedBox(height: 8),
                          Row(children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () => _open(const CarFormScreen()),
                                icon: const Icon(Icons.add),
                                label: const Text('Көлік'),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () => _open(const ClientFormScreen()),
                                icon: const Icon(Icons.person_add_alt),
                                label: const Text('Клиент'),
                              ),
                            ),
                          ]),
                        ] else
                          const Card(
                            margin: EdgeInsets.zero,
                            child: ListTile(
                              leading: Icon(Icons.info_outline),
                              title: Text('Бронь жасау және деректерді өзгерту тек әкімшіге қолжетімді'),
                            ),
                          ),
                        const SizedBox(height: 24),
                        Row(children: [
                          Expanded(child: Text('Тарифтер', style: Theme.of(context).textTheme.titleMedium)),
                          TextButton(
                              onPressed: () => openDetails(context, const CategoriesScreen()).then((_) => _reload()),
                              child: const Text('Барлығы')),
                        ]),
                        ...data.categories.map((c) => ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: const Icon(Icons.sell_outlined),
                              title: Text(c.name),
                              trailing: Text('${money(c.dailyRate)} / тәул.'),
                            )),
                      ]),
                    ),
        );
      },
    );
  }

  Widget _grid(Snapshot s, ColorScheme scheme) {
    final day = today();
    final active = s.rentals
        .where((r) => statusOf(r, day) == RentalStatus.active || statusOf(r, day) == RentalStatus.overdue)
        .length;
    final free = s.cars.where((c) => !s.isCarBusy(c.id, day)).length;
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 12,
      crossAxisSpacing: 12,
      childAspectRatio: 1.5,
      children: [
        _StatTile('$free / ${s.cars.length}', 'Бос көліктер', Icons.directions_car, scheme.primaryContainer,
            () => widget.onOpenTab(1)),
        _StatTile('$active', 'Қазір жалда', Icons.key, scheme.tertiaryContainer, () => widget.onOpenTab(2)),
        _StatTile('${s.clients.length}', 'Клиенттер', Icons.people, scheme.secondaryContainer,
            () => widget.onOpenTab(3)),
        _StatTile(money(s.revenue), 'Барлық табыс', Icons.payments, scheme.surfaceContainerHighest,
            () => widget.onOpenTab(2)),
      ],
    );
  }
}

class _StatTile extends StatelessWidget {
  final String value;
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback? onTap;

  const _StatTile(this.value, this.label, this.icon, this.color, this.onTap);

  @override
  Widget build(BuildContext context) => Material(
        color: color,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(icon),
              const Spacer(),
              FittedBox(child: Text(value, style: Theme.of(context).textTheme.headlineSmall)),
              Text(label),
            ]),
          ),
        ),
      );
}
