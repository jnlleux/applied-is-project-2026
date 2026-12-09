// Business Logic Layer: one consistent view of all data with lookups,
// rental status and notifications computed on the device.
import '../data/api_client.dart';
import '../data/models.dart';

/// Same rule as the server (app/routers/qr.py): booked -> picked up -> returned.
enum RentalStatus { upcoming, active, overdue, finished, expired }

DateTime today() => DateUtilsLite.dateOnly(DateTime.now());

class DateUtilsLite {
  static DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);
}

/// Status comes from the actual hand-over times recorded by QR scanning;
/// dates only decide "overdue" (not returned in time) and "expired" (never picked up).
/// Interval [start, end): the car is returned on [end] and may be rented again that day.
RentalStatus statusOf(Rental r, DateTime day) {
  if (r.returnedAt != null) return RentalStatus.finished;
  if (r.pickedUpAt != null) return day.isAfter(r.endDate) ? RentalStatus.overdue : RentalStatus.active;
  if (!day.isBefore(r.endDate)) return RentalStatus.expired;
  return RentalStatus.upcoming;
}

String statusLabel(RentalStatus s) => switch (s) {
      RentalStatus.upcoming => 'Күтілуде',
      RentalStatus.active => 'Жалда',
      RentalStatus.overdue => 'Мерзімі өтті',
      RentalStatus.finished => 'Қайтарылды',
      RentalStatus.expired => 'Алынбады',
    };

enum NoticeKind { pickupToday, pickupTomorrow, returnToday, returnTomorrow }

class Notice {
  final NoticeKind kind;
  final Rental rental;

  const Notice(this.kind, this.rental);

  String get title => switch (kind) {
        NoticeKind.pickupToday => 'Бүгін көлік беріледі',
        NoticeKind.pickupTomorrow => 'Ертең көлік беріледі',
        NoticeKind.returnToday => 'Бүгін көлік қайтарылады',
        NoticeKind.returnTomorrow => 'Ертең көлік қайтарылады',
      };

  bool get urgent => kind == NoticeKind.pickupToday || kind == NoticeKind.returnToday;
}

/// Pick-ups (not handed over yet) and returns (car still out) for today and tomorrow,
/// most urgent first. Overdue cars count as "return today".
List<Notice> noticesFor(List<Rental> rentals, DateTime day) {
  final tomorrow = day.add(const Duration(days: 1));
  final out = <Notice>[];
  for (final r in rentals) {
    final waiting = r.pickedUpAt == null && r.returnedAt == null;
    final carOut = r.pickedUpAt != null && r.returnedAt == null;
    if (waiting && r.startDate == day) out.add(Notice(NoticeKind.pickupToday, r));
    if (waiting && r.startDate == tomorrow) out.add(Notice(NoticeKind.pickupTomorrow, r));
    if (carOut && !r.endDate.isAfter(day)) out.add(Notice(NoticeKind.returnToday, r));
    if (carOut && r.endDate == tomorrow) out.add(Notice(NoticeKind.returnTomorrow, r));
  }
  out.sort((a, b) => a.kind.index.compareTo(b.kind.index));
  return out;
}

/// Customer reminders on "Брондарым": pick up / return today or tomorrow, overdue return.
class Reminder {
  final String title;
  final Rental rental;
  final bool urgent;

  const Reminder(this.title, this.rental, {this.urgent = false});
}

List<Reminder> customerReminders(List<Rental> rentals, DateTime day) {
  final tomorrow = day.add(const Duration(days: 1));
  final out = <Reminder>[];
  for (final r in rentals) {
    final status = statusOf(r, day);
    if (status == RentalStatus.overdue) {
      out.add(Reminder('Қайтару мерзімі өтті! Әр кешіккен күнге айыппұл қосылады', r, urgent: true));
    } else if (status == RentalStatus.active && r.endDate == day) {
      out.add(Reminder('Бүгін көлікті қайтару күні', r, urgent: true));
    } else if (status == RentalStatus.active && r.endDate == tomorrow) {
      out.add(Reminder('Ертең көлікті қайтару күні', r));
    } else if (status == RentalStatus.upcoming && r.startDate == day) {
      out.add(Reminder('Бүгін көлікті алу күні — QR-талонды дайындаңыз', r, urgent: true));
    } else if (status == RentalStatus.upcoming && r.startDate == tomorrow) {
      out.add(Reminder('Ертең көлікті алу күні', r));
    }
  }
  out.sort((a, b) => (b.urgent ? 1 : 0).compareTo(a.urgent ? 1 : 0));
  return out;
}

class Snapshot {
  final List<Category> categories;
  final List<Car> cars;
  final List<Client> clients;
  final List<Rental> rentals;

  /// Workshop log (staff only); empty when not loaded.
  final List<Maintenance> maintenance;
  late final Map<int, Category> categoryById = {for (final c in categories) c.id: c};
  late final Map<int, Car> carById = {for (final c in cars) c.id: c};
  late final Map<int, Client> clientById = {for (final c in clients) c.id: c};

  Snapshot(this.categories, this.cars, this.clients, this.rentals, {this.maintenance = const []});

  static Future<Snapshot> load(ApiClient api) async {
    final r = await Future.wait([api.categories(), api.cars(), api.clients(), api.rentals()]);
    List<Maintenance> service = const [];
    try {
      service = await api.maintenance();
    } on ApiException {
      // an older server without the workshop log still works
    }
    return Snapshot(r[0] as List<Category>, r[1] as List<Car>, r[2] as List<Client>, r[3] as List<Rental>,
        maintenance: service);
  }

  /// The car is in the workshop on [day].
  Maintenance? serviceOf(int carId, DateTime day) =>
      maintenance.where((m) => m.carId == carId && m.isOn(day)).firstOrNull;

  int? rateOf(Car car) => categoryById[car.categoryId]?.dailyRate;
  String carName(int id) => carById[id]?.title ?? 'Көлік #$id';
  String clientName(int id) => clientById[id]?.fullName ?? 'Клиент #$id';

  List<Rental> rentalsOfCar(int carId) => rentals.where((r) => r.carId == carId).toList()
    ..sort((a, b) => b.startDate.compareTo(a.startDate));
  List<Rental> rentalsOfClient(int clientId) => rentals.where((r) => r.clientId == clientId).toList()
    ..sort((a, b) => b.startDate.compareTo(a.startDate));

  /// The car is physically out: handed over and not returned yet.
  bool isCarBusy(int carId, DateTime day) => rentals.any((r) =>
      r.carId == carId && (statusOf(r, day) == RentalStatus.active || statusOf(r, day) == RentalStatus.overdue));

  int get revenue => rentals.fold(0, (sum, r) => sum + r.total);
}
