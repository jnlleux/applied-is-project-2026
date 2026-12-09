import 'package:material_ui/material_ui.dart';

import '../../data/models.dart';
import '../../logic/snapshot.dart';
import '../tr.dart';

/// Month calendar of a car: busy days (bookings, workshop) are red, past days grey.
/// With [onChanged] the customer taps the pick-up day, then the return day.
class AvailabilityCalendar extends StatelessWidget {
  final List<BusyPeriod> busy;
  final DateTime? start;
  final DateTime? end;
  final void Function(DateTime? start, DateTime? end)? onChanged;
  final int months;

  const AvailabilityCalendar(
      {super.key, required this.busy, this.start, this.end, this.onChanged, this.months = 3});

  static const _monthsKk = [
    'Қаңтар', 'Ақпан', 'Наурыз', 'Сәуір', 'Мамыр', 'Маусым',
    'Шілде', 'Тамыз', 'Қыркүйек', 'Қазан', 'Қараша', 'Желтоқсан'
  ];
  static const _monthsRu = [
    'Январь', 'Февраль', 'Март', 'Апрель', 'Май', 'Июнь',
    'Июль', 'Август', 'Сентябрь', 'Октябрь', 'Ноябрь', 'Декабрь'
  ];
  static const _weekKk = ['Дс', 'Сс', 'Ср', 'Бс', 'Жм', 'Сб', 'Жс'];
  static const _weekRu = ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'];

  /// A day is busy when some period covers it: [start, end).
  bool isBusy(DateTime d) => busy.any((b) => !d.isBefore(b.start) && d.isBefore(b.end));

  void _tap(DateTime d) {
    final cb = onChanged;
    if (cb == null) return;
    if (start == null || end != null || !d.isAfter(start!)) {
      if (!isBusy(d)) cb(d, null); // a new pick-up day must be free
      return;
    }
    cb(start, d); // return day may be the first day of the next booking
  }

  @override
  Widget build(BuildContext context) {
    final ru = isRussian(context);
    final first = today();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (var m = 0; m < months; m++)
        _month(context, DateTime(first.year, first.month + m), first, ru ? _monthsRu : _monthsKk, ru ? _weekRu : _weekKk),
      const SizedBox(height: 8),
      Wrap(spacing: 16, runSpacing: 4, children: [
        _legend(context, Theme.of(context).colorScheme.errorContainer, tr(context, 'Бос емес')),
        _legend(context, Theme.of(context).colorScheme.primary, tr(context, 'Таңдалған')),
        _legend(context, Theme.of(context).colorScheme.surfaceContainerHighest, tr(context, 'Өткен күн')),
      ]),
    ]);
  }

  Widget _legend(BuildContext context, Color color, String text) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 14, height: 14, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(4))),
        const SizedBox(width: 6),
        Text(text, style: Theme.of(context).textTheme.bodySmall),
      ]);

  Widget _month(BuildContext context, DateTime month, DateTime first, List<String> names, List<String> week) {
    final scheme = Theme.of(context).colorScheme;
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final offset = DateTime(month.year, month.month, 1).weekday - 1; // Monday first
    final cells = <Widget>[
      for (final w in week)
        Center(child: Text(w, style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant))),
      for (var i = 0; i < offset; i++) const SizedBox.shrink(),
    ];
    for (var dayNo = 1; dayNo <= daysInMonth; dayNo++) {
      final d = DateTime(month.year, month.month, dayNo);
      final past = d.isBefore(first);
      final busyDay = isBusy(d);
      final isStart = start != null && d == start;
      final isEnd = end != null && d == end;
      final inRange = start != null && end != null && d.isAfter(start!) && d.isBefore(end!);
      Color? bg;
      Color fg = scheme.onSurface;
      if (past) {
        bg = scheme.surfaceContainerHighest;
        fg = scheme.onSurfaceVariant;
      } else if (isStart || isEnd) {
        bg = scheme.primary;
        fg = scheme.onPrimary;
      } else if (busyDay) {
        bg = scheme.errorContainer;
        fg = scheme.onErrorContainer;
      } else if (inRange) {
        bg = scheme.primaryContainer;
        fg = scheme.onPrimaryContainer;
      }
      cells.add(Padding(
        padding: const EdgeInsets.all(2),
        child: Material(
          color: bg ?? Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            key: Key('cal_${d.year}_${d.month}_${d.day}'),
            borderRadius: BorderRadius.circular(10),
            onTap: past || onChanged == null ? null : () => _tap(d),
            child: Center(
              child: Text('$dayNo',
                  style: TextStyle(
                    color: fg,
                    fontWeight: isStart || isEnd ? FontWeight.w700 : FontWeight.w400,
                    decoration: busyDay && !past ? TextDecoration.lineThrough : null,
                  )),
            ),
          ),
        ),
      ));
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Text('${names[month.month - 1]} ${month.year}', style: Theme.of(context).textTheme.titleSmall),
        ),
        GridView.count(
          crossAxisCount: 7,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          childAspectRatio: 1.15,
          children: cells,
        ),
      ]),
    );
  }
}
