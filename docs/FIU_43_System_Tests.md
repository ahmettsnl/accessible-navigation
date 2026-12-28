# FIU 43 | Route and report integration tests

## Run locally

Activate the backend virtual environment. Run the commands from the backend directory.

```powershell
python -m unittest discover -s tests -p "test_system43.py" -v
python -m unittest discover -s tests -v
```

The first command runs nine new tests. The second includes them in the full suite.
The new tests use FastAPI TestClient and a fresh in-memory SQLite database for each test.
They use the real profile, report, admin and routing code. They do not contact Render,
send notifications, use device GPS or need a running PostgreSQL server.

## Expected results on the fictional graph

| Scenario | What the test checks |
| --- | --- |
| Two logins | Saved details survive a second login. A different user has no access. Clearing the profile removes the data. |
| Review | A pending obstacle is private. After approval only Wheelchair takes the detour in both directions. Resolution restores the direct route. |
| Triple cost | Wheelchair gets the 70 m detour. The 40 m path still measures 40 m and now costs 120. The shortest option includes a warning. |
| Smaller penalty | A 1.5 multiplier changes the cost to 60. Crutches stays on the direct path and gets a warning. Wheelchair gets no warning. |
| Rejection | A rejected report stays private and cannot be approved later. |
| Expiry | An expired block no longer affects the route. The dashboard still counts it in history. |
| Full closure | Blocking both paths leaves no route. Resolving the second block opens the detour. |
| Missing data | Standard can use the sample path. The other three profiles have no route when all widths, slopes and wheelchair access values are missing. |
| Permissions | Guests cannot read personal reports. Regular users cannot approve them. Administrators cannot approve their own reports. |

## Web demonstration

In Campus select FIU front · west corner and Car park · west bend. With Standard, the observed
pilot result was 94.72 m on 28 December 2026. The other three default profiles returned
"No suitable route found". All 20 active connections in the observed pilot lacked width,
slope and wheelchair access data. A missing measurement does not prove that a path is blocked.

In Admin dashboard, open Try report demo. Submit the sample, approve a Wheelchair-only
block, switch to Standard, then resolve the sample. This screen uses fictional costs.
Never publish a practice obstacle in the live moderation queue.

The tests cover application behaviour. They cannot confirm physical access or validate
PostgreSQL migrations and real GPS behaviour. Survey the paths before any live navigation.
