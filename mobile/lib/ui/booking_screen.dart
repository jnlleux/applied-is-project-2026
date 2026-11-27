import 'package:material_ui/material_ui.dart';

import '../data/api_client.dart';
import '../data/models.dart';
import '../logic/snapshot.dart';
import '../logic/validators.dart';
import '../main.dart';
import 'client_form_screen.dart';
import 'common.dart';

/// Create or edit a booking: car + client + dates. Cost is calculated before
/// sending; the backend still checks overlapping bookings (HTTP 409).
class BookingScreen extends StatefulWidget {
  final int? carId;
  final int? clientId;
  final Rental? rental; // edit mode when not null

  const BookingScreen({super.key, this.carId, this.clientId, this.rental});

  @override
  State<BookingScreen> createState() => _BookingScreenState();
}

class _BookingScreenState extends State<BookingScreen> {
  final _form = GlobalKey<FormState>();
  Snapshot? _data;
  late int? _carId = widget.rental?.carId ?? widget.carId;
  late int? _clientId = widget.rental?.clientId ?? widget.clientId;
  late DateTimeRange? _range =
      widget.rental == null ? null : DateTimeRange(start: widget.rental!.startDate, end: widget.rental!.endDate);
  String? _dateError;
  String? _loadError;
  bool _saving = false;

