"""Local API tests for report impacts, using an isolated synthetic area."""
import argparse
import getpass
import math
import sys
from datetime import datetime, timezone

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

        def create_report(user, edge_id, report_type="road_damage"):
            data = request('POST', '/reports', 201, user, json={
                'area_id': area_id, 'edge_id': edge_id, 'report_type': report_type,
                'description': 'Synthetic obstacle for automated dynamic routing test.'})
            check(data['status'] == 'pending', 'New report must be pending.')
            return data['id']

        def approve(report_id, edge_id, impact=None):
            # Track attempted approvals too, so cleanup can inspect them if a response fails.
            approved_reports.add(report_id)
            payload = {'status': 'approved', 'edge_id': edge_id, 'review_note': 'Automated test approval.'}
            if impact is not None:
                payload['routing_impact'] = impact
            data = request('PATCH', f'/admin/reports/{report_id}', 200, admin, json=payload)
            check(data['status'] == 'approved' and data['edge_id'] == edge_id,
                  'Report approval/edge mismatch.')
            if impact is not None:
                for key, value in impact.items():
                    check(data.get('routing_impact', {}).get(key) == value, f'Impact mismatch: {key}')

        def resolve(report_id):
            data = request('PATCH', f'/admin/reports/{report_id}', 200, admin, json={
                'status': 'resolved', 'review_note': 'Automated test cleanup.'})
            check(data['status'] == 'resolved', 'Report did not resolve.')
            approved_reports.discard(report_id)

        try:
            print('Local API tests. Passwords are hidden and not saved. Use existing accounts.')
            user = login('Normal user')
            admin = login('Admin')
            check(request('GET', '/auth/me', 200, user)['role'] == 'user', 'Normal account must have role=user.')
            check(request('GET', '/auth/me', 200, admin)['role'] == 'admin', 'Admin account must have role=admin.')
            stamp = datetime.now(timezone.utc).strftime('%Y%m%d-%H%M%S-%f')
            area_id = request('POST', '/areas', 201, admin, json={
                'name': f'Automated Routing Test {stamp}', 'area_type': 'campus',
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
            route(a, c, [a, b, c], 44.38)
            route(a, c, [a, b, c], 44.38, profile='standard')
            passed('Baseline routes for standard and wheelchair')

            report = create_report(user, main_edge)
            route(a, c, [a, b, c], 44.38)
            passed('Pending report does not affect routing')
            approve(report, main_edge)
            route(a, c, [a, n, c], 70.40)
            route(a, c, [a, n, c], 70.40, profile='standard')
            resolve(report)
            passed('Default full block affects both profiles')

            report = create_report(user, main_edge)
            approve(report, main_edge, {'impact_type': 'profile_block', 'affected_profiles': ['wheelchair']})
            route(a, c, [a, n, c], 70.40)
            route(a, c, [a, b, c], 44.38, profile='standard')
            public = request('GET', '/reports/public', 200, params={'area_id': area_id})
            check(any(r['id'] == report and r['routing_impact']['impact_type'] == 'profile_block' for r in public), 'Public impact missing')
            resolve(report)
            passed('Profile block affects wheelchair only; public impact included')

            report = create_report(user, main_edge)
            penalty = {'impact_type': 'cost_penalty', 'affected_profiles': ['wheelchair'], 'cost_multiplier': 2}
            approve(report, main_edge, penalty)
            route(a, c, [a, b, c], 44.38, cost=66.57)
            route(a, c, [a, b, c], 44.38, profile='standard')
            passed('2x penalty changes cost, not distance, for wheelchair only')

            second = create_report(user, main_edge)
            approve(second, main_edge, penalty)
            route(a, c, [a, b, c], 44.38, cost=66.57)
            passed('Overlapping penalties use maximum, not multiplication')
            resolve(second)
            second = create_report(user, main_edge)
            approve(second, main_edge, dict(penalty, cost_multiplier=3))
            route(a, c, [a, n, c], 70.40)
            passed('3x penalty selects lower-cost alternative')
            resolve(second)
            resolve(report)
            route(a, c, [a, b, c], 44.38)
            passed('Resolving reports restores original route and cost')

            report = create_report(user, main_edge, 'blocked_road')
            approved_reports.add(report)
            request('PATCH', f'/admin/reports/{report}', 400, admin, json={
                'status': 'approved', 'routing_impact': penalty})
            request('PATCH', f'/admin/reports/{report}', 422, admin, json={
                'status': 'approved', 'routing_impact': {'impact_type': 'cost_penalty', 'affected_profiles': ['wheelchair'], 'cost_multiplier': 0.5}})
            request('PATCH', f'/admin/reports/{report}', 403, user, json={'status': 'approved'})
            check(request('GET', f'/admin/reports/{report}', 200, admin)['status'] == 'pending', 'Invalid review changed status')
            request('PATCH', f'/admin/reports/{report}', 200, admin, json={'status': 'rejected', 'review_note': 'Synthetic invalid-impact test cleanup.'})
            approved_reports.discard(report)
            passed('Hard closure cannot be weakened; invalid multiplier and unauthorized review rejected')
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
