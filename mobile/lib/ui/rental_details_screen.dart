import 'package:material_ui/material_ui.dart';

import '../data/api_client.dart';
import '../logic/snapshot.dart';
import '../main.dart';
import 'booking_screen.dart';
import 'car_details_screen.dart';
import 'client_details_screen.dart';
import 'common.dart';

/// One booking: car, client, period, cost, status; edit and delete for admin.
class RentalDetailsScreen extends StatefulWidget {
  final int rentalId;

  const RentalDetailsScreen({super.key, required this.rentalId});

  @override
  State<RentalDetailsScreen> createState() => _RentalDetailsScreenState();
}

class _RentalDetailsScreenState extends State<RentalDetailsScreen> {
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

  Future<void> _delete() async {
    if (!await confirm(context, 'Броньды өшіру', 'Бронь №${widget.rentalId} өшірілсін бе? Бұл әрекетті қайтару мүмкін емес.')) {
      return;
    }
    if (!mounted) return;
    try {
      await SessionScope.read(context).api!.deleteRental(widget.rentalId);
      if (!mounted) return;
      notify(context, 'Бронь өшірілді');
      Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (mounted) notify(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin = SessionScope.of(context).isAdmin;
    final data = _data;
    final rental = data?.rentals.where((r) => r.id == widget.rentalId).firstOrNull;
    return Scaffold(
      appBar: AppBar(
        title: Text('Бронь №${widget.rentalId}'),
        actions: [
          if (isAdmin && rental != null) ...[
            IconButton(
              tooltip: 'Өңдеу',
              icon: const Icon(Icons.edit_outlined),
              onPressed: () async {
                if (await openScreen(context, BookingScreen(rental: rental))) _load();
              },
            ),
            IconButton(tooltip: 'Өшіру', onPressed: _delete, icon: const Icon(Icons.delete_outline)),
          ],
        ],
      ),
      body: _error != null
          ? ErrorView(message: _error!, onRetry: _load)
          : data == null
              ? const Center(child: CircularProgressIndicator())
              : rental == null
                  ? const EmptyView(Icons.search_off, 'Бронь табылмады (өшірілген болуы мүмкін)')
                  : ListView(padding: const EdgeInsets.symmetric(vertical: 8), children: [
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Row(children: [
                          Expanded(
                            child: Text(money(rental.total), style: Theme.of(context).textTheme.headlineMedium),
                          ),
                          StatusChip(statusOf(rental, today())),
                        ]),
                      ),
                      ListTile(
                        leading: const Icon(Icons.directions_car),
                        title: Text(data.carName(rental.carId)),
                        subtitle: Text(data.carById[rental.carId]?.plate ?? '—'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => openDetails(context, CarDetailsScreen(carId: rental.carId)).then((_) => _load()),
                      ),
                      ListTile(
                        leading: const Icon(Icons.person),
                        title: Text(data.clientName(rental.clientId)),
                        subtitle: Text(data.clientById[rental.clientId]?.licenseNumber ?? '—'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () =>
                            openDetails(context, ClientDetailsScreen(clientId: rental.clientId)).then((_) => _load()),
                      ),
                      InfoRow(Icons.login, 'Беру күні', day(rental.startDate)),
                      InfoRow(Icons.logout, 'Қайтару күні', day(rental.endDate)),
                      InfoRow(Icons.timelapse, 'Тәулік саны', '${rental.days}'),
                      InfoRow(Icons.sell_outlined, 'Броньдағы тариф', '${money(rental.dailyRate)} / тәул.'),
                      const Padding(
                        padding: EdgeInsets.all(16),
                        child: Text('Құны = тәулік саны × броньдау кезіндегі тариф. '
                            'Санат тарифі кейін өзгерсе де, бұл броньның сомасы өзгермейді.'),
                      ),
                    ]),
    );
  }
}
