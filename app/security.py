"""Local teaching authentication. Use HTTPS when deployed outside localhost."""
import hashlib
import json
import os
import secrets
import threading
from pathlib import Path
from fastapi import Depends, HTTPException
from fastapi.security import HTTPBasic, HTTPBasicCredentials

basic = HTTPBasic(auto_error=False)

def hash_password(password, salt=None):
    if len(password) < 12 or not any(c.isalpha() for c in password) or not any(c.isdigit() for c in password):
        raise ValueError("Пароль: минимум 12 символов, буквы и цифры")
    salt = salt or secrets.token_hex(16)
    digest = hashlib.pbkdf2_hmac('sha256', password.encode(), bytes.fromhex(salt), 200000).hex()
    return salt + ':' + digest

ROLES = ('admin', 'viewer', 'client')
accounts_lock = threading.Lock()  # serialises read-modify-write of the accounts file

def accounts_path():
    return Path(os.getenv('AUTORENT_USERS_FILE', 'data/users.json'))

def read_accounts():
    path = accounts_path()
    if not path.exists():
        return {}
    return json.loads(path.read_text())

def write_accounts(users):
    path = accounts_path()
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_suffix('.tmp')
    with open(tmp, 'w', opener=lambda name, flags: os.open(name, flags, 0o600)) as f:
        json.dump(users, f)
    os.replace(tmp, path)  # atomic: a crash never leaves a half-written file

DUMMY_HASH = hash_password(secrets.token_urlsafe(24) + '1')

def require_user(credentials: HTTPBasicCredentials = Depends(basic)):
    accounts = read_accounts()
    account = accounts.get(credentials.username) if credentials else None
    stored = account['password_hash'] if account else DUMMY_HASH
    salt, expected = stored.split(':')
    password = credentials.password if credentials else ''
    actual = hashlib.pbkdf2_hmac('sha256', password.encode(), bytes.fromhex(salt), 200000).hex()
    if not secrets.compare_digest(actual, expected) or not account:
        raise HTTPException(401, 'Неверные учётные данные', headers={'WWW-Authenticate':'Basic'})
    user = {'username': credentials.username, 'role': account['role']}
    if account.get('client_id') is not None:
        user['client_id'] = account['client_id']
    return user

def require_admin(user=Depends(require_user)):
    if user['role'] != 'admin':
        raise HTTPException(403, 'Недостаточно прав')
    return user

def require_staff(user=Depends(require_user)):
    """Managers only (admin or viewer): customers must not read other people's data."""
    if user['role'] not in ('admin', 'viewer'):
        raise HTTPException(403, 'Недостаточно прав')
    return user

def require_client(user=Depends(require_user)):
    if user['role'] != 'client' or user.get('client_id') is None:
        raise HTTPException(403, 'Только для клиентов')
    return user
