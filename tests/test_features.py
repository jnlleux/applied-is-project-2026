"""Lab 11+: extra services, reviews, maintenance, late fee, extension, availability search."""
import json
from datetime import date, datetime, timedelta

import pytest

from app.database.db import EXTRAS
from app.main import app
from app.security import hash_password, require_user
from test_api import client, setup_data  # noqa: F401  (fixture)

PASSWORD = 'TestingPassword123'
D = lambda n: (date.today() + timedelta(days=n)).isoformat()
ADMIN, CUSTOMER = ('admin', PASSWORD), ('aru', PASSWORD)


@pytest.fixture
def shop(client, tmp_path, monkeypatch):
    path = tmp_path / 'users.json'
    path.write_text(json.dumps({'admin': {'role': 'admin', 'password_hash': hash_password(PASSWORD)}}))
    monkeypatch.setenv('AUTORENT_USERS_FILE', str(path))
    cat, car, _ = setup_data(client)
    extras = [client.post('/extras', json={'name': n, 'daily_price': p, 'description': d}).json() for n, p, d in EXTRAS]
    app.dependency_overrides.pop(require_user)
    r = client.post('/auth/register', json={'username': 'aru', 'password': PASSWORD,
                                            'full_name': 'Нұрлан Ару', 'license_number': 'KZ-777'})
    assert r.status_code == 201
    return client, car, extras


def book(c, car, start, end, extras=()):
    return c.post('/me/rentals', auth=CUSTOMER, json={'car_id': car['id'], 'start_date': start, 'end_date': end,
                                                      'extra_ids': list(extras)})


def test_booking_with_extras_adds_their_price(shop):
    c, car, extras = shop
    r = book(c, car, D(1), D(4), [extras[0]['id'], extras[2]['id']])
    assert r.status_code == 201, r.text
    rental = r.json()
    assert rental['extras_daily'] == 2000 + 5000
    names = [e['name'] for e in c.get(f"/rentals/{rental['id']}/extras", auth=CUSTOMER).json()]
    assert names == ['Балалар орындығы', 'Толық сақтандыру']
    ticket = c.get(f"/rentals/qr/{rental['qr_token']}", auth=ADMIN).json()
    assert ticket['total'] == 3 * (20000 + 7000) and len(ticket['extras']) == 2
    assert book(c, car, D(10), D(11), [999]).status_code == 422          # unknown extra
    assert c.delete(f"/extras/{extras[0]['id']}", auth=ADMIN).status_code == 409   # used by a booking
    assert c.delete(f"/me/rentals/{rental['id']}", auth=CUSTOMER).status_code == 204  # links removed too


def test_extras_price_is_fixed_at_booking_time(shop):
    c, car, extras = shop
    rental = book(c, car, D(1), D(2), [extras[1]['id']]).json()
    c.patch(f"/extras/{extras[1]['id']}", auth=ADMIN, json={'daily_price': 9999})
    assert c.get(f"/rentals/{rental['id']}/extras", auth=CUSTOMER).json()[0]['daily_price'] == 1500


def test_review_only_after_return_and_only_once(shop):
    c, car, _ = shop
    rental = book(c, car, D(0), D(2)).json()
    assert c.post(f"/me/rentals/{rental['id']}/review", auth=CUSTOMER, json={'rating': 5}).status_code == 409
    c.post(f"/rentals/{rental['id']}/pickup", auth=ADMIN)
    c.post(f"/rentals/{rental['id']}/return", auth=ADMIN)
    assert c.post(f"/me/rentals/{rental['id']}/review", auth=CUSTOMER, json={'rating': 6}).status_code == 422
    r = c.post(f"/me/rentals/{rental['id']}/review", auth=CUSTOMER, json={'rating': 4, 'comment': 'Таза көлік'})
    assert r.status_code == 201
    assert c.post(f"/me/rentals/{rental['id']}/review", auth=CUSTOMER, json={'rating': 5}).status_code == 409
    assert c.get('/cars/ratings').json()[str(car['id'])] == {'avg': 4.0, 'count': 1}
    public = c.get(f"/cars/{car['id']}/reviews").json()[0]
    assert public['author'] == 'Ару' and 'Нұрлан' not in json.dumps(public)   # first name only
    assert c.get('/reviews', auth=ADMIN).json()[0]['client'] == 'Нұрлан Ару'
    assert c.delete(f"/reviews/{r.json()['id']}", auth=CUSTOMER).status_code == 403
    assert c.delete(f"/reviews/{r.json()['id']}", auth=ADMIN).status_code == 204


