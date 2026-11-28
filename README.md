# UNI-SHOP

Student marketplace for Malawian colleges and universities. Flutter (Android first, iOS compatible) on Supabase, with Firebase Cloud Messaging for push.

This zip is **build stage 3**. Stage 3 adds listing editing, public profiles with recommendations, offline caching with a queue for safe actions, real byte-level photo upload progress, shared links that open the app, billing reminder emails, a moderation API and widget tests. Stage 2 added posting, discovery, maps, chat, billing, notifications and analytics. Stage 1 was splash, sign in, the 7-step account wizard, seller verification and guest browsing. Stage 2 adds the posting wizard with the photo pipeline, discovery with search and filters, the listing detail page with Geoapify maps and routes, real-time chat, PayChangu billing, the notification center with push deep links, seller analytics, favorites, reviews and reports.

## What works in this build

**Account and onboarding (stage 1)**: splash with "Powered By MTech Systems", email and social sign in, forgot password by 6-digit code, the 6-step wizard (details, password with confirmation on one screen, email code, university and campus, profile and role, seller details and optional ID plus selfie), buyer to seller upgrade, guest browsing with auth gating, live content filter on text inputs.

**Posting**: six steps (type, basics, details, photos, location and contact, review and publish). Product and service change the fields. Draft autosaves to the server and you can resume it. Photos: up to 4, picked from gallery or camera, orientation fixed, long edge about 1280 px, EXIF and GPS stripped, quality lowered until each file is about 200 KB or less, a 320 px thumbnail generated, upload with retry (3 attempts), per-photo status and overall progress, cancel, reorder by dragging, set cover, remove. Posting is blocked with a renew prompt when the trial or plan has ended. Orphaned files are removed by the maintenance job.

**Discovery**: Home has new arrivals, trending, recommended for your university and a cursor-paginated latest feed. Search is debounced with suggestions, typo tolerance (trigram matching in Postgres), recent searches and full filters: university, campus, category, price range, condition, product or service, verified sellers only, and sort by newest, price, popularity or nearest. Every list uses cursor pagination, skeletons, empty states, error states with retry, and a back-to-top button.

**Listing detail**: auto-advancing carousel that pauses on touch, tappable thumbnail strip, full-screen zoomable gallery with blurred placeholders, price, description, category, condition or service terms, posted date, verified badge, Message and WhatsApp (WhatsApp opens with the item name, price and link), save, share, report, seller reviews with ratings, related items, and a Geoapify map with seller and buyer pins, zoom buttons, route line, distance, ETA and a walk, drive or cycle toggle. If location is denied the map still shows the seller pin and explains why there is no route.

**Chat**: one-to-one over Supabase Realtime, item card at the top of the thread (opens the listing), sent, delivered and read states, typing indicator, unread counts on the tab, image attachments through the same compression pipeline into a private bucket, message pagination, block and report.

**Billing**: free listings (4 live) and plan status, weekly and monthly plans, PayChangu mobile money direct charge, live status while you approve on your phone, payment history with receipts you can share, renew or extend.

**Notifications**: in-app center with unread badges, swipe to delete, mark all read, preferences, and Firebase push for new messages, payments, reminders and verification decisions. Tapping a push or a notification opens the exact conversation, listing or billing screen. Token register, refresh and delete on sign out.

**Seller analytics**: views, unique viewers, contact clicks, saves, shares, chats started, daily chart, conversion funnel, per-listing performance, 7, 30 or 90 day ranges, auto refresh every 30 seconds. Events are batched on the phone, rate limited and aggregated in the database.

## Added in stage 3

- **Edit a published listing**: Edit from Your listings or from the listing page (owners see an Edit listing button). It reuses the posting wizard with everything filled in; the type is locked. Removed photos are only deleted from storage after the save succeeds. Editing needs an active trial or plan; otherwise the renew prompt shows.
- **Public profiles**: tap a seller on a listing, a chat header, a review or a recommender, or open "View my public profile". Cover and avatar, verified badge, bio, university and campus (hidden if the person turns that off), rating, recommendation count, and tabs for Listings, Reviews and Recommended by. Recommend and undo; you can only recommend someone you have chatted with, they must allow it, and each account gets 20 per day. Profile edit has cover, avatar, name, bio, shop name and two privacy switches. Share profile sends a link.
- **Offline**: the first page of Home, Your listings, Saved items, Conversations, Notifications, plus categories and universities, is saved on the phone and opens without a connection with a notice. Images are cached by the image library. Safe actions wait in a queue and send themselves when you reconnect: saving a listing, marking notifications read, analytics events and chat text messages. Messages carry a client id so a retry can never post twice; the bubble shows Sending, and Not sent with tap to retry if the server refuses. Signed-in cache is wiped on sign out.
- **Upload progress**: listing photos upload in 16 KB chunks over HTTPS with real byte progress per photo and overall, cancel that stops bytes on the wire, and per-photo retry (up to 3 automatic attempts, each restarting that photo). Finished photos are never re-sent.
- **Shared links**: `https://<your domain>/l/<id>` and `/p/<id>` plus `com.mtechsystems.unishop://listing/<id>` open the right screen, also from a cold start. Setup files are in `deploy/app-links/`.
- **Reminder emails**: the hourly `maintenance` function emails plan and payment reminders and billing events (once per notification, respecting the Billing and Email reminders switches).
- **Moderation API**: `moderate-text` checks text with the same database rule, logs blocked attempts to the audit log (context only, never the text), and serves the maintained word list, which the app downloads daily and merges into its on-device filter. Database triggers still enforce everything.
- **Tests**: widget tests for OTP entry, live moderation on fields, password meter, sign in validation, guest gating, the registration wizard (validation, disabled Next, social mode), listing cards and state messages; unit tests for offline cache and feed fallback, shared link parsing, listing filters, edit mode and formatters.

