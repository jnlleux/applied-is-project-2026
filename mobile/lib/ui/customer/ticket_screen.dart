import 'package:material_ui/material_ui.dart';

import '../../data/api_client.dart';
import '../../data/models.dart';
import '../../logic/snapshot.dart';
import '../../main.dart';
import '../common.dart';
import '../qr_ticket.dart';
import '../tr.dart';
import 'customer_car_screen.dart' show Stars;

/// Customer's booking ticket: unique QR, period, extras, cost, progress;
/// extend the return date, cancel before start, review after return.
class TicketScreen extends StatefulWidget {
  final Rental rental;
  final String carTitle;

  const TicketScreen({super.key, required this.rental, required this.carTitle});

  @override
  State<TicketScreen> createState() => _TicketScreenState();
}

class _TicketScreenState extends State<TicketScreen> {
  late Rental _rental = widget.rental;
  List<Extra>? _extras;
  Review? _review;
  bool _changed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final api = SessionScope.read(context).api!;
    try {
      final extras = await api.rentalExtras(_rental.id);
      if (mounted) setState(() => _extras = extras);
    } on ApiException {
      if (mounted) setState(() => _extras = const []);
    }
    if (_rental.returnedAt == null) return;
    try {
      final mine = await api.myReviews();
      if (mounted) setState(() => _review = mine.where((r) => r.rentalId == _rental.id).firstOrNull);
    } on ApiException {
      // the review button simply stays visible
    }
  }

  Future<void> _cancel() async {
    if (!await confirm(context, tr(context, 'Броньнан бас тарту'),
        '${widget.carTitle}, ${day(_rental.startDate)} — ${day(_rental.endDate)}')) {
      return;
    }
    if (!mounted) return;
    try {
      await SessionScope.read(context).api!.cancelMyRental(_rental.id);
      if (!mounted) return;
      notify(context, tr(context, 'Бронь тоқтатылды'));
      Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (mounted) {
        notify(context, e.status == 409 ? tr(context, 'Басталған жалдауды тек менеджер тоқтата алады') : e.message,
            error: true);
      }
    }
  }

  Future<void> _extend() async {
    final current = _rental.endDate;
    final picked = await showDatePicker(
      context: context,
      firstDate: current.add(const Duration(days: 1)),
      lastDate: _rental.startDate.add(const Duration(days: 90)),
      initialDate: current.add(const Duration(days: 1)),
      helpText: tr(context, 'Жаңа қайтару күні'),
    );
    if (picked == null || !mounted) return;
    final newEnd = DateUtils.dateOnly(picked);
    final extraDays = newEnd.difference(current).inDays;
    final extraCost = extraDays * (_rental.dailyRate + _rental.extrasDaily);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(tr(c, 'Мерзімді ұзарту')),
        content: Text('${day(current)} → ${day(newEnd)}\n+$extraDays ${tr(c, 'тәул.')} · +${money(extraCost)}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr(c, 'Артқа'))),
          FilledButton(
              key: const Key('extend_confirm'),
              onPressed: () => Navigator.pop(c, true),
              child: Text(tr(c, 'Растау'))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      final updated = await SessionScope.read(context).api!.extendMyRental(_rental.id, newEnd);
      if (!mounted) return;
      setState(() {
        _rental = updated;
        _changed = true;
      });
      notify(context, tr(context, 'Мерзім ұзартылды'));
    } on ApiException catch (e) {
      if (mounted) {
        notify(context, e.status == 409 ? tr(context, 'Бұл күндері көлік басқа клиентке брондалған') : e.message,
            error: true);
      }
    }
  }

  Future<void> _writeReview() async {
    final review = await showDialog<Review>(context: context, builder: (_) => _ReviewDialog(rentalId: _rental.id));
    if (review != null && mounted) {
      setState(() => _review = review);
      notify(context, tr(context, 'Рақмет! Пікіріңіз жарияланды'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final rental = _rental;
    final status = statusOf(rental, today());
    final canExtend = status == RentalStatus.upcoming || status == RentalStatus.active;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.pop(context, _changed);
      },
      child: Scaffold(
        appBar: AppBar(title: Text('${tr(context, 'Бронь')} №${rental.id}')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          Center(child: StatusChip(status)),
          const SizedBox(height: 12),
          Center(child: BookingQr(rental, size: 240)),
          const SizedBox(height: 8),
          Text(
            tr(
                context,
                status == RentalStatus.upcoming
                    ? 'Көлікті алғанда осы QR-кодты менеджерге көрсетіңіз'
                    : 'Көлікті қайтарғанда да осы QR-кодты көрсетіңіз'),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const Divider(height: 32),
          InfoRow(Icons.directions_car, tr(context, 'Көлік'), widget.carTitle),
          InfoRow(Icons.date_range, tr(context, 'Кезең'),
              '${day(rental.startDate)} — ${day(rental.endDate)} · ${rental.days} ${tr(context, 'тәул.')}'),
          InfoRow(Icons.sell_outlined, tr(context, 'Тариф'), '${money(rental.dailyRate)} / ${tr(context, 'тәулік')}'),
          if (_extras != null && _extras!.isNotEmpty)
            InfoRow(Icons.add_circle_outline, tr(context, 'Қосымша қызметтер'),
                _extras!.map((e) => '${tr(context, e.name)} (${money(e.dailyPrice)})').join(', ')),
          if (rental.lateFee > 0)
            InfoRow(Icons.warning_amber, tr(context, 'Кешіккені үшін айыппұл'), money(rental.lateFee)),
          InfoRow(Icons.payments_outlined, tr(context, 'Жиыны'), money(rental.total)),
          SectionTitle(tr(context, 'Броньның барысы')),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: TicketTimeline(rental)),
          const SizedBox(height: 16),
          if (canExtend)
            FilledButton.tonalIcon(
              key: const Key('ticket_extend'),
              onPressed: _extend,
              icon: const Icon(Icons.more_time),
              label: Text(tr(context, 'Мерзімді ұзарту')),
            ),
          if (status == RentalStatus.finished)
            _review == null
                ? FilledButton.icon(
                    key: const Key('ticket_review'),
                    onPressed: _writeReview,
                    icon: const Icon(Icons.rate_review_outlined),
                    label: Text(tr(context, 'Пікір қалдыру')),
                  )
                : Card(
                    margin: EdgeInsets.zero,
                    child: ListTile(
                      leading: const Icon(Icons.rate_review_outlined),
                      title: Stars(_review!.rating, size: 18),
                      subtitle: Text(_review!.comment.isEmpty ? tr(context, 'Сіздің пікіріңіз') : _review!.comment),
                    ),
                  ),
          if (status == RentalStatus.upcoming && rental.startDate.isAfter(today())) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              key: const Key('ticket_cancel'),
              onPressed: _cancel,
              icon: const Icon(Icons.close),
              label: Text(tr(context, 'Броньнан бас тарту')),
            ),
          ],
        ]),
      ),
    );
  }
}