def test_maintenance_blocks_booking_and_search(shop):
    c, car, _ = shop
    m = c.post('/maintenance', auth=ADMIN, json={'car_id': car['id'], 'start_date': D(5), 'end_date': D(8),
                                                 'reason': 'Майды ауыстыру', 'cost': 25000})
    assert m.status_code == 201
    assert book(c, car, D(6), D(7)).status_code == 409
    assert book(c, car, D(1), D(5)).status_code == 201                     # ends the day service starts
    assert [x['id'] for x in c.get('/cars/available', params={'start_date': D(5), 'end_date': D(6)}).json()] == []
    assert [x['id'] for x in c.get('/cars/available', params={'start_date': D(8), 'end_date': D(9)}).json()] == [car['id']]
    busy = c.get(f"/cars/{car['id']}/busy", auth=CUSTOMER).json()
    assert {'start_date': D(5), 'end_date': D(8)} in busy
    # Workshop visit cannot overlap a booking, and the customer cannot read the workshop log.
    clash = c.post('/maintenance', auth=ADMIN, json={'car_id': car['id'], 'start_date': D(2), 'end_date': D(3), 'reason': 'x'})
    assert clash.status_code == 409
    assert c.get('/maintenance', auth=CUSTOMER).status_code == 403
    assert c.delete(f"/cars/{car['id']}", auth=ADMIN).status_code == 409


def test_extend_checks_the_next_booking(shop):
    c, car, _ = shop
    mine = book(c, car, D(1), D(3)).json()
    c.post('/auth/register', json={'username': 'bek', 'password': PASSWORD, 'full_name': 'Бек', 'license_number': 'KZ-2'})
    assert c.post('/me/rentals', auth=('bek', PASSWORD), json={'car_id': car['id'], 'start_date': D(5), 'end_date': D(6)}).status_code == 201
    url = f"/me/rentals/{mine['id']}/extend"
    assert c.post(url, auth=CUSTOMER, json={'end_date': D(2)}).status_code == 422   # earlier than now
    assert c.post(url, auth=CUSTOMER, json={'end_date': D(6)}).status_code == 409   # next booking
    r = c.post(url, auth=CUSTOMER, json={'end_date': D(5)})
    assert r.status_code == 200 and r.json()['end_date'] == D(5)
    assert c.post(url, auth=('bek', PASSWORD), json={'end_date': D(5)}).status_code == 404  # not their booking


def test_late_return_adds_a_fee(shop):
    c, car, extras = shop
    rental = book(c, car, D(0), D(1), [extras[1]['id']]).json()
    c.post(f"/rentals/{rental['id']}/pickup", auth=ADMIN)
    from app.routers import rules
    assert rules.late_fee(type('R', (), {'end_date': date.today() - timedelta(days=2), 'daily_rate': 20000,
                                          'extras_daily': 1500})(), date.today()) == int(2 * 21500 * 1.5)
    on_time = c.post(f"/rentals/{rental['id']}/return", auth=ADMIN).json()
    assert on_time['rental']['late_fee'] == 0 and on_time['late_days'] == 0
    assert c.get('/stats', auth=ADMIN).json()['late_fees_total'] == 0


def test_returned_booking_frees_the_car(shop):
    c, car, _ = shop
    rental = book(c, car, D(0), D(3)).json()
    c.post(f"/rentals/{rental['id']}/pickup", auth=ADMIN)
    c.post(f"/rentals/{rental['id']}/return", auth=ADMIN)                 # returned early
    assert book(c, car, D(1), D(2)).status_code == 201
