# Accessible Navigation — Backend

**Graduation project | Final International University (FIU)**  
**Student:** Ahmet Şenel

## Overview

This backend supports route planning for wheelchair users, people using crutches, people with limited mobility and standard pedestrians. The initial pilot is the FIU campus and its surroundings. The data model supports multiple areas, buildings and floors without hardcoding the pilot area into the routing algorithm.

This is an academic prototype, not a certified accessible navigation service. The mobile and web clients are planned for a later stage.

## Features

- Area, building, floor, node and edge management.
- Dijkstra routing with physical distance and accessibility-related cost.
- Indoor and outdoor graph connections, including ramps, stairs and elevators.
- Four mobility profiles: `standard`, `wheelchair`, `crutches`, `limited_mobility`.
- GPS nearest-node matching and coordinate-based route requests.
- Guest navigation; JWT authentication for private operations; admin-only map editing and report moderation.
- Community obstacle reports with approval, expiry, full closure, profile-specific closure and cost penalties.
- OpenStreetMap file import, automated tests, Docker and a GitHub Actions workflow.

## Architecture

```mermaid
flowchart TD
  C[Future mobile and web clients] --> A[FastAPI REST API]
  A --> S[Authentication and service layer]
  S --> G[Graph construction and Dijkstra]
  S --> R[Report moderation]
  R --> G
  G --> D[(PostgreSQL and PostGIS)]
  S --> D
  O[OSM file import] --> D
```

Python 3.14, FastAPI, SQLAlchemy, Alembic, PostgreSQL 16, PostGIS, Pydantic, Psycopg 3, PyJWT, Argon2 password hashing and Docker Compose are used. See `requirements.txt` for dependency versions.

```text
backend/
  app/
    api/        REST endpoints
    core/       Settings, authentication and security
    db/         Database configuration
    models/     SQLAlchemy models
    schemas/    Request and response validation
    services/   Business logic and routing
  alembic/      Database migrations
  scripts/      Import, administration and integration checks
  tests/        Unit tests
  test_data/    Local sample/import files, when available
  Dockerfile
  requirements.txt
```

## Local development (Windows PowerShell)

Install Python 3.14, Git and Docker Desktop. Clone the repository using your authorized GitHub account. From the repository root, create a private `.env` file using the settings accepted by `app/core/config.py`. Use the same database credentials as the local Compose service. Never commit real secrets.

```dotenv
# Example only: replace placeholders before use.
POSTGRES_PASSWORD=REPLACE_WITH_LOCAL_DATABASE_PASSWORD
JWT_SECRET_KEY=REPLACE_WITH_RANDOM_SECRET
JWT_ALGORITHM=HS256
ACCESS_TOKEN_EXPIRE_MINUTES=60
APP_ENVIRONMENT=development
CORS_ALLOWED_ORIGINS=http://localhost:8080,http://127.0.0.1:8080
```

Generate a random JWT key locally with `python -c "import secrets; print(secrets.token_hex(32))"`. If the database volume already exists, changing its password in `.env` does not change the PostgreSQL role password. Coordinate password rotation with the actual database configuration.

From the repository root:

```powershell
docker compose up -d
cd backend
python -m venv .venv
.\.venv\Scripts\Activate.ps1
python -m pip install -r requirements.txt
python -m alembic upgrade head
python -m uvicorn app.main:app --reload
```

Local API: <http://127.0.0.1:8000/docs>. Check `/health` and `/health/db`. The development database used in the project is exposed locally on port 5433; use the actual settings in the repository if different. Existing environments do not need a new virtual environment.

## Hosted demo

- Swagger: <https://accessible-navigation-api.onrender.com/docs>
- OpenAPI: <https://accessible-navigation-api.onrender.com/openapi.json>
- Health: <https://accessible-navigation-api.onrender.com/health>
- Database health: <https://accessible-navigation-api.onrender.com/health/db>

The hosted database is separate from the local database. Local records and accounts do not transfer automatically. Availability depends on the hosting plan; the demo may sleep and the free database has a limited lifetime.

## Routing and safety

Nodes represent navigation points and edges represent connections. Edges have distance, direction, surface, slope, width and accessibility attributes. The graph excludes unavailable nodes and edges. Dijkstra minimizes routing cost, which may differ from physical distance. Active approved obstacle reports can close edges or increase cost; rejected, pending, resolved and expired reports do not block routing. Penalties do not change the physical distance. GPS matching is an approximation, not a verified walking connection.

Unknown wheelchair accessibility is not treated as verified accessibility. Prototype profile thresholds and cost weights require real-world validation. The local FIU OSM pilot contains 20 imported nodes and 20 edges from eight service ways; pedestrian access and wheelchair suitability have not been verified. This pilot is for development tests only and must not be used for live guidance. Indoor layouts still require validated data. OSM attribution: © OpenStreetMap contributors, <https://www.openstreetmap.org/copyright>.

## Further documentation

- [API documentation](../docs/API_DOCUMENTATION.md)
- [Deployment and testing](../docs/DEPLOYMENT_AND_TESTING.md)
