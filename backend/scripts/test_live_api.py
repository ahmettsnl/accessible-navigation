"""Read-only smoke checks for the deployed graduation-project API."""
import sys
import httpx

BASE_URL = 'https://accessible-navigation-api.onrender.com'


def require(condition, message):
    if not condition:
        raise RuntimeError(message)


def main():
    passed = 0
    with httpx.Client(base_url=BASE_URL, timeout=100, follow_redirects=False) as client:
        def request(method, path, status, **kwargs):
            response = client.request(method, path, **kwargs)
            require(response.status_code == status,
                    f'{method} {path}: expected {status}, got {response.status_code}')
            return response

        def check(name, fn):
            nonlocal passed
            fn()
            passed += 1
            print(f'[PASS] {name}', flush=True)

        def health(path):
            result = request('GET', path, 200).json()
            require(isinstance(result, dict), 'Expected health JSON object')
            require(not result.get('error') and 'error' not in str(result.get('status', '')).lower()
                    and str(result.get('status', '')).lower() not in {'failed', 'unhealthy', 'down'},
                    'Health response indicates an error')
            require(result.get('connected') is not False and result.get('database') is not False,
                    'Database response indicates disconnected')

        def openapi():
            spec = request('GET', '/openapi.json', 200).json()
            for path, method in [('/auth/login', 'post'), ('/auth/register', 'post'),
                                 ('/routes/calculate', 'post'), ('/navigation/calculate-route', 'post'),
                                 ('/navigation/nearest-node', 'post'), ('/reports/public', 'get'),
                                 ('/admin/reports', 'get')]:
                require(method in spec.get('paths', {}).get(path, {}), f'Missing {method} {path}')

        def areas():
            require(isinstance(request('GET', '/areas', 200).json(), list), 'Expected area list')

        try:
            check('HTTPS backend health', lambda: health('/health'))
            check('Database health response', lambda: health('/health/db'))
            check('OpenAPI endpoint registration', openapi)
            check('Guest area listing', areas)
            check('Unauthenticated profile rejected', lambda: request('GET', '/auth/me', 401))
            check('Invalid JWT rejected', lambda: request('GET', '/auth/me', 401,
                  headers={'Authorization': 'Bearer invalid-token'}))
            check('Unauthenticated admin access rejected', lambda: request('GET', '/admin/reports', 401))
            check('Invalid route payload rejected', lambda: request('POST', '/routes/calculate', 422,
                  json={'start_node_id': 0, 'end_node_id': 0, 'profile': 'invalid'}))
        except (RuntimeError, ValueError, httpx.HTTPError) as exc:
            print(f'[FAIL] {exc}')
            print(f'RESULT: {passed}/8 checks passed - FAILED')
            return 1
    print('RESULT: 8/8 checks passed - SUCCESS')
    return 0


if __name__ == '__main__':
    sys.exit(main())
