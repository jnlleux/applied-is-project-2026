import 'package:material_ui/material_ui.dart';

import '../../data/api_client.dart';
import '../../data/models.dart';
import '../../main.dart';
import '../common.dart';
import 'customer_car_screen.dart';

enum CatalogSort { priceAsc, priceDesc, name }

/// Public catalogue: search, filter by class, sort by price.
class CatalogScreen extends StatefulWidget {
  final VoidCallback onBooked;

  const CatalogScreen({super.key, required this.onBooked});

  @override
  State<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends State<CatalogScreen> {
  final _search = TextEditingController();
  List<Car>? _cars;
  Map<int, Category> _categories = {};
  int? _category;
  CatalogSort _sort = CatalogSort.priceAsc;
  String? _error;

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
    final api = SessionScope.read(context).api!;
    setState(() => _error = null);
    try {
      final r = await Future.wait([api.cars(), api.categories()]);
      if (!mounted) return;
      setState(() {
        _cars = r[0] as List<Car>;
        _categories = {for (final c in r[1] as List<Category>) c.id: c};
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  int _rate(Car c) => _categories[c.categoryId]?.dailyRate ?? 0;

  @override
  Widget build(BuildContext context) {
    final user = SessionScope.of(context).user!;
    return Scaffold(
      appBar: AppBar(
        title: Text('Сәлем, ${user.username}!'),
        actions: [
          PopupMenuButton<CatalogSort>(
            tooltip: 'Сұрыптау',
            icon: const Icon(Icons.sort),
            initialValue: _sort,
            onSelected: (s) => setState(() => _sort = s),
            itemBuilder: (_) => const [
              PopupMenuItem(value: CatalogSort.priceAsc, child: Text('Арзанынан бастап')),
              PopupMenuItem(value: CatalogSort.priceDesc, child: Text('Қымбатынан бастап')),
              PopupMenuItem(value: CatalogSort.name, child: Text('Атауы А → Я')),
            ],
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(112),
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: TextField(
                key: const Key('catalog_search'),
                controller: _search,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: 'Қандай көлік іздейсіз?',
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
                  for (final id in [null, ..._categories.keys])
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: ChoiceChip(
                        label: Text(id == null ? 'Барлығы' : _categories[id]!.name),
                        selected: _category == id,
                        onSelected: (_) => setState(() => _category = id),
                      ),
                    ),
                ],
              ),
            ),
          ]),
        ),
      ),
      body: _body(),
    );
  }

  Widget _body() {
    if (_error != null) return ErrorView(message: _error!, onRetry: _load);
    final all = _cars;
    if (all == null) return const Center(child: CircularProgressIndicator());
    final q = _search.text.trim().toLowerCase();
    final list = all
        .where((c) => _category == null || c.categoryId == _category)
        .where((c) => q.isEmpty || '${c.brand} ${c.model}'.toLowerCase().contains(q))
        .toList();
    switch (_sort) {
      case CatalogSort.priceAsc:
        list.sort((a, b) => _rate(a).compareTo(_rate(b)));
      case CatalogSort.priceDesc:
        list.sort((a, b) => _rate(b).compareTo(_rate(a)));
      case CatalogSort.name:
        list.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
    }
    if (list.isEmpty) return const EmptyView(Icons.search_off, 'Сұраныс бойынша көлік табылмады');
    final scheme = Theme.of(context).colorScheme;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        itemCount: list.length,
        itemBuilder: (context, i) {
          final car = list[i];
          final cat = _categories[car.categoryId];
          return Card(
            key: Key('catalog_car_${car.id}'),
            margin: const EdgeInsets.only(bottom: 12),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () async {
                final booked = await openScreen(context, CustomerCarScreen(car: car, category: cat));
                if (booked) widget.onBooked();
              },
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Container(
                  height: 110,
                  color: scheme.primaryContainer,
                  child: Icon(Icons.directions_car_filled, size: 64, color: scheme.onPrimaryContainer),
                ),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(car.title, style: Theme.of(context).textTheme.titleMedium),
                        Text(cat?.name ?? '—', style: TextStyle(color: scheme.onSurfaceVariant)),
                      ]),
                    ),
                    Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Text(money(_rate(car)), style: Theme.of(context).textTheme.titleMedium),
                      const Text('тәулігіне', style: TextStyle(fontSize: 12)),
                    ]),
                  ]),
                ),
              ]),
            ),
          );
        },
      ),
    );
  }
}
