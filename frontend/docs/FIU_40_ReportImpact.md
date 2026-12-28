# FIU 40 | Reviewing obstacles

## Practice for a demonstration

Sign in as an administrator. Choose **Account → Admin dashboard → Try report demo**. Loading the real dashboard needs the API. The practice page runs entirely on the device. It does not post reports, change dashboard counts or use GPS. The sketch and routing costs are fictional.

1. Select **Submit sample report**. The sample is pending and the direct path is still available.
2. Choose **Approve → Block selected profiles → Wheelchair → Demo Approve**.
3. Switch between Wheelchair and Standard. The first uses the detour. The second keeps the direct path.
4. Select **Resolve → Demo Resolve**. Both can use the direct path again.
5. Start over or close the page to discard the sample. Try Reject to keep the direct path.

The example compares a direct path costing 40 with a detour costing 70. A multiplier of 1.5 raises the direct cost to 60. A multiplier of 2 raises it to 80. No distances, travel times or field observations are implied.

## Real reports

- Submit a real observation from Reports with the correct connecting segment. A different user with administrator access can review it. Do not approve a synthetic report on the live server.
- Check the physical obstacle and segment before publishing. Use the review note for the decision, without personal information. Reviewers can reject inaccurate or unverified reports.
- For road damage and temporary obstacles, choose a full block, a block for selected mobility profiles or a higher cost for selected profiles. Cost changes can influence route choice without forcing a detour. Existing accessibility rules and other reports still apply.
- Other obstacle types keep the server's full-block rule. The default obstacle expiry is 72 hours. Resolve a verified removal promptly. Recalculate the route to see the current effect.
- The app offers only rejection for pending descriptions starting with “DEMO TEST -”. This is a UI precaution, not a backend guarantee. A rejected report remains in historical counts.
- The status filters apply to the existing review window of up to 100 reports. Dashboard totals cover the entire area. Resolved and rejected reports have separate filter chips.

## Local verification

From frontend, run `flutter analyze`, `flutter test test/fiu_report_impact_test.dart`, and `flutter test`. This update uses the existing API. No database migration or backend redeployment is required.
