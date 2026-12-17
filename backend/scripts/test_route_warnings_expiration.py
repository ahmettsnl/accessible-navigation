"""Local API tests for route warnings and expiry, using an isolated synthetic area."""
import argparse
import getpass
import math
import sys
import time
from datetime import datetime, timezone, timedelta

import httpx


class TestFailure(Exception):
    pass


def run(base_url):
    area_id = None
    approved_reports = set()
    count = 0
    admin = None
    failed = False
    with httpx.Client(base_url=base_url.rstrip('/'), timeout=20) as client:
        def request(method, path, expected, token=None, **kwargs):
            headers = {'Authorization': f'Bearer {token}'} if token else {}
            response = client.request(method, path, headers=headers, **kwargs)
            if response.status_code not in (expected if isinstance(expected, tuple) else (expected,)):
                raise TestFailure(f'{method} {path}: expected {expected}, got {response.status_code}. {response.text[:400]}')
            return response.json() if response.content else None

        def login(label):
            email = input(f'{label} email: ').strip()
            password = getpass.getpass(f'{label} password: ')
            response = client.post('/auth/login', data={'username': email, 'password': password})
            if response.status_code in (415, 422):
                response = client.post('/auth/login', json={'email': email, 'password': password})
            if response.status_code != 200:
                raise TestFailure(f'{label} login failed (HTTP {response.status_code}). Check credentials/login format.')
            token = response.json().get('access_token')
            if not token:
                raise TestFailure('Login response did not contain access_token.')
            return token

        def passed(label):
            nonlocal count
            count += 1
            print(f'[PASS] {label}', flush=True)

        def check(condition, message):
            if not condition:
                raise TestFailure(message)

        def node(name, lat, lon):
            return request('POST', '/nodes', 201, admin, json={
                'area_id': area_id, 'floor_id': None, 'name': name,
                'node_type': 'outdoor', 'latitude': lat, 'longitude': lon,
                'is_active': True})['id']

        def edge(start, end, distance):
            return request('POST', '/edges', 201, admin, json={
                'start_node_id': start, 'end_node_id': end, 'distance': distance,
                'edge_type': 'walkway', 'slope': 0, 'width': 1.5,
                'surface_type': 'concrete', 'wheelchair_accessible': True,
                'is_bidirectional': True, 'is_active': True})['id']

        def route(start, end, expected_path=None, distance=None, profile='wheelchair', cost=None):
            data = request('POST', '/routes/calculate', 404 if expected_path is None else 200,
                           json={'start_node_id': start, 'end_node_id': end, 'profile': profile})
            if expected_path is not None:
                check(data['node_ids'] == expected_path, f'Unexpected route: {data["node_ids"]}; expected {expected_path}')
                check(math.isclose(data['total_distance'], distance, abs_tol=0.02),
                      f'Unexpected distance: {data["total_distance"]}; expected {distance}')
                expected_cost = distance if cost is None else cost
                check(math.isclose(data['total_cost'], expected_cost, abs_tol=0.02),
                      f'Unexpected cost: {data["total_cost"]}; expected {expected_cost}')
            else:
                check(data.get('detail') == 'No suitable route found', f'Unexpected 404 response: {data}')
            return data

        def create_report(user, edge_id, report_type="road_damage"):
            data = request('POST', '/reports', 201, user, json={
                'area_id': area_id, 'edge_id': edge_id, 'report_type': report_type,
                'description': 'Synthetic obstacle for automated dynamic routing test.'})
            check(data['status'] == 'pending', 'New report must be pending.')
            return data['id']

        def approve(report_id, edge_id, impact=None, expires_at=None):
            # Track attempted approvals too, so cleanup can inspect them if a response fails.
            approved_reports.add(report_id)
            payload = {'status': 'approved', 'edge_id': edge_id, 'review_note': 'Automated test approval.'}
            if impact is not None:
                payload['routing_impact'] = impact
            if expires_at is not None:
                payload['expires_at'] = expires_at.isoformat()
            data = request('PATCH', f'/admin/reports/{report_id}', 200, admin, json=payload)
            check(data['status'] == 'approved' and data['edge_id'] == edge_id,
                  'Report approval/edge mismatch.')
            if impact is not None:
                for key, value in impact.items():
                    check(data.get('routing_impact', {}).get(key) == value, f'Impact mismatch: {key}')
            return data

        def resolve(report_id):
            data = request('PATCH', f'/admin/reports/{report_id}', 200, admin, json={
                'status': 'resolved', 'review_note': 'Automated test cleanup.'})
            check(data['status'] == 'resolved', 'Report did not resolve.')
            approved_reports.discard(report_id)

        try:
            print('Local warning and expiry tests. Passwords are hidden and not saved. Use existing accounts.')
            user = login('Normal user')
            admin = login('Admin')
            check(request('GET', '/auth/me', 200, user)['role'] == 'user', 'Normal account must have role=user.')
            check(request('GET', '/auth/me', 200, admin)['role'] == 'admin', 'Admin account must have role=admin.')
            stamp = datetime.now(timezone.utc).strftime('%Y%m%d-%H%M%S-%f')
            area_id = request('POST', '/areas', 201, admin, json={
                'name': f'Automated Warning Expiry Test {stamp}', 'area_type': 'campus',
                'description': 'Synthetic isolated API test area. Not real map data.', 'is_active': True})['id']
            print(f'Isolated test area ID: {area_id}')
            a = node('Test Start', 35.3200, 33.3000)
            b = node('Test Middle', 35.3202, 33.3000)
            c = node('Test End', 35.3204, 33.3000)
            main_edge = edge(a, b, 22.19)
            edge(b, c, 22.19)
            n = node('Test Alternative', 35.3202, 33.2997)
            edge(a, n, 35.2)
            edge(n, c, 35.2)
            def warnings(data):
                result = data.get('warnings')
                check(isinstance(result, list), 'Route response must contain a warnings list.')
                return result

            def public_ids():
                return {r['id'] for r in request('GET', '/reports/public', 200, params={'area_id': area_id})}

            check(warnings(route(a, c, [a, b, c], 44.38)) == [], 'Baseline must have no warnings.')
            passed('Baseline route has no warnings')

            report = create_report(user, main_edge)
            check(warnings(route(a, c, [a, b, c], 44.38)) == [], 'Pending report must not create warnings.')
            check(report not in public_ids(), 'Pending report must not be public.')
            passed('Pending report creates no warnings')

            penalty = {'impact_type': 'cost_penalty', 'affected_profiles': ['wheelchair'], 'cost_multiplier': 2}
            approve(report, main_edge, penalty)
            result = warnings(route(a, c, [a, b, c], 44.38, cost=66.57))
            check(len(result) == 1, f'Expected one warning, got {result}')
            warning = result[0]
            check(warning['report_id'] == report and warning['edge_id'] == main_edge,
                  'Warning references wrong report or edge.')
            check(warning['report_type'] == 'road_damage' and warning['cost_multiplier'] == 2,
                  'Warning type or multiplier is incorrect.')
            check(isinstance(warning['message'], str) and bool(warning['message'].strip()), 'Warning message missing.')
            check(report in public_ids(), 'Approved penalty missing from public reports.')
            passed('2x penalty produces correct warning and route cost')

            check(warnings(route(a, c, [a, b, c], 44.38, profile='standard')) == [], 'Unaffected profile must not get warning.')
            passed('Unaffected standard profile has no warnings')

            second = create_report(user, main_edge)
            approve(second, main_edge, dict(penalty, cost_multiplier=3))
            check(warnings(route(a, c, [a, n, c], 70.40)) == [], 'Avoided edges must not create route warnings.')
            passed('Alternative route does not warn about avoided edges')

            resolve(second)
            resolve(report)
            check(warnings(route(a, c, [a, b, c], 44.38)) == [], 'Resolved warnings must disappear.')
            check(report not in public_ids() and second not in public_ids(), 'Resolved reports must not be public.')
            passed('Resolved reports no longer affect warnings or cost')

            expiring = create_report(user, main_edge, 'blocked_road')
            approved_reports.add(expiring)
            past = datetime.now(timezone.utc) - timedelta(minutes=5)
            request('PATCH', f'/admin/reports/{expiring}', 400, admin, json={'status': 'approved', 'expires_at': past.isoformat()})
            naive = (datetime.now(timezone.utc) + timedelta(days=1)).replace(tzinfo=None)
            request('PATCH', f'/admin/reports/{expiring}', 400, admin, json={'status': 'approved', 'expires_at': naive.isoformat()})
            check(request('GET', f'/admin/reports/{expiring}', 200, admin)['status'] == 'pending', 'Invalid expiry changed report status.')
            passed('Past and timezone-less expiry are rejected')

            expiry = datetime.now(timezone.utc) + timedelta(seconds=12)
            approve(expiring, main_edge, expires_at=expiry)
            check(expiring in public_ids(), 'Unexpired closure must be public.')
            check(warnings(route(a, c, [a, n, c], 70.40)) == [], 'Closure must select the alternative route.')
            passed('Unexpired closure selects alternative route')

            print('[INFO] Checking automatic expiry; no manual action required.', flush=True)
            deadline = time.monotonic() + 25
            while expiring in public_ids():
                if time.monotonic() >= deadline:
                    raise TestFailure('Expired report is still public. Check server clock and expiry filter.')
                time.sleep(0.5)
            check(warnings(route(a, c, [a, b, c], 44.38)) == [], 'Expired closure must restore original route.')
            detail = request('GET', f'/admin/reports/{expiring}', 200, admin)
            check(detail['status'] == 'approved', 'Expiry should not require a status change.')
            check(request('GET', f'/edges/{main_edge}', 200)['is_active'] is True, 'Temporary closure changed permanent edge status.')
            resolve(expiring)
            passed('Expiry restores original route without changing permanent edge')
        except (TestFailure, httpx.HTTPError, KeyError, ValueError) as exc:
            failed = True
            print(f'[FAIL] {exc}')
        finally:
            if admin and area_id is not None:
                for report_id in sorted(approved_reports):
                    try:
                        data = request('GET', f'/admin/reports/{report_id}', 200, admin)
                        if data['status'] == 'approved':
                            resolve(report_id)
                    except Exception as exc:
                        print(f'[CLEANUP WARNING] Report {report_id}: {exc}')
                        failed = True
                try:
                    request('DELETE', f'/areas/{area_id}', (200, 204), admin)
                    print(f'[CLEANUP] Test area {area_id} deactivated; test records retained.')
                except Exception as exc:
                    print(f'[CLEANUP WARNING] Could not deactivate test area {area_id}: {exc}')
                    failed = True
        print(f'RESULT: {count}/9 checks passed' + (' — FAILED or cleanup incomplete' if failed else ' — SUCCESS'))
    return 1 if failed or count != 9 else 0


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--base-url', default='http://127.0.0.1:8000')
    args = parser.parse_args()
    sys.exit(run(args.base_url))
