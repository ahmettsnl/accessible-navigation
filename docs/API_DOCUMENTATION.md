# Backend API Guide

Accessible Navigation — FIU graduation project

## Base URLs

| Environment | URL |
| --- | --- |
| Local Uvicorn | `http://127.0.0.1:8000` |
| Local Docker | `http://127.0.0.1:8001` |
| Render demo | `https://accessible-navigation-api.onrender.com` |

Use `/docs` for Swagger UI and `/openapi.json` for the exact request and response schemas of the running version. The tables below describe the main implemented API groups, not a complete generated OpenAPI specification.

## Authentication and authorization

Guest clients may read map data and calculate routes. Registering and logging in allows users to manage their own profile and reports. Admins may manage map records, users and report verification. Send the JWT as `Authorization: Bearer <access_token>` on protected requests. Never share real credentials or tokens in documentation.

| Method | Path | Access |
| --- | --- | --- |
| POST | `/auth/register` | Public |
| POST | `/auth/login` | Public |
| GET / PATCH | `/auth/me` | Authenticated |
| POST | `/auth/change-password` | Authenticated |
| GET | `/admin/users` | Admin |
| GET / PATCH | `/admin/users/{user_id}` | Admin |

Registration example (synthetic values; use a new password):

```json
{
  "full_name": "Demo User",
  "email": "demo@example.com",
  "password": "REPLACE_WITH_A_TEST_PASSWORD",
  "mobility_profile": "wheelchair"
}
```

For the OAuth2 login form, use the email address as `username` and the account password as `password`. See the running Swagger schema for the accepted content type.

## Map data

| Method | Path | Access |
| --- | --- | --- |
| GET | `/areas`, `/buildings`, `/floors`, `/nodes`, `/edges` | Guest |
| GET | `/areas/{area_id}`, `/buildings/{building_id}`, `/floors/{floor_id}`, `/nodes/{node_id}`, `/edges/{edge_id}` | Guest |
| POST | `/areas`, `/buildings`, `/floors`, `/nodes`, `/edges` | Admin |
| PATCH / DELETE | Individual area, building, floor, node or edge endpoint | Admin |

DELETE uses deactivation rather than physical deletion in the map management implementation. Example list filters: `/nodes?area_id=3`, `/edges?node_id=15`, `/floors?building_id=1`. IDs are database-specific; retrieve them from the target environment rather than hardcoding them into the application.

## Navigation

| Method | Path | Access |
| --- | --- | --- |
| POST | `/routes/calculate` | Guest |
| POST | `/navigation/nearest-node` | Guest |
| POST | `/navigation/calculate-route` | Guest |

Node-based route request (illustrative IDs):

```json
{
  "start_node_id": 15,
  "end_node_id": 17,
  "profile": "wheelchair",
  "preferences": {
    "avoid_stairs": true,
    "max_slope": 5,
    "min_width": 1.2,
    "avoid_rough_surfaces": true,
    "avoid_steep_slopes": true
  }
}
```

GPS nearest-node request:

```json
{
  "area_id": 3,
  "latitude": 35.3200,
  "longitude": 33.3000,
  "profile": "standard",
  "max_distance": 100
}
```

GPS-based route request:

```json
{
  "area_id": 3,
  "start_latitude": 35.3200,
  "start_longitude": 33.3000,
  "end_latitude": 35.3204,
  "end_longitude": 33.3000,
  "profile": "standard",
  "max_distance": 100
}
```

These coordinates and IDs are synthetic examples, not real navigation instructions. The route response contains node IDs, locations, steps, total distance, total cost, profile, preferences and warnings. GPS route responses also contain the snapped start and end nodes. The route can be unavailable if no suitable connected path exists. GPS snapping does not verify travel between the GPS point and the snapped node.

## Community reports

| Method | Path | Access |
| --- | --- | --- |
| POST | `/reports` | Authenticated |
| GET | `/reports/me` | Authenticated; own reports |
| GET | `/reports/me/{report_id}` | Authenticated; own report |
| GET | `/reports/public?area_id=3` | Guest; active approved obstacles |
| GET | `/admin/reports` | Admin |
| GET / PATCH | `/admin/reports/{report_id}` | Admin |
| GET | `/admin/reports/{report_id}/suggested-edges` | Admin |

Create a report:

```json
{
  "area_id": 3,
  "report_type": "road_damage",
  "description": "The walkway surface is damaged near the entrance.",
  "latitude": 35.3201,
  "longitude": 33.3000
}
```

An edge ID or a complete GPS coordinate pair is required. The server assigns the user ID and pending status. An admin must assign a valid edge before approving an obstacle. Suggested edges are candidates, not automatic approvals.

Example admin approval with profile-specific closure:

```json
{
  "status": "approved",
  "edge_id": 15,
  "review_note": "Synthetic test: unsuitable for wheelchair users.",
  "routing_impact": {
    "impact_type": "profile_block",
    "affected_profiles": ["wheelchair"]
  }
}
```

`road_damage` and `temporary_obstacle` may use partial effects. Other obstacle types require a full closure. `cost_penalty` requires affected profiles and a multiplier greater than 1 and at most 10. For overlapping reports, closures override penalties and the largest applicable multiplier is used. Default obstacle expiry is 72 hours when not explicitly provided; supplied expiry must be a future timezone-aware timestamp. Status transitions are `pending → approved/rejected` and `approved → resolved`. An admin cannot review their own report. Public report responses omit private user and review details.

## Errors and limits

| HTTP code | Meaning |
| --- | --- |
| 200 / 201 | Successful read/update or creation |
| 400 | Invalid business rule or state |
| 401 | Missing or invalid authentication |
| 403 | Insufficient permissions |
| 404 | Resource or suitable route not found |
| 409 | Conflict, e.g. invalid report transition |
| 422 | Request schema validation failed |
| 429 | Rate limit exceeded; observe `Retry-After` |

Prototype IP-based limits per minute: login 10, registration 5, report creation 10, node/GPS route calculation 60 shared, nearest-node 120. Limits are in-memory and per process. They reset on restart and do not provide distributed protection. Client applications should handle errors without exposing private data.
