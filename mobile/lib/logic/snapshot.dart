// Business Logic Layer: one consistent view of all data with lookups,
// rental status and notifications computed on the device.
import '../data/api_client.dart';
import '../data/models.dart';

enum RentalStatus { upcoming, active, finished }

DateTime today() => DateUtilsLite.dateOnly(DateTime.now());

class DateUtilsLite {
  static DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);
}

/// Interval [start, end): the car is returned on [end] and may be rented again that day.
RentalStatus statusOf(Rental r, DateTime day) {
  if (r.startDate.isAfter(day)) return RentalStatus.upcoming;
  if (r.endDate.isAfter(day)) return RentalStatus.active;
  return RentalStatus.finished;
}

String statusLabel(RentalStatus s) => switch (s) {
      RentalStatus.upcoming => 'Күтілуде',
      RentalStatus.active => 'Жалда',
      RentalStatus.finished => 'Аяқталды',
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

/// Pick-ups and returns for today and tomorrow, most urgent first.
List<Notice> noticesFor(List<Rental> rentals, DateTime day) {
  final tomorrow = day.add(const Duration(days: 1));
  final out = <Notice>[];
  for (final r in rentals) {
    if (r.startDate == day) out.add(Notice(NoticeKind.pickupToday, r));
    if (r.startDate == tomorrow) out.add(Notice(NoticeKind.pickupTomorrow, r));
    if (r.endDate == day) out.add(Notice(NoticeKind.returnToday, r));
    if (r.endDate == tomorrow) out.add(Notice(NoticeKind.returnTomorrow, r));
  }
  out.sort((a, b) => a.kind.index.compareTo(b.kind.index));
  return out;
}

class Snapshot {
  final List<Category> categories;
  final List<Car> cars;
  final List<Client> clients;
  final List<Rental> rentals;
  late final Map<int, Category> categoryById = {for (final c in categories) c.id: c};
  late final Map<int, Car> carById = {for (final c in cars) c.id: c};
  late final Map<int, Client> clientById = {for (final c in clients) c.id: c};

  Snapshot(this.categories, this.cars, this.clients, this.rentals);

  static Future<Snapshot> load(ApiClient api) async {
    final r = await Future.wait([api.categories(), api.cars(), api.clients(), api.rentals()]);
    return Snapshot(r[0] as List<Category>, r[1] as List<Car>, r[2] as List<Client>, r[3] as List<Rental>);
  }

  int? rateOf(Car car) => categoryById[car.categoryId]?.dailyRate;
  String carName(int id) => carById[id]?.title ?? 'Көлік #$id';
  String clientName(int id) => clientById[id]?.fullName ?? 'Клиент #$id';

  List<Rental> rentalsOfCar(int carId) => rentals.where((r) => r.carId == carId).toList()
    ..sort((a, b) => b.startDate.compareTo(a.startDate));
  List<Rental> rentalsOfClient(int clientId) => rentals.where((r) => r.clientId == clientId).toList()
    ..sort((a, b) => b.startDate.compareTo(a.startDate));

  bool isCarBusy(int carId, DateTime day) =>
      rentals.any((r) => r.carId == carId && statusOf(r, day) == RentalStatus.active);

  int get revenue => rentals.fold(0, (sum, r) => sum + r.total);
}
