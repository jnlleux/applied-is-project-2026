# AutoRent Mobile (Flutter)

Labs 9–11 mobile client for the AutoRent FastAPI backend (lab 8). Two interfaces chosen by role after login:

- **Staff** (`admin`, `viewer`): dashboard, cars, bookings, clients, categories, notifications, profile.
- **Customer** (`client`): sign-up, catalogue, car page with busy dates and booking, my bookings (cancel), profile.

```
lib/
  main.dart                    app, theme, SessionScope, role -> interface
  data/api_client.dart         REST client (HTTP Basic), status -> message, offline cache
  data/models.dart             Category, Car, Client, Rental, UserInfo, BusyPeriod
  logic/session.dart           login/register, SharedPreferences (server + username only)
  logic/validators.dart        validation, rentalTotal(), sortCars()
  logic/snapshot.dart          all data + lookups, rental status, notifications
  ui/                          staff screens + common widgets
  ui/customer/                 customer screens
test/                          unit + widget tests
```

## Run

1. Backend (repo root): `python seed.py`, `python -m scripts.create_user admin --role admin`
   (password 12+ chars, letters and digits), then
   `python -m uvicorn app.main:app --host 0.0.0.0 --port 8000`.
2. `cd mobile && ./setup.sh` (runs `flutter create .` for android/ios/web and allows HTTP to the local server).
3. `flutter run` — Android emulator, server `http://10.0.2.2:8000`;
   `flutter run -d chrome` — server `http://127.0.0.1:8000`.
4. Customer: tap «Тіркелу» on the login screen. Staff viewer: `python -m scripts.create_user reader --role viewer`.
5. `flutter test`.

Android Studio is optional: open the `mobile` folder with the Flutter plugin installed, pick an emulator in Device Manager and press Run.
