# FIU 46 | Offer a route estimate after a data gap

## How it works

Choose two campus points and a profile. **Calculate route** runs the normal search first. A successful search returns the usual route. If the search fails because access details are missing, a dialog offers a terrain estimate. **Cancel** or Back keeps the points. **Show estimated routes** sends one new request with the selected points, profile, preferences and explicit consent. The optional comparison shortcut is also available near the terrain preview.

The dialog applies only to manual FIU searches. It does not appear during GPS routing or tracking. An estimate has no directions or tracking. The terrain model can miss kerbs, ramps and short steep slopes. Field observations are still required. Never use this pilot for live navigation.

## API behaviour

A missing route still returns HTTP 404 and the same detail. The manual endpoint POST /routes/calculate adds the reason `incomplete_access_data` only when the eligible study network connects the points with missing access data and cannot connect them using only complete data. The check uses connectivity, without ranking paths or returning a route. It respects known conflicts, approved closures, one-way edges, model coverage and explicit user limits. No database migration is needed.

A generic 404, invalid point, server error, full closure or incompatible preference alone must never trigger the offer. A missing reason on older servers retains the old behaviour. The app ignores stale consent if the profile, search, report revision or session changes. POST /routes/estimated checks current closures again. It may return no result after the dialog opens.

## Release checklist

1. Run backend tests, Flutter analysis and Flutter tests. Check the Git diff.
2. Release the API first. Run the installer with `--check-live` from PowerShell. It only checks public pilot data and the two normal route requests. It does not accept a preview for a user.
3. Publish the FIU 46 web build, then check the release marker with `--check-web`. Launch the updated Android app with the same API and area 1.
4. On both devices, use the manual example below. Test the keyboard or Android Back, large text, profile changes and the warning label.
5. To roll back, restore the previous web build first. The previous app ignores the additional response field.

## Five-minute demonstration

- 0–1 min. Open Campus as a guest. Choose Car park · northwest corner and Car park · south bend middle. With the original pilot data, Standard returns 64.31 m.
- 1–2 min. Switch to Wheelchair. Press Calculate route, cancel the offer and show that the points remain selected. Repeat and accept. Compare the two paths on the map.
- 2–3 min. With default settings and no closures, the 66.19 m option scores 79.01 and the 64.31 m option scores 83.11 under Wheelchair. Explain distance, estimated slope and rough or unknown surface. These scores compare paths within one profile. Avoid presenting either path as accessible.
- 3–4 min. Use the indoor example Pastry Shop to CR 129. Explain the floor plan and any unverified connections.
- 4–5 min. Use the report demo to block a path for Wheelchair and resolve it. Show the practice SOS prompt if time permits. Use demo data only.

These distances and scores may change if the network, preferences or approved reports change.
