import 'package:material_ui/material_ui.dart';

import '../data/api_client.dart';
import '../logic/snapshot.dart';
import '../main.dart';
import 'booking_screen.dart';
import 'car_form_screen.dart';
import 'common.dart';
import 'maintenance_screen.dart';
import 'rental_details_screen.dart';

/// Car card: data, tariff, current status, rental history and actions.
class CarDetailsScreen extends StatefulWidget {
  final int carId;

  const CarDetailsScreen({super.key, required this.carId});

  @override
  State<CarDetailsScreen> createState() => _CarDetailsScreenState();
}

class _CarDetailsScreenState extends State<CarDetailsScreen> {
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
    final car = _data!.carById[widget.carId]!;
    if (!await confirm(context, 'Көлікті өшіру', '${car.title} (${car.plate}) өшірілсін бе?')) return;
    if (!mounted) return;
    try {
      await SessionScope.read(context).api!.deleteCar(car.id);
      if (!mounted) return;
      notify(context, 'Көлік өшірілді');
      Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (!mounted) return;
      notify(context, e.status == 409 ? 'Көліктің брондары бар, алдымен оларды өшіріңіз' : e.message,
          error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin = SessionScope.of(context).isAdmin;
    final data = _data;
    final car = data?.carById[widget.carId];
    // Callers reload after returning from a details screen, so no result is needed here.
    return Scaffold(
        appBar: AppBar(
          title: Text(car?.title ?? 'Көлік'),
          actions: [
            if (isAdmin && car != null) ...[
              IconButton(
                  tooltip: 'Өңдеу',
                  onPressed: () => _open(CarFormScreen(car: car)),
                  icon: const Icon(Icons.edit_outlined)),
              IconButton(
                  key: const Key('car_to_service'),
                  tooltip: 'Жөндеуге жіберу',
                  onPressed: () => _open(MaintenanceScreen(carId: car.id)),
                  icon: const Icon(Icons.build_outlined)),
              IconButton(tooltip: 'Өшіру', onPressed: _delete, icon: const Icon(Icons.delete_outline)),
            ],
          ],
        ),
        floatingActionButton: isAdmin && car != null
            ? FloatingActionButton.extended(
                onPressed: () => _open(BookingScreen(carId: car.id)),
                icon: const Icon(Icons.event_available),
                label: const Text('Брондау'),
              )
            : null,
        body: _error != null
            ? ErrorView(message: _error!, onRetry: _load)
            : data == null
                ? const Center(child: CircularProgressIndicator())
                : car == null
                    ? const EmptyView(Icons.search_off, 'Көлік табылмады (өшірілген болуы мүмкін)')
                    : _content(data, car.id),
    );
  }

  Widget _content(Snapshot data, int carId) {
    final car = data.carById[carId]!;
    final cat = data.categoryById[car.categoryId];
    final history = data.rentalsOfCar(carId);
    final busy = data.isCarBusy(carId, today());
    final service = data.serviceOf(carId, today());
    final serviceLog = data.maintenance.where((m) => m.carId == carId).toList()
      ..sort((a, b) => b.startDate.compareTo(a.startDate));
    final scheme = Theme.of(context).colorScheme;
    return ListView(padding: const EdgeInsets.only(bottom: 96), children: [
      Container(
        margin: const EdgeInsets.all(16),
        height: 140,
        decoration: BoxDecoration(color: scheme.primaryContainer, borderRadius: BorderRadius.circular(20)),
        child: Stack(children: [
          Center(child: Icon(Icons.directions_car_filled, size: 80, color: scheme.onPrimaryContainer)),
          Positioned(
            right: 12,
            top: 12,
            child: Chip(
              avatar: Icon(service != null ? Icons.build : Icons.circle,
                  size: 12, color: service != null ? scheme.error : (busy ? Colors.orange : Colors.green)),
              label: Text(service != null ? 'Жөндеуде (${day(service.endDate)} дейін)' : (busy ? 'Қазір жалда' : 'Бос')),
            ),
          ),
        ]),
      ),
      InfoRow(Icons.badge_outlined, 'Мемлекеттік нөмір', car.plate),
      InfoRow(Icons.category_outlined, 'Санат', cat?.name ?? '—'),
      InfoRow(Icons.sell_outlined, 'Тариф', cat == null ? '—' : '${money(cat.dailyRate)} / тәулік'),
      InfoRow(Icons.payments_outlined, 'Барлық табыс',
          money(history.fold(0, (sum, r) => sum + r.total))),
      SectionTitle('Техникалық қызмет (${serviceLog.length})'),
      if (serviceLog.isEmpty)
        const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: Text('Жөндеу жазбалары жоқ')),
      for (final m in serviceLog)
        ListTile(
          leading: Icon(m.isOn(today()) ? Icons.build : Icons.check_circle_outline),
          title: Text(m.reason),
          subtitle: Text('${day(m.startDate)} — ${day(m.endDate)} · ${money(m.cost)}'),
          dense: true,
        ),
      SectionTitle('Брондар тарихы (${history.length})'),
      if (history.isEmpty)
        const Padding(padding: EdgeInsets.all(16), child: Text('Бұл көлік әлі жалға берілмеген')),
      for (final r in history)
        RentalTile(
          rental: r,
          title: data.clientName(r.clientId),
          subtitle: 'Бронь №${r.id}',
          onTap: () => openDetails(context, RentalDetailsScreen(rentalId: r.id)).then((_) => _load()),
        ),
    ]);
  }
}
