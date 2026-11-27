import 'package:autorent_mobile/data/models.dart';
import 'package:autorent_mobile/logic/snapshot.dart';
import 'package:flutter_test/flutter_test.dart';

Rental rent(int id, DateTime s, DateTime e) =>
    Rental(id: id, carId: 1, clientId: 1, startDate: s, endDate: e, dailyRate: 10000);

void main() {
  final day = DateTime(2026, 11, 25);
  DateTime d(int n) => day.add(Duration(days: n));

  test('бронь күйі: аралық [басталу, аяқталу)', () {
    expect(statusOf(rent(1, d(1), d(3)), day), RentalStatus.upcoming);
    expect(statusOf(rent(1, d(0), d(2)), day), RentalStatus.active);
    expect(statusOf(rent(1, d(-3), d(0)), day), RentalStatus.finished); // қайтару күні — бос
  });

  test('хабарламалар: бүгін/ертең беру және қайтару, шұғылдары бірінші', () {
    final list = noticesFor([rent(1, d(1), d(4)), rent(2, d(-2), d(0)), rent(3, d(5), d(7))], day);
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
      [rent(1, d(-1), d(1)), rent(2, d(3), d(4))],
    );
    expect(s.revenue, 30000);
    expect(s.isCarBusy(1, day), isTrue);
    expect(s.isCarBusy(1, d(1)), isFalse);
    expect(s.rentalsOfClient(1).first.id, 2);
    expect(s.carName(99), 'Көлік #99');
  });
}
