import 'package:material_ui/material_ui.dart';

import '../../data/api_client.dart';
import '../../data/models.dart';
import '../../logic/validators.dart';
import '../../main.dart';
import '../common.dart';
import '../tr.dart';
import 'availability_calendar.dart';

/// Booking in three steps: dates on the calendar -> extra services -> confirmation.
/// The price shown is a preview; the server takes the tariff and extras prices itself.
class BookingWizardScreen extends StatefulWidget {
  final Car car;
  final Category? category;
  final List<BusyPeriod> busy;

  const BookingWizardScreen({super.key, required this.car, required this.category, required this.busy});

  @override
  State<BookingWizardScreen> createState() => _BookingWizardScreenState();
}

class _BookingWizardScreenState extends State<BookingWizardScreen> {
  int _step = 0;
  DateTime? _start;
  DateTime? _end;
  List<Extra>? _extras;
  final Set<int> _chosen = {};
  bool _saving = false;
  String? _dateError;

  int get _rate => widget.category?.dailyRate ?? 0;
  int get _days => _start == null || _end == null ? 0 : _end!.difference(_start!).inDays;
  int get _extrasDaily =>
      (_extras ?? const <Extra>[]).where((e) => _chosen.contains(e.id)).fold(0, (s, e) => s + e.dailyPrice);
  int get _total => _days * (_rate + _extrasDaily);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        final list = await SessionScope.read(context).api!.extras();
        if (mounted) setState(() => _extras = list);
      } on ApiException {
        if (mounted) setState(() => _extras = const []);
      }
    });
  }

  /// Checks of step 1; returns a message or null.
  String? _checkDates() {
    final rangeError = Validators.dateRange(_start, _end);
    if (rangeError != null) return tr(context, 'Алу және қайтару күнін күнтізбеден таңдаңыз');
    if (_days > 90) return tr(context, 'Ең ұзақ мерзім — 90 тәулік');
    if (widget.busy.any((b) => b.overlaps(_start!, _end!))) {
      return tr(context, 'Таңдалған аралықта көлік бос емес');
    }
    return null;
  }

  void _next() {
    if (_step == 0) {
      final error = _checkDates();
      setState(() => _dateError = error);
      if (error != null) return;
    }
    if (_step < 2) setState(() => _step++);
  }

  Future<void> _book() async {
    setState(() => _saving = true);
    try {
      await SessionScope.read(context)
          .api!
          .book(widget.car.id, _start!, _end!, extraIds: _chosen.toList()..sort());
      if (!mounted) return;
      notify(context, tr(context, 'Бронь қабылданды! «Брондарым» бөлімінде көресіз'));
      Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (!mounted) return;
      notify(context, e.status == 409 ? tr(context, 'Біреу сізден бұрын брондап үлгерді, басқа күндерді таңдаңыз') : e.message,
          error: true);
      setState(() => _step = 0);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('${tr(context, 'Брондау')}: ${widget.car.title}')),
      body: Stepper(
        currentStep: _step,
        onStepTapped: (i) {
          if (i < _step) setState(() => _step = i);
        },
        controlsBuilder: (context, details) => Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Row(children: [
            if (_step < 2)
              FilledButton(key: const Key('wizard_next'), onPressed: _next, child: Text(tr(context, 'Әрі қарай')))
            else
              FilledButton.icon(
                key: const Key('wizard_book'),
                onPressed: _saving ? null : _book,
                icon: const Icon(Icons.event_available),
                label: Text(_saving ? tr(context, 'Жіберілуде…') : tr(context, 'Брондау')),
              ),
            const SizedBox(width: 8),
            if (_step > 0)
              TextButton(
                key: const Key('wizard_back'),
                onPressed: () => setState(() => _step--),
                child: Text(tr(context, 'Артқа')),
              ),
          ]),
        ),
        steps: [
          Step(
            title: Text(tr(context, 'Күндер')),
            subtitle: _days > 0 ? Text('${day(_start!)} — ${day(_end!)} · $_days ${tr(context, 'тәул.')}') : null,
            isActive: _step >= 0,
            state: _step > 0 ? StepState.complete : StepState.indexed,
            content: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(tr(context, 'Алдымен алу күнін, сосын қайтару күнін басыңыз'),
                  style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: 8),
              AvailabilityCalendar(
                busy: widget.busy,
                start: _start,
                end: _end,
                onChanged: (s, e) => setState(() {
                  _start = s;
                  _end = e;
                  _dateError = null;
                }),
              ),
              if (_dateError != null)
                Text(_dateError!, key: const Key('wizard_date_error'),
                    style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ]),
          ),
          Step(
            title: Text(tr(context, 'Қосымша қызметтер')),
            subtitle: _chosen.isEmpty ? null : Text('+${money(_extrasDaily)} / ${tr(context, 'тәулік')}'),
            isActive: _step >= 1,
            state: _step > 1 ? StepState.complete : StepState.indexed,
            content: _extras == null
                ? const LinearProgressIndicator()
                : Column(children: [
                    if (_extras!.isEmpty) Text(tr(context, 'Қосымша қызмет жоқ')),
                    for (final e in _extras!)
                      CheckboxListTile(
                        key: Key('extra_${e.id}'),
                        value: _chosen.contains(e.id),
                        onChanged: (v) => setState(() {
                          if (v == true) {
                            _chosen.add(e.id);
                          } else {
                            _chosen.remove(e.id);
                          }
                        }),
                        title: Text(tr(context, e.name)),
                        subtitle: Text('${money(e.dailyPrice)} / ${tr(context, 'тәулік')}'
                            '${e.description.isEmpty ? '' : '\n${tr(context, e.description)}'}'),
                        isThreeLine: e.description.isNotEmpty,
                        contentPadding: EdgeInsets.zero,
                      ),
                  ]),
          ),
          Step(
            title: Text(tr(context, 'Растау')),
            isActive: _step >= 2,
            content: Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  _row(tr(context, 'Көлік'), widget.car.title),
                  if (_days > 0) _row(tr(context, 'Кезең'), '${day(_start!)} — ${day(_end!)}'),
                  _row(tr(context, 'Тариф'), '$_days × ${money(_rate)}'),
                  for (final e in (_extras ?? const <Extra>[]).where((e) => _chosen.contains(e.id)))
                    _row(tr(context, e.name), '$_days × ${money(e.dailyPrice)}'),
                  const Divider(height: 24),
                  Row(children: [
                    Expanded(child: Text(tr(context, 'Жиыны'), style: Theme.of(context).textTheme.titleMedium)),
                    Text(money(_total), key: const Key('wizard_total'),
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                  ]),
                  const SizedBox(height: 8),
                  Text(tr(context, 'Төлем көлікті алған кезде жасалады. Басталмаған броньнан тегін бас тартуға болады.'),
                      style: Theme.of(context).textTheme.bodySmall),
                ]),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          Expanded(child: Text(label, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant))),
          Text(value),
        ]),
      );
}
