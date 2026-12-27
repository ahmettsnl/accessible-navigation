# FIU 39 | Admin dashboard

Sign in with an enabled administrator account and choose **Account → Admin dashboard**. The dashboard reads the configured campus area. Refresh for a new snapshot. **Review reports** opens the existing moderation screen, which loads up to 100 reports. Its filters may show fewer entries than the summary.

## Counting rules

- Accounts cover the whole system. Enabled means allowed to sign in. This does not measure online activity. Administrators are included in account totals and may be disabled.
- Reports cover the selected active area. The dashboard counts all matching rows, including older reports. Reviewed means approved, resolved or rejected. The percentage is hidden for zero reports.
- Expired approvals are a subset of approved reports. These historical counts do not indicate how many barriers currently affect routing.
- New accounts and reports use a rolling seven-day UTC window. The update time is displayed in local time.

## Access and deployment

Both read-only endpoints require an active administrator. Requests use the existing session token. The app uses HTTPS or local loopback. Deploy the backend before testing the hosted version. The database schema stays unchanged.

- GET /admin/dashboard?area_id=<configured area ID>
- GET /admin/dashboard/accounts?state=all&limit=10

The directory opens on request and shows only the account ID, name, role and enabled status. It does not include contact details, disability information, locations or navigation history. Use test accounts for screenshots.

## Quick checks

1. Open Account as a guest and as a standard user. The shortcut should be hidden.
2. As an administrator, refresh the summary. Compare counts with the same campus and check empty areas.
3. Choose Browse accounts. Change the filter and check the first page. With more than ten accounts, try Next and Previous.
4. Choose Review reports. Return via Account to get a fresh snapshot after a review.
5. On an expired or revoked session, the next dashboard request should return to sign-in. On a network error choose Retry.
