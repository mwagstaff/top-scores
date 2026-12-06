# Kick-off updates

The API adds an optional `kickoff_update` to fixture lists, match details and batch states. BSD remains authoritative for match status. A report cannot mark a match postponed, change the scheduled fixture, start a clock or trigger a notification.

The API process checks its fixture projection every 30 seconds. It looks for explicit delays, postponements and fixtures at least 15 minutes overdue without evidence of play. Automatic discovery runs from 24 hours before scheduled kick-off until six hours afterwards. It checks eligible fixtures every two minutes, outside the request path.

Sources include BSD commentary, the latest 200 match and team social items per feed, BBC Sport, Sky Sports and Sky News RSS. Official coverage includes recognised competition and club accounts, the Premier League news index and Manchester United’s structured news index. Website coverage varies by club. The matcher requires a fixture link or matching team names, a recent report and explicit wording. It does not infer causes from weather, images or unrelated mentions. Coverage is best effort.

The API chooses the reason and revised time independently, preferring official sources and then newer reports. Automatic times require an explicit later UK time on the same match day. Use an override for a rearrangement on another date. Clients display dates in local time. A separate `time_source` credits a different publisher. Commentary without a publication timestamp is labelled with the check time.

Mongo stores automatic reports in `bsd_kickoff_updates` and overrides in `bsd_kickoff_overrides`. The API serves these from memory. An unmatched automatic report expires after 15 minutes. Reports follow the same fixture ID at either the original or the explicitly reported revised kick-off, since the list and detail feeds can switch at different times. They disappear once play starts. On the web, an omitted update can retain a matching report across partial refreshes. An explicit null clears it. If no reliable report is available, the pill appears alone.

## Manual correction

1. Set a strong secret in `KICKOFF_UPDATE_ADMIN_TOKEN` for each API process and restart through normal deployment. Automatic discovery works without this secret. Writes are disabled when it is absent.
2. Open the fixture from Admin → Fixtures, or visit `/admin/results/<match ID>`. Expand **Override automatic reporting**.
3. Enter the reason or revised time, source name, HTTPS link and publication time. Dates use the browser’s local time. Supply the token and save. The override replaces the complete automatic report.
4. **Clear override** restores automatic reporting. Other API workers pick up changes on their next refresh.

The write endpoint is `PUT /api/v1/admin/results/<match ID>/kickoff-update` with bearer authentication. Send a JSON object containing `update`, or set `update` to null to clear it. Never put the token in a URL.
