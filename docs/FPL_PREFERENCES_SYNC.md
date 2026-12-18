# Login-free FPL preferences sync

First-time setup and **FPL team settings** (`/fpl/settings`) show a ten-minute QR code when the browser is disconnected. A connected browser offers **Unsync this browser**, which keeps its local preferences. Scan
it using the phone camera, open Top Scores, check the matching six-digit code
and tap **Connect this browser**. The website detects approval and imports the
app setup automatically, with no further browser confirmation. The app is the
source for the team ID. The website offers replace or merge (rivals/leagues)
before scanning.

A phone confirmation is intentional: opening an unsolicited link must not
silently grant another browser ongoing access. Pairing connects viewing preferences.
The optional pitch and [Scout](FPL_SCOUT.md) permission is separate and specific to one
browser, phone and manager. Neither permission allows transfers or FPL sign-in.

## Upcoming pitch

The signed-in app publishes saved picks during a full FPL refresh. The same
per-browser permission covers Scout and the pitch. Pull down in FPL after
changing the team or granting access. The browser reads the ordered team from
`GET /api/fpl-sync/pitch?manager=…` with its existing session cookie. This
response is never shared or embedded in public HTML. Snapshots expire after
six hours and grants after 30 days. The pitch also checks the gameweek and deadline.

Both clients keep the scoring team through the evening of the last fixture.
The default changes at 06:00 Europe/London the next day, or when new picks
are published after an earlier deadline. FPL supplies completion flags and
kick-off times, so the calendar day uses kick-off plus two hours and every
fixture assigned to the week must be finished or provisionally finished.
Rivals and shared links use published picks. Without a fresh authorised snapshot,
the website keeps the published team visible and offers sync instructions.

## Website-first pairing

`POST browser-pair` creates a pending request with two independent secrets:
- A scanner secret in the QR link's fragment, which can only inspect or approve
  the request. Approval also requires the app's existing sync credential.
- A browser-owner secret in a separate HttpOnly, Secure, SameSite=Strict cookie,
  which is required to claim the approved connection. The QR never contains it.

The phone inspects `browser-pair/inspect` then explicitly approves with
`browser-pair/approve`. The originating browser polls `browser-pair/status`
every two seconds while visible; this transaction attaches a distinct browser
credential and sets its HttpOnly cookie. Repeated scans/claims cannot create
extra devices, and lost responses can be recovered. Device revocation invalidates
the request, so polling cannot revive a revoked credential. Cancellation and
regeneration invalidate the old QR. Session storage lets a waiting browser resume
after refresh without copying its owner credential into JavaScript.

The link is `https://top-scores.skynolimit.dev/fpl/connect#pair=…`. Universal Links
are scoped to `/fpl/connect` by the app entitlement and
`/.well-known/apple-app-site-association` (app ID
`SJ8X4DLAN9.topscores.dev.skynolimit`). If Safari opens instead, the fallback page
provides **Open Top Scores**, using the existing `topscores` scheme. Both handlers
validate the origin/path/secret and reject unexpected parameters. GET requests
and link previews never approve or claim a connection.

The iOS scene delegate captures browsing activities and URL contexts, including
cold-start connection options. A memory-only inbox retains the request until
the SwiftUI scene is active, then selects FPL and presents the pairing sheet.
SwiftUI URL delivery feeds the same inbox. Diagnostic breadcrumbs record the
delivery path and validation result, never the URL or pairing secret.

This requires a newly signed app build with Associated Domains enabled in its
provisioning profile. A website deploy alone does not activate the link handler
in an already installed app. Camera-to-app Universal Link behaviour must also be
verified on a signed device after the app update; simulator URL tests are separate.

## Data and lifecycle

- Synced: manager entry ID, ordered rival entry IDs, ordered tracked league IDs
  and league display-name hints. Automatically discovered manager leagues still
  come from public FPL data. The app's separate order for automatically discovered
  leagues is not part of the tracked-league list.
- No FPL session, password, APNs token or raw existing device token is stored.
  With explicit pitch and Scout consent, a separate grant can hold the upcoming squad,
  captaincy, selling prices, bank, transfer details and chips. Grants last 30
  days. Snapshots expire after six hours. Changing manager clears grants and
  disconnecting a participating device removes its grants.
- Each device has an independent 256-bit credential. Web uses an HttpOnly,
  Secure, SameSite=Strict host-only cookie; iOS uses a device-only Keychain item.
  Device credentials and pairing secrets are stored as SHA-256 hashes. The six-digit matching code is a display-only check, never a credential.
- Pairing secrets travel in the URL fragment and POST body, never a query string.
  Preview does not approve a link. Completion is transactional. New QR codes
  invalidate previous requests for that browser; revoking the approving device
  invalidates its pending approvals. Pairing attempts are rate limited.
- Maximum 20 devices per connection, 100 rivals and 100 tracked leagues. Imports
  over the limit fail visibly rather than truncating data.
- Connections expire after 180 days of device inactivity; browser cookies last
  180 days and renew on successful website sync. Each website address has its own
  connection. Clearing browser cookies requires pairing again. Orphaned spaces and
  expired links/credentials are cleaned up hourly and on startup.

