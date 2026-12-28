# FIU 45 – Profile-based route estimates

## What users see

On Campus, select two manual points, select a mobility profile and press **Compare estimated routes**. Read the warning and choose **Show estimates**. The amber line is a planning example. Switching options redraws it. Editing, changing profile, changing preferences or refreshing obstacles clears the result. The profile changes ranking only after a new request. No GPS, route tracking or turn instructions are offered for an estimate.

The normal route button still calls the original API. It may return no suitable route when the data is incomplete. This never triggers a fallback. The separate FIU 44 terrain chart still uses its dated snapshot without live reports.

## Reproducible example

Use Car park · northwest corner → Car park · south bend middle. In the FIU test network with no reports or custom preferences, Standard ranks the 64.31 m path first. Wheelchair ranks the 66.19 m path first. Comparing these paths under Wheelchair gives the following values.

| Length | Slope points | Surface points | Report points | Score | Largest absolute section average |
| --- | --- | --- | --- | --- | --- |
| 66.19 m | 4.46 | 8.36 | 0 | 79.01 | 2.49% |
| 64.31 m | 5.94 | 12.86 | 0 | 83.11 | 3.05% |

Totals are calculated before display rounding. A different pair, FIU front · west corner → Car park · west bend, gives the same 94.72 m first path for both profiles. A longer path can have a lower net grade solely because the same height difference is divided by more metres. Individual sections still matter. A route with a lower total score may include a steeper short section. Inspect both values.

## Technical behaviour

POST /routes/estimated requires start_node_id, end_node_id and acknowledge_unverified set to the boolean true. It accepts profile and preferences from the route form. The server returns mode estimated, access_verified false, profile and options. The UI rejects a missing or inconsistent safety label. Requests are guest-accessible and use the existing route limiter. They contain selected point IDs and filters. No live position is needed.

Only active, matched, outdoor walkway links in a single active area are included. The algorithm checks the FIU 44 coordinates to within 0.000001° per axis, topology, direction and a 0.05 m length tolerance. These values are consistency checks on stored data. They provide no survey accuracy. Ambiguous parallel links, changed geometry, steps, profile conflicts, approved closures and unavailable links are excluded. An explicit minimum width requires a known width. When no explicit minimum is set, unknown widths and unconfirmed wheelchair access can appear in this opt-in study only. Each path carries counts of these gaps. Recorded wheelchair exclusions are respected for Wheelchair. Check ramps, kerbs, clearances and pedestrian access separately.

Slope is the absolute stored percent when present, otherwise 100 × absolute model height difference / length. Both directions use the magnitude. The planner uses the existing profile limits and user filters. Each segment receives distance points equal to metres. When avoiding steep slopes, the added grade points equal length × weight × grade². The prototype weights are 2/64 for Wheelchair, 1/100 for Crutches and 1/64 for Limited mobility. Standard defaults to distance and uses 1/100 if avoiding slopes is enabled. When avoiding rough surfaces, add 50% of length for rough material or 20% for unknown material. Apply the existing approved edge penalty multiplier after adding those points. Closures override penalties. Dijkstra minimises the sum, with distinct alternatives calculated on the same graph. These weights are illustrative design choices. They require user research and validation. Scores have no physical unit.

The estimate uses live eligible reports at request time. The FIU road mesh is dated 28 December 2026. See frontend/docs/FIU_44_Terrain.md for the model assumptions. Short sections under 30 m are particularly uncertain. Model averages may hide local gradients. No accessibility guarantee, surveyed width, kerb height or navigation advice can be inferred. Source geometry © OpenStreetMap contributors, ODbL, https://www.openstreetmap.org/copyright and the project archiMap export.

## Release

Run backend unit tests and Flutter analysis and tests. Deploy the updated API before testing remote estimates or publishing the Flutter release. The existing API routes, auth, schema and production data are unchanged. The Netlify build targets area 1 and the project Render URL. The installer supports an optional --check-live after backend deployment. It reads public nodes and requests only two public estimates. No login or writes. Changes to the graph, reports or preferences may change results.

If the new endpoint is missing, the app shows that estimates are unavailable. A normal strict route request never becomes an estimated path. To roll back, restore the previous web release first and revert the API change after client rollback. No data migration is required.
