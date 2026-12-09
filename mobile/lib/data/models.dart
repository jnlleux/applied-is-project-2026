// Data Layer: models mirror app/database/models.py of the lab 8 backend.

class Category {
  final int id;
  final String name;
  final int dailyRate;

  const Category({required this.id, required this.name, required this.dailyRate});

  factory Category.fromJson(Map<String, dynamic> j) =>
      Category(id: j['id'] as int, name: j['name'] as String, dailyRate: j['daily_rate'] as int);
}

class Car {
  final int id;
  final String brand;
  final String model;
  final String plate;
  final int categoryId;

  const Car({
    required this.id,
    required this.brand,
    required this.model,
    required this.plate,
    required this.categoryId,
  });

  String get title => '$brand $model';

  factory Car.fromJson(Map<String, dynamic> j) => Car(
        id: j['id'] as int,
        brand: j['brand'] as String,
        model: j['model'] as String,
        plate: j['plate'] as String,
        categoryId: j['category_id'] as int,
      );

  Map<String, dynamic> toJson() =>
      {'brand': brand, 'model': model, 'plate': plate, 'category_id': categoryId};
}

class Client {
  final int id;
  final String fullName;
  final String licenseNumber;

  const Client({required this.id, required this.fullName, required this.licenseNumber});

  factory Client.fromJson(Map<String, dynamic> j) => Client(
        id: j['id'] as int,
        fullName: j['full_name'] as String,
        licenseNumber: j['license_number'] as String,
      );
}

class Rental {
  final int id;
  final int carId;
  final int clientId;
  final DateTime startDate;
  final DateTime endDate;
  final int dailyRate;

  /// Random ticket value; the QR image encodes "AR1:<qrToken>" and nothing personal.
  final String? qrToken;
  final DateTime? pickedUpAt;
  final DateTime? returnedAt;

  /// Sum of extra services per day (price fixed at booking time) and late-return fine.
  final int extrasDaily;
  final int lateFee;

  const Rental({
    required this.id,
    required this.carId,
    required this.clientId,
    required this.startDate,
    required this.endDate,
    required this.dailyRate,
    this.qrToken,
    this.pickedUpAt,
    this.returnedAt,
    this.extrasDaily = 0,
    this.lateFee = 0,
  });

  int get days => endDate.difference(startDate).inDays;
  int get total => days * (dailyRate + extrasDaily) + lateFee;
  String? get qrData => qrToken == null ? null : 'AR1:$qrToken';

  static DateTime? _time(Object? v) => v == null ? null : DateTime.parse(v as String).toLocal();

  factory Rental.fromJson(Map<String, dynamic> j) => Rental(
        id: j['id'] as int,
        carId: j['car_id'] as int,
        clientId: j['client_id'] as int,
        startDate: DateTime.parse(j['start_date'] as String),
        endDate: DateTime.parse(j['end_date'] as String),
        dailyRate: j['daily_rate'] as int,
        qrToken: j['qr_token'] as String?,
        pickedUpAt: _time(j['picked_up_at']),
        returnedAt: _time(j['returned_at']),
        extrasDaily: (j['extras_daily'] as int?) ?? 0,
        lateFee: (j['late_fee'] as int?) ?? 0,
      );
}

/// Result of a QR lookup: the booking with its car and client (staff only).
class Ticket {
  final Rental rental;
  final Car? car;
  final Client? client;
  final List<Extra> extras;
  final int lateDays;

  const Ticket(this.rental, this.car, this.client, {this.extras = const [], this.lateDays = 0});

  factory Ticket.fromJson(Map<String, dynamic> j) => Ticket(
        Rental.fromJson(j['rental'] as Map<String, dynamic>),
        j['car'] == null ? null : Car.fromJson(j['car'] as Map<String, dynamic>),
        j['client'] == null ? null : Client.fromJson(j['client'] as Map<String, dynamic>),
        extras: [for (final e in (j['extras'] as List?) ?? const []) Extra.fromJson(e as Map<String, dynamic>)],
        lateDays: (j['late_days'] as int?) ?? 0,
      );
}

/// Optional service of a booking: child seat, GPS, full insurance.
class Extra {
  final int id;
  final String name;
  final int dailyPrice;
  final String description;

  const Extra({required this.id, required this.name, required this.dailyPrice, this.description = ''});

  factory Extra.fromJson(Map<String, dynamic> j) => Extra(
        id: j['id'] as int,
        name: j['name'] as String,
        dailyPrice: j['daily_price'] as int,
        description: (j['description'] as String?) ?? '',
      );
}

/// Customer feedback for a returned booking (1-5 stars).
class Review {
  final int id;
  final int rating;
  final String comment;
  final DateTime createdAt;
  final int? rentalId;
  final int? carId;

  /// Public list: reviewer's first name; staff list: full name.
  final String author;
  final String car;

  const Review(
      {required this.id,
      required this.rating,
      required this.comment,
      required this.createdAt,
      this.rentalId,
      this.carId,
      this.author = '',
      this.car = ''});

  factory Review.fromJson(Map<String, dynamic> j) => Review(
        id: j['id'] as int,
        rating: j['rating'] as int,
        comment: (j['comment'] as String?) ?? '',
        createdAt: DateTime.parse(j['created_at'] as String).toLocal(),
        rentalId: j['rental_id'] as int?,
        carId: j['car_id'] as int?,
        author: (j['author'] ?? j['client'] ?? '') as String,
        car: (j['car'] as String?) ?? '',
      );
}

/// Average rating of a car.
class CarRating {
  final double avg;
  final int count;

  const CarRating(this.avg, this.count);
}

/// Car service period: the car cannot be booked on these dates.
class Maintenance {
  final int id;
  final int carId;
  final DateTime startDate;
  final DateTime endDate;
  final String reason;
  final int cost;

  const Maintenance(
      {required this.id,
      required this.carId,
      required this.startDate,
      required this.endDate,
      required this.reason,
      this.cost = 0});

  /// [start, end): the car is back from the workshop on [endDate].
  bool isOn(DateTime day) => !day.isBefore(startDate) && day.isBefore(endDate);

  factory Maintenance.fromJson(Map<String, dynamic> j) => Maintenance(
        id: j['id'] as int,
        carId: j['car_id'] as int,
        startDate: DateTime.parse(j['start_date'] as String),
        endDate: DateTime.parse(j['end_date'] as String),
        reason: j['reason'] as String,
        cost: (j['cost'] as int?) ?? 0,
      );
}

class UserInfo {
  final String username;
  final String role; // admin | viewer | client
  final int? clientId;

  const UserInfo({required this.username, required this.role, this.clientId});

  bool get isAdmin => role == 'admin';
  bool get isClient => role == 'client';
}

/// A period when a car is taken (customer view: no personal data).
class BusyPeriod {
  final DateTime start;
  final DateTime end;

  const BusyPeriod(this.start, this.end);

  factory BusyPeriod.fromJson(Map<String, dynamic> j) =>
      BusyPeriod(DateTime.parse(j['start_date'] as String), DateTime.parse(j['end_date'] as String));

  bool overlaps(DateTime s, DateTime e) => start.isBefore(e) && end.isAfter(s);
}
