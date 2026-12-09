import 'package:material_ui/material_ui.dart';

import '../data/api_client.dart';
import '../data/models.dart';
import '../logic/snapshot.dart';
import '../main.dart';
import 'common.dart';

/// Workshop log: which car is in service and when. While a car is in the
/// workshop the server refuses bookings for it (409).
class MaintenanceScreen extends StatefulWidget {
  /// Open the "add" form for this car right away (from the car page).
  final int? carId;

  const MaintenanceScreen({super.key, this.carId});

  @override
  State<MaintenanceScreen> createState() => _MaintenanceScreenState();
}

class _MaintenanceScreenState extends State<MaintenanceScreen> {
  List<Maintenance>? _items;
  Map<int, Car> _cars = {};
  String? _error;
  bool _changed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _load();
      if (!mounted) return;
      if (widget.carId != null && SessionScope.read(context).isAdmin) _add(carId: widget.carId);
    });
  }

  Future<void> _load() async {
    if (!mounted) return;
    final api = SessionScope.read(context).api!;
    setState(() => _error = null);
    try {
      final r = await Future.wait([api.maintenance(), api.cars()]);
      if (!mounted) return;
      setState(() {
        _items = (r[0] as List<Maintenance>)..sort((a, b) => b.startDate.compareTo(a.startDate));
        _cars = {for (final c in r[1] as List<Car>) c.id: c};
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _add({int? carId}) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _MaintenanceForm(cars: _cars.values.toList(), carId: carId),
    );
    if (saved == true && mounted) {
      _changed = true;
      notify(context, 'Техникалық қызмет жазылды');
      _load();
    }
  }

  Future<void> _delete(Maintenance m) async {
    if (!await confirm(context, 'Жазбаны өшіру', '${_cars[m.carId]?.title ?? ''}: ${m.reason}')) return;
    if (!mounted) return;
    try {
      await SessionScope.read(context).api!.deleteMaintenance(m.id);
      if (!mounted) return;
      _changed = true;
      notify(context, 'Жазба өшірілді');
      _load();
    } on ApiException catch (e) {
      if (mounted) notify(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin = SessionScope.of(context).isAdmin;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.pop(context, _changed);
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Техникалық қызмет')),
        floatingActionButton: isAdmin
            ? FloatingActionButton.extended(
                key: const Key('add_maintenance'),
                onPressed: _items == null ? null : () => _add(),
                icon: const Icon(Icons.build_outlined),
                label: const Text('Жөндеуге жіберу'),
              )
            : null,
        body: _body(isAdmin),
      ),
    );
  }

  Widget _body(bool isAdmin) {
    if (_error != null) return ErrorView(message: _error!, onRetry: _load);
    final items = _items;
    if (items == null) return const Center(child: CircularProgressIndicator());
    if (items.isEmpty) return const EmptyView(Icons.build_outlined, 'Техникалық қызмет жазбалары жоқ');
    final now = today();
    final scheme = Theme.of(context).colorScheme;
    final total = items.fold(0, (s, m) => s + m.cost);
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(padding: const EdgeInsets.only(bottom: 96), children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: Text('${items.length} жазба · шығын ${money(total)} · '
              'қазір жөндеуде: ${items.where((m) => m.isOn(now)).length}',
              style: Theme.of(context).textTheme.bodySmall),
        ),
        for (final m in items)
          Card(
            key: Key('maintenance_${m.id}'),
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: m.isOn(now) ? scheme.errorContainer : scheme.primaryContainer,
                child: Icon(m.isOn(now) ? Icons.build : (m.endDate.isAfter(now) ? Icons.schedule : Icons.check)),
              ),
              title: Text(_cars[m.carId]?.title ?? 'Көлік #${m.carId}'),
              subtitle: Text('${m.reason}\n${day(m.startDate)} — ${day(m.endDate)} · ${money(m.cost)}'),
              isThreeLine: true,
              trailing: isAdmin
                  ? IconButton(tooltip: 'Өшіру', onPressed: () => _delete(m), icon: const Icon(Icons.delete_outline))
                  : Text(m.isOn(now) ? 'Жөндеуде' : (m.endDate.isAfter(now) ? 'Жоспарда' : 'Аяқталды')),
            ),
          ),
      ]),
    );
  }
}

class _MaintenanceForm extends StatefulWidget {
  final List<Car> cars;
  final int? carId;

  const _MaintenanceForm({required this.cars, this.carId});

  @override
  State<_MaintenanceForm> createState() => _MaintenanceFormState();
}

class _MaintenanceFormState extends State<_MaintenanceForm> {
  final _form = GlobalKey<FormState>();
  final _reason = TextEditingController();
  final _cost = TextEditingController(text: '0');
  late int? _carId = widget.carId;
  DateTimeRange? _range;
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _reason.dispose();
    _cost.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final first = today();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: first.subtract(const Duration(days: 30)),
      lastDate: first.add(const Duration(days: 365)),
      initialDateRange: _range,
      helpText: 'Жөндеу кезеңі',
    );
    if (picked != null && mounted) {
      setState(() => _range = DateTimeRange(start: DateUtils.dateOnly(picked.start), end: DateUtils.dateOnly(picked.end)));
    }
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final range = _range;
    if (range == null || !range.end.isAfter(range.start)) {
      setState(() => _error = 'Кезеңді таңдаңыз: аяқталу күні басталудан кейін');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await SessionScope.read(context).api!.createMaintenance(
          carId: _carId!, start: range.start, end: range.end, reason: _reason.text.trim(), cost: int.parse(_cost.text.trim()));
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e.status == 409 ? 'Бұл күндері көліктің броны немесе басқа жөндеуі бар' : e.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Жөндеуге жіберу'),
        content: Form(
          key: _form,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              DropdownButtonFormField<int>(
                key: Key('maintenance_car_${widget.cars.length}'),
                initialValue: _carId,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Көлік'),
                items: [
                  for (final c in widget.cars)
                    DropdownMenuItem(value: c.id, child: Text('${c.title} · ${c.plate}', overflow: TextOverflow.ellipsis)),
                ],
                validator: (v) => v == null ? 'Көлікті таңдаңыз' : null,
                onChanged: (v) => setState(() => _carId = v),
              ),
              const SizedBox(height: 12),
              InkWell(
                key: const Key('maintenance_dates'),
                onTap: _pick,
                child: InputDecorator(
                  decoration: const InputDecoration(labelText: 'Кезең', prefixIcon: Icon(Icons.date_range)),
                  child: Text(_range == null ? 'Таңдаңыз' : '${day(_range!.start)} — ${day(_range!.end)}'),
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('maintenance_reason'),
                controller: _reason,
                maxLength: 300,
                decoration: const InputDecoration(labelText: 'Себебі (мысалы, май ауыстыру)'),
                validator: (v) => (v ?? '').trim().isEmpty ? 'Себебін жазыңыз' : null,
              ),
              TextFormField(
                key: const Key('maintenance_cost'),
                controller: _cost,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Құны, ₸'),
                validator: (v) {
                  final n = int.tryParse((v ?? '').trim());
                  return n == null || n < 0 ? 'Теріс емес бүтін сан' : null;
                },
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                ),
            ]),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Болдырмау')),
          FilledButton(
              key: const Key('maintenance_save'),
              onPressed: _saving ? null : _save,
              child: Text(_saving ? 'Сақталуда…' : 'Сақтау')),
        ],
      );
}
