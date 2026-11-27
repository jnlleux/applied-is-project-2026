import 'package:material_ui/material_ui.dart';

import '../../data/api_client.dart';
import '../../data/models.dart';
import '../../logic/snapshot.dart';
import '../../logic/validators.dart';
import '../../main.dart';
import '../common.dart';

/// Customer car page: tariff, busy dates, choose period, see total, book.
class CustomerCarScreen extends StatefulWidget {
  final Car car;
  final Category? category;

  const CustomerCarScreen({super.key, required this.car, required this.category});

  @override
  State<CustomerCarScreen> createState() => _CustomerCarScreenState();
}

class _CustomerCarScreenState extends State<CustomerCarScreen> {
  List<BusyPeriod>? _busy;
  String? _error;
  DateTimeRange? _range;
  bool _saving = false;

  int get _rate => widget.category?.dailyRate ?? 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() => _error = null);
    try {
      final b = await SessionScope.read(context).api!.busy(widget.car.id);
      if (mounted) setState(() => _busy = b);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  BusyPeriod? get _clash =>
      _range == null ? null : _busy?.where((b) => b.overlaps(_range!.start, _range!.end)).firstOrNull;

  Future<void> _pick() async {
    final first = today();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: first,
      lastDate: first.add(const Duration(days: 180)),
      initialDateRange: _range,
      helpText: 'Алу және қайтару күндері',
      saveText: 'Таңдау',
    );
    if (picked != null) {
      setState(() => _range =
          DateTimeRange(start: DateUtils.dateOnly(picked.start), end: DateUtils.dateOnly(picked.end)));
    }
  }

  Future<void> _book() async {
    final range = _range;
    final rangeError = Validators.dateRange(range?.start, range?.end);
    if (rangeError != null) {
      notify(context, rangeError, error: true);
      return;
    }
    if (range!.duration.inDays > 90) {
      notify(context, 'Ең ұзақ мерзім — 90 тәулік', error: true);
      return;
    }
    if (_clash != null) {
      notify(context, 'Таңдалған күндері көлік бос емес', error: true);
      return;
    }
    final total = rentalTotal(range.start, range.end, _rate);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Броньды растау'),
        content: Text('${widget.car.title}\n${day(range.start)} — ${day(range.end)}\n'
            'Жиыны: ${money(total)}\n\nТөлем көлікті алған кезде жасалады.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Артқа')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Растау')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _saving = true);
    try {
      await SessionScope.read(context).api!.book(widget.car.id, range.start, range.end);
      if (!mounted) return;
      notify(context, 'Бронь қабылданды! «Брондарым» бөлімінде көресіз');
      Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (!mounted) return;
      notify(context, e.status == 409 ? 'Біреу сізден бұрын брондап үлгерді, басқа күндерді таңдаңыз' : e.message,
          error: true);
      _load();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final range = _range;
    final clash = _clash;
    final total = range == null ? null : rentalTotal(range.start, range.end, _rate);
    return Scaffold(
      appBar: AppBar(title: Text(widget.car.title)),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Container(
          height: 160,
          decoration: BoxDecoration(color: scheme.primaryContainer, borderRadius: BorderRadius.circular(20)),
          child: Icon(Icons.directions_car_filled, size: 96, color: scheme.onPrimaryContainer),
        ),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(child: Text(widget.car.title, style: Theme.of(context).textTheme.headlineSmall)),
          Chip(label: Text(widget.category?.name ?? '—')),
        ]),
        Text('${money(_rate)} / тәулік', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 16),
        Text('Бос емес күндер', style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 4),
        if (_error != null)
          Text(_error!, style: TextStyle(color: scheme.error))
        else if (_busy == null)
          const LinearProgressIndicator()
        else if (_busy!.isEmpty)
          const Text('Жақын күндері толық бос')
        else
          Wrap(spacing: 8, runSpacing: 4, children: [
            for (final b in _busy!)
              Chip(
                avatar: const Icon(Icons.block, size: 16),
                label: Text('${day(b.start)} — ${day(b.end)}'),
                visualDensity: VisualDensity.compact,
              ),
          ]),
        const SizedBox(height: 20),
        InkWell(
          key: const Key('customer_dates'),
          onTap: _pick,
          child: InputDecorator(
            decoration: InputDecoration(
              labelText: 'Жалға алу кезеңі',
              prefixIcon: const Icon(Icons.date_range),
              errorText: clash == null ? null : 'Бұл күндері бос емес: ${day(clash.start)} — ${day(clash.end)}',
            ),
            child: Text(range == null ? 'Күндерді таңдаңыз' : '${day(range.start)} — ${day(range.end)}'),
          ),
        ),
        const SizedBox(height: 16),
        Card(
          margin: EdgeInsets.zero,
          color: scheme.secondaryContainer,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(children: [
              Expanded(
                child: Text(range == null ? 'Жиыны' : 'Жиыны (${range.duration.inDays} тәул. × ${money(_rate)})'),
              ),
              Text(total == null ? '—' : money(total),
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
            ]),
          ),
        ),
        const SizedBox(height: 8),
        Text('Көлікті алу күні таңертең, қайтару күні кешке дейін. Басталмаған броньнан тегін бас тартуға болады.',
            style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 24),
        FilledButton.icon(
          key: const Key('customer_book'),
          onPressed: _saving || clash != null ? null : _book,
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          icon: const Icon(Icons.event_available),
          label: Text(_saving ? 'Жіберілуде…' : 'Брондау'),
        ),
      ]),
    );
  }
}
