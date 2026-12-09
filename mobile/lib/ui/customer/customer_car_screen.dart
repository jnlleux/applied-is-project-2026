import 'package:material_ui/material_ui.dart';

import '../../data/api_client.dart';
import '../../data/models.dart';
import '../../main.dart';
import '../common.dart';
import '../tr.dart';
import 'availability_calendar.dart';
import 'booking_wizard_screen.dart';

/// Customer car page: tariff, rating and reviews, availability calendar, favourite, book.
class CustomerCarScreen extends StatefulWidget {
  final Car car;
  final Category? category;

  const CustomerCarScreen({super.key, required this.car, required this.category});

  @override
  State<CustomerCarScreen> createState() => _CustomerCarScreenState();
}

class _CustomerCarScreenState extends State<CustomerCarScreen> {
  List<BusyPeriod>? _busy;
  List<Review>? _reviews;
  String? _error;

  int get _rate => widget.category?.dailyRate ?? 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    if (!mounted) return;
    final api = SessionScope.read(context).api!;
    setState(() => _error = null);
    try {
      final b = await api.busy(widget.car.id);
      if (mounted) setState(() => _busy = b);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
    try {
      final r = await api.carReviews(widget.car.id);
      if (mounted) setState(() => _reviews = r);
    } on ApiException {
      if (mounted) setState(() => _reviews = const []);
    }
  }

  Future<void> _book() async {
    final booked = await openScreen(
        context, BookingWizardScreen(car: widget.car, category: widget.category, busy: _busy ?? const []));
    if (booked && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final settings = SettingsScope.of(context);
    final favorite = settings.isFavorite(widget.car.id);
    final reviews = _reviews ?? const <Review>[];
    final avg = reviews.isEmpty ? 0.0 : reviews.fold(0, (s, r) => s + r.rating) / reviews.length;
    return Scaffold(
      appBar: AppBar(title: Text(widget.car.title), actions: [
        IconButton(
          key: const Key('favorite_toggle'),
          tooltip: tr(context, 'Таңдаулылар'),
          onPressed: () => settings.toggleFavorite(widget.car.id),
          icon: Icon(favorite ? Icons.favorite : Icons.favorite_border, color: favorite ? scheme.error : null),
        ),
      ]),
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
        Text('${money(_rate)} / ${tr(context, 'тәулік')}', style: Theme.of(context).textTheme.titleMedium),
        if (reviews.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(children: [
              Stars(avg.round()),
              const SizedBox(width: 6),
              Text('${avg.toStringAsFixed(1)} · ${reviews.length} ${tr(context, 'пікір')}'),
            ]),
          ),
        SectionTitle(tr(context, 'Бос күндер күнтізбесі')),
        if (_error != null)
          Text(_error!, style: TextStyle(color: scheme.error))
        else if (_busy == null)
          const LinearProgressIndicator()
        else
          AvailabilityCalendar(busy: _busy!, months: 2),
        const SizedBox(height: 12),
        FilledButton.icon(
          key: const Key('customer_book'),
          onPressed: _busy == null ? null : _book,
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          icon: const Icon(Icons.event_available),
          label: Text(tr(context, 'Брондау')),
        ),
        SectionTitle(tr(context, 'Пікірлер')),
        if (_reviews == null)
          const LinearProgressIndicator()
        else if (reviews.isEmpty)
          Text(tr(context, 'Әлі пікір жоқ. Жалға алғаннан кейін бірінші болып жазыңыз!'))
        else
          for (final r in reviews)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                title: Row(children: [Stars(r.rating, size: 16), const SizedBox(width: 8), Text(r.author)]),
                subtitle: Text('${r.comment.isEmpty ? '—' : r.comment}\n${day(r.createdAt)}'),
                isThreeLine: true,
              ),
            ),
      ]),
    );
  }
}

/// Row of 1-5 stars.
class Stars extends StatelessWidget {
  final int value;
  final double size;
  final void Function(int)? onTap;

  const Stars(this.value, {super.key, this.size = 20, this.onTap});

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        for (var i = 1; i <= 5; i++)
          GestureDetector(
            key: Key('star_$i'),
            onTap: onTap == null ? null : () => onTap!(i),
            child: Icon(i <= value ? Icons.star_rounded : Icons.star_outline_rounded,
                size: size, color: const Color(0xFFE5A04B)),
          ),
      ]);
}