class _ReviewDialog extends StatefulWidget {
  final int rentalId;

  const _ReviewDialog({required this.rentalId});

  @override
  State<_ReviewDialog> createState() => _ReviewDialogState();
}

class _ReviewDialogState extends State<_ReviewDialog> {
  int _rating = 0;
  final _comment = TextEditingController();
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_rating == 0) {
      setState(() => _error = tr(context, 'Жұлдызша санын таңдаңыз'));
      return;
    }
    setState(() => _saving = true);
    try {
      final review =
          await SessionScope.read(context).api!.leaveReview(widget.rentalId, _rating, _comment.text.trim());
      if (mounted) Navigator.pop(context, review);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e.status == 409 ? tr(context, 'Бұл бронь бойынша пікір бұрын қалдырылған') : e.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(tr(context, 'Пікір қалдыру')),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Stars(_rating, size: 36, onTap: (v) => setState(() {
                _rating = v;
                _error = null;
              })),
          const SizedBox(height: 12),
          TextField(
            key: const Key('review_comment'),
            controller: _comment,
            maxLength: 500,
            maxLines: 3,
            decoration: InputDecoration(hintText: tr(context, 'Көлік, қызмет көрсету туралы бірнеше сөз')),
          ),
          if (_error != null) Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(tr(context, 'Болдырмау'))),
          FilledButton(
              key: const Key('review_send'),
              onPressed: _saving ? null : _send,
              child: Text(tr(context, 'Жіберу'))),
        ],
      );
}
