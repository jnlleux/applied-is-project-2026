import 'package:material_ui/material_ui.dart';

import '../data/api_client.dart';
import '../data/models.dart';
import '../main.dart';
import 'common.dart';
import 'customer/customer_car_screen.dart' show Stars;

/// Staff view of customer reviews: average, filter by stars, remove abusive ones (admin).
class ReviewsScreen extends StatefulWidget {
  const ReviewsScreen({super.key});

  @override
  State<ReviewsScreen> createState() => _ReviewsScreenState();
}

class _ReviewsScreenState extends State<ReviewsScreen> {
  List<Review>? _reviews;
  String? _error;
  int? _stars;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() => _error = null);
    try {
      final r = await SessionScope.read(context).api!.allReviews();
      if (mounted) setState(() => _reviews = r);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _delete(Review r) async {
    if (!await confirm(context, 'Пікірді өшіру', '${r.author}: «${r.comment}»')) return;
    if (!mounted) return;
    try {
      await SessionScope.read(context).api!.deleteReview(r.id);
      if (!mounted) return;
      notify(context, 'Пікір өшірілді');
      _load();
    } on ApiException catch (e) {
      if (mounted) notify(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin = SessionScope.of(context).isAdmin;
    return Scaffold(
      appBar: AppBar(title: const Text('Клиент пікірлері')),
      body: _body(isAdmin),
    );
  }

  Widget _body(bool isAdmin) {
    if (_error != null) return ErrorView(message: _error!, onRetry: _load);
    final all = _reviews;
    if (all == null) return const Center(child: CircularProgressIndicator());
    if (all.isEmpty) return const EmptyView(Icons.rate_review_outlined, 'Әлі пікір жоқ');
    final avg = all.fold(0, (s, r) => s + r.rating) / all.length;
    final list = all.where((r) => _stars == null || r.rating == _stars).toList();
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(padding: const EdgeInsets.only(bottom: 24), children: [
        Card(
          margin: const EdgeInsets.all(16),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(children: [
              Text(avg.toStringAsFixed(1),
                  key: const Key('reviews_avg'),
                  style: Theme.of(context).textTheme.displaySmall?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(width: 12),
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Stars(avg.round()),
                Text('${all.length} пікір'),
              ]),
            ]),
          ),
        ),
        SizedBox(
          height: 44,
          child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12), children: [
            for (final s in [null, 5, 4, 3, 2, 1])
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: ChoiceChip(
                  label: Text(s == null ? 'Барлығы' : '$s ★ (${all.where((r) => r.rating == s).length})'),
                  selected: _stars == s,
                  onSelected: (_) => setState(() => _stars = s),
                ),
              ),
          ]),
        ),
        for (final r in list)
          Card(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: ListTile(
              title: Row(children: [Stars(r.rating, size: 16), const SizedBox(width: 8), Expanded(child: Text(r.car))]),
              subtitle: Text('${r.comment.isEmpty ? '—' : r.comment}\n${r.author} · ${day(r.createdAt)}'),
              isThreeLine: true,
              trailing: isAdmin
                  ? IconButton(tooltip: 'Өшіру', onPressed: () => _delete(r), icon: const Icon(Icons.delete_outline))
                  : null,
            ),
          ),
      ]),
    );
  }
}