## Setup

### 1. Flutter project files
This zip has `lib/`, `assets/`, `test/` and `pubspec.yaml` but not the generated `android/` and `ios/` folders. From this folder run:

```bash
flutter create . --org com.mtechsystems --project-name uni_shop --platforms=android,ios,web
flutter pub get
```

For web, run `bash tool/add_web.sh` instead (it does the same and adds the image compressor script tag to `web/index.html`).

### 2. Client config (no env files)
Edit `lib/core/config/app_config.dart`: set `supabaseProjectRef` and `supabaseAnonKey`. The anon key is public by design. Set `shareBaseUrl` to your own domain when you have one. Nothing else is in the client.

### 3. Supabase database
Run the files in `supabase/migrations/` in order: `0001` to `0008`. `0005` and the end of `0007` schedule jobs and need the `pg_cron` extension (optional). In Database > Replication confirm `messages` and `notifications` are in the `supabase_realtime` publication (0007 adds them).

Review `0004_seed.sql`: the college and campus list, and the plan prices (MWK 1,500 weekly, 5,000 monthly) are placeholders.

To verify your setup run `supabase/tests/stage2_rls_and_billing.sql` in the SQL editor on a non-production project. It checks that ended plans hide listings and renewal restores them, that people cannot grant themselves verification, that strangers cannot read chats, that blocking works and that the database rejects offensive text. It rolls back when it finishes.

### 4. Supabase Auth settings
- Providers: enable Google and Facebook (credentials are entered in the dashboard).
- URL Configuration: add `com.mtechsystems.unishop://login-callback/` to the redirect allow list.
- Keep **Confirm email** on. Accounts are created by the `auth-register` function with the email already verified.

### 5. Edge functions and secrets
Set values with `supabase secrets set NAME=value`. Never commit values.

| Secret | Used by | Purpose |
|---|---|---|
| `CODE_PEPPER` | auth functions | Random string, 32+ characters, salts code hashes |
| `GMAIL_USER`, `GMAIL_APP_PASSWORD`, `EMAIL_FROM_NAME` (optional) | auth functions, maintenance | Gmail SMTP for codes, welcome and reminders. The password is a Google App Password, not your normal one |
| `PAYCHANGU_SECRET_KEY` | paychangu-charge, paychangu-webhook | PayChangu API key |
| `PAYCHANGU_WEBHOOK_SECRET` | paychangu-webhook | Verifies webhook signatures |
| `GEOAPIFY_API_KEY` | geoapify-proxy | Map tiles, routes, geocoding |
| `FIREBASE_SERVICE_ACCOUNT` | notification-dispatch | The whole service account JSON, as one line |
| `NOTIFY_WEBHOOK_SECRET` | notification-dispatch | Shared secret for the database webhook |
| `REVIEW_SECRET` | verification-review | Protects the reviewer endpoint |
| `SENTRY_DSN` | all functions | Optional |

`SUPABASE_URL` and `SUPABASE_SERVICE_ROLE_KEY` are provided to functions automatically.

```bash
supabase functions deploy auth-send-code auth-verify-code auth-register auth-reset-password \
  paychangu-charge geoapify-proxy maintenance verification-review moderate-text
supabase functions deploy paychangu-webhook notification-dispatch --no-verify-jwt
```

