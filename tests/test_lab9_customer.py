"""Lab 9: customer (role client) self-service API used by the mobile app."""
import json
from datetime import date, timedelta

import pytest

from app.main import app
from app.security import hash_password, require_user
from test_api import client, setup_data  # noqa: F401  (fixture)

PASSWORD = 'TestingPassword123'
D = lambda n: (date.today() + timedelta(days=n)).isoformat()


@pytest.fixture
def shop(client, tmp_path, monkeypatch):
    path = tmp_path / 'users.json'
    path.write_text(json.dumps({u: {'role': r, 'password_hash': hash_password(PASSWORD)}
                                for u, r in [('admin', 'admin'), ('reader', 'viewer')]}))
    monkeypatch.setenv('AUTORENT_USERS_FILE', str(path))
    cat, car, _ = setup_data(client)  # created while the admin override is active
    app.dependency_overrides.pop(require_user)
    return client, car, path


def register(c, username='aru', license='KZ-111'):
    return c.post('/auth/register', json={'username': username, 'password': PASSWORD,
                                          'full_name': 'Ару Нұрлан', 'license_number': license})


def test_register_creates_client_account(shop):
    c, _, path = shop
    r = register(c)
    assert r.status_code == 201 and r.json()['role'] == 'client'
    me = c.get('/auth/me', auth=('aru', PASSWORD)).json()
    assert me['role'] == 'client' and me['client_id'] == r.json()['client_id']
    assert PASSWORD not in path.read_text()  # only the salted PBKDF2 hash is stored
    assert c.get('/me/client', auth=('aru', PASSWORD)).json()['license_number'] == 'KZ-111'


@pytest.mark.parametrize('body,status', [
    ({'username': 'x', 'password': PASSWORD, 'full_name': 'A', 'license_number': 'L1'}, 422),       # short login
    ({'username': 'bad name', 'password': PASSWORD, 'full_name': 'A', 'license_number': 'L1'}, 422),  # space
    ({'username': 'okname', 'password': 'short1', 'full_name': 'A', 'license_number': 'L1'}, 422),   # weak password
    ({'username': 'okname', 'password': PASSWORD, 'full_name': '', 'license_number': 'L1'}, 422),    # empty name
])
def test_register_validation(shop, body, status):
    c, _, _ = shop
    r = c.post('/auth/register', json=body)
    assert r.status_code == status
    assert PASSWORD not in r.text and 'short1' not in r.text


def test_register_duplicates(shop):
    c, _, _ = shop
    assert register(c).status_code == 201
    assert register(c, license='OTHER').status_code == 409          # same login
    assert register(c, username='other').status_code == 409         # same licence
    assert register(c, username='admin', license='NEW').status_code == 409


def test_customer_cannot_read_other_people(shop):
    c, _, _ = shop
    register(c)
    auth = ('aru', PASSWORD)
    assert c.get('/clients', auth=auth).status_code == 403
    assert c.get('/rentals', auth=auth).status_code == 403
    assert c.post('/cars', json={}, auth=auth).status_code in (403, 422)
    assert c.get('/clients', auth=('reader', PASSWORD)).status_code == 200  # staff still can
    assert c.get('/me/rentals', auth=('admin', PASSWORD)).status_code == 403


def test_booking_flow_price_from_server(shop):
    c, car, _ = shop
    register(c)
    auth = ('aru', PASSWORD)
    r = c.post('/me/rentals', json={'car_id': car['id'], 'start_date': D(2), 'end_date': D(5)}, auth=auth)
    assert r.status_code == 201
    assert r.json()['daily_rate'] == 20000                       # category rate, not client input
    assert [x['id'] for x in c.get('/me/rentals', auth=auth).json()] == [r.json()['id']]
    busy = c.get(f"/cars/{car['id']}/busy", auth=auth).json()
    assert busy == [{'start_date': D(2), 'end_date': D(5)}]
    assert 'client' not in json.dumps(busy)


def test_booking_rejections(shop):
    c, car, _ = shop
    register(c)
    register(c, 'bek', 'KZ-222')
    a, b = ('aru', PASSWORD), ('bek', PASSWORD)
    ok = {'car_id': car['id'], 'start_date': D(2), 'end_date': D(5)}
    assert c.post('/me/rentals', json=ok, auth=a).status_code == 201
    assert c.post('/me/rentals', json={**ok, 'start_date': D(4), 'end_date': D(6)}, auth=b).status_code == 409
    assert c.post('/me/rentals', json={**ok, 'start_date': D(5), 'end_date': D(6)}, auth=b).status_code == 201
    assert c.post('/me/rentals', json={**ok, 'start_date': D(-1), 'end_date': D(1)}, auth=b).status_code == 422
    assert c.post('/me/rentals', json={**ok, 'start_date': D(9), 'end_date': D(9)}, auth=b).status_code == 422
    assert c.post('/me/rentals', json={**ok, 'start_date': D(10), 'end_date': D(200)}, auth=b).status_code == 422
    assert c.post('/me/rentals', json={**ok, 'car_id': 999}, auth=b).status_code == 422
    assert c.post('/me/rentals', json={**ok, 'daily_rate': 1}, auth=b).status_code == 422  # extra field forbidden


def test_cancel_only_own_future_booking(shop):
    c, car, _ = shop
    register(c)
    register(c, 'bek', 'KZ-222')
    a, b = ('aru', PASSWORD), ('bek', PASSWORD)
    rid = c.post('/me/rentals', json={'car_id': car['id'], 'start_date': D(3), 'end_date': D(4)}, auth=a).json()['id']
    assert c.delete(f'/me/rentals/{rid}', auth=b).status_code == 404     # not yours
    assert c.delete(f'/me/rentals/{rid}', auth=a).status_code == 204
    assert c.get('/me/rentals', auth=a).json() == []
    started = c.post('/me/rentals', json={'car_id': car['id'], 'start_date': D(0), 'end_date': D(2)}, auth=a).json()['id']
    assert c.delete(f'/me/rentals/{started}', auth=a).status_code == 409


def test_catalogue_is_public(shop):
    c, car, _ = shop
    assert c.get('/cars').status_code == 200 and c.get('/categories').status_code == 200
    assert c.get(f"/cars/{car['id']}/busy").status_code == 401
