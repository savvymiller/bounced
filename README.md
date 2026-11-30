# TapID

A demo door-scan app: an attendant scans the PDF417 barcode on the back of
a US driver's license/ID with their phone's camera, the app reads off the
holder's age and issuing state, and the attendant makes the call. This is a
personal demo project, not a production or compliance product.

## How it works

- `apps/verifier_app` — the Flutter app. One screen, `DoorScreen`: scan →
  see age/state → attendant allows or refuses → next patron.
- The scan itself sits behind a small interface, `VerificationRail`
  (`lib/rails/verification_rail.dart`) — one async call in, one outcome
  out. `Pdf417Rail` is the real implementation: camera scan + a small AAMVA
  barcode parser (`lib/rails/aamva.dart`). `MockRail` backs the test suite
  and can script canned outcomes for a demo without a camera.
- `services/api/lambda` + `infra/terraform` — a minimal AWS backend (API
  Gateway + Lambda + DynamoDB) the app reports outcomes to. Deployed to a
  `dev` environment already: `GET /v1/config` (open), `POST /v1/shifts` and
  `POST /v1/events` (require a real signed-in Cognito user — see below).
- `infra/terraform/modules/auth` — a Cognito User Pool backing real
  per-user sign-in. Each user has a `custom:venueId` attribute; the backend
  derives `venueId` from the signed-in user's own token, never from the
  request body, so a user can only ever write under their own venue.
  `scanner`/`manager` groups exist as scaffolding for a future manager
  dashboard — not enforced anywhere yet.
- `lib/screens/auth/sign_in_screen.dart` + `lib/api/cognito_auth_client.dart`
  — a plain email/password sign-in screen, calling Cognito's public
  `InitiateAuth` endpoint directly over HTTPS (no AWS SDK needed). The door
  screen is gated behind being signed in, but only when Cognito is
  configured for the build (see below) — without it, the app has no
  sign-in route at all and runs exactly as a scan-only demo.
- `lib/api/tapid_api_client.dart` — the client that POSTs each decision to
  `POST /v1/events`, using the signed-in user's token. Fire-and-forget: a
  dropped connection or backend error never blocks the door screen, it's
  just logged.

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
   - Make a test user (one-time, needs AWS CLI access to the account):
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
     challenge on first login — this app doesn't implement that flow.)
   - Run with both Cognito `--dart-define`s plus the API URL:
     ```
     flutter run -d <device> \
       --dart-define=API_BASE_URL=<api_endpoint> \
       --dart-define=COGNITO_APP_CLIENT_ID=<cognito_app_client_id> \
       --dart-define=COGNITO_REGION=us-east-1
     ```
   Without `COGNITO_APP_CLIENT_ID`/`COGNITO_REGION`, the app has no
   sign-in screen at all and runs exactly as a scan-only demo.
5. If a sign-in screen appeared, sign in with the user from step 4. Tap
   "Scan ID" and scan the barcode on the back of a US driver's license or
   state ID.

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
- Sign-in sessions aren't persisted across app launches, and there's no
  refresh-token handling — signing out and back in is the only "session
  expired" story right now.
- Cognito's forced-password-change challenge on first login isn't
  implemented client-side — demo users get a permanent password set via
  the AWS CLI at creation time instead (see above).
- Reporting to the backend is fire-and-forget, not a real offline-outbox —
  if a POST fails, it's logged and dropped, not retried or queued.

See [`ROADMAP.md`](ROADMAP.md) for what's done and what's next.
