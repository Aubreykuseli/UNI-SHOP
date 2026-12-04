import 'package:flutter/foundation.dart' show kIsWeb;

/// Client configuration. Only public values live here.
/// The Supabase anon key is designed to be public; Row Level Security protects data.
/// Every private key (PayChangu, Firebase service account, Geoapify, email provider,
/// Sentry auth) stays in Supabase secrets and is only used by edge functions.
abstract final class AppConfig {
  /// Supabase project ref, found in Project Settings > General.
  static const String supabaseProjectRef = 'zoqibqadvlnckbcciosc';

  /// Supabase anon (public) key, found in Project Settings > API.
  static const String supabaseAnonKey = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InpvcWlicWFkdmxuY2tiY2Npb3NjIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTU2MTA0NTMsImV4cCI6MjExMTE4NjQ1M30.fzEwghwbOGshzXBfe1Nv510DnPx22FejIR-yl9FXgQA';

  static String get supabaseUrl => 'https://$supabaseProjectRef.supabase.co';

  /// Sentry DSN is a public client identifier. Leave empty to disable Sentry.
  static const String sentryDsn = '';

  /// Deep link used by Google sign in. Must match the Android
  /// intent filter, the iOS URL scheme and the Supabase Auth redirect allow list.
  static const String oauthRedirect = 'com.mtechsystems.unishop://login-callback/';

  /// Google sign in. Both are public client identifiers from Google Cloud Console (APIs and Services > Credentials).
  /// Leave them empty and Google sign in still works through the browser. Fill them in and phones show Google's own
  /// account sheet (faster, no browser). Set them here or at build time with
  /// `--dart-define=GOOGLE_WEB_CLIENT_ID=...` and `--dart-define=GOOGLE_IOS_CLIENT_ID=...`. See GOOGLE_SIGNIN.md.
  ///
  /// The WEB client ID (type "Web application", the same one saved in the Supabase Google provider).
  static const String googleWebClientId = String.fromEnvironment('322149809995-5pn3t0cpc2to7hsbf5sjmetefa33qti0.apps.googleusercontent.com');

  /// The iOS client ID (type "iOS"). Only needed for the iPhone app.
  static const String googleIosClientId = String.fromEnvironment('GOOGLE_IOS_CLIENT_ID');

  static const String supportEmail = 'unishop@gmail.com';
  /// Shown on the website's Contact us page. Edit these to your real details.
  static const String contactLocation = 'Malawi';
  static const String contactHours = 'Monday to Friday, 08:00 to 17:00 (CAT)';
  static String get contactMapUrl => 'https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(contactLocation)}';

  static const String developerFacebookUrl = 'https://web.facebook.com/aubreykuseli.1999';

  /// The production web address. Phone apps use it for shared links and for matching opened links.
  static const String productionOrigin = 'https://uni-shop.app';

  /// Public web address for shared links. Listing links look like <origin>/l/<id> and profile links
  /// <origin>/p/<id>. On the web it is the address the site is actually running on, so the .vercel.app
  /// address works before the domain is attached. Phone apps use [productionOrigin].
  static String get shareOrigin => kIsWeb ? Uri.base.origin : productionOrigin;
  static String get shareBaseUrl => '$shareOrigin/l';
  static String get profileBaseUrl => '$shareOrigin/p';
  /// Host of [productionOrigin]; opened https links are matched against it (phone apps only).
  static String get shareHost => Uri.parse(productionOrigin).host;
  static const String appScheme = 'com.mtechsystems.unishop';

  /// Where the website's "Download for Android" button points. Put the signed release APK at this
  /// address (web/downloads/uni-shop.apk) or change it to wherever you host the file.
  static String get androidApkUrl => '$shareOrigin/downloads/uni-shop.apk';

  static String get functionsUrl => '$supabaseUrl/functions/v1';

  static const int codeLength = 6;
  static const int resendCooldownSeconds = 60;
  /// Live listings (products and services together) every account can have for free.
  static const int freeListingLimit = 4;
}
