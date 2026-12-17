"""Read-only smoke tests for the FIU OSM pilot. Not a field safety audit."""
import argparse
import heapq
import math
import sys

import httpx


def require(condition, message):
    if not condition:
        raise AssertionError(message)


def shortest(graph, start):
    distances = {start: 0.0}
    queue = [(0.0, start)]
    while queue:
        distance, node = heapq.heappop(queue)
        if distance != distances[node]:
            continue
        for target, weight in graph[node]:
            candidate = distance + weight
            if candidate < distances.get(target, math.inf):
                distances[target] = candidate
                heapq.heappush(queue, (candidate, target))
    return distances


def run(client, area_id, expected_nodes=20, expected_edges=20):
    passed = 0

    def request(method, path, status=200, **kwargs):
        response = client.request(method, path, **kwargs)
        require(response.status_code == status,
                f'{method} {path}: expected {status}, got {response.status_code}. {response.text[:400]}')
        return response.json()

    def ok(message):
        nonlocal passed
        passed += 1
        print(f'[PASS] {message}', flush=True)

    area = request('GET', f'/areas/{area_id}')
    require(area['is_active'] and area['name'] == 'FIU OSM Pilot',
            'Expected an active FIU OSM Pilot area. Check --area-id.')
    ok(f'Active FIU OSM Pilot area {area_id}')

    raw_nodes = request('GET', '/nodes', params={'area_id': area_id})
    require(len(raw_nodes) == expected_nodes, f'Expected {expected_nodes} nodes, got {len(raw_nodes)}')
    nodes = {n['id']: n for n in raw_nodes}
    require(len(nodes) == expected_nodes, 'Duplicate node IDs')
    for n in nodes.values():
        require(n['area_id'] == area_id and n['is_active'] and n['floor_id'] is None,
                f'Node {n["id"]} is not an active outdoor pilot node')
        lat, lon = n['latitude'], n['longitude']
        require(lat is not None and lon is not None and 35.329413 <= lat <= 35.330441
                and 33.361029 <= lon <= 33.362024, f'Node {n["id"]} outside exported pilot bounds')
    ok(f'{len(nodes)} active outdoor nodes within FIU export bounds')

    # The existing API supports node_id rather than area_id for edges.
    edges = {}
    for node_id in nodes:
        for edge in request('GET', '/edges', params={'node_id': node_id}):
            require(edge['start_node_id'] in nodes and edge['end_node_id'] in nodes,
                    f'Edge {edge["id"]} connects outside the pilot area')
            edges[edge['id']] = edge
    require(len(edges) == expected_edges, f'Expected {expected_edges} edges, got {len(edges)}')
    graph = {node: [] for node in nodes}
    for edge in edges.values():
        a, b, d = edge['start_node_id'], edge['end_node_id'], edge['distance']
        require(edge['is_active'] and a != b and math.isfinite(d) and d > 0,
                f'Invalid or inactive edge {edge["id"]}')
        graph[a].append((b, d))
        if edge['is_bidirectional']:
            graph[b].append((a, d))
    ok(f'{len(edges)} valid active edges, no cross-area connections')

    reports = request('GET', '/reports/public', params={'area_id': area_id})
    require(not reports, 'Active obstacles exist in pilot area; baseline test requires no active obstacles. No changes were made.')
    # Select a long reachable pair, using independent shortest distances.
    candidates = [(d, a, b) for a in graph for b, d in shortest(graph, a).items() if a != b]
    require(candidates, 'No connected pair in the pilot graph')
    expected_distance, start, end = max(candidates)
    ok(f'Baseline graph has reachable node pair {start} -> {end}')

    def route_body(profile):
        return {'start_node_id': start, 'end_node_id': end, 'profile': profile}

    def validate_route(route):
        path = route['node_ids']
        steps = route['steps']
        require(path[0] == start and path[-1] == end and len(steps) == len(path)-1,
                'Route endpoints or step count mismatch')
        total = 0.0
        for a, b, step in zip(path, path[1:], steps):
            edge = edges.get(step['edge_id'])
            require(edge is not None, 'Route references a non-pilot edge')
            forward = (a, b) == (edge['start_node_id'], edge['end_node_id'])
            reverse = edge['is_bidirectional'] and (b, a) == (edge['start_node_id'], edge['end_node_id'])
            require(forward or reverse, 'Route traverses invalid edge direction')
            require((step['start_node_id'], step['end_node_id']) == (a, b), 'Route step endpoints mismatch')
            require(math.isclose(step['distance'], edge['distance'], abs_tol=.02), 'Step distance mismatch')
            total += edge['distance']
        require(math.isclose(route['total_distance'], total, abs_tol=.05), 'Total route distance mismatch')
        require(math.isclose(total, expected_distance, abs_tol=.05), 'Route is not shortest by distance')
        require(math.isclose(route['total_cost'], total, abs_tol=.05), 'Standard profile cost mismatch')
        require(route['warnings'] == [], 'Unexpected obstacle warning')

    route = request('POST', '/routes/calculate', json=route_body('standard'))
    validate_route(route)
    ok(f'Standard Dijkstra route: {route["total_distance"]:.2f} m, {len(route["steps"])} steps; independent shortest-path check')

    # The selected start has an outgoing connection. Exact coordinates
    # should snap to that node, not an arbitrary unconnected point.
    first, last = nodes[start], nodes[end]
    nearest = request('POST', '/navigation/nearest-node', json={
        'area_id': area_id, 'latitude': first['latitude'], 'longitude': first['longitude'],
        'profile': 'standard', 'max_distance': 1})
    require(nearest['node_id'] == start and abs(nearest['distance']) <= .02,
            'Exact-coordinate nearest-node mismatch')
    ok('Standard GPS nearest-node lookup')

    gps = request('POST', '/navigation/calculate-route', json={
        'area_id': area_id, 'start_latitude': first['latitude'], 'start_longitude': first['longitude'],
        'end_latitude': last['latitude'], 'end_longitude': last['longitude'],
        'profile': 'standard', 'max_distance': 1})
    require(gps['start_node']['node_id'] == start and gps['end_node']['node_id'] == end,
            'GPS route snapped to unexpected nodes')
    validate_route(gps['route'])
    ok('GPS-based route matches independent shortest distance')

    require(all(e['wheelchair_accessible'] is not True for e in edges.values()),
            'Pilot now contains wheelchair-verified tags; this unknown-only baseline test must be updated after field validation.')
    denied = request('POST', '/routes/calculate', status=404, json=route_body('wheelchair'))
    require(denied.get('detail') == 'No suitable route found', 'Unexpected wheelchair rejection reason')
    denied = request('POST', '/navigation/nearest-node', status=404, json={
        'area_id': area_id, 'latitude': first['latitude'], 'longitude': first['longitude'],
        'profile': 'wheelchair', 'max_distance': 100})
    require(denied.get('detail') == 'No suitable nearby navigation node', 'Unexpected wheelchair GPS rejection reason')
    ok('Unverified edges rejected for wheelchair route and GPS snapping')
    print(f'RESULT: {passed}/8 checks passed - SUCCESS')
    print('PILOT ONLY: no field-verified pedestrian or wheelchair guidance. No database changes.')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--area-id', type=int, required=True)
    parser.add_argument('--base-url', default='http://127.0.0.1:8000')
    args = parser.parse_args()
    try:
        with httpx.Client(base_url=args.base_url.rstrip('/'), timeout=20) as client:
            run(client, args.area_id)
    except (AssertionError, httpx.HTTPError, KeyError, TypeError, ValueError, IndexError) as exc:
        print(f'[FAIL] {exc}', file=sys.stderr)
        return 1
    return 0


if __name__ == '__main__':
    sys.exit(main())
