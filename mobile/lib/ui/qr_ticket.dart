import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../data/models.dart';
import '../logic/snapshot.dart';
import 'common.dart';

String dateTime(DateTime? t) => t == null
    ? '—'
    : '${day(t)} ${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

/// Booking QR: unique per booking, encodes only "AR1:<random token>".
class BookingQr extends StatelessWidget {
  final Rental rental;
  final double size;

  const BookingQr(this.rental, {super.key, this.size = 220});

  @override
  Widget build(BuildContext context) {
    final data = rental.qrData;
    if (data == null) return const SizedBox.shrink();
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
        child: QrImageView(key: const Key('booking_qr'), data: data, size: size, backgroundColor: Colors.white),
      ),
      const SizedBox(height: 6),
      SelectableText(data, style: Theme.of(context).textTheme.bodySmall),
    ]);
  }
}

/// Booked -> handed over -> returned, with the recorded times.
class TicketTimeline extends StatelessWidget {
  final Rental rental;

  const TicketTimeline(this.rental, {super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final status = statusOf(rental, today());
    final steps = [
      ('Брондалды', '${day(rental.startDate)} — ${day(rental.endDate)}', true),
      ('Көлік берілді', dateTime(rental.pickedUpAt), rental.pickedUpAt != null),
      ('Көлік қайтарылды', dateTime(rental.returnedAt), rental.returnedAt != null),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final (title, subtitle, done) in steps)
        ListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          leading: Icon(done ? Icons.check_circle : Icons.radio_button_unchecked,
              color: done ? scheme.primary : scheme.outline),
          title: Text(title),
          subtitle: Text(subtitle),
        ),
      if (status == RentalStatus.overdue)
        Text('Қайтару мерзімі өтіп кетті', style: TextStyle(color: scheme.error, fontWeight: FontWeight.bold)),
      if (status == RentalStatus.expired)
        Text('Көлік алынбады, броньның мерзімі аяқталды', style: TextStyle(color: scheme.error)),
    ]);
  }
}
