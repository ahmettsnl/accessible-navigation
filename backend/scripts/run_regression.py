"""Run the existing backend regression suites on a local development database.
From backend: python -m scripts.run_regression
Stop any existing Uvicorn on port 8000 first. Docker/PostgreSQL must be running.
"""
import builtins
import getpass
import importlib
import os
from pathlib import Path
import socket
import subprocess
import sys
import time
from contextlib import contextmanager
from unittest.mock import patch

import httpx

ROOT = Path(__file__).resolve().parents[1]
HOST, PORT = '127.0.0.1', 8000
BASE_URL = f'http://{HOST}:{PORT}'
API_SUITES = (
    ('Dynamic routing', 'test_dynamic_routing'),
    ('Report impacts', 'test_report_impacts'),
    ('Warnings and expiration', 'test_route_warnings_expiration'),
    ('API security', 'test_api_security'),
)


def require_local_development():
    from app.core.config import settings
    from app.db.session import engine
    if getattr(settings, 'app_environment', None) != 'development':
        raise RuntimeError('APP_ENVIRONMENT must be development.')
    if engine.dialect.name != 'postgresql' or engine.url.host not in {
        '127.0.0.1', 'localhost', '::1'
    }:
        raise RuntimeError('A local PostgreSQL database is required.')


def require_free_port():
    with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as sock:
        try:
            sock.bind((HOST, PORT))
        except OSError:
            raise RuntimeError('Port 8000 is in use. Stop the existing Uvicorn first.') from None


@contextmanager
def local_server():
    require_free_port()
    process = subprocess.Popen(
        [sys.executable, '-m', 'uvicorn', 'app.main:app',
         '--host', HOST, '--port', str(PORT), '--workers', '1',
         '--no-access-log'], cwd=ROOT,
    )
    try:
        deadline = time.monotonic() + 30
        with httpx.Client(timeout=1, trust_env=False) as client:
            while time.monotonic() < deadline:
                if process.poll() is not None:
                    raise RuntimeError('Uvicorn exited before startup. Check the terminal output.')
                try:
                    response = client.get(BASE_URL + '/health')
                    if response.status_code == 200 and process.poll() is None:
                        break
                except httpx.RequestError:
                    pass
                time.sleep(0.25)
            else:
                raise RuntimeError('Local health endpoint did not become ready.')
        yield
    finally:
        if process.poll() is None:
            process.terminate()
            try:
                process.wait(timeout=10)
            except subprocess.TimeoutExpired:
                process.kill()
                process.wait()


def run_command(*args):
    return subprocess.run([sys.executable, *args], cwd=ROOT).returncode


def run_api_suite(module_name, credentials):
    module = importlib.import_module(f'scripts.{module_name}')

    def read_credential(prompt, field):
        label = prompt.strip().lower()
        if label.startswith('admin '):
            return credentials['admin'][field]
        if label.startswith('normal user '):
            return credentials['user'][field]
        raise RuntimeError('Unexpected credential prompt in test script.')

    # Existing scripts request these credentials interactively. Supply them
    # only in memory, without putting passwords in argv, files or environment.
    no_proxy = ','.join(filter(None, [os.environ.get('NO_PROXY', ''),
                                    os.environ.get('no_proxy', ''), HOST, 'localhost']))
    with patch.dict(os.environ, {'NO_PROXY': no_proxy, 'no_proxy': no_proxy}), \
         patch.object(builtins, 'input', side_effect=lambda p='': read_credential(p, 0)), \
         patch.object(getpass, 'getpass', side_effect=lambda p='Password: ': read_credential(p, 1)):
        with local_server():
            if module_name == 'test_api_security':
                return module.run()
            return module.run(BASE_URL)


def main():
    os.chdir(ROOT)
    results = []
    total = 2 + len(API_SUITES)
    try:
        require_local_development()
        require_free_port()
        needed = ['test_database_integrity', *(name for _, name in API_SUITES)]
        missing = [f'scripts/{name}.py' for name in needed
                   if not (ROOT / 'scripts' / f'{name}.py').is_file()]
        if missing:
            raise RuntimeError('Missing files: ' + ', '.join(missing))
        if not any((ROOT / 'tests').glob('test_*.py')):
            raise RuntimeError('No unit test files found in backend/tests.')
        print('LOCAL DEVELOPMENT ONLY. API suites create synthetic records and deactivate them during cleanup.', flush=True)
        for label, args in (
            ('Unit tests', ('-m', 'unittest', 'discover', '-s', 'tests', '-v')),
            ('Database integrity', ('-m', 'scripts.test_database_integrity')),
        ):
            print(f'\n=== {label} ===', flush=True)
            ok = run_command(*args) == 0
            results.append((label, ok))
            if not ok:
                return 1

        print('\nEnter your existing normal test user and admin credentials once.', flush=True)
        user = (input('Normal user email: ').strip(), getpass.getpass('Normal user password: '))
        admin = (input('Admin email: ').strip(), getpass.getpass('Admin password: '))
        if not all((*user, *admin)) or user[0].casefold() == admin[0].casefold():
            raise RuntimeError('Two distinct accounts with nonempty credentials are required.')
        credentials = {'user': user, 'admin': admin}
        for label, module_name in API_SUITES:
            print(f'\n=== {label} ===', flush=True)
            ok = run_api_suite(module_name, credentials) == 0
            results.append((label, ok))
            if not ok:
                return 1
        return 0
    except KeyboardInterrupt:
        print('\nInterrupted. Check cleanup of any synthetic records.', flush=True)
        return 130
    except RuntimeError as exc:
        print(f'\n[ERROR] {exc}', flush=True)
        return 1
    except Exception as exc:
        # Avoid printing settings, connection URLs, or credentials from errors.
        print(f'\n[ERROR] {type(exc).__name__}. Check the preceding output.', flush=True)
        return 1
    finally:
        print('\n=== REGRESSION SUMMARY ===', flush=True)
        for label, ok in results:
            print(f'[{"PASS" if ok else "FAIL"}] {label}', flush=True)
        for label in ['Unit tests', 'Database integrity', *(label for label, _ in API_SUITES)]:
            if not any(name == label for name, _ in results):
                print(f'[NOT COMPLETED] {label}', flush=True)
        passed = sum(ok for _, ok in results)
        print(f'RESULT: {passed}/{total} suites passed' + (' - SUCCESS' if passed == total else ' - CHECK REQUIRED'), flush=True)


if __name__ == '__main__':
    sys.exit(main())
