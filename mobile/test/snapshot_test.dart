import 'package:autorent_mobile/data/models.dart';
import 'package:autorent_mobile/logic/snapshot.dart';
import 'package:flutter_test/flutter_test.dart';

Rental rent(int id, DateTime s, DateTime e, {DateTime? picked, DateTime? returned}) => Rental(
    id: id,
    carId: 1,
    clientId: 1,
    startDate: s,
    endDate: e,
    dailyRate: 10000,
    qrToken: 'token$id',
    pickedUpAt: picked,
    returnedAt: returned);

void main() {
  final day = DateTime(2026, 11, 25);
  DateTime d(int n) => day.add(Duration(days: n));

  test('бронь күйі нақты беру/қайтару уақытынан анықталады', () {
    expect(statusOf(rent(1, d(1), d(3)), day), RentalStatus.upcoming);
    expect(statusOf(rent(1, d(0), d(2)), day), RentalStatus.upcoming); // күні келді, бірақ әлі берілмеген
    expect(statusOf(rent(1, d(0), d(2), picked: d(0)), day), RentalStatus.active);
    expect(statusOf(rent(1, d(-3), d(-1), picked: d(-3)), day), RentalStatus.overdue);
    expect(statusOf(rent(1, d(-3), d(0), picked: d(-3), returned: d(0)), day), RentalStatus.finished);
    expect(statusOf(rent(1, d(-3), d(0)), day), RentalStatus.expired); // ешкім алмаған
  });

  test('QR деректері: тек кездейсоқ токен, AR1 префиксі', () {
    final r = Rental.fromJson({
      'id': 7, 'car_id': 1, 'client_id': 2, 'start_date': '2026-12-01', 'end_date': '2026-12-03',
      'daily_rate': 15000, 'qr_token': 'Xy9_abc', 'picked_up_at': '2026-12-01T05:00:00Z', 'returned_at': null,
    });
    expect(r.qrData, 'AR1:Xy9_abc');
    expect(r.pickedUpAt, isNotNull);
    expect(r.returnedAt, isNull);
  });

  test('хабарламалар: бүгін/ертең беру және қайтару, шұғылдары бірінші', () {
    final list = noticesFor(
        [rent(1, d(1), d(4)), rent(2, d(-2), d(0), picked: d(-2)), rent(3, d(5), d(7))], day);
    expect(list.map((n) => n.kind).toList(), [NoticeKind.pickupTomorrow, NoticeKind.returnToday]);
    expect(list[0].urgent, isFalse);
    expect(list[1].urgent, isTrue);
    expect(list.where((n) => n.rental.id == 3), isEmpty);
  });

  test('BusyPeriod қиылысуы: шекаралас күндер қиылыспайды', () {
    final b = BusyPeriod(d(2), d(5));
    expect(b.overlaps(d(4), d(6)), isTrue);
    expect(b.overlaps(d(5), d(6)), isFalse);
    expect(b.overlaps(d(0), d(2)), isFalse);
  });

  test('Snapshot: тарих, табыс, көліктің бостығы', () {
    final s = Snapshot(
      const [Category(id: 1, name: 'Эконом', dailyRate: 10000)],
      const [Car(id: 1, brand: 'Kia', model: 'Rio', plate: '123ABC02', categoryId: 1)],
      const [Client(id: 1, fullName: 'Ару', licenseNumber: 'AB1234')],
      [rent(1, d(-1), d(1), picked: d(-1)), rent(2, d(3), d(4))],
    );
    expect(s.revenue, 30000);
    expect(s.isCarBusy(1, day), isTrue);
    expect(s.isCarBusy(1, d(2)), isTrue); // қайтарылғанша көлік бос емес (мерзімі өтсе де)
    expect(s.rentalsOfClient(1).first.id, 2);
    expect(s.carName(99), 'Көлік #99');
  });
}
