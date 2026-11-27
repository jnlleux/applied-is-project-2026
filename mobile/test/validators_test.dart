import 'package:autorent_mobile/logic/validators.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Validators', () {
    test('бос өріс қабылданбайды', () {
      expect(Validators.required(''), isNotNull);
      expect(Validators.required('   '), isNotNull);
      expect(Validators.required('Toyota'), isNull);
    });

    test('мемлекеттік нөмір форматы', () {
      expect(Validators.plate('123ABC02'), isNull);
      expect(Validators.plate('123 abc 02'), isNull);
      expect(Validators.plate('DEMO-001'), isNull);
      expect(Validators.plate('ABC'), isNotNull);
      expect(Validators.plate('123АВС02'), isNotNull); // кирилл әріптері
      expect(Validators.plate(''), isNotNull);
    });

    test('сан орнына мәтін және теріс сан', () {
      expect(Validators.positiveInt('abc'), isNotNull);
      expect(Validators.positiveInt('-5'), isNotNull);
      expect(Validators.positiveInt('0'), isNotNull);
      expect(Validators.positiveInt('15000'), isNull);
    });

    test('өте ұзын мәтін', () {
      expect(Validators.maxLength('a' * 101, 100), isNotNull);
      expect(Validators.maxLength('a' * 100, 100), isNull);
    });

    test('сервер мекенжайы', () {
      expect(Validators.url('http://10.0.2.2:8000'), isNull);
      expect(Validators.url('localhost'), isNotNull);
    });

    test('тіркелу өрістері: логин, құпия сөз, аты-жөні, куәлік', () {
      expect(Validators.username('aru_n'), isNull);
      expect(Validators.username('ab'), isNotNull);
      expect(Validators.username('аружан'), isNotNull); // кирилл логинде жоқ
      expect(Validators.password('Qwerty123456'), isNull);
      expect(Validators.password('short1'), isNotNull);
      expect(Validators.password('onlyletterslong'), isNotNull);
      expect(Validators.password('123456789012'), isNotNull);
      expect(Validators.fullName('Ару Нұрлан'), isNull);
      expect(Validators.fullName('R2D2'), isNotNull);
      expect(Validators.license('ab123456'), isNull);
      expect(Validators.license('AB'), isNotNull);
      expect(Validators.maxValue('20000000', 10000000), isNotNull);
    });

    test('күндер аралығы: аяқталу басталудан кейін', () {
      final d = DateTime(2026, 12, 1);
      expect(Validators.dateRange(d, d), isNotNull);
      expect(Validators.dateRange(d, d.subtract(const Duration(days: 1))), isNotNull);
      expect(Validators.dateRange(d, d.add(const Duration(days: 3))), isNull);
      expect(Validators.dateRange(null, d), isNotNull);
    });
  });

  test('бронь құны = тәулік × тариф (backend Rental.total сияқты)', () {
    expect(rentalTotal(DateTime(2026, 12, 1), DateTime(2026, 12, 4), 15000), 45000);
  });

  test('сұрыптау: алфавит және жаңалары', () {
    final items = [(3, 'Kia Rio'), (1, 'BMW X5'), (2, 'Toyota Camry')];
    String t((int, String) e) => e.$2;
    int id((int, String) e) => e.$1;
    expect(sortCars(items, CarSort.brandAsc, t, id).map(t), ['BMW X5', 'Kia Rio', 'Toyota Camry']);
    expect(sortCars(items, CarSort.brandDesc, t, id).first.$2, 'Toyota Camry');
    expect(sortCars(items, CarSort.newest, t, id).first.$1, 3);
  });
}
