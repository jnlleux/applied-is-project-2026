import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/api_client.dart';
import '../data/models.dart';
import '../logic/snapshot.dart';
import '../logic/validators.dart';
import '../main.dart';
import 'booking_screen.dart';
import 'car_details_screen.dart';
import 'car_form_screen.dart';
import 'common.dart';

/// Car list: server-side search, filter by category, local sort, edit, delete.
class CarsScreen extends StatefulWidget {
  const CarsScreen({super.key});

  @override
  State<CarsScreen> createState() => _CarsScreenState();
}

class _CarsScreenState extends State<CarsScreen> {
  final _search = TextEditingController();
  Timer? _debounce;
  CarSort _sort = CarSort.brandAsc;
  int? _categoryFilter;
  List<Car> _cars = [];
  Snapshot? _data;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (!mounted) return;
    final api = SessionScope.read(context).api!;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await Snapshot.load(api);
      final query = _search.text.trim();
      final cars = query.isEmpty ? data.cars : await api.cars(search: query);
      if (!mounted) return;
      setState(() {
        _data = data;
        _cars = cars;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _onSearch(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), _load);
  }

  Future<void> _open(Widget screen) async {
    if (await openScreen(context, screen)) _load();
  }

  Future<void> _delete(Car car) async {
    if (!await confirm(context, 'Көлікті өшіру', '${car.title} (${car.plate}) өшірілсін бе?')) return;
    if (!mounted) return;
    try {
      await SessionScope.read(context).api!.deleteCar(car.id);
      if (!mounted) return;
      notify(context, 'Көлік өшірілді');
      _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      // 409: the car has rentals, the backend refuses to delete it.
      notify(context, e.status == 409 ? 'Көліктің брондары бар, алдымен оларды өшіріңіз' : e.message,
          error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin = SessionScope.of(context).isAdmin;
    var cars = sortCars<Car>(_cars, _sort, (c) => c.title, (c) => c.id);
    if (_categoryFilter != null) cars = cars.where((c) => c.categoryId == _categoryFilter).toList();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Көліктер'),
        actions: [
          PopupMenuButton<CarSort>(
            tooltip: 'Сұрыптау',
            icon: const Icon(Icons.sort),
            initialValue: _sort,
            onSelected: (s) => setState(() => _sort = s),
            itemBuilder: (_) => const [
              PopupMenuItem(value: CarSort.brandAsc, child: Text('Атауы А → Я')),
              PopupMenuItem(value: CarSort.brandDesc, child: Text('Атауы Я → А')),
              PopupMenuItem(value: CarSort.newest, child: Text('Алдымен жаңалары')),
            ],
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(112),
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: TextField(
                key: const Key('car_search'),
                controller: _search,
                onChanged: _onSearch,
                decoration: InputDecoration(
                  hintText: 'Марка, модель немесе нөмір',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _search.text.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () {
                            _search.clear();
                            _load();
                          }),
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
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: ChoiceChip(
                      label: const Text('Барлығы'),
                      selected: _categoryFilter == null,
                      onSelected: (_) => setState(() => _categoryFilter = null),
                    ),
                  ),
                  for (final c in _data?.categories ?? const <Category>[])
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: ChoiceChip(
                        label: Text(c.name),
                        selected: _categoryFilter == c.id,
                        onSelected: (_) => setState(() => _categoryFilter = c.id),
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
              key: const Key('add_car'),
              onPressed: () => _open(const CarFormScreen()),
              icon: const Icon(Icons.add),
              label: const Text('Қосу'),
            )
          : null,
      body: Column(children: [
        // Thin progress bar while a search or refresh reloads an already shown list.
        if (_loading && _data != null) const LinearProgressIndicator(minHeight: 2),
        Expanded(child: _body(cars, isAdmin)),
      ]),
    );
  }

  Widget _body(List<Car> cars, bool isAdmin) {
    if (_error != null) return ErrorView(message: _error!, onRetry: _load);
    if (_data == null) return const Center(child: CircularProgressIndicator());
    if (cars.isEmpty) {
      return EmptyView(
          Icons.search_off,
          _search.text.isEmpty && _categoryFilter == null
              ? 'Көліктер әлі жоқ'
              : 'Сұраныс бойынша ештеңе табылмады');
    }
    final data = _data!;
    final now = today();
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        padding: const EdgeInsets.only(top: 8, bottom: 96),
        itemCount: cars.length,
        itemBuilder: (context, i) {
          final car = cars[i];
          final cat = data.categoryById[car.categoryId];
          final busy = data.isCarBusy(car.id, now);
          return Card(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: ListTile(
              leading: CircleAvatar(child: Text(car.brand.isEmpty ? '?' : car.brand[0].toUpperCase())),
              title: Text(car.title),
              subtitle: Text('${car.plate} · ${cat?.name ?? '—'} · ${cat == null ? '' : money(cat.dailyRate)}\n'
                  '${busy ? 'Қазір жалда' : 'Бос'}'),
              isThreeLine: true,
              onTap: () => openDetails(context, CarDetailsScreen(carId: car.id)).then((_) => _load()),
              trailing: isAdmin
                  ? PopupMenuButton<String>(
                      onSelected: (a) {
                        if (a == 'edit') _open(CarFormScreen(car: car));
                        if (a == 'book') _open(BookingScreen(carId: car.id));
                        if (a == 'delete') _delete(car);
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'book', child: Text('Брондау')),
                        PopupMenuItem(value: 'edit', child: Text('Өңдеу')),
                        PopupMenuItem(value: 'delete', child: Text('Өшіру')),
                      ],
                    )
                  : Icon(Icons.circle, size: 12, color: busy ? Colors.orange : Colors.green),
            ),
          );
        },
      ),
    );
  }
}