## Sync and conflicts

Clients retain local settings and the last sync baseline across restarts. Web
syncs after edits (600 ms debounce), every 15 seconds while visible and on
foreground/reconnection. The app syncs every 15 seconds while FPL is selected
and active. Offline edits remain local and retry. Neither surface promises
background sync while closed.

The server performs three-way merges against the supplied baseline: independent
additions/removals combine, changes to different settings combine, and conflicting
team changes or competing reorders return HTTP 409 with the current snapshot.
Clients preserve local choices until the user picks local or synced settings.
Edits made during a request remain pending for the next sync. Disconnecting
revokes the credential while preserving local preferences. Import-once revocation
of an old browser connection is part of the same transaction as redemption.

## Hosting

`web/fpl-sync.mjs` runs inside the existing website service; no sports API or
new process is needed. `better-sqlite3` is pinned to 12.9.0, which provides a prebuilt binary for production Node 20.
Local Node 26 builds it from source (npm emits an engine-range warning); the
focused sync tests verify that local build. Prefer Node 22 or 24 for development.

Default store: `$HOME/.local/share/top-scores-web/fpl-sync.sqlite`, outside the
deployment tree. Set `FPL_SYNC_DB` to override. Directory permissions are 0700
and database permissions 0600. SQLite WAL and transactions protect concurrent
updates and redemption. Browser requests allow the explicit public origins
`https://top-scores.com` and `https://top-scores.skynolimit.dev`, plus the configured
`TOP_SCORES_WEB_ORIGIN` for local deployments. QR links continue to use that
configured origin, which must be supported by the app's Universal Links.
TLS is terminated by the existing proxy.

Preserve this directory across deployment. For live backups use SQLite's backup
API (or stop the website before copying the database); do not copy only the main
database file while WAL writes are active. Loss of this store requires users to
pair again, but local FPL preferences remain intact. Existing operational backup
coverage for this new directory should be checked before promising recovery.

API prefix: `/api/fpl-sync`. Routes: `POST session`, authenticated `GET/PUT state`,
authenticated `POST pair`, `POST preview`, `POST redeem`, authenticated
`POST disconnect`. Native clients send `X-FPL-Client: ios` and a bearer token;
browser responses never expose device credentials to JavaScript. The original app-issued
pair/preview/redeem routes remain available for compatibility, but current UI uses
the website-first browser-pair routes described above. Responses are
no-store; no credentials or pairing request bodies are logged.

## Verification and release

Run `npm test`, `npm run check`, `npm run build` in `web`; run
`FantasyPreferenceSyncTests` with the Top Scores Xcode scheme. Browser checks
cover importing, both sync directions, existing settings, revocation and narrow
layouts. Website deployment does not distribute the iOS changes: ship an app
update separately. Do not install on physical devices without explicit consent.

## Top Scores accounts

The Account page and the iOS Profile screen offer Google and Apple. Use the same provider on each device. The provider's verified subject identifies the account. A new account takes its initial FPL setup from the device signing in. When an existing setup differs, the client offers a choice. Signing out revokes the current device and keeps its local settings. Account deletion requires a fresh sign-in and removes the shared space and its devices.

Competition selections, favourites, notification competition rules and shared display flags are stored alongside the account. Each client uploads changed fields, with local defaults used only for fields the server has never received. The website requests the app's competition, team and preset filters through the matches API. Active clients check every 15 seconds. On first sync, differing competition preferences require a choice between the device and account. Private pitch and Scout sharing defaults on for signed-in browsers and can be disabled in the iOS account screen. The phone publishes during FPL refreshes. QR-only browsers still require their own grant. FPL login credentials stay on the phone.

The website service reads the following settings from its environment or its ignored `.env.local` file. Environment variables take precedence.

| Setting | Value |
| --- | --- |
| TOP_SCORES_GOOGLE_ID | Web OAuth client ID from the dedicated Top Scores Google Cloud project |
| TOP_SCORES_GOOGLE_SECRET | That client's secret |
| TOP_SCORES_APPLE_ID | Services ID associated with the production Top Scores app |
| TOP_SCORES_APPLE_BUNDLE_ID | topscores.dev.skynolimit |
| TOP_SCORES_APPLE_TEAM | SJ8X4DLAN9 |
| TOP_SCORES_APPLE_KEY_ID | Identifier for the Sign in with Apple key |
| TOP_SCORES_APPLE_KEY_FILE | Absolute path to the protected Apple private key on the website host |

Register the Google redirect URL `https://top-scores.com/account/callback/google`. Register `top-scores.com` and `https://top-scores.com/account/callback/apple` with Apple. Both website origins return users to their starting origin. The iOS Google flow uses the system authentication browser. Apple on iOS uses native Sign in with Apple and validates the app bundle audience. Account deletion uses a fresh browser authorization, including Apple grant revocation. Pending authorizations last ten minutes and expire when the single website process restarts. The SQLite store and its backups now contain persistent accounts.
