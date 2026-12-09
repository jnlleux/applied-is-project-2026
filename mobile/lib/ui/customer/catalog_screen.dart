import 'package:material_ui/material_ui.dart';

import '../../data/api_client.dart';
import '../../data/models.dart';
import '../../logic/snapshot.dart' show today;
import '../../main.dart';
import '../common.dart';
import '../tr.dart';
import 'customer_car_screen.dart' show CustomerCarScreen, Stars;

enum CatalogSort { priceAsc, priceDesc, name, rating }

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
  Map<int, CarRating> _ratings = {};
  bool _onlyFavorites = false;

  /// Period chosen in "free on dates" search and the ids of cars free then.
  DateTimeRange? _period;
  Set<int>? _freeIds;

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
    try {
      final ratings = await api.ratings();
      if (mounted) setState(() => _ratings = ratings);
    } on ApiException {
      // ratings are optional decoration
    }
  }

  /// "Which cars are free on 15-18 December?" — asks the server for the period.
  Future<void> _searchFree() async {
    final first = today();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: first,
      lastDate: first.add(const Duration(days: 180)),
      initialDateRange: _period,
      helpText: tr(context, 'Қай күндері көлік керек?'),
      saveText: tr(context, 'Іздеу'),
    );
    if (picked == null || !mounted) return;
    final period = DateTimeRange(start: DateUtils.dateOnly(picked.start), end: DateUtils.dateOnly(picked.end));
    if (!period.end.isAfter(period.start)) {
      notify(context, tr(context, 'Қайтару күні алу күнінен кейін болуы керек'), error: true);
      return;
    }
    try {
      final ids = await SessionScope.read(context).api!.availableCarIds(period.start, period.end);
      if (mounted) {
        setState(() {
          _period = period;
          _freeIds = ids;
        });
      }
    } on ApiException catch (e) {
      if (mounted) notify(context, e.message, error: true);
    }
  }

  int _rate(Car c) => _categories[c.categoryId]?.dailyRate ?? 0;

  @override
  Widget build(BuildContext context) {
    final user = SessionScope.of(context).user!;
    return Scaffold(
      appBar: AppBar(
        title: Text('${tr(context, 'Сәлем')}, ${user.username}!'),
        actions: [
          IconButton(
            key: const Key('search_free'),
            tooltip: tr(context, 'Бос көлікті күн бойынша іздеу'),
            onPressed: _searchFree,
            icon: const Icon(Icons.event_available),
          ),
          PopupMenuButton<CatalogSort>(
            tooltip: 'Сұрыптау',
            icon: const Icon(Icons.sort),
            initialValue: _sort,
            onSelected: (s) => setState(() => _sort = s),
            itemBuilder: (_) => [
              for (final (value, text) in const [
                (CatalogSort.priceAsc, 'Арзанынан бастап'),
                (CatalogSort.priceDesc, 'Қымбатынан бастап'),
                (CatalogSort.name, 'Атауы А → Я'),
                (CatalogSort.rating, 'Рейтингі жоғары'),
              ])
                PopupMenuItem(value: value, child: Text(tr(context, text))),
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
                  hintText: tr(context, 'Қандай көлік іздейсіз?'),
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
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: FilterChip(
                      key: const Key('only_favorites'),
                      avatar: const Icon(Icons.favorite, size: 16),
                      label: Text(tr(context, 'Таңдаулылар')),
                      selected: _onlyFavorites,
                      onSelected: (v) => setState(() => _onlyFavorites = v),
                    ),
                  ),
                  for (final id in [null, ..._categories.keys])
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: ChoiceChip(
                        label: Text(id == null ? tr(context, 'Барлығы') : _categories[id]!.name),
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
    final settings = SettingsScope.of(context);
    final free = _freeIds;
    final list = all
        .where((c) => _category == null || c.categoryId == _category)
        .where((c) => !_onlyFavorites || settings.isFavorite(c.id))
        .where((c) => free == null || free.contains(c.id))
        .where((c) => q.isEmpty || '${c.brand} ${c.model}'.toLowerCase().contains(q))
        .toList();
    switch (_sort) {
      case CatalogSort.priceAsc:
        list.sort((a, b) => _rate(a).compareTo(_rate(b)));
      case CatalogSort.priceDesc:
        list.sort((a, b) => _rate(b).compareTo(_rate(a)));
      case CatalogSort.name:
        list.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
      case CatalogSort.rating:
        list.sort((a, b) => (_ratings[b.id]?.avg ?? 0).compareTo(_ratings[a.id]?.avg ?? 0));
    }
    final scheme = Theme.of(context).colorScheme;
    final banner = _period == null
        ? null
        : Card(
            key: const Key('free_banner'),
            margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            color: scheme.primaryContainer,
            child: ListTile(
              leading: const Icon(Icons.event_available),
              title: Text('${day(_period!.start)} — ${day(_period!.end)}'),
              subtitle: Text('${tr(context, 'Осы күндері бос көліктер')}: ${list.length}'),
              trailing: IconButton(
                key: const Key('clear_free'),
                icon: const Icon(Icons.close),
                onPressed: () => setState(() {
                  _period = null;
                  _freeIds = null;
                }),
              ),
            ),
          );
    if (list.isEmpty) {
      return Column(children: [
        if (banner != null) banner,
        Expanded(child: EmptyView(Icons.search_off, tr(context, 'Сұраныс бойынша көлік табылмады'))),
      ]);
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        itemCount: list.length + (banner == null ? 0 : 1),
        itemBuilder: (context, index) {
          if (banner != null && index == 0) return banner;
          final i = banner == null ? index : index - 1;
          final car = list[i];
          final rating = _ratings[car.id];
          final favorite = settings.isFavorite(car.id);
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
                  child: Stack(children: [
                    Center(child: Icon(Icons.directions_car_filled, size: 64, color: scheme.onPrimaryContainer)),
                    Positioned(
                      right: 4,
                      top: 4,
                      child: IconButton(
                        key: Key('fav_${car.id}'),
                        tooltip: tr(context, 'Таңдаулылар'),
                        onPressed: () => settings.toggleFavorite(car.id),
                        icon: Icon(favorite ? Icons.favorite : Icons.favorite_border,
                            color: favorite ? scheme.error : scheme.onPrimaryContainer),
                      ),
                    ),
                  ]),
                ),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(car.title, style: Theme.of(context).textTheme.titleMedium),
                        Text(cat?.name ?? '—', style: TextStyle(color: scheme.onSurfaceVariant)),
                        if (rating != null)
                          Row(children: [
                            Stars(rating.avg.round(), size: 14),
                            const SizedBox(width: 4),
                            Text('${rating.avg.toStringAsFixed(1)} (${rating.count})',
                                style: Theme.of(context).textTheme.bodySmall),
                          ]),
                      ]),
                    ),
                    Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Text(money(_rate(car)), style: Theme.of(context).textTheme.titleMedium),
                      Text(tr(context, 'тәулігіне'), style: const TextStyle(fontSize: 12)),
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
