// Business Logic Layer: the analytics report as CSV text, shared from the phone
// (WhatsApp, e-mail, Telegram ...). Semicolons open correctly in Excel.

String _cell(Object? v) {
  final s = '$v';
  return s.contains(';') || s.contains('"') || s.contains('\n') ? '"${s.replaceAll('"', '""')}"' : s;
}

String reportCsv(Map<String, dynamic> s, int days, {DateTime? now}) {
  final when = now ?? DateTime.now();
  final rows = <List<Object?>>[
    ['AutoRent есебі', 'соңғы $days күн', '${when.day.toString().padLeft(2, '0')}.${when.month.toString().padLeft(2, '0')}.${when.year}'],
    [],
    ['Көрсеткіш', 'Мәні'],
    ['Көліктер', s['cars_total']],
    ['Жолда', s['cars_on_road']],
    ['Жөндеуде', s['cars_in_service'] ?? 0],
    ['Клиенттер', s['clients_total']],
    ['Брондар', s['rentals_total']],
    ['Табыс, ₸', s['revenue_total']],
    ['Қосымша қызметтер, ₸', s['extras_total'] ?? 0],
    ['Айыппұлдар, ₸', s['late_fees_total'] ?? 0],
    ['Орташа рейтинг', s['rating_avg'] ?? '—'],
    [],
    ['Күйі', 'Брондар саны'],
    for (final e in ((s['statuses'] as Map?) ?? const {}).entries) [e.key, e.value],
    [],
    ['Санат', 'Табыс, ₸'],
    for (final e in ((s['revenue_by_category'] as Map?) ?? const {}).entries) [e.key, e.value],
    [],
    ['Көлік', 'Табыс, ₸'],
    for (final c in ((s['top_cars'] as List?) ?? const [])) [(c as Map)['car'], c['revenue']],
    [],
    ['Күні', 'Брондар'],
    for (final d in ((s['rentals_per_day'] as List?) ?? const [])) [(d as Map)['date'], d['count']],
  ];
  return rows.map((r) => r.map(_cell).join(';')).join('\n');
}
