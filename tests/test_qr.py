"""Labs 9-11: unique QR ticket per booking, hand-over/return, statistics, migration."""
import json
import sqlite3
from datetime import date, timedelta

import pytest
from sqlalchemy import create_engine, inspect

from app.main import app
from app.security import hash_password, require_user
from test_api import client, setup_data  # noqa: F401  (fixture)

PASSWORD = 'TestingPassword123'
D = lambda n: (date.today() + timedelta(days=n)).isoformat()


def book(c, car_id, client_id, start, end):
    r = c.post('/rentals', json={'car_id': car_id, 'client_id': client_id,
                                 'start_date': start, 'end_date': end, 'daily_rate': 20000})
    assert r.status_code == 201, r.text
    return r.json()


def test_every_booking_gets_its_own_random_qr(client):
    _, car, person = setup_data(client)
    a = book(client, car['id'], person['id'], D(1), D(3))
    b = book(client, car['id'], person['id'], D(3), D(5))
    assert a['qr_token'] and b['qr_token'] and a['qr_token'] != b['qr_token']
    assert len(a['qr_token']) >= 16
    assert person['full_name'] not in a['qr_token']
    assert client.patch(f"/rentals/{a['id']}", json={'end_date': D(2)}).json()['qr_token'] == a['qr_token']


def test_lookup_by_scanned_text_or_typed_token(client):
    _, car, person = setup_data(client)
    r = book(client, car['id'], person['id'], D(1), D(3))
    by_scan = client.get(f"/rentals/qr/AR1:{r['qr_token']}").json()
    by_hand = client.get(f"/rentals/qr/{r['qr_token']}").json()
    assert by_scan['rental']['id'] == by_hand['rental']['id'] == r['id']
    assert by_scan['qr'] == 'AR1:' + r['qr_token']
    assert by_scan['status'] == 'booked' and by_scan['total'] == 40000
    assert by_scan['client']['id'] == person['id']
    assert client.get('/rentals/qr/AR1:not-a-real-token').status_code == 404


def test_pickup_then_return_records_times_once(client):
    _, car, person = setup_data(client)
    r = book(client, car['id'], person['id'], D(0), D(2))
    assert client.post(f"/rentals/{r['id']}/return").status_code == 409      # not handed over yet
    picked = client.post(f"/rentals/{r['id']}/pickup")
    assert picked.status_code == 200 and picked.json()['status'] == 'active'
    first_time = picked.json()['rental']['picked_up_at']
    assert client.post(f"/rentals/{r['id']}/pickup").status_code == 409      # second scan changes nothing
    assert client.get(f"/rentals/{r['id']}").json()['picked_up_at'] == first_time
    back = client.post(f"/rentals/{r['id']}/return")
    assert back.status_code == 200 and back.json()['status'] == 'returned'
    assert client.post(f"/rentals/{r['id']}/return").status_code == 409


def test_car_must_be_returned_before_next_pickup(client):
    _, car, person = setup_data(client)
    first = book(client, car['id'], person['id'], D(-1), D(1))
    second = book(client, car['id'], person['id'], D(1), D(2))
    assert client.post(f"/rentals/{first['id']}/pickup").status_code == 200
    assert client.post(f"/rentals/{second['id']}/pickup").status_code == 409
    client.post(f"/rentals/{first['id']}/return")
    assert client.post(f"/rentals/{second['id']}/pickup").status_code == 200


def test_expired_booking_cannot_be_picked_up(client):
    _, car, person = setup_data(client)
    old = book(client, car['id'], person['id'], D(-5), D(-2))
    assert client.post(f"/rentals/{old['id']}/pickup").status_code == 409
    assert client.get(f"/rentals/qr/{old['qr_token']}").json()['status'] == 'expired'


def test_stats_for_dashboards(client):
    _, car, person = setup_data(client)
    r = book(client, car['id'], person['id'], D(0), D(2))
    book(client, car['id'], person['id'], D(3), D(4))
    client.post(f"/rentals/{r['id']}/pickup")
    s = client.get('/stats?days=7').json()
    assert s['rentals_total'] == 2 and s['revenue_total'] == 60000
    assert s['statuses']['active'] == 1 and s['statuses']['booked'] == 1
    assert s['cars_on_road'] == 1
    assert len(s['rentals_per_day']) == 7 and s['rentals_per_day'][-1]['count'] == 1
    assert sum(s['revenue_by_category'].values()) == 60000


@pytest.fixture
def real_auth(client, tmp_path, monkeypatch):
    path = tmp_path / 'users.json'
    path.write_text(json.dumps({u: {'role': r, 'password_hash': hash_password(PASSWORD)}
                                for u, r in [('admin', 'admin'), ('reader', 'viewer')]}))
    monkeypatch.setenv('AUTORENT_USERS_FILE', str(path))
    _, car, person = setup_data(client)
    rental = book(client, car['id'], person['id'], D(0), D(2))
    app.dependency_overrides.pop(require_user)
    return client, rental


def test_roles_for_qr_actions(real_auth):
    c, rental = real_auth
    assert c.get(f"/rentals/qr/{rental['qr_token']}").status_code == 401
    assert c.get(f"/rentals/qr/{rental['qr_token']}", auth=('reader', PASSWORD)).status_code == 200
    assert c.post(f"/rentals/{rental['id']}/pickup", auth=('reader', PASSWORD)).status_code == 403
    assert c.get('/stats', auth=('reader', PASSWORD)).status_code == 200
    assert c.post(f"/rentals/{rental['id']}/pickup", auth=('admin', PASSWORD)).status_code == 200


def test_customer_cannot_cancel_after_pickup(real_auth):
    c, _ = real_auth
    c.post('/auth/register', json={'username': 'aru', 'password': PASSWORD,
                                   'full_name': 'Ару Нұрлан', 'license_number': 'KZ-777'})
    car_id = c.get('/cars').json()[0]['id']
    mine = c.post('/me/rentals', json={'car_id': car_id, 'start_date': D(5), 'end_date': D(6)},
                  auth=('aru', PASSWORD)).json()
    assert mine['qr_token']
    assert c.post(f"/rentals/{mine['id']}/pickup", auth=('admin', PASSWORD)).status_code == 200
    assert c.delete(f"/me/rentals/{mine['id']}", auth=('aru', PASSWORD)).status_code == 409


def test_migration_adds_columns_and_unique_tokens(tmp_path, monkeypatch):
    """A database created by labs 3-8 (no QR columns) is upgraded on start-up."""
    db = tmp_path / 'old.db'
    con = sqlite3.connect(db)
    con.executescript("""
        CREATE TABLE rental (id INTEGER PRIMARY KEY, car_id INTEGER, client_id INTEGER,
                             start_date DATE, end_date DATE, daily_rate INTEGER);
        INSERT INTO rental VALUES (1, 1, 1, '2026-10-01', '2026-10-03', 15000),
                                  (2, 1, 1, '2026-10-05', '2026-10-06', 15000);""")
    con.commit(); con.close()
    import app.database.db as dbmod
    monkeypatch.setattr(dbmod, 'engine', create_engine(f'sqlite:///{db}'))
    dbmod.migrate_rental_qr()
    dbmod.migrate_rental_qr()  # idempotent
    cols = {c['name'] for c in inspect(dbmod.engine).get_columns('rental')}
    assert {'qr_token', 'picked_up_at', 'returned_at'} <= cols
    tokens = [t for (t,) in sqlite3.connect(db).execute('SELECT qr_token FROM rental')]
    assert len(tokens) == 2 and all(tokens) and tokens[0] != tokens[1]
