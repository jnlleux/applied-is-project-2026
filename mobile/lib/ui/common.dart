import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../logic/snapshot.dart';
import 'tr.dart';

/// SnackBar with the result of an operation (success or error).
void notify(BuildContext context, String message, {bool error = false}) {
  final scheme = Theme.of(context).colorScheme;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(message),
      backgroundColor: error ? scheme.error : null,
      behavior: SnackBarBehavior.floating,
    ));
}

/// Asks before an irreversible action such as delete.
Future<bool> confirm(BuildContext context, String title, String text) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: Text(text),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Болдырмау')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: Theme.of(c).colorScheme.error),
          onPressed: () => Navigator.pop(c, true),
          child: const Text('Өшіру'),
        ),
      ],
    ),
  );
  return ok ?? false;
}

/// Opens a screen and returns true when it reported a change (Navigator.pop(context, true)).
/// Detail screens may change data without reporting it; use [openDetails] for them.
Future<bool> openScreen(BuildContext context, Widget screen) async =>
    await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => screen)) == true;

/// Opens a details screen; the caller should always reload afterwards.
Future<void> openDetails(BuildContext context, Widget screen) =>
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen));

String money(int tenge) {
  final s = tenge.abs().toString();
  final b = StringBuffer(tenge < 0 ? '-' : '');
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(' ');
    b.write(s[i]);
  }
  return '$b ₸';
}

String day(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';

/// Error placeholder with a retry button (e.g. when the server is offline).
class ErrorView extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const ErrorView({super.key, required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.cloud_off, size: 48, color: Theme.of(context).colorScheme.error),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            OutlinedButton.icon(onPressed: onRetry, icon: const Icon(Icons.refresh), label: const Text('Қайталау')),
          ]),
        ),
      );
}

class EmptyView extends StatelessWidget {
  final IconData icon;
  final String text;

  const EmptyView(this.icon, this.text, {super.key});

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 48, color: Theme.of(context).colorScheme.outline),
            const SizedBox(height: 12),
            Text(text, textAlign: TextAlign.center),
          ]),
        ),
      );
}

class StatusChip extends StatelessWidget {
  final RentalStatus status;

  const StatusChip(this.status, {super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = switch (status) {
      RentalStatus.active => const Color(0xFFDCECE3),
      RentalStatus.upcoming => scheme.primaryContainer,
      RentalStatus.overdue => scheme.errorContainer,
      RentalStatus.finished => scheme.surfaceContainerHighest,
      RentalStatus.expired => scheme.outlineVariant,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(12)),
      child: Text(tr(context, statusLabel(status)), style: const TextStyle(fontSize: 12)),
    );
  }
}

/// Rental card used in the rentals list and in car/client details.
class RentalTile extends StatelessWidget {
  final Rental rental;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  const RentalTile({super.key, required this.rental, required this.title, required this.subtitle, this.onTap});

  @override
  Widget build(BuildContext context) => Card(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: ListTile(
          title: Text(title),
          subtitle: Text('$subtitle\n${day(rental.startDate)} — ${day(rental.endDate)} · ${rental.days} тәул.'),
          isThreeLine: true,
          onTap: onTap,
          trailing: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(money(rental.total), style: const TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              StatusChip(statusOf(rental, today())),
            ],
          ),
        ),
      );
}

/// Label/value row for detail screens.
class InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const InfoRow(this.icon, this.label, this.value, {super.key});

  @override
  Widget build(BuildContext context) => ListTile(
        leading: Icon(icon),
        title: Text(value),
        subtitle: Text(label),
        dense: true,
      );
}

class SectionTitle extends StatelessWidget {
  final String text;

  const SectionTitle(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
        child: Text(text, style: Theme.of(context).textTheme.titleMedium),
      );
}