  bool get _editing => widget.rental != null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() => _loadError = null);
    try {
      final d = await Snapshot.load(SessionScope.read(context).api!);
      if (mounted) setState(() => _data = d);
    } on ApiException catch (e) {
      if (mounted) setState(() => _loadError = e.message);
    }
  }

  /// Editing keeps the historical rate unless another car is chosen.
  int? get _rate {
    final r = widget.rental;
    if (r != null && r.carId == _carId) return r.dailyRate;
    final car = _data?.carById[_carId];
    return car == null ? null : _data!.rateOf(car);
  }

  /// Local pre-check against bookings already loaded (server re-checks).
  String? get _overlapWarning {
    final d = _data;
    final range = _range;
    if (d == null || range == null || _carId == null) return null;
    final clash = d.rentals.where((r) =>
        r.carId == _carId &&
        r.id != widget.rental?.id &&
        r.startDate.isBefore(range.end) &&
        r.endDate.isAfter(range.start));
    if (clash.isEmpty) return null;
    final c = clash.first;
    return 'Көлік ${day(c.startDate)} — ${day(c.endDate)} аралығында бос емес';
  }

  Future<void> _pickDates() async {
    final first = today();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: _range != null && _range!.start.isBefore(first) ? _range!.start : first,
      lastDate: first.add(const Duration(days: 365)),
      initialDateRange: _range,
      helpText: 'Жалға алу кезеңі',
      saveText: 'Таңдау',
    );
    if (picked != null) {
      setState(() {
        _range = DateTimeRange(start: DateUtils.dateOnly(picked.start), end: DateUtils.dateOnly(picked.end));
        _dateError = Validators.dateRange(_range!.start, _range!.end);
      });
    }
  }

  Future<void> _newClient() async {
    final created = await Navigator.push<Client>(
        context, MaterialPageRoute(builder: (_) => const ClientFormScreen(returnCreated: true)));
    if (created == null || !mounted) return;
    await _load();
    if (mounted) setState(() => _clientId = created.id);
  }

  Future<void> _save() async {
    final formOk = _form.currentState!.validate();
    setState(() => _dateError = Validators.dateRange(_range?.start, _range?.end));
    if (!formOk || _dateError != null || _rate == null) {
      notify(context, 'Барлық өрістерді дұрыс толтырыңыз', error: true);
      return;
    }
    setState(() => _saving = true);
    final api = SessionScope.read(context).api!;
    try {
      if (_editing) {
        await api.updateRental(widget.rental!.id,
            carId: _carId!, clientId: _clientId!, start: _range!.start, end: _range!.end, dailyRate: _rate!);
      } else {
        await api.createRental(
            carId: _carId!, clientId: _clientId!, start: _range!.start, end: _range!.end, dailyRate: _rate!);
      }
      if (!mounted) return;
      notify(context, _editing ? 'Бронь жаңартылды' : 'Бронь сақталды');
      Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (!mounted) return;
      notify(context, e.status == 409 ? 'Бұл көлік таңдалған күндері бос емес' : e.message, error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    return Scaffold(
      appBar: AppBar(title: Text(_editing ? 'Броньды өңдеу №${widget.rental!.id}' : 'Жаңа бронь')),
      body: _loadError != null
          ? ErrorView(message: _loadError!, onRetry: _load)
          : data == null
              ? const Center(child: CircularProgressIndicator())
              : _formView(data),
    );
  }

  Widget _formView(Snapshot data) {
    final rate = _rate;
    final total = (rate != null && _range != null && _dateError == null)
        ? rentalTotal(_range!.start, _range!.end, rate)
        : null;
    final warning = _overlapWarning;
    final scheme = Theme.of(context).colorScheme;
    return Form(
      key: _form,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        DropdownButtonFormField<int>(
          key: const Key('booking_car'),
          initialValue: data.carById.containsKey(_carId) ? _carId : null,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Көлік*', prefixIcon: Icon(Icons.directions_car)),
          items: [
            for (final c in data.cars)
              DropdownMenuItem(
                value: c.id,
                child: Text('${c.title} · ${c.plate} · ${money(data.rateOf(c) ?? 0)}',
                    overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (v) => setState(() => _carId = v),
          validator: (v) => v == null ? 'Көлікті таңдаңыз' : null,
        ),
        const SizedBox(height: 16),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: DropdownButtonFormField<int>(
              // Key includes the selection so a client created via "+" re-initialises the field.
              key: Key('booking_client_$_clientId'),
              initialValue: data.clientById.containsKey(_clientId) ? _clientId : null,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Клиент*', prefixIcon: Icon(Icons.person)),
              items: [
                for (final c in data.clients)
                  DropdownMenuItem(value: c.id, child: Text(c.fullName, overflow: TextOverflow.ellipsis)),
              ],
              onChanged: (v) => setState(() => _clientId = v),
              validator: (v) => v == null ? 'Клиентті таңдаңыз' : null,
            ),
          ),
          const SizedBox(width: 8),
          IconButton.filledTonal(
            tooltip: 'Жаңа клиент',
            onPressed: _newClient,
            icon: const Icon(Icons.person_add),
            padding: const EdgeInsets.all(14),
          ),
        ]),
        const SizedBox(height: 16),
        InkWell(
          key: const Key('booking_dates'),
          onTap: _pickDates,
          child: InputDecorator(
            decoration: InputDecoration(
              labelText: 'Кезең*',
              prefixIcon: const Icon(Icons.date_range),
              errorText: _dateError,
            ),
            child: Text(_range == null ? 'Күндерді таңдаңыз' : '${day(_range!.start)} — ${day(_range!.end)}'),
          ),
        ),
        if (warning != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: scheme.errorContainer, borderRadius: BorderRadius.circular(12)),
            child: Row(children: [
              const Icon(Icons.warning_amber),
              const SizedBox(width: 8),
              Expanded(child: Text(warning)),
            ]),
          ),
        ],
        const SizedBox(height: 24),
        Card(
          margin: EdgeInsets.zero,
          color: scheme.primaryContainer,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _row('Тариф', rate == null ? '—' : '${money(rate)} / тәул.'),
              _row('Тәулік саны', _range == null ? '—' : '${_range!.end.difference(_range!.start).inDays}'),
              const Divider(),
              _row('Жиыны', total == null ? '—' : money(total), bold: true),
            ]),
          ),
        ),
        const SizedBox(height: 8),
        Text(
            _editing
                ? 'Сол көлік қалса, броньдағы бұрынғы тариф сақталады.'
                : 'Қайтару күні келесі жалға беру күні бола алады.',
            style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 24),
        FilledButton.icon(
          key: const Key('booking_save'),
          onPressed: _saving ? null : _save,
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          icon: const Icon(Icons.check),
          label: Text(_saving ? 'Сақталуда…' : (_editing ? 'Сақтау' : 'Брондау')),
        ),
      ]),
    );
  }

  Widget _row(String label, String value, {bool bold = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text(label),
          Text(value, style: bold ? const TextStyle(fontWeight: FontWeight.bold, fontSize: 18) : null),
        ]),
      );
}
