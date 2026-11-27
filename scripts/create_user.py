"""Run: python -m scripts.create_user USERNAME --role admin"""
import argparse
import getpass
import json
import os
from pathlib import Path
from app.security import hash_password, read_accounts, write_accounts

def main():
    parser=argparse.ArgumentParser()
    parser.add_argument('username')
    parser.add_argument('--role', choices=['admin','viewer'], default='viewer')
    args=parser.parse_args()
    users=read_accounts()
    if args.username in users:
        parser.error('Пользователь уже существует')
    password=getpass.getpass('Новый пароль (12+ символов, буквы и цифры): ')
    # Customer accounts (role client) are created by the app via POST /auth/register.
    users[args.username]={'role':args.role, 'password_hash':hash_password(password)}
    write_accounts(users)
    print('Пользователь создан')
if __name__=='__main__': main()
