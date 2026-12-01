# Bounced

A demo door-scan app: an attendant scans the PDF417 barcode on the back of
a US driver's license/ID with their phone's camera, the app reads off the
holder's age and issuing state, and the attendant makes the call. This is a
personal demo project, not a production or compliance product.

## How it works

- `apps/verifier_app` — the Flutter app. The door screen's camera is live
  the instant it opens — no button to tap. Scan → the outcome (age/state)
  overlays the still-live camera feed → attendant allows or refuses →
  scanning resumes automatically for the next patron.
- The scan itself sits behind a small interface, `VerificationRail`
  (`lib/rails/verification_rail.dart`) — one async call in, one outcome
  out. `Pdf417Rail` is the real implementation: it consumes barcode
  detections from a `MobileScannerController` the door screen renders,
  plus a small AAMVA barcode parser (`lib/rails/aamva.dart`). `MockRail`
  backs the test suite and can script canned outcomes for a demo without a
  camera.
- `services/api/lambda` + `infra/terraform` — a minimal AWS backend (API
  Gateway + Lambda + DynamoDB) the app reports outcomes to. Deployed to a
  `dev` environment already:
  - `GET /v1/config` — open, no auth.
  - `POST /v1/shifts`, `POST /v1/events`, `GET /v1/summary` — all require a
    real signed-in Cognito user.
- `infra/terraform/modules/auth` — a Cognito User Pool backing real
  per-user sign-in, with self-service sign-up (email-verified via a code
  Cognito sends). Each user has a `custom:venueId` attribute; the backend
  derives `venueId` from the signed-in user's own token, never from the
  request body, so a user can only ever read/write under their own venue.
  `scanner`/`manager` groups exist as unused scaffolding from an earlier,
  abandoned role-based design — nothing in the app checks them, by
  choice: there are no manager-only screens, just the one dashboard any
  signed-in user can open for their own venue (see below).
- `lib/screens/auth/sign_in_screen.dart` +
  `lib/screens/auth/create_account_screen.dart` — sign in, or create an
  account by picking a venue name (slugified into `custom:venueId` — two
  people signing up with the identical venue name land in the same venue,
  e.g. shared door staff at one bar). Both talk to Cognito directly over
  HTTPS via `lib/api/cognito_auth_client.dart` — no AWS SDK needed. The
  door screen is gated behind being signed in, but only when Cognito is
  configured for the build (see below) — without it, the app has no
  sign-in route at all and runs exactly as a scan-only demo.
- Sign-in survives app restarts: `lib/api/auth_session.dart` persists the
  Cognito refresh token (via `lib/api/token_store.dart`, backed by
  `flutter_secure_storage`/the iOS Keychain) and silently mints a fresh ID
  token at launch. A brief splash screen covers that restore window.
- `lib/screens/auth/account_screen.dart` — reachable from an
  account-circle icon on the door screen, currently just a sign-out
  button.
- `lib/screens/dashboard/dashboard_screen.dart` — reachable from a
  bar-chart icon on the door screen (only shown once a backend is
  configured), this calls `GET /v1/summary` and shows a demographic
  rollup (age band, sex, home city/state, result/decision counts) for the
  signed-in user's own venue, for a selectable date. Not a manager-only
  view — any signed-in user sees their own venue's data, nothing more.
- `lib/api/tapid_api_client.dart` — the client that POSTs each decision to
  `POST /v1/events` and fetches `GET /v1/summary`, using the signed-in
  user's token. Event reporting is fire-and-forget: a dropped connection
  or backend error never blocks the door screen, it's just logged.

## Running it

Needs a physical iPhone — barcode scanning needs a real camera, which the
iOS Simulator doesn't have.

1. `cd apps/verifier_app && flutter pub get`
2. Open `ios/Runner.xcworkspace` in Xcode once. Select the `Runner` target →
   Signing & Capabilities → sign in with your own Apple ID and pick it as
   the Team (a free personal account works fine).
3. Plug in an iPhone. Enable Developer Mode on it (Settings → Privacy &
   Security → Developer Mode). If prompted, trust the computer and the new
   developer certificate.
4. To sign in and report outcomes to the backend:
   - Get the outputs from `infra/terraform/environments/dev`:
     `terraform output api_endpoint`, `terraform output cognito_app_client_id`.
   - Run with both Cognito `--dart-define`s plus the API URL:
     ```
     flutter run -d <device> \
       --dart-define=API_BASE_URL=<api_endpoint> \
       --dart-define=COGNITO_APP_CLIENT_ID=<cognito_app_client_id> \
       --dart-define=COGNITO_REGION=us-east-1
     ```
     Without `COGNITO_APP_CLIENT_ID`/`COGNITO_REGION`, the app has no
     sign-in screen at all and runs exactly as a scan-only demo.
   - From the sign-in screen, tap "Don't have an account? Create one" and
     sign up with a real email + a venue name — Cognito emails a
     confirmation code to enter. Or, to reuse an existing account (or
     script one without the UI), create one via the AWS CLI:
     ```
     aws cognito-idp admin-create-user \
       --user-pool-id <cognito_user_pool_id> \
       --username you@example.com \
       --user-attributes Name=email,Value=you@example.com \
         Name=email_verified,Value=true Name=custom:venueId,Value=v_yourvenue \
       --message-action SUPPRESS

     aws cognito-idp admin-set-user-password \
       --user-pool-id <cognito_user_pool_id> \
       --username you@example.com \
       --password <a-real-password> \
       --permanent
     ```
     (The `--permanent` password skips Cognito's forced-password-change
     challenge on first login, which this app doesn't implement
     client-side — self-service sign-up sidesteps that challenge
     entirely, so it's only needed for CLI-created users.)
5. If a sign-in screen appeared, sign in (or create an account per above).
   Once on the door screen, just point the camera at the barcode on the
   back of a US driver's license or state ID — scanning starts
   automatically, no button to tap.

## Known limitations

- The barcode isn't cryptographically signed by the issuing state — unlike
  what an Apple Wallet ID would have provided, this is only as trustworthy
  as the plastic card itself (the same trust level as a bouncer eyeballing
  a card today, not a regression below it).
- All 50 states + DC + US territories are recognized by barcode issuer code
  (IIN), from AAMVA's published table (`lib/rails/aamva.dart`). Canadian and
  Mexican issuers are recognized but intentionally out of scope — they come
  back `unsupportedIssuer` with the jurisdiction still filled in. A wholly
  unrecognized IIN comes back `unsupportedIssuer` with no jurisdiction.
- No shift-claim UI yet — the backend has a stubbed PIN-roster endpoint for
  it (`POST /v1/shifts`), unused by the app so far. Every event reported to
  the backend is attributed to a fixed placeholder shift ID (`sft_demo`)
  instead. (Who's signed in is now real — see below — it's just which
  *shift* that isn't.)
- Cognito's forced-password-change challenge on first login isn't
  implemented client-side — it only matters for admin-created users now
  (see above); self-service sign-up never hits it.
- No "resend confirmation code" on the create-account screen — if the
  email doesn't arrive, the only recourse today is signing up again.
- The dashboard shows demographic data (age band, sex, home city/state)
  per venue per night — a deliberate reversal of this project's original
  zero-retention stance, scoped down from a full manager-role design to
  "any signed-in user sees their own venue's own data," with no
  role/group gating anywhere.
- Reporting to the backend is fire-and-forget, not a real offline-outbox —
  if a POST fails, it's logged and dropped, not retried or queued.

See [`ROADMAP.md`](ROADMAP.md) for what's done and what's next.
