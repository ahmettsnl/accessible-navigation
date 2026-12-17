"""Local development API security checks. Creates isolated, synthetic test records.
Run from backend: python -m scripts.test_api_security
Only targets loopback; credentials are not printed or stored.
"""
import getpass
import secrets
import sys
import uuid

import httpx


class TestFailure(Exception):
    pass


def require(condition, message):
    if not condition:
        raise TestFailure(message)


def run():
    admin = None
    area = None
    users = []
    count = 0
    failed = False
    cleanup_errors = []
    with httpx.Client(base_url='http://127.0.0.1:8000', timeout=20,
                      trust_env=False, follow_redirects=False) as client:
        def request(method, path, expected, token=None, **kwargs):
            headers = {'Authorization': f'Bearer {token}'} if token else {}
            response = client.request(method, path, headers=headers, **kwargs)
            codes = expected if isinstance(expected, tuple) else (expected,)
            require(response.status_code in codes,
                    f'{method} {path}: expected {codes}, got {response.status_code}')
            return response.json() if response.content else None

        def login(email, password, expected=200):
            response = client.post('/auth/login', data={'username': email, 'password': password})
            if response.status_code in (415, 422):
                response = client.post('/auth/login', json={'email': email, 'password': password})
            codes = expected if isinstance(expected, tuple) else (expected,)
            require(response.status_code in codes,
                    f'POST /auth/login: expected {codes}, got {response.status_code}')
            if response.status_code == 200:
                token = response.json().get('access_token')
                require(isinstance(token, str) and bool(token), 'Login token missing')
                return token
            return None

        def passed(label):
            nonlocal count
            count += 1
            print(f'[PASS] {label}', flush=True)

        def register():
            email = f'api-test-{uuid.uuid4().hex}@example.com'
            password = 'Test!9a' + secrets.token_urlsafe(24)
            data = request('POST', '/auth/register', (200, 201), json={
                'full_name': 'Automated Test User', 'email': email,
                'password': password, 'mobility_profile': 'standard'})
            if isinstance(data, dict) and isinstance(data.get('id'), int):
                users.append(data['id'])
            # Look up the generated user even if registration returns a token instead.
            if not isinstance(data, dict) or not isinstance(data.get('id'), int):
                records = request('GET', '/admin/users', 200, admin)
                match = next((u for u in records if u.get('email') == email), None)
                require(match is not None, 'Cannot find temporary user for cleanup')
                users.append(match['id'])
            token = login(email, password)
            me = request('GET', '/auth/me', 200, token)
            require(me['id'] == users[-1] and me['role'] == 'user', 'Registration must create normal user')
            require(me.get('email') == email, 'Logged-in identity mismatch')
            require('password' not in me and 'password_hash' not in me, 'Private password data exposed')
            return email, password, token, me['id']

        def node(name, latitude):
            return request('POST', '/nodes', 201, admin, json={
                'area_id': area, 'floor_id': None, 'name': name,
                'node_type': 'outdoor', 'latitude': latitude, 'longitude': 33.3,
                'is_active': True})['id']

        def check_public_report_payload(items):
            for item in items:
                require(not {'user_id', 'reviewed_by', 'review_note', 'photo_url', 'latitude', 'longitude'} & item.keys(),
                        'Public reports expose private fields')

        try:
            print('LOCAL DEVELOPMENT ONLY. Creates two temporary users and one test area.')
            request('GET', '/health', 200)
            admin = login(input('Admin email: ').strip(), getpass.getpass('Admin password: '))
            require(request('GET', '/auth/me', 200, admin)['role'] == 'admin', 'Admin account required')
            email, password, user, user_id = register()
            _, _, other, _ = register()
            passed('Registration, login and private identity response')

            login(email, password + 'wrong', (400, 401, 403))
            login(f'missing-{uuid.uuid4().hex}@example.com', password, (400, 401, 403))
            passed('Wrong password and unknown account are rejected')

            request('GET', '/auth/me', 401)
            request('GET', '/auth/me', 401, 'not-a-valid-jwt')
            header, payload, signature = user.split('.')
            bad_signature = ('A' if signature[0] != 'A' else 'B') + signature[1:]
            request('GET', '/auth/me', 401, '.'.join((header, payload, bad_signature)))
            passed('Missing, malformed and tampered JWT rejected')

            request('GET', '/admin/users', 403, user)
            request('GET', '/admin/reports', 403, user)
            request('GET', '/admin/reports', 401)
            request('GET', '/admin/users', 200, admin)
            passed('Admin-only reads enforce authentication and roles')

            area_payload = {'name': f'Security Test {uuid.uuid4().hex[:12]}',
                            'area_type': 'campus', 'description': 'Synthetic security test area.',
                            'is_active': True}
            request('POST', '/areas', 403, user, json=area_payload)
            request('POST', '/areas', 401, json=area_payload)
            area = request('POST', '/areas', 201, admin, json=area_payload)['id']
            print(f'Isolated area ID: {area}', flush=True)
            passed('Map creation restricted to admin')

            a, b = node('Security Test A', 35.32), node('Security Test B', 35.3202)
            edge = request('POST', '/edges', 201, admin, json={
                'start_node_id': a, 'end_node_id': b, 'distance': 22.19,
                'edge_type': 'walkway', 'slope': 0, 'width': 1.5,
                'surface_type': 'concrete', 'wheelchair_accessible': True,
                'is_bidirectional': True, 'is_active': True})['id']
            request('GET', f'/areas/{area}', 200)
            request('GET', '/nodes', 200, params={'area_id': area})
            route = request('POST', '/routes/calculate', 200, json={
                'start_node_id': a, 'end_node_id': b, 'profile': 'wheelchair'})
            require(route['node_ids'] == [a, b], 'Guest route path mismatch')
            passed('Guest map and routing access preserved')

            report_payload = {'area_id': area, 'edge_id': edge, 'report_type': 'road_damage',
                              'description': 'Synthetic security test obstacle report.'}
            request('POST', '/reports', 401, json=report_payload)
            report = request('POST', '/reports', 201, user, json=report_payload)
            report_id = report['id']
            require(report['status'] == 'pending' and report['user_id'] == user_id, 'Invalid report owner or status')
            request('GET', f'/reports/me/{report_id}', 200, user)
            request('GET', f'/reports/me/{report_id}', 404, other)
            require(not any(r['id'] == report_id for r in request('GET', '/reports/me', 200, other)),
                    'Other user can list private report')
            passed('Report ownership and private access enforced')

            request('PATCH', f'/admin/reports/{report_id}', 403, user, json={'status': 'approved'})
            require(request('GET', f'/admin/reports/{report_id}', 200, admin)['status'] == 'pending',
                    'Unauthorized review changed report')
            request('POST', '/reports', 422, user, json=dict(report_payload, status='approved'))
            request('POST', '/reports', 422, user, json=dict(report_payload, user_id=users[-1]))
            passed('Unauthorized moderation and report field injection rejected')

            for invalid in [dict(report_payload, latitude=91, longitude=33.3),
                            dict(report_payload, latitude=35.32),
                            dict(report_payload, report_type='not_a_report_type'),
                            dict(report_payload, description='x')]:
                request('POST', '/reports', 422, user, json=invalid)
            no_location = dict(report_payload)
            del no_location['edge_id']
            request('POST', '/reports', 422, user, json=no_location)
            request('POST', '/routes/calculate', 422, json={
                'start_node_id': a, 'end_node_id': b, 'profile': 'unknown'})
            passed('Invalid coordinates, report data and route profile rejected')

            public = request('GET', '/reports/public', 200, params={'area_id': area})
            require(not any(r['id'] == report_id for r in public), 'Pending report leaked publicly')
            request('PATCH', f'/admin/reports/{report_id}', 200, admin, json={'status': 'approved'})
            public = request('GET', '/reports/public', 200, params={'area_id': area})
            require(any(r['id'] == report_id for r in public), 'Approved report missing')
            check_public_report_payload(public)
            request('PATCH', f'/admin/reports/{report_id}', 200, admin, json={'status': 'resolved'})
            passed('Public reports expose only approved, non-private data')

            new_password = 'New!8b' + secrets.token_urlsafe(24)
            request('POST', '/auth/change-password', (400, 401, 403), user, json={
                'current_password': password + 'wrong', 'new_password': new_password})
            request('POST', '/auth/change-password', (200, 204), user, json={
                'current_password': password, 'new_password': new_password})
            login(email, password, (400, 401, 403))
            user = login(email, new_password)
            passed('Password change rejects incorrect current password and invalidates old password')

            request('PATCH', f'/admin/users/{user_id}', 403, user, json={'is_active': False})
            request('PATCH', f'/admin/users/{user_id}', 200, admin, json={'is_active': False})
            request('GET', '/auth/me', (401, 403), user)
            login(email, new_password, (400, 401, 403))
            passed('Deactivated account cannot log in or reuse its token')

        except (TestFailure, httpx.HTTPError, KeyError, ValueError, TypeError, IndexError, EOFError) as exc:
            failed = True
            # Avoid printing server response bodies or credential-bearing exceptions.
            print(f'[FAIL] {exc if isinstance(exc, TestFailure) else type(exc).__name__}')
        finally:
            if admin and area is not None:
                try:
                    request('DELETE', f'/areas/{area}', (200, 204), admin)
                    print(f'[CLEANUP] Test area {area} deactivated')
                except Exception:
                    cleanup_errors.append(f'area {area}')
            if admin:
                for uid in users:
                    try:
                        request('PATCH', f'/admin/users/{uid}', 200, admin, json={'is_active': False})
                        print(f'[CLEANUP] Test user {uid} deactivated')
                    except Exception:
                        cleanup_errors.append(f'user {uid}')
            if cleanup_errors:
                print('[CLEANUP WARNING] Check these synthetic records: ' + ', '.join(cleanup_errors))
        print(f'RESULT: {count}/12 checks passed — ' + ('SUCCESS' if count == 12 and not failed and not cleanup_errors else 'CHECK REQUIRED'))
    return 0 if count == 12 and not failed and not cleanup_errors else 1


if __name__ == '__main__':
    sys.exit(run())
