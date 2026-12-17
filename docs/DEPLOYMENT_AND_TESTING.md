# Deployment and Testing

Accessible Navigation — Backend

## Local Docker

The existing `docker-compose.yml` runs PostgreSQL/PostGIS. The additional `compose.backend.yml` runs the API on loopback port 8001 and reads `.env` and `.env.docker`. Preserve the existing database volume.

Copy `docker.env.example` to `.env.docker` and configure the database URL with the actual local credentials and internal Docker host `accessible_navigation_db:5432` (or the configured service hostname). If the settings build the URL from separate fields, set `POSTGRES_HOST` and `POSTGRES_PORT` accordingly. Keep `.env.docker` private.

From the repository root:

```powershell
docker compose up -d
docker compose -f docker-compose.yml -f compose.backend.yml config --quiet
docker compose -f docker-compose.yml -f compose.backend.yml build backend
docker compose -f docker-compose.yml -f compose.backend.yml run --rm --no-deps backend python -m alembic upgrade head
docker compose -f docker-compose.yml -f compose.backend.yml up -d --no-deps backend
Invoke-RestMethod http://127.0.0.1:8001/health
Invoke-RestMethod http://127.0.0.1:8001/health/db
```

Do not use `docker compose down -v` on the existing project database unless deliberate data deletion is intended and a backup exists.

## Render demo

The deployed service uses the backend Dockerfile and a separate PostgreSQL database in the same hosting region. Root directory: `backend`; Dockerfile: `./Dockerfile`; health check: `/health`. The default Docker startup script (`scripts/start_backend.py`) reads `PORT`; in production it enables PostGIS, applies Alembic migrations and starts Uvicorn. Leave the Docker Command override empty to use this default. Startup migrations are intended for the single-instance demo; larger deployments should coordinate migrations separately.

Set runtime environment variables in the web service settings. Values below are names or placeholders, not actual secrets.

| Variable | Configuration |
| --- | --- |
| `POSTGRES_HOST`, `POSTGRES_PORT`, `POSTGRES_DB`, `POSTGRES_USER`, `POSTGRES_PASSWORD` | Render internal database settings |
| `DATABASE_URL` | Internal connection URL using `postgresql+psycopg://` |
| `JWT_SECRET_KEY` | New randomly generated secret, at least 32 bytes |
| `JWT_ALGORITHM` | `HS256` |
| `ACCESS_TOKEN_EXPIRE_MINUTES` | `60` |
| `APP_ENVIRONMENT` | `production` |
| `CORS_ALLOWED_ORIGINS` | Explicit trusted HTTPS web origins; update when the frontend is deployed |
| `PORT` | `10000` for the current demo |

Keep the database URL consistent with separate PostgreSQL fields. Do not copy the development JWT secret or database password to the hosted service. Rotate any credentials that have been shared. Restrict external database access after authorized administration, and verify that the internal connection still works.

### Administrator bootstrap

For local development use the existing `scripts/create_admin.py` with local settings. For the hosted demo, `python -m scripts.create_render_admin` (from `backend`) is a one-time operator tool: it requests the external Render URL and a new admin account, uses TLS for the connection and verifies the account against the hosted API. Do not repeat it for an account that already exists. Never put credentials in the repository or command arguments. The script is designed for the current Render demo hostname.

## OSM pilot import (local development only)

Save the authorized OpenStreetMap XML export as `backend/test_data/fiu.osm`. From `backend`, preview before applying:

```powershell
python -m scripts.import_osm_file --file test_data/fiu.osm --allow-unverified-service
python -m scripts.import_osm_file --file test_data/fiu.osm --allow-unverified-service --apply
```

The flag is intended only for research on unverified service roads. Do not publish these routes as live guidance. Initial import is not automatic synchronization. Preserve OSM attribution and comply with the applicable ODbL terms when distributing the data. Field verification is required before real accessibility claims.

## Automated tests

Run commands from `backend` using the local virtual environment. For database tests, Docker/PostgreSQL must be running. Use a disposable development database when possible.

| Command | Scope |
| --- | --- |
| `python -m unittest discover -s tests -v` | Unit tests: routing rules, validation, rate limiting, CORS |
| `python -m scripts.test_database_integrity` | 12 database integrity tests |
| `python -m scripts.run_regression` | Six local suites: unit, DB, dynamic routing, report impacts, warnings/expiry, API security |
| `python -m scripts.test_real_map_routing --area-id 36` | Eight local pilot tests; replace ID with the imported pilot ID |
| `python -m scripts.test_live_api` | Eight read-only hosted API smoke checks |

Stop local Uvicorn on port 8000 before running `run_regression`. It starts and stops its own local server and requests separate normal-user and admin credentials. API integration tests create synthetic records and deactivate them; they may leave inactive records. Database integrity tests roll back test rows. Never target the hosted production demo with the local write-based test suites. For the real-map test, run the local API and use the original unverified pilot data.

## Continuous integration

`.github/workflows/backend-ci.yml` defines the Backend CI workflow. On push, pull request or manual dispatch, it provisions an isolated PostgreSQL/PostGIS service, generates a temporary JWT key, applies migrations, runs unit and database tests, checks API startup and builds the Docker image. Interactive regression suites remain local. The workflow is not proof of success until its actual GitHub Actions run is green.

## Verification record and remaining work

Status recorded on 18 December 2026 from development-session results, not an independent audit:

- Developer reported 9/9 dynamic-routing API checks, 12/12 API security groups and 8/8 real-map checks passing.
- FIU pilot import returned 20 nodes and 20 edges, with zero skipped edges (local area 36).
- Local Docker Swagger opened successfully. Hosted Swagger and both health URLs opened successfully. The hosted admin account was reported created.
- Other suites were progressed through during development; retain actual terminal output for final evidence rather than treating assumed results as verified.
- Confirm the latest GitHub Actions run and the hosted smoke-test result separately.

Remaining limitations: field validation of outdoor and indoor routes, missing official floor plans, unverified OSM pedestrian access and accessibility tags, unstable live Overpass retrieval, no full OSM synchronization, prototype routing thresholds, nearest-node connectivity limitations, no live rerouting push notifications, process-local rate limits, no full report review history, JWT revocation limitations and later mobile/web implementation. The hosted service is an academic demo, not ready for unrestricted real navigation. Keep an independent backup of data before the free database expires.
