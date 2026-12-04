# Google sign in and sign up: set up

Google sign in and sign up are one button. A new Google account is signed up (the app then asks for the missing
details: username, phone, university). A known account is signed in. Nothing in the app changes between the two.

How it works on each platform:

| Where | What happens |
| --- | --- |
| Website | Redirect to Google, then back to the site. The account chooser always opens. |
| Android / iPhone, **client IDs set** | Google's own account sheet inside the app. No browser. |
| Android / iPhone, client IDs empty, or the native sheet fails | Falls back to the browser flow, so sign in never gets stuck. |

The website and the browser fallback work with only steps 1 to 3. Steps 4 to 6 turn on the native sheet.

## 1. Google Cloud Console (one time)

APIs and Services > OAuth consent screen: set the app name, support email and logo. Add the scopes `email`,
`profile`, `openid`. Move the app to **In production** (in "Testing" only listed test users can sign in).

APIs and Services > Credentials > Create credentials > OAuth client ID:

1. **Web application** (always needed). Authorised redirect URI:
   `https://zoqibqadvlnckbcciosc.supabase.co/auth/v1/callback`
   Copy the client ID and secret.

## 2. Supabase dashboard

Authentication > Providers > Google: turn on, paste the Web client ID and secret.
Turn on **Skip nonce checks** (needed for the native sheet: the Google library on phones does not send a nonce).

Authentication > URL Configuration:
- Site URL: your website address (for example `https://uni-shop.app`).
- Redirect URLs, add all of: `https://uni-shop.app`, `https://uni-shop.app/**`,
  `com.mtechsystems.unishop://login-callback/`, and your local test address (for example `http://localhost:3000`).

## 3. Database

Run `supabase/migrations/0045_google_signup_profile.sql`. It fills the starting name from Google (name, or given
and family name).

## 4. Android native sheet

Credentials > Create credentials > OAuth client ID > **Android**: package name `com.mtechsystems.unishop`, and the
SHA-1 of your signing key. Create one for each key you use: the debug key (`./gradlew signingReport`), your
release key, and the Google Play app signing key (Play Console > App integrity). A missing SHA-1 is the most
common reason the native sheet fails; the app then silently uses the browser flow.

## 5. iPhone native sheet

Credentials > Create credentials > OAuth client ID > **iOS** with bundle ID `com.mtechsystems.unishop`.
In `ios/Runner/Info.plist` add the **reversed client ID** as a URL scheme next to the existing one:

```xml
<dict>
  <key>CFBundleTypeRole</key><string>Editor</string>
  <key>CFBundleURLSchemes</key>
  <array><string>com.googleusercontent.apps.YOUR_IOS_CLIENT_NUMBER</string></array>
</dict>
```

## 6. Give the app the client IDs

Either edit `AppConfig.googleWebClientId` and `googleIosClientId` in `lib/core/config/app_config.dart`, or pass
them when you build:

```
flutter build apk --dart-define=GOOGLE_WEB_CLIENT_ID=xxxx.apps.googleusercontent.com
flutter build ios --dart-define=GOOGLE_WEB_CLIENT_ID=xxxx.apps.googleusercontent.com --dart-define=GOOGLE_IOS_CLIENT_ID=yyyy.apps.googleusercontent.com
```

Use the **Web** client ID for `GOOGLE_WEB_CLIENT_ID` (not the Android one). Then run `flutter pub get`.

## Behaviour you can rely on

- Closing the Google sheet or pressing back does nothing and shows no error.
- Returning from the browser without finishing gives the button back after a few seconds.
- Errors are short and plain: no connection, cancelled, email already has a password account, Google switched off.
- An email that already has a password account and then signs in with the same verified Google email is linked to
  that account by Supabase, not duplicated.
- The Google photo is offered as the starting profile photo on sign up. The person can keep, replace or remove it.
- Signing out also signs out of Google on the phone, so the next sign in shows the account chooser.

## Test checklist

1. New Google account on the website: lands on the profile steps with name and photo filled, finishes, sees Welcome.
2. Same account again: goes straight in.
3. Android and iPhone: account sheet opens in the app. Turn off network: a "No internet" message.
4. Press back on the sheet: nothing happens, no error.
5. Email account, then Google with the same email: same account, not a second one.
6. Sign out, tap Google: the chooser shows.
