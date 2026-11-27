import 'package:material_ui/material_ui.dart';

import '../data/api_client.dart';
import '../logic/snapshot.dart';
import '../main.dart';
import 'booking_screen.dart';
import 'common.dart';
import 'rental_details_screen.dart';

enum RentalSort { newest, oldest, totalDesc }

/// Bookings list with status filter, search by car/client and sort.
class RentalsScreen extends StatefulWidget {
  const RentalsScreen({super.key});

  @override
  State<RentalsScreen> createState() => _RentalsScreenState();
}

class _RentalsScreenState extends State<RentalsScreen> {
  final _search = TextEditingController();
  Snapshot? _data;
  String? _error;
  RentalStatus? _status;
  RentalSort _sort = RentalSort.newest;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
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
    final isAdmin = SessionScope.of(context).isAdmin;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Брондар'),
        actions: [
          PopupMenuButton<RentalSort>(
            tooltip: 'Сұрыптау',
            icon: const Icon(Icons.sort),
            initialValue: _sort,
            onSelected: (s) => setState(() => _sort = s),
            itemBuilder: (_) => const [
              PopupMenuItem(value: RentalSort.newest, child: Text('Күні: жаңалары')),
              PopupMenuItem(value: RentalSort.oldest, child: Text('Күні: ескілері')),
              PopupMenuItem(value: RentalSort.totalDesc, child: Text('Сомасы бойынша')),
            ],
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(112),
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: TextField(
                controller: _search,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: 'Көлік немесе клиент',
                  prefixIcon: const Icon(Icons.search),
                  isDense: true,
                  filled: true,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(28), borderSide: BorderSide.none),
                ),
              ),
            ),
            SizedBox(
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
          ]),
        ),
      ),
      floatingActionButton: isAdmin
          ? FloatingActionButton.extended(
              key: const Key('add_rental'),
              onPressed: () async {
                if (await openScreen(context, const BookingScreen())) _load();
              },
              icon: const Icon(Icons.event_available),
              label: const Text('Брондау'))
          : null,
      body: _body(),
    );
  }

  Widget _body() {
    if (_error != null) return ErrorView(message: _error!, onRetry: _load);
    final data = _data;
    if (data == null) return const Center(child: CircularProgressIndicator());
    final day = today();
    final q = _search.text.trim().toLowerCase();
    final list = data.rentals.where((r) {
      if (_status != null && statusOf(r, day) != _status) return false;
      if (q.isEmpty) return true;
      final car = data.carById[r.carId];
      final hay = '${data.carName(r.carId)} ${car?.plate ?? ''} ${data.clientName(r.clientId)}'.toLowerCase();
      return hay.contains(q);
    }).toList();
    switch (_sort) {
      case RentalSort.newest:
        list.sort((a, b) => b.startDate.compareTo(a.startDate));
      case RentalSort.oldest:
        list.sort((a, b) => a.startDate.compareTo(b.startDate));
      case RentalSort.totalDesc:
        list.sort((a, b) => b.total.compareTo(a.total));
    }
    if (list.isEmpty) return const EmptyView(Icons.event_busy, 'Брондар табылмады');
    final sum = list.fold(0, (s, r) => s + r.total);
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        padding: const EdgeInsets.only(bottom: 96),
        itemCount: list.length + 1,
        itemBuilder: (context, i) {
          if (i == 0) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Text('${list.length} бронь · жиыны ${money(sum)}',
                  style: Theme.of(context).textTheme.bodySmall),
            );
          }
          final r = list[i - 1];
          return RentalTile(
            rental: r,
            title: data.carName(r.carId),
            subtitle: data.clientName(r.clientId),
            onTap: () => openDetails(context, RentalDetailsScreen(rentalId: r.id)).then((_) => _load()),
          );
        },
      ),
    );
  }
}
