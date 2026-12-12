# Live Activity Troubleshooting

This document is a focused runbook for debugging server-driven Live Activity issues in Top Scores.

## Quick Summary

- `POST /api/v1/live-activity/reconcile` forces a reconcile for one device.
- `POST /api/v1/live-activity/reconcile-all` forces a reconcile for all known devices.
- `GET /api/v1/live-activity/test/state?userDeviceToken=...` is the main inspection endpoint.

If the server preview is correct but the activity on-device does not update, the next question is whether the server actually sent a push and whether APNS accepted it.

## Key Endpoints

### Inspect one device

```bash
curl "https://api.skynolimit.dev/top-scores/api/v1/live-activity/test/state?userDeviceToken=DEVICE_TOKEN"
```

Important fields:

- `serverPresentation`
- `serverPresentation.debug.contentState`
- `liveActivity`
- `liveActivityDispatchDebug.recentPushes`
- `liveActivityDispatchDebug.recentDecisions`

### Missing card after an eight-hour renewal

Check recent decisions for `unconfirmed_renewal_wait`. Apple accepted a
replacement start, but the server has no confirmed replacement token. The
decision includes the acceptance time, elapsed seconds and 12-hour limit.

A later phone report naming the original activity and explicitly reporting
zero active activities releases this hold. The monitor can then start once,
subject to normal scheduling and dismissal rules. Expiry alone, an unknown
count or a different activity ID leaves duplicate protection in place.

Verify recovery with a successful start, a new activity ID and update token,
then a successful update. Confirm visibility separately on the Lock Screen.

### Recover a visible activity with no update token

If the monitor records `activity_token_wait`, compare the last dispatch with the
Lock Screen. A push-to-start token cannot update a card that already exists.

Open Top Scores with the card still visible. After two minutes without an update
token, foreground reconciliation requests replacement only when the phone
reports the same single activity ID. The monitor reserves starts per device for
30 seconds to keep a simultaneous remote start from racing the phone. The longer
duplicate suppression window still applies to unattended remote starts.

The updated app also refreshes stale content during eligible iOS background
refreshes. iOS controls their timing. Verify recovery by checking for a saved
activity token, a subsequent successful update push, and fresh scores on the
phone. A successful start push alone cannot confirm recovery.

### Trace registration on Sky

Filter the API log for `Live Activity registration` and the device prefix.
The app reports `waiting_for_token`, `observer_restarted`, `token_available`,
`registered` and `registration_failed` as applicable. Reports are asynchronous
and may arrive out of order. Confirm acceptance with the server's
`activity-token saved` entry for the same activity ID. The registration
diagnostics endpoint accepts only predefined stages and optional activity UUIDs.
Redis stores them in the bounded Live Activity history as `client_registration`.

While active, the app checks registration after 5 seconds, again 15 seconds
later and then every 30 seconds. It renews a missing token observation and
uploads a newly available token. A failed foreground refresh gets one retry
with the latest activity IDs. Look for `refresh_timeout`, `refresh_retry` and
`refresh_failed`. A normal end removes the current token, so check the history
before interpreting an empty token after the evening cutoff.

### Force one device

```bash
curl -X POST "https://api.skynolimit.dev/top-scores/api/v1/live-activity/reconcile?force=true" \
  -H "Content-Type: application/json" \
  -d '{"userDeviceToken":"DEVICE_TOKEN"}'
```

### Force all devices

```bash
curl -X POST "https://api.skynolimit.dev/top-scores/api/v1/live-activity/reconcile-all"
```

Useful flags:

- `force=true|false`
- `allowEnd=true|false`
- JSON body `{"trigger":"manual_reconcile_all"}` or another operator label

## What `ExpiredToken` Means

Example server log:

```text
[APNS] Failed Live Activity push (sandbox, event=update): ExpiredToken
```

This means APNS rejected the stored Live Activity push token for that activity instance. The server may still report the evaluation itself as successful, because the evaluation ran and attempted dispatch, but APNS rejected the actual push.

Common causes:

- development/sandbox activity token became stale after reinstalling or redeploying the app
- the device started a newer activity and the stored `currentActivityPushToken` is no longer current
- the activity ended or was replaced, but the server still has the older token
- test devices running debug builds rotated to a fresh sandbox token after app changes

In practice, this is much more common on debug/sandbox devices than on stable production devices.

## Important Caveat About `reconcile-all`

`reconcile-all` only forces evaluation and push attempts. It cannot recover an expired APNS activity token.

If the stored token is stale:

1. the server builds the correct payload
2. the server attempts the push
3. APNS rejects it with `ExpiredToken`
4. the activity does not update

The fix is not another server reconcile. The fix is to get the device to register a fresh activity token.

## Development / Sandbox Recovery

If a debug device shows `ExpiredToken`:

1. Foreground the app so it can sync fresh Live Activity state.
2. If that does not help, restart the Live Activity from the app flow.
3. If that still does not help, reinstall or redeploy the app so the device re-registers tokens.
4. Then call `reconcile` or `reconcile-all` again.

Expected behavior:

- after reinstall/redeploy, the device should upload a new `currentActivityPushToken`
- subsequent update pushes should stop failing with `ExpiredToken`

## Production Expectations

For production devices, `reconcile-all` should work as long as:

- the device has an active Live Activity
- the server has the current activity push token
- APNS accepts the push

If a production device does not update:

1. inspect `test/state`
2. confirm `serverPresentation.debug.contentState` is correct
3. inspect `liveActivityDispatchDebug.recentPushes`
4. look for:
   - `status: "success"` with the expected payload
   - or a concrete APNS failure such as `ExpiredToken`

## Reading `test/state`

### Case 1: server selection is wrong

Symptoms:

- `serverPresentation.matches` is wrong
- `serverPresentation.debug.filteredCanonicalMatches` is wrong

This is a feed/selection/dedupe issue on the server before dispatch.

### Case 2: server selection is right, push never sent

Symptoms:

- `serverPresentation.debug.contentState` is correct
- `liveActivityDispatchDebug.recentPushes` has no new update push

This is an evaluation/skip-path problem.

### Case 3: push sent, APNS rejected

Symptoms:

- `recentPushes` includes an `update`
- push has an error like `ExpiredToken`

This is a stale token problem, not a payload-selection problem.

### Case 4: push sent and accepted, UI still wrong

Symptoms:

- `recentPushes` shows `status: "success"`
- payload content is correct
- device UI still shows old content

This is likely client-side or widget-side state retention.

## Current Server Behavior To Remember

Live Activity fixture selection is not BBC-only.

The Live Activity path still reads operational fallback datasets:

- `merged_matches`
- `bbc_range_matches`
- `recent_matches`

Those datasets can still contain LiveFootballOnTV-derived fixture rows. BBC-backed canonical matches should win, but fallback rows may still appear in Redis and can still affect troubleshooting if dedupe regresses.

## Recommended Operator Workflow

For one broken device:

1. Call `test/state`
2. Verify `serverPresentation.debug.contentState`
3. Call `reconcile?force=true`
4. Reload `test/state`
5. Inspect `recentPushes`

For broad production recovery:

1. Deploy server fix
2. Call `reconcile-all`
3. Inspect logs for APNS failures
4. Spot-check affected devices with `test/state`

## Known Good Signal

When the server side is healthy, you should see all of the following:

- `serverPresentation.matches` contains the expected fixtures
- `serverPresentation.debug.contentState.matches` contains the expected fixtures
- `liveActivityDispatchDebug.recentPushes` shows a recent `update`
- that push has `status: "success"`
- APNS logs do not show `ExpiredToken`
