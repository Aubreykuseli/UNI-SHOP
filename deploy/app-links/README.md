# Shared links that open the app

Links look like `https://YOUR-DOMAIN/l/<listing id>` (listing) and `https://YOUR-DOMAIN/p/<profile id>` (profile).
If the app is installed, the link opens it. If not, the website opens the same listing or profile.

1. Set `AppConfig.shareOrigin` in `lib/core/config/app_config.dart` to `https://YOUR-DOMAIN`.
2. Host these on that domain over HTTPS (no redirects):
   - `https://YOUR-DOMAIN/.well-known/assetlinks.json` from `assetlinks.json` here (put your release signing SHA-256 fingerprint in it).
   - `https://YOUR-DOMAIN/.well-known/apple-app-site-association` from `apple-app-site-association` here (replace `TEAMID`). Serve it as `application/json`.
   - Nothing else: `/l/*` and `/p/*` are served by the website itself (see `api/`, `vercel.json` and `WEB_VERSION.md`), so people without the app see the listing or profile on the web.
3. Android, inside the main `<activity>` in `android/app/src/main/AndroidManifest.xml`:

```xml
<intent-filter android:autoVerify="true">
  <action android:name="android.intent.action.VIEW" />
  <category android:name="android.intent.category.DEFAULT" />
  <category android:name="android.intent.category.BROWSABLE" />
  <data android:scheme="https" android:host="YOUR-DOMAIN" android:pathPrefix="/l/" />
  <data android:scheme="https" android:host="YOUR-DOMAIN" android:pathPrefix="/p/" />
</intent-filter>
<intent-filter>
  <action android:name="android.intent.action.VIEW" />
  <category android:name="android.intent.category.DEFAULT" />
  <category android:name="android.intent.category.BROWSABLE" />
  <data android:scheme="com.mtechsystems.unishop" android:host="listing" />
  <data android:scheme="com.mtechsystems.unishop" android:host="profile" />
</intent-filter>
```
   Check with: `adb shell pm get-app-links com.mtechsystems.unishop`.
4. iOS: in Xcode add the capability Associated Domains with `applinks:YOUR-DOMAIN`, and keep the `com.mtechsystems.unishop` URL scheme from the sign in setup.

The app reads the link in `lib/core/services/app_links_service.dart`. It waits until the home screen is showing, so a link that launches the app from closed still opens the right listing or profile.
