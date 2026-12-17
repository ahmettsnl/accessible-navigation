"""One-time admin creation for the Render demo database. Never uses local DB settings."""
import getpass
import sys

import httpx
import psycopg
from psycopg.conninfo import conninfo_to_dict
from pwdlib import PasswordHash
from email_validator import validate_email, EmailNotValidError

BASE_URL = 'https://accessible-navigation-api.onrender.com'


def main():
    print('Creates one NEW administrator in the external Render demo database.')
    print('Existing accounts are never promoted or overwritten.')
    raw_url = getpass.getpass('Render External Database URL (hidden): ').strip()
    if raw_url.startswith('postgresql+psycopg://'):
        raw_url = 'postgresql://' + raw_url.split('://', 1)[1]
    try:
        if not raw_url.startswith(('postgresql://', 'postgres://')):
            raise ValueError('URL required')
        info = conninfo_to_dict(raw_url)
        host = info.get('host', '')
        if not host.startswith('dpg-') or not host.endswith('.render.com') or ',' in host:
            raise ValueError('Use the full Render external hostname')
        if not all(info.get(k) for k in ('dbname', 'user', 'password')):
            raise ValueError('Incomplete external URL')
    except (ValueError, psycopg.Error):
        print('Invalid Render external URL; no database changes made.')
        return 1
    print(f'Target host: {host}; database: {info["dbname"]}')
    if input('Confirm this is your Render database. Type CREATE: ').strip() != 'CREATE':
        print('Cancelled; no changes made.')
        return 1
    try:
        email = validate_email(input('New admin email: ').strip(), check_deliverability=False).normalized.lower()
    except EmailNotValidError:
        print('Invalid email; no changes made.')
        return 1
    password = getpass.getpass('New admin password (12-128 characters): ')
    if not 12 <= len(password) <= 128 or password != getpass.getpass('Confirm password: '):
        print('Password length or confirmation is invalid; no changes made.')
        return 1
    try:
        password_hash = PasswordHash.recommended().hash(password)
        with psycopg.connect(host=host, port=info.get('port', '5432'),
                             dbname=info['dbname'], user=info['user'], password=info['password'],
                             sslmode='require', connect_timeout=20) as conn:
            with conn.cursor() as cur:
                cur.execute('''INSERT INTO users
                    (full_name, email, password_hash, role, mobility_profile, is_active, created_at, updated_at)
                    VALUES (%s, %s, %s, 'admin', 'standard', TRUE, now(), now())
                    ON CONFLICT (email) DO NOTHING RETURNING id''',
                    ('Navigation Administrator', email, password_hash))
                row = cur.fetchone()
                if row is None:
                    print('Email already exists. Existing account unchanged. Use a new email.')
                    return 1
                admin_id = row[0]
        print(f'[PASS] New admin created (ID {admin_id}).')
    except Exception as exc:
        print(f'Database operation failed ({type(exc).__name__}); check access rules and schema.')
        return 1
    # Verify against the public API without printing credentials or tokens.
    try:
        with httpx.Client(base_url=BASE_URL, timeout=100, follow_redirects=False) as client:
            response = client.post('/auth/login', data={'username': email, 'password': password})
            if response.status_code in (415, 422):
                response = client.post('/auth/login', json={'email': email, 'password': password})
            response.raise_for_status()
            token = response.json()['access_token']
            headers = {'Authorization': f'Bearer {token}'}
            me = client.get('/auth/me', headers=headers)
            me.raise_for_status()
            if me.json().get('id') != admin_id or me.json().get('role') != 'admin':
                raise RuntimeError('Identity mismatch')
            client.get('/admin/reports', headers=headers).raise_for_status()
        print('[PASS] Live admin login and admin access verified.')
        print('ADMIN SETUP SUCCESS')
        return 0
    except Exception as exc:
        print(f'Admin was created, but live verification failed ({type(exc).__name__}).')
        print('Do not create a duplicate. Check the API and try logging in via Swagger.')
        return 1


if __name__ == '__main__':
    sys.exit(main())
