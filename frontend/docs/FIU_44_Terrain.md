# FIU 44 – Campus terrain preview

Open **Campus → Explore terrain · Estimates**. Choose two pilot points, compare paths when available and swap the endpoints. The initial example runs from FIU front · west corner to Car park · west bend. Selecting new points here leaves the main planner untouched.

## What the numbers mean

- The dated snapshot contains 20 points and 20 bidirectional links. The display matches selected points by coordinates within 0.000001 degree on each axis. Missing, identical or unfamiliar endpoints open the labelled example.
- Path 1 is the shortest by stored length. The small graph has one cycle, so some pairs also have a second simple path. The preview follows all simple paths in this fixed snapshot and ignores current closures, preferences and reports.
- The height graph connects model points at their cumulative distance. Its vertical scale is exaggerated. Net grade (%) = 100 × (end elevation − start elevation) / horizontal path length. Positive is uphill. Reverse direction changes the sign. Both paths can have the same net rise but different lengths and local gradients.
- Values are rounded for display after calculation. Two decimals help explain arithmetic and convey no survey accuracy. A low average can hide a steep ramp or a step. Short sections under 30 m are flagged as a precaution. The precise resolution at FIU is unknown. archiMap describes a common 30 m terrain source and finer sources where available. The contour interval is independent of the underlying resolution.
- All profiles see the same geometry. The profile name provides context only. No section is certified accessible. Road width does not establish pedestrian clearance. Kerb heights, ramp access, traffic separation, surface details and actual longitudinal or cross slopes require independent checks.
- This local preview never requests a position, contacts an API, saves a route or modifies routing rules. It cannot start live tracking. Leave width, slope and wheelchair accessibility unchanged in production.

## Source and alignment

The source was archiMap_20261228_2051_3d.3dm, a 400 m square export from 28 December 2026. SHA-256 fingerprint:

    2eea749024b9e276d0f1635d3e517d5ebcdcf261050ececa12b96aeadd5fae5e

The original model is not included. Model units are millimetres. Convert to metres. Fit independent scale and translation on longitude and latitude using the seven distinct campus polygon vertices (OSM way 1266800351) and the 2D Land_use_OSM_Facility layer. Check the four FIU building corners (way 483051946). The largest building residual is under 0.15 m in model coordinates. Both sources may share geometry, so agreement does not establish real-world accuracy.

Interpolate Z on the containing triangle in the 3D Road layer, avoiding roofs, decorative features and the model base. A second fit using the building corners changed all 20 estimated heights by less than 0.005 m. Interpolation found road geometry at all 101 sampled positions per section. This checks model coverage only. The CSV reports individual section changes in the stored direction. IDs refer to this snapshot only.

## Reproduction

Run the supplied installer with --check-model followed by the original 3DM path from the project root to recalculate all heights. This optional step uses numpy and rhino3dm in a separate Python environment. The app and normal installer require neither. Run flutter analyze and flutter test in the frontend folder. To check manually, inspect the shorter example path (94.72 m, +1.07 m, +1.12%), swap points, compare the other path, then return to the campus planner.

## Credits

- Project FIU pilot network, © OpenStreetMap contributors, ODbL 1.0. https://www.openstreetmap.org/copyright
- archiMap 3D site model and terrain documentation. https://archimap.masslabs-archi.com/3d-site-model and https://archimap.masslabs-archi.com/contour-map
