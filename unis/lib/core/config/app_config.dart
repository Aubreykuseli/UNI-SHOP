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

  static const String supportEmail = 'kuseli13@gmail.com';
  /// Shown on the website's Contact us page. Edit these to your real details.
  static const String contactLocation = 'Malawi';
  static const String contactHours = 'Monday to Friday, 08:00 to 17:00 (CAT)';
  static String get contactMapUrl => 'https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(contactLocation)}';

  static const String developerFacebookUrl = 'https://web.facebook.com/aubreykuseli.1999';

  /// Your public web address for shared links. Listing links look like <origin>/l/<id> and
  /// profile links <origin>/p/<id>. Change it to your domain and complete deploy/app-links.
  static const String shareOrigin = 'https://uni-shop.app';
  static String get shareBaseUrl => '$shareOrigin/l';
  static String get profileBaseUrl => '$shareOrigin/p';
  static String get shareHost => Uri.parse(shareOrigin).host;
  static const String appScheme = 'com.mtechsystems.unishop';

  /// Where the website's "Download for Android" button points. Put the signed release APK at this
  /// address (web/downloads/uni-shop.apk) or change it to wherever you host the file.
  static const String androidApkUrl = '$shareOrigin/downloads/uni-shop.apk';

  static String get functionsUrl => '$supabaseUrl/functions/v1';

  static const int codeLength = 6;
  static const int resendCooldownSeconds = 60;
  /// Live listings (products and services together) every account can have for free.
  static const int freeListingLimit = 4;
}
