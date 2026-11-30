# Roadmap

## Done

- Flutter app shell (DI, routing, theming)
- Door screen (mock-backed)
- `Pdf417Rail`: barcode-scan verification rail, replacing the never-built
  Apple Wallet rail (no Apple entitlement needed)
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
  `USER_PASSWORD_AUTH`), a `custom:venueId` attribute per user, and
  `scanner`/`manager` groups — scaffolding for a future multi-venue manager
  dashboard, not enforced anywhere yet. `POST /v1/shifts` and
  `POST /v1/events` now require a valid Cognito JWT, checked by API
  Gateway before the Lambda ever runs; `venueId` is derived from the
  signed-in user's own token, never from the request body. The client got
  a real sign-in screen (`lib/screens/auth/sign_in_screen.dart`, backed by
  `lib/api/cognito_auth_client.dart` — a raw HTTP call to Cognito's public
  endpoint, no AWS SDK needed) and the door screen is gated behind it, but
  only when Cognito is configured for the build — otherwise the app has no
  sign-in route at all and runs exactly as it did before auth existed.

## Next

Nothing specifically planned — the core demo loop (sign in → scan → decide
→ report) is complete end to end, now with real per-user auth instead of a
shared secret. See Stretch below for ideas if picked back up — several of
these build directly on the `scanner`/`manager` groups and `custom:venueId`
attribute already in place.

## Stretch (not currently planned)

- The manager dashboard itself: a gated screen (behind the `manager`
  group) showing patron demographics per venue per night. Would need
  extracting a couple more AAMVA fields (sex, home zip/city/state — both
  already present in the raw barcode payload, just not parsed today) and
  a new aggregation endpoint. Deliberately not started — see the
  conversation that led here for the retention/privacy tradeoff this
  reopens before building it.
- Shift-claim screen (PIN entry) wired to the existing `POST /v1/shifts`
- Offline queue if the network drops mid-demo
- Persisted sessions / refresh-token handling, so signing in survives an
  app restart
- Cognito's forced-password-change challenge, if self-service user
  creation is ever wanted instead of admin-created users
