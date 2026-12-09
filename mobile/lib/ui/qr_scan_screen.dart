import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../data/api_client.dart';
import '../data/models.dart';
import '../logic/snapshot.dart';
import '../main.dart';
import 'common.dart';
import 'qr_ticket.dart';

/// Staff desk: scan the customer's booking QR (camera) or type the code, check
/// the booking, then hand the car over or accept it back (admin only).
class QrScanScreen extends StatefulWidget {
  const QrScanScreen({super.key});

  @override
  State<QrScanScreen> createState() => _QrScanScreenState();
}

class _QrScanScreenState extends State<QrScanScreen> {
  final _code = TextEditingController();
  bool _camera = false;
  bool _busy = false;
  bool _changed = false;
  String? _error;
  Ticket? _ticket;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _find(String raw) async {
    final code = raw.trim();
    if (code.isEmpty) {
      setState(() => _error = 'QR-кодты сканерлеңіз немесе кодты енгізіңіз');
      return;
    }
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _camera = false; // stop scanning once a code is read
    });
    try {
      final t = await SessionScope.read(context).api!.findByQr(code);
      if (mounted) setState(() => _ticket = t);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _ticket = null;
          _error = e.status == 404 ? 'Бұл QR-талон табылмады' : e.message;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _act(bool pickup) async {
    final t = _ticket!;
    final api = SessionScope.read(context).api!;
    setState(() => _busy = true);
    try {
      final updated = pickup ? await api.pickup(t.rental.id) : await api.returnCar(t.rental.id);
      if (!mounted) return;
      _changed = true;
      setState(() => _ticket = updated);
      notify(context, pickup ? 'Көлік клиентке берілді' : 'Көлік қайтарылды');
    } on ApiException catch (e) {
      if (!mounted) return;
      notify(context, e.status == 409 ? _conflict(pickup) : e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _conflict(bool pickup) => pickup
      ? 'Беру мүмкін емес: көлік бұрын берілген, мерзімі өткен немесе алдыңғы клиенттен қайтарылмаған'
      : 'Қайтару мүмкін емес: көлік әлі берілмеген немесе бұрын қайтарылған';

  @override
  Widget build(BuildContext context) {
    final isAdmin = SessionScope.of(context).isAdmin;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.pop(context, _changed);
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('QR-талонды тексеру')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          if (_camera)
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: SizedBox(
                height: 280,
                child: MobileScanner(
                  onDetect: (capture) {
                    final value = capture.barcodes.isEmpty ? null : capture.barcodes.first.rawValue;
                    if (value != null) {
                      _code.text = value;
                      _find(value);
                    }
                  },
                ),
              ),
            )
          else
            OutlinedButton.icon(
              key: const Key('open_camera'),
              onPressed: () => setState(() => _camera = true),
              icon: const Icon(Icons.qr_code_scanner),
              label: const Text('Камерамен сканерлеу'),
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(56)),
            ),
          const SizedBox(height: 16),
          TextField(
            key: const Key('qr_code_input'),
            controller: _code,
            decoration: InputDecoration(
              labelText: 'Немесе талондағы кодты енгізіңіз',
              hintText: 'AR1:…',
              prefixIcon: const Icon(Icons.confirmation_number_outlined),
              errorText: _error,
              suffixIcon: IconButton(
                key: const Key('qr_find'),
                tooltip: 'Іздеу',
                icon: const Icon(Icons.search),
                onPressed: () => _find(_code.text),
              ),
            ),
            onSubmitted: _find,
          ),
          if (_busy) const Padding(padding: EdgeInsets.only(top: 12), child: LinearProgressIndicator()),
          if (_ticket != null) ...[const SizedBox(height: 16), _ticketCard(_ticket!, isAdmin)],
        ]),
      ),
    );
  }

  Widget _ticketCard(Ticket t, bool isAdmin) {
    final r = t.rental;
    final status = statusOf(r, today());
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text('Бронь №${r.id}', style: Theme.of(context).textTheme.titleLarge)),
            StatusChip(status),
          ]),
          const SizedBox(height: 8),
          InfoRow(Icons.directions_car, 'Көлік', t.car == null ? '—' : '${t.car!.title} · ${t.car!.plate}'),
          InfoRow(Icons.person, 'Клиент (куәлікті салыстырыңыз)',
              t.client == null ? '—' : '${t.client!.fullName} · ${t.client!.licenseNumber}'),
          InfoRow(Icons.payments_outlined, '${day(r.startDate)} — ${day(r.endDate)} · ${r.days} тәул.',
              money(r.total)),
          TicketTimeline(r),
          if (isAdmin) ...[
            const SizedBox(height: 8),
            FilledButton.icon(
              key: const Key('qr_pickup'),
              onPressed: !_busy && status == RentalStatus.upcoming ? () => _act(true) : null,
              icon: const Icon(Icons.key),
              label: const Text('Көлікті беру'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              key: const Key('qr_return'),
              onPressed: !_busy && (status == RentalStatus.active || status == RentalStatus.overdue)
                  ? () => _act(false)
                  : null,
              icon: const Icon(Icons.assignment_return),
              label: const Text('Қайтаруды қабылдау'),
            ),
          ] else
            const Text('Беру мен қайтаруды тек әкімші растайды'),
        ]),
      ),
    );
  }
}
