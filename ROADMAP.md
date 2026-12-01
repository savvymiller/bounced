# Roadmap

## Done

- Flutter app shell (DI, routing, theming)
- Door screen: camera live the instant it opens, no button — scan →
  outcome overlays the still-live feed → attendant allows or refuses →
  scanning resumes automatically for the next patron
- `Pdf417Rail`: barcode-scan verification rail, replacing the never-built
  Apple Wallet rail (no Apple entitlement needed). Consumes detections
  from a `MobileScannerController` the door screen renders and owns, so
  the camera never starts/stops on its own — `VerificationRail`'s
  one-Future-in/one-Future-out contract stayed untouched through that
  rework.
- Demo AWS backend: API Gateway + Lambda + DynamoDB, deployed to `dev`
- Repo cleanup + doc simplification
- Fixed the barcode scanner issuer bug: a real card thought to be from
  Illinois came back `unsupportedIssuer` — turned out to actually be an
  Indiana-issued ID (IIN `636037`), which simply wasn't in the curated
  table yet (not a wrong mapping, a missing one). Diagnosed with a
  temporary debug log of the raw scanned payload, added `'636037': 'IN'`
  to `supportedIins`, then removed the debug log again (it would otherwise
  print barcode PII — name, address, DL number — to the device log on
  every future unsupported scan).
- Expanded `supportedIins` to all 50 states + DC + US territories, sourced
  from AAMVA's published IIN table rather than guessed. Canadian/Mexican
  issuers are now recognized-but-unsupported (`knownUnsupportedIins`)
  instead of wholly unknown.
- Connected the frontend to the live API: `lib/api/tapid_api_client.dart`
  POSTs every captured decision to `POST /v1/events`. Provider-injected the
  same way `VerificationRail` is (`app_shell.dart`/`main.dart`), nullable —
  the app runs scan-only if no backend `--dart-define`s are supplied.
  Fire-and-forget from `door_screen.dart`'s `_captureDecision`: a failure
  is logged via `AppLogger`, never blocks or surfaces in the UI. Every
  event uses a fixed placeholder `shiftId` (`sft_demo`) since there's no
  shift-claim UI yet.
- Replaced the shared static bearer token with real per-user Cognito auth.
  `infra/terraform/modules/auth` adds a User Pool (no-secret app client,
  `USER_PASSWORD_AUTH`) and a `custom:venueId` attribute per user.
  `POST /v1/shifts` and `POST /v1/events` require a valid Cognito JWT,
  checked by API Gateway before the Lambda ever runs; `venueId` is derived
  from the signed-in user's own token, never from the request body. The
  client got a real sign-in screen (`lib/screens/auth/sign_in_screen.dart`,
  backed by `lib/api/cognito_auth_client.dart` — a raw HTTP call to
  Cognito's public endpoint, no AWS SDK needed) and the door screen is
  gated behind it, but only when Cognito is configured for the build —
  otherwise the app has no sign-in route at all and runs exactly as it did
  before auth existed.
- Manager dashboard — built, but deliberately *not* as a manager-only
  screen. Extracted sex/age-band/home-city/home-state from the AAMVA
  barcode payload, stored them per event, added `GET /v1/summary` (an
  aggregation endpoint keyed on the caller's own `venueId`, same
  safe-by-construction pattern as the write routes), and a
  `lib/screens/dashboard/dashboard_screen.dart` reachable from a
  bar-chart icon on the door screen. No role/group checks anywhere — the
  `scanner`/`manager` Cognito groups from the auth work above were
  deliberately left as unused scaffolding rather than wired up; any
  signed-in user sees their own venue's data, nothing more. This reopens
  the project's original zero-retention stance on purpose — see the
  commit history around this work for the tradeoff.
- Persisted sessions / refresh-token handling: `lib/api/auth_session.dart`
  now persists the Cognito refresh token (`lib/api/token_store.dart`, via
  `flutter_secure_storage`) and silently restores a session at launch by
  minting a fresh ID token, rather than trusting a stored one. A splash
  screen covers the brief restore window. Caught and fixed a real bug
  during this work: the splash hung forever on a physical device even
  though the restore logic completed correctly — go_router doesn't
  reliably rebuild a route's `builder` output on a `refreshListenable`
  tick that doesn't change the matched location, so the gate had to move
  out of the router entirely (a `ListenableBuilder` in `AppShell` now
  wraps the whole router instead).
- Self-service account creation: `lib/screens/auth/create_account_screen.dart`
  — email/password/venue-name sign-up, then the confirmation code Cognito
  emails. The venue name is slugified into `custom:venueId`
  (`lib/api/venue_slug.dart`) rather than asking for an ID directly, so two
  signups with the identical venue name land in the same venue. Required a
  small Terraform change (`auto_verified_attributes = ["email"]`) so
  Cognito has something to check the emailed code against.
  Cognito's forced-password-change challenge still isn't implemented
  client-side, but no longer matters for this flow — it only affects
  admin-created users now.
- Account screen: `lib/screens/auth/account_screen.dart`, reachable from
  an account-circle icon on the door screen — just a sign-out button for
  now, but it's the first place in the UI you can actually sign out from.
- Rebrand from TapID/"Verifier App" to Bounced: display name, camera
  permission copy, in-app title, a violet Material 3 theme replacing the
  generic default-Flutter-starter indigo, and a generated home-screen app
  icon (`flutter_launcher_icons`, source at `assets/icon/app_icon.png`).
  Scoped to display-level strings only — the `verifier_app` Dart package,
  `CFBundleName`, and `TapidApiClient` are untouched by choice.

## Next

Nothing specifically planned — the core demo loop (sign up or sign in →
scan → decide → report, with persisted sessions and a per-venue dashboard)
is complete end to end. See Stretch below for ideas if picked back up.

## Stretch (not currently planned)

- Shift-claim screen (PIN entry) wired to the existing `POST /v1/shifts`
- Offline queue if the network drops mid-demo
- "Resend confirmation code" on the create-account screen
- Cognito's forced-password-change challenge, for the admin-created-user
  path that still needs it