Then:
1. **PayChangu**: in the PayChangu dashboard set the webhook URL to `https://<ref>.supabase.co/functions/v1/paychangu-webhook` and copy its secret into `PAYCHANGU_WEBHOOK_SECRET`.
2. **Push**: Database > Webhooks > create a webhook on table `notifications`, event INSERT, type Supabase Edge Function `notification-dispatch`, add the HTTP header `x-webhook-secret` with your `NOTIFY_WEBHOOK_SECRET`.
3. **Hourly job**: Integrations > Cron, run `maintenance` hourly with the service role as the bearer token. It expires plans, queues 3-day and 1-day reminders, expires stale charges and deletes orphaned photos. If `pg_cron` is enabled, migration 0007 already schedules the database part of this.
4. **Verification review** (no admin app yet): `curl -X POST .../functions/v1/verification-review -H "x-review-secret: ..." -d '{"request_id":"...","decision":"signed_urls"}'` returns 10 minute links to the ID and selfie. Use `"decision":"verified"` or `"rejected"` with `"reason"` to decide. The database syncs the badge, writes the audit log and notifies the person.

### 6. Android and iOS
Android `AndroidManifest.xml`: add the deep link intent filter from stage 1, plus `CAMERA`, `ACCESS_COARSE_LOCATION`, `ACCESS_FINE_LOCATION`, `POST_NOTIFICATIONS`, `INTERNET`; `minSdkVersion 23`. iOS `Info.plist`: URL scheme, `NSCameraUsageDescription`, `NSPhotoLibraryUsageDescription`, `NSLocationWhenInUseUsageDescription`. Add `google-services.json` or `GoogleService-Info.plist` for Firebase push (git-ignored). Without them the app runs and push is skipped.

### 7. Run and test
```bash
flutter run
flutter test
flutter analyze
```

## Web

```bash
bash tool/add_web.sh
flutter run -d chrome
flutter build web --release      # output in build/web, host it on any static host over HTTPS
```

- In Supabase Authentication > URL Configuration, add your web address (for example `http://localhost:PORT` while testing and your real domain after) to the redirect allow list and set Site URL. Google and Facebook sign in redirect back to that address.
- Web differences: no push notifications, photo upload has no byte-level progress (the bar completes when the upload finishes), the session is kept in browser storage, and "camera" opens the file chooser (a phone browser may offer the camera).
- Hosting: configure the host to serve `index.html` for unknown paths so shared links like `/l/<id>` open the app.

## Architecture

```
lib/
  core/        config, DI (get_it), theme + tokens, UI kit, utils, services (analytics, geo, push), navigation
  features/
    splash/ auth/ home/ profile/     (stage 1, home extended)
    listings/    search, filters, detail, gallery, map, reviews, reports, favorites
    posting/     post controller, wizard, location picker, your listings
    chat/        repository, conversations, chat screen
    billing/     repository, billing screen, renew prompt
    notifications/  repository, live badges, center, preferences
    analytics/   seller dashboard
supabase/
  migrations/  0001 to 0007: schema, RLS, storage, seed, RPCs, cron
  functions/   auth-*, paychangu-charge, paychangu-webhook, geoapify-proxy, notification-dispatch, maintenance, verification-review
  tests/       SQL integration checks
```

- **Server decides**: listing visibility, posting rights, ownership, photo paths, verification status and rate limits are enforced in Postgres (RLS, triggers, security definer functions), never trusted from the app. `user_has_access()` is the single rule for trial or plan, used by the feed, search, detail, related items, favorites and insert policies.
- **Billing**: the client never marks anything paid. `paychangu-charge` creates a pending payment and starts the charge; both the webhook and the app's verify call settle through the same function, which asks PayChangu directly for the truth and checks the amount. Activation is idempotent. Subscription states are trialing, active, past_due, expired and canceled, derived on the server.
- **Secrets**: the phone holds only the Supabase URL and anon key. Geoapify tiles and routes pass through `geoapify-proxy`.
- **Content safety**: the same filter runs live in the app and in database triggers for profiles, listings, messages, reviews and reports.
- **Chat**: Realtime row changes respect RLS. Typing uses a broadcast channel. Blocking is checked by the insert policy, so it cannot be bypassed from the client.
- **Analytics**: the phone batches events and calls `track_events`, which validates, rate limits and skips the owner's own views. Funnel events like chats started and saves are written by the server itself.

## Assumptions

- PayChangu endpoints follow their public mobile money direct charge docs: `GET /mobile-money` (operators), `POST /mobile-money/payments/initialize`, `GET /mobile-money/payments/{charge_id}/verify`. The webhook signature is checked as an HMAC-SHA256 of the raw body in the `Signature` header; if PayChangu documents a different header or format for your account, adjust `webhookSignatureValid` in `_shared/paychangu.ts`. Settlement never relies on the webhook alone, so a signature mismatch cannot cause a wrong payment, only a delay until the app's own verify call or the next retry. The phone number is sent as 9 digits without the country code. Confirm with a small test charge.
- Plan prices are placeholders. Paying early extends the current plan.
- Phone numbers are Malawian mobile numbers stored as `+265XXXXXXXXX`.
- Chichewa term list is a starting set; extend `Moderation.exactTerms` and the `blocked_terms` seed together.
- Fonts load through `google_fonts` at runtime; bundle Nunito before release.

