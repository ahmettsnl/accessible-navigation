# FIU 48 | Route comparison on mobile and web

## What changed

The estimate dialog names the active profile, highlights the planning warning and stays within 504 logical pixels on wide screens. It scrolls on short screens. Actions stack on narrow screens or with larger text. Cancel, Back and Escape leave the estimate request unconfirmed.

If the lowest-score path is longer than a separate shortest option, the panel compares their distance and score for this profile. A lower score reflects the model settings. It cannot confirm physical access. No backend logic, preferences, stored data or GPS behaviour changed.

## Checks before the demo

- In the FIU pilot, choose Car park · northwest corner and Car park · south bend middle.
- Try Standard first, then Wheelchair. Choose Calculate route. Cancel and verify that the original points remain. Reopen and choose Show estimated routes.
- With the original network, defaults and no closures, compare 66.19 m at 79.01 points with 64.31 m at 83.11 points. The longer path adds 1.88 m and scores 4.10 points lower. The slope and surface penalties are smaller for that path. Scores only compare paths within one profile.
- Tap the shortest option. Confirm the highlighted path and the score details change. Check that no GPS tracking is offered for an estimate.
- Repeat on a phone with enlarged text. Scroll to both buttons. On a desktop check Escape and read the width and slope warnings.

The previous FIU 46 backend is compatible. The web archive contains the FIU 48 frontend for area 1. Keep the last working build as a backup.
