// Business Logic Layer: input checks run before any request is sent.
// Returning null means "valid" (Flutter TextFormField convention).

class Validators {
  static String? required(String? v, [String field = 'Өріс']) {
    if (v == null || v.trim().isEmpty) return '$field толтырылуы керек';
    return null;
  }

  static String? maxLength(String? v, int max) {
    if (v != null && v.trim().length > max) return 'Ең көбі $max таңба';
    return null;
  }

  /// Plate: 3-12 Latin letters, digits or hyphens after removing spaces,
  /// e.g. 123ABC02 (KZ) or DEMO-001 (seed data). Must contain a digit.
  static String? plate(String? v) {
    final empty = required(v, 'Мемлекеттік нөмір');
    if (empty != null) return empty;
    final normalized = v!.replaceAll(' ', '').toUpperCase();
    if (!RegExp(r'^[A-Z0-9-]{3,12}$').hasMatch(normalized) || !RegExp(r'\d').hasMatch(normalized)) {
      return 'Латын әріптері мен сандар, мысалы 123ABC02';
    }
    return null;
  }

  static String? maxValue(String? v, int max) {
    final n = int.tryParse(v?.trim() ?? '');
    if (n != null && n > max) return 'Ең көбі $max';
    return null;
  }

  /// Same rule as the backend: 3-40 Latin letters, digits, "_", "." or "-".
  static String? username(String? v) {
    final empty = required(v, 'Логин');
    if (empty != null) return empty;
    if (!RegExp(r'^[A-Za-z0-9_.-]{3,40}$').hasMatch(v!.trim())) {
      return '3–40 латын әрпі, сан, _ . -';
    }
    return null;
  }

  /// Same policy as app/security.py: 12+ characters with letters and digits.
  static String? password(String? v) {
    if (v == null || v.isEmpty) return 'Құпия сөз толтырылуы керек';
    if (v.length < 12) return 'Кемінде 12 таңба';
    if (!RegExp(r'[A-Za-zА-Яа-яӘәҒғҚқҢңӨөҰұҮүҺһІі]').hasMatch(v) || !RegExp(r'\d').hasMatch(v)) {
      return 'Әріп пен сан болуы керек';
    }
    return null;
  }

  /// Full name: letters, spaces, hyphens; no digits.
  static String? fullName(String? v) {
    final empty = required(v, 'Аты-жөні');
    if (empty != null) return empty;
    final t = v!.trim();
    if (t.length < 2) return 'Тым қысқа';
    if (t.length > 200) return 'Ең көбі 200 таңба';
    if (RegExp(r'\d').hasMatch(t)) return 'Атында сан болмауы керек';
    return null;
  }

  /// Driver licence number: 4-20 Latin letters, digits or hyphens.
  static String? license(String? v) {
    final empty = required(v, 'Куәлік нөмірі');
    if (empty != null) return empty;
    if (!RegExp(r'^[A-Z0-9-]{4,20}$').hasMatch(v!.trim().toUpperCase())) {
      return '4–20 латын әрпі, сан немесе сызықша';
    }
    return null;
  }

  static String? positiveInt(String? v, [String field = 'Мән']) {
    final empty = required(v, field);
    if (empty != null) return empty;
    final n = int.tryParse(v!.trim());
    if (n == null) return '$field сан болуы керек';
    if (n <= 0) return '$field 0-ден үлкен болуы керек';
    return null;
  }

  static String? url(String? v) {
    final empty = required(v, 'Сервер мекенжайы');
    if (empty != null) return empty;
    final uri = Uri.tryParse(v!.trim());
    if (uri == null || !(uri.isScheme('http') || uri.isScheme('https')) || uri.host.isEmpty) {
      return 'Мысалы: http://10.0.2.2:8000';
    }
    return null;
  }

  /// Rental interval: start inclusive, end exclusive, at least one day (same rule as the API).
  static String? dateRange(DateTime? start, DateTime? end) {
    if (start == null || end == null) return 'Басталу және аяқталу күнін таңдаңыз';
    if (!end.isAfter(start)) return 'Аяқталу күні басталу күнінен кейін болуы керек';
    return null;
  }
}

/// Cost = days x daily rate, the same formula as Rental.total in the backend.
int rentalTotal(DateTime start, DateTime end, int dailyRate) =>
    end.difference(start).inDays * dailyRate;

enum CarSort { brandAsc, brandDesc, newest }

List<T> sortCars<T>(List<T> cars, CarSort sort, String Function(T) title, int Function(T) id) {
  final copy = [...cars];
  switch (sort) {
    case CarSort.brandAsc:
      copy.sort((a, b) => title(a).toLowerCase().compareTo(title(b).toLowerCase()));
    case CarSort.brandDesc:
      copy.sort((a, b) => title(b).toLowerCase().compareTo(title(a).toLowerCase()));
    case CarSort.newest:
      copy.sort((a, b) => id(b).compareTo(id(a)));
  }
  return copy;
}
