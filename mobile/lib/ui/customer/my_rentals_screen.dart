import 'package:material_ui/material_ui.dart';

import '../../data/api_client.dart';
import '../../data/models.dart';
import '../../logic/snapshot.dart';
import '../../main.dart';
import '../common.dart';

/// The customer's own bookings with status filter and cancellation.
class MyRentalsScreen extends StatefulWidget {
  const MyRentalsScreen({super.key});

  @override
  State<MyRentalsScreen> createState() => _MyRentalsScreenState();
}

class _MyRentalsScreenState extends State<MyRentalsScreen> {
  List<Rental>? _rentals;
  Map<int, Car> _cars = {};
  RentalStatus? _status;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    if (!mounted) return;
    final api = SessionScope.read(context).api!;
    setState(() => _error = null);
    try {
      final r = await Future.wait([api.myRentals(), api.cars()]);
      if (!mounted) return;
      setState(() {
        _rentals = r[0] as List<Rental>;
        _cars = {for (final c in r[1] as List<Car>) c.id: c};
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _cancel(Rental r) async {
    if (!await confirm(context, 'Броньнан бас тарту', '${_cars[r.carId]?.title ?? 'Көлік'}, '
        '${day(r.startDate)} — ${day(r.endDate)}. Бас тартасыз ба?')) {
      return;
    }
    if (!mounted) return;
    try {
      await SessionScope.read(context).api!.cancelMyRental(r.id);
      if (!mounted) return;
      notify(context, 'Бронь тоқтатылды');
      _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      notify(context, e.status == 409 ? 'Басталған жалдауды тек менеджер тоқтата алады' : e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Брондарым'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(48),
          child: SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                for (final s in [null, ...RentalStatus.values])
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: ChoiceChip(
                      label: Text(s == null ? 'Барлығы' : statusLabel(s)),
                      selected: _status == s,
                      onSelected: (_) => setState(() => _status = s),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
      body: _body(),
    );
  }

  Widget _body() {
    if (_error != null) return ErrorView(message: _error!, onRetry: _load);
    final all = _rentals;
    if (all == null) return const Center(child: CircularProgressIndicator());
    final now = today();
    final list = all.where((r) => _status == null || statusOf(r, now) == _status).toList();
    if (all.isEmpty) return const EmptyView(Icons.receipt_long, 'Сізде әлі бронь жоқ.\nКаталогтан көлік таңдаңыз.');
    if (list.isEmpty) return const EmptyView(Icons.filter_alt_off, 'Бұл күйде бронь жоқ');
    final spent = all.fold(0, (s, r) => s + r.total);
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        padding: const EdgeInsets.only(bottom: 24),
        itemCount: list.length + 1,
        itemBuilder: (context, i) {
          if (i == 0) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Text('Барлығы ${all.length} бронь · ${money(spent)}',
                  style: Theme.of(context).textTheme.bodySmall),
            );
          }
          final r = list[i - 1];
          final upcoming = statusOf(r, now) == RentalStatus.upcoming;
          return Column(children: [
            RentalTile(
              rental: r,
              title: _cars[r.carId]?.title ?? 'Көлік #${r.carId}',
              subtitle: 'Бронь №${r.id} · ${money(r.dailyRate)}/тәул.',
            ),
            if (upcoming)
              Align(
                alignment: Alignment.centerRight,
                child: Padding(
                  padding: const EdgeInsets.only(right: 16),
                  child: TextButton.icon(
                    key: Key('cancel_${r.id}'),
                    onPressed: () => _cancel(r),
                    icon: const Icon(Icons.close),
                    label: const Text('Бас тарту'),
                  ),
                ),
              ),
          ]);
        },
      ),
    );
  }
}
