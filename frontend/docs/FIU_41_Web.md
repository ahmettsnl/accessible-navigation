# FIU 41 | Browser release

Build from the `frontend` folder after the profile-based report update. The application entry point is the account shell. Area 1 is the hosted pilot. The local database has separate area IDs.

```powershell
flutter pub get
flutter analyze
flutter test
flutter build web --release --no-web-resources-cdn -t lib/fiu_account/main.dart --dart-define=API_URL=https://accessible-navigation-api.onrender.com --dart-define=AREA_ID=1
```

## Publishing

For a manual deploy, open the existing accessiblenavigation project on Netlify. Upload the contents of the compiled build/web folder via Deploys. The publish root must contain index.html, flutter_bootstrap.js, main.dart.js, canvaskit, assets, icons and _headers. The source folder frontend/web contains templates only. Publishing it directly leaves the app unable to start. If Netlify builds from Git, make sure that its build environment has Flutter and that the publish folder is frontend/build/web relative to the repository root.

Keep the Render origin allowlist restricted to trusted HTTPS origins including https://accessiblenavigation.netlify.app. A localhost preview may not be able to contact the production API. Do not disable browser security. Inspect the deployed app in a fresh tab.

## Browser checks

1. The loading screen should clear on the first Flutter frame. Confirm that Campus loads the FIU pilot. Test a manual route and open Indoors. The routes are unverified.
2. Test a wide window and a narrow one. Check navigation, scrolling, keyboard focus and browser zoom.
3. In a test account, open Navigation profile and cancel address selection without saving. Check that guest access still works after logout.
4. Open Route check and try the offline GPS demo. If testing device location, allow precise location only when desired. Hiding the tab should stop tracking. A desktop location may be too imprecise for routing.
5. In SOS, try copying the plain message. A copied location can persist on the system clipboard. Check that nothing sends automatically. External phone and messaging apps depend on the device.
6. Sign in as an administrator, open the dashboard and choose Try report demo. Simulate a wheelchair-only block and resolve it. Keep synthetic reports away from the live moderation queue.
7. To verify public assets and Render origin headers after publishing, run the FIU 41 installer with --check-live. This optional check uses only unauthenticated GET and OPTIONS requests. It does not log in or publish.