## Not built yet or worth knowing

- **Upload resume**: a failed photo restarts from the beginning (finished photos are kept). True mid-file resume would need the TUS protocol.
- **Raw-body upload**: progress uploads POST the file as the request body to Supabase Storage. If your project rejects that, the app falls back to the SDK upload for that file (no progress bar for it). Test one photo early.
- **Offline limits**: search results, listing details and chat history are not cached; only the screens listed above. Image messages, reviews, reports and posting need a connection.
- **Links**: your domain is needed before shared links open the app from the web (follow `deploy/app-links/README.md`). Until then the custom scheme links work.
- **Emails**: sent through Resend from the hourly function; emails go out within the next hourly run after the event.
- **Admin**: still no admin app. Reports and verification are handled from the Supabase dashboard and the `verification-review` function.
- **Not covered by tests**: the posting wizard UI, chat screen, map and billing flows (they need Supabase and device features; use the SQL test and a device).

This code was written without a Flutter or Deno toolchain, so it has not been compiled or run, including the new tests. Expect analyzer errors and a few failing tests on the first run. Treat the first run of the SQL test and a test PayChangu charge as part of setup.

## Web: app stays blank / "Failed to fetch canvaskit.js"

Flutter web downloads its CanvasKit renderer from `www.gstatic.com` by default. If that address is blocked or unreachable (VPN, firewall, antivirus, DNS or a weak connection) the app never starts and Chrome shows `ERR_SOCKET_NOT_CONNECTED`. Run with CanvasKit from your own machine instead:

    flutter run -d chrome --web-port 5000 --no-web-resources-cdn      (or double-click run_web.bat)
    flutter build web --release --no-web-resources-cdn                (or build_web.bat)

The first run compiles for a few minutes; later runs are faster. Nunito comes from Google Fonts at runtime, so on a blocked network text falls back to a default font until you bundle the font files (see the google_fonts package docs).

## Finding network errors

In debug runs (`flutter run`) the terminal prints:

- `[diag]` a startup check that probes your Supabase auth service and database API and says which of them are reachable.
- `[net]` one line for every Supabase request (`OK` or `FAIL`, status code, time). Failed requests also print the server's error body, or the real exception with a hint (DNS, blocked host, CORS, TLS, timeout).
- `[error]` the real exception behind every friendly message shown in the app, with Postgrest/Auth/Function details.
- `[feed]` / `[catalog]` failures when loading listings, categories and universities.

Nothing is printed in release builds.

## Stage 4 changes

- Run `supabase/migrations/0009_stage4_dashboard_counts_filters.sql` (category counters, negotiable and posted-within filters, `seller_dashboard`).
- Redeploy the edge functions (`auth-register`, `auth-reset-password` share the relaxed password check in `_shared/util.ts`).
- Supabase Auth: set the minimum password length to 6 (or lower) under Authentication, Providers, Email, so the server does not add its own rules.
- Numbers other than prices use `formatCount` / `formatNumber` / `countLabel` from `lib/core/utils/formatters.dart`.

## Stage 6: trust and safety

- Run `0010_abuse_hardening.sql`, `0011_trust_and_safety.sql` (replaces parts of 0010), then `0012_finish_trust.sql`.
- Linked accounts: the app registers an install id (`DeviceRegistry`); accounts that share an install, a phone number or a WhatsApp number cannot chat, save, recommend or review each other, and their activity is ignored in stats.
- Reviews: the seller marks a listing sold to a chat partner, the buyer confirms in the chat, then one review per deal. Ratings are weighted (`seller_rating`).
- Moderation, from the Supabase SQL editor: `select * from moderation_queue;`, `select * from moderation_dashboard;`, `select moderate_issue_strike('<user>', 'warning', 'Reason');`, `select moderate_decide_flag(1, 'dismissed', 'note');`, `select moderate_decide_review('<review>', 'removed');`, `select moderate_decide_appeal('<strike>', true);`.
- Sentry: create alert rules on the `rate_limited`, `linked_account` and `account_suspended` errors; the database side is the `moderation_dashboard` view.

## Stage 9: free listings, alerts and navigation

- Run `0013_free_listings.sql` after 0012. There is no free trial now: every account can have 4 live listings (products and services together). More needs a weekly or monthly plan. When a plan ends, the 4 oldest live listings stay on and the rest are archived. Running the migration applies this to accounts that already have more than 4 live listings.
- Redeploy `auth-register` (welcome email text).
- Bottom navigation is Home, Browse, Post, Messages and Alerts. Notifications are called alerts in the app.
- Only categories that have listings show on Home, Browse and in filters. The posting and seller setup screens still list every category.
