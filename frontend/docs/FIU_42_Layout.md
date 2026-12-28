# FIU 42 | Profile and report demo

The navigation profile groups personal details, emergency contact and favourite destination. The report demo shows the decision beside the route and explains the result in words. Wide screens use two columns when at least 920 logical pixels are available inside the page padding and 16 px text scales to at most 21 px. Small screens and large text use one column. The graph uses example costs. No live moderation, account or GPS rules changed.

## Rehearsal

1. Use a test account and open Navigation profile. Edit a field, resize the browser and check the draft before saving. Avoid showing real contact details on a projector.
2. In Admin dashboard open the report demo. Submit a sample and approve a block only for Wheelchair. Check that Wheelchair takes the detour and Standard keeps the direct path. Resolve the sample.
3. Start over. Increase the route cost for Wheelchair by a factor of 3. The direct path now costs 120 and the detour costs 70. Switch to Standard and check that 40 wins. End the demo.
4. Repeat at phone width and increased text size. Check that you can reach all controls and that changing width does not discard a draft.

## Release

Run from frontend with the FIU 41 entry point and hosted area. Avoid publishing the source web directory.

```powershell
flutter analyze
flutter test
flutter build web --release --no-web-resources-cdn -t lib/fiu_account/main.dart --dart-define=API_URL=https://accessible-navigation-api.onrender.com --dart-define=AREA_ID=1
```

The release marker is 42. For manual deployment, upload the compiled build/web folder to the existing site. Use the FIU 42 installer with --check-live after publishing. This checks the release marker and public connectivity. Check login and layout separately.
