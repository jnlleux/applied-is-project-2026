import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../data/api_client.dart';
import '../logic/report.dart';
import '../main.dart';
import 'common.dart';

/// Reports for staff: rentals per day, status split, revenue by category, top cars.
/// Numbers come from GET /stats, the same endpoint as the web admin dashboard.
class AnalyticsScreen extends StatefulWidget {
  const AnalyticsScreen({super.key});

  @override
  State<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends State<AnalyticsScreen> {
  int _days = 30;
  Map<String, dynamic>? _s;
  String? _error;

  static const _statusNames = {
    'booked': 'Күтілуде',
    'active': 'Жалда',
    'overdue': 'Мерзімі өтті',
    'returned': 'Қайтарылды',
    'expired': 'Алынбады',
  };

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
      final s = await api.stats(days: _days);
      if (mounted) setState(() => _s = s);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  /// Sends the report as CSV text through WhatsApp, Telegram, e-mail...;
  /// where sharing is unavailable the text is copied to the clipboard.
  Future<void> _share() async {
    final csv = reportCsv(_s!, _days);
    try {
      await SharePlus.instance.share(ShareParams(text: csv, subject: 'AutoRent есебі ($_days күн)'));
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: csv));
      if (mounted) notify(context, 'Есеп (CSV) алмасу буферіне көшірілді');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Есептер мен талдау'), actions: [
        IconButton(
          key: const Key('share_report'),
          tooltip: 'Есепті жіберу (CSV)',
          onPressed: _s == null ? null : _share,
          icon: const Icon(Icons.share_outlined),
        ),
      ]),
      body: _error != null
          ? ErrorView(message: _error!, onRetry: _load)
          : _s == null
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(onRefresh: _load, child: _content(_s!)),
    );
  }

  Widget _content(Map<String, dynamic> s) {
    final scheme = Theme.of(context).colorScheme;
    final perDay = (s['rentals_per_day'] as List).cast<Map<String, dynamic>>();
    final statuses = (s['statuses'] as Map).cast<String, dynamic>();
    final byCategory = (s['revenue_by_category'] as Map).cast<String, dynamic>();
    final topCars = (s['top_cars'] as List).cast<Map<String, dynamic>>();
    return ListView(padding: const EdgeInsets.all(16), children: [
      SegmentedButton<int>(
        segments: const [ButtonSegment(value: 7, label: Text('7 күн')), ButtonSegment(value: 30, label: Text('30 күн'))],
        selected: {_days},
        onSelectionChanged: (v) {
          setState(() => _days = v.first);
          _load();
        },
      ),
      const SizedBox(height: 16),
      Row(children: [
        _kpi('Табыс', money(s['revenue_total'] as int), scheme.primaryContainer),
        const SizedBox(width: 8),
        _kpi('Жолда', '${s['cars_on_road']} / ${s['cars_total']}', kMint),
      ]),
      const SizedBox(height: 8),
      Row(children: [
        _kpi('Бүгін беру', '${s['pickups_today']}', scheme.secondaryContainer),
        const SizedBox(width: 8),
        _kpi('Бүгін қайтару', '${s['returns_today']}', scheme.tertiaryContainer),
      ]),
      const SizedBox(height: 8),
      Row(children: [
        _kpi('Айыппұлдар', money((s['late_fees_total'] as int?) ?? 0), scheme.errorContainer),
        const SizedBox(width: 8),
        _kpi('Қосымша қызмет', money((s['extras_total'] as int?) ?? 0), scheme.secondaryContainer),
      ]),
      const SizedBox(height: 8),
      Row(children: [
        _kpi('Орташа рейтинг', s['rating_avg'] == null ? '—' : '${s['rating_avg']} ★', scheme.primaryContainer),
        const SizedBox(width: 8),
        _kpi('Жөндеуде', '${s['cars_in_service'] ?? 0}', scheme.surfaceContainerHighest),
      ]),
      const SectionTitle('Брондардың түсуі (басталу күні)'),
      _DayBars(perDay, color: scheme.primary),
      const SectionTitle('Брондардың күйі'),
      ...statuses.entries.map((e) => _bar(_statusNames[e.key] ?? e.key, e.value as int,
          statuses.values.fold<int>(0, (m, v) => (v as int) > m ? v : m), '${e.value}', scheme.primary)),
      const SectionTitle('Санаттар бойынша табыс'),
      ...byCategory.entries.map((e) => _bar(e.key, e.value as int,
          byCategory.values.fold<int>(0, (m, v) => (v as int) > m ? v : m), money(e.value as int), scheme.tertiary)),
      const SectionTitle('Ең табысты көліктер'),
      for (final (i, c) in topCars.indexed)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: CircleAvatar(child: Text('${i + 1}')),
          title: Text(c['car'] as String),
          trailing: Text(money(c['revenue'] as int), style: const TextStyle(fontWeight: FontWeight.bold)),
        ),
    ]);
  }

  Widget _kpi(String label, String value, Color color) => Expanded(
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(16)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            FittedBox(child: Text(value, style: Theme.of(context).textTheme.headlineSmall)),
            Text(label),
          ]),
        ),
      );

  Widget _bar(String label, int value, int max, String text, Color color) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          SizedBox(width: 104, child: Text(label, overflow: TextOverflow.ellipsis)),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: max == 0 ? 0 : value / max,
                minHeight: 14,
                color: color,
                backgroundColor: color.withValues(alpha: 0.12),
              ),
            ),
          ),
          SizedBox(width: 96, child: Text(text, textAlign: TextAlign.right)),
        ]),
      );
}

/// Simple column chart of bookings per day.
class _DayBars extends StatelessWidget {
  final List<Map<String, dynamic>> days;
  final Color color;

  const _DayBars(this.days, {required this.color});

  @override
  Widget build(BuildContext context) {
    final max = days.fold<int>(1, (m, d) => (d['count'] as int) > m ? d['count'] as int : m);
    return SizedBox(
      height: 140,
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        for (final d in days)
          Expanded(
            child: Tooltip(
              message: '${(d['date'] as String).substring(5)}: ${d['count']}',
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 1),
                height: 4 + 120 * (d['count'] as int) / max,
                decoration: BoxDecoration(
                  color: (d['count'] as int) == 0 ? color.withValues(alpha: 0.15) : color,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
                ),
              ),
            ),
          ),
      ]),
    );
  }
}
