# UNI-SHOP Web Version

The website uses the same Flutter code, Supabase backend and design rules as the app.
Phones (window narrower than 720px) keep the bottom bar layout. Wider windows get the website layout.

## Website layout

- 720px to 1099px: top bar, slim icon sidebar, page.
- 1100px and wider: top bar, full left sidebar, page, right sidebar on every page on desktop except Messages and conversations.
- Content is centered and capped at 1680px. No splash screen on the web; visitors start as guests.
- Pages opened from cards, alerts, the account menu and links appear inside the content area, so the bars stay.

| Area | File |
| --- | --- |
| Breakpoints, embed flag, shell actions | lib/web/web_layout.dart |
| Website shell | lib/web/web_shell.dart |
| Top bar, sidebars, footer | lib/web/web_top_nav.dart, web_sidebars.dart, web_footer.dart |
| Information pages, messages split view | lib/web/web_pages.dart, web_messages_page.dart |
| Picks phone or website layout | lib/web/adaptive_shell.dart |

## Addresses and the back button (new)

Every page now has a real address, the address bar follows what is on screen, and the browser back and forward
buttons step through pages. Opening or refreshing any address shows that page.

| Address | Page |
| --- | --- |
| / , /browse , /sellers , /messages | Main tabs |
| /l/LISTING-ID | Listing |
| /p/SELLER-ID | Seller profile |
| /c/CATEGORY-SLUG | Category |
| /search?q=...&category=...&type=...&sort=... | Search results |
| /favorites /notifications /my-listings /dashboard /settings /billing /chat/ID | Need an account (guests land on Home) |
| /about /help /safety /contact /terms /privacy | Information |

How it works:

- lib/web/app_router.dart: the app now runs on a Router (MaterialApp.router) with clean URLs (`usePathUrlStrategy` in main.dart).
- lib/web/web_routes.dart: the list of addresses, the page for each address, and how a page finds its address.
- lib/web/web_history.dart: watches the navigators, reports the top page's address to the browser, and opens the right page when the
  browser goes back, forward or loads an address. Pages opened by existing code (cards, alerts, deep links) get their address
  automatically, so no screen had to be changed.
- Old `/#/l/ID` links still work.
- History follows the order you visited pages, like most websites: pressing the in-app Back button also adds an entry.

## Search engine pages (new)

Flutter draws on a canvas, so crawlers get a server rendered copy of each public page. It comes from Vercel functions
and shows the same facts as the app.

| Address | Server rendered content |
| --- | --- |
| /l/ID | Title, price, description, photos, seller, Product or Service data, breadcrumbs, link preview tags. 404 and noindex if sold or removed |
| /p/ID | Seller name, bio, listings, ProfilePage data |
| /c/SLUG | Category with its newest listings, ItemList data |
| / and /browse | Categories and newest listings |
| /about /help /safety /contact /terms /privacy /sellers | Text of the page, FAQ data on /help |
| /sitemap.xml and /sitemaps/*.xml | Index, pages, listings (5000 per file), sellers (5000 per file) |

Real visitors get the normal app on the same address; the text sits off screen for crawlers and screen readers. Link previews
(WhatsApp, Facebook, X) now show the listing title, price and photo. If the database cannot be reached, or the key is missing,
the plain app is served instead of an error. Good pages are cached on Vercel's edge for 10 minutes.

Files: `api/page.mjs` and `api/sitemap.mjs` (the two Vercel functions), `seo/` (rendering, sitemap, tests), `web/index.html`
(markers the functions fill), `vercel.json` (addresses, headers, security policy), `.vercelignore`, `web/robots.txt`,
`supabase/migrations/0035_seo_feed.sql`.

Note: Vercel serves a real file before it applies rewrites, so `/` (Home) stays the static page, which has the site name, a short
description and links to Browse, Sellers and the information pages. Every other public address is server rendered, and the sitemap
lists all listings, so crawlers reach everything.

### Deploy on Vercel

Vercel does not have Flutter, so build the website on your computer and upload it with the functions:

```
flutter pub get
flutter build web --release --base-href /
npm i -g vercel
vercel login
vercel link            # first time only: create or pick the project
vercel --prod
```

`vercel.json` already tells Vercel to publish `build/web`, skip its own build, and run `api/*.mjs` as functions.
`.vercelignore` keeps the Flutter source out of the upload but keeps `build/`.

One time setup in the Vercel project (Settings, Environment Variables, Production):

| Name | Value |
| --- | --- |
| SUPABASE_SERVICE_KEY | service_role key from Supabase (Project Settings, API). Mark it Sensitive. Never put it in the app |
| SITE_ORIGIN | https://uni-shop.app (optional: when it is not set, each deployment uses its own address, so a .vercel.app deployment works before the domain is attached) |
| SUPABASE_URL | optional, defaults to your project |

Then:

1. Run `supabase/migrations/0035_seo_feed.sql` in Supabase. It adds read only functions with public facts about active listings. They are granted to the service role only, so crawlers never use your app's guest rate limits.
2. Settings, Domains: add `uni-shop.app` (HTTPS is automatic). Redeploy after adding the environment variables.
3. Search Console: add the site and submit `https://uni-shop.app/sitemap.xml`.
4. Check one page: `curl -s https://uni-shop.app/l/LISTING-ID | grep -i "<title>"` shows the listing title.

Plan note: Vercel's free Hobby plan is for non commercial use only. A marketplace with paid seller subscriptions needs the Pro plan.

## Android download button

A black "Download for Android (APK)" button (green Android robot outline, drawn in the app, no Google logo) is on the website in the
right sidebar, the footer and the end of Home on phone width. It opens `AppConfig.androidApkUrl`
(`https://uni-shop.app/downloads/uni-shop.apk`), and `vercel.json` makes the browser download it as a file.

1. Build the file: `flutter build apk --release`, then copy `build/app/outputs/flutter-apk/app-release.apk` to `web/downloads/uni-shop.apk` before `flutter build web`.
2. Vercel accepts files up to 100 MB. If the APK is bigger, host it elsewhere (for example a GitHub release) and change `AppConfig.androidApkUrl`.
3. If the file is missing the link opens the website instead of a download, so check it after each deploy.
4. I did not use Google's "Get it on Google Play" badge: Google only allows it on links to the Play Store. When the app is on Google Play, use the official badge from play.google.com/intl/en_us/badges with your Play link.

## Supabase settings to check

- Authentication, URL Configuration: Site URL `https://uni-shop.app`, and add `https://uni-shop.app` to Redirect URLs (Google and Facebook sign in return there).
- The map proxy function must allow the browser origin (CORS) for `https://uni-shop.app`.
- App links for the mobile apps: see `deploy/app-links/README.md`. The old static `/l` and `/p` pages are gone because the website now serves those addresses.

## Tests

- `cd seo && node --test`: 13 tests for the server rendered pages, sitemaps, escaping, 404 handling and fallback. All pass.
- `flutter test test/web_routes_test.dart`: addresses, page lookup, search round trip.

## Honest limits

- The Flutter code was written without a Flutter SDK available, so it has not been compiled or run. Run `flutter pub get`,
  `flutter analyze`, `flutter test` and `flutter run -d chrome`, and send me any error lines.
- Search engines index the server rendered copy. Rankings still depend on content, speed and time; expect weeks, not days.
- Listings from sellers who are not active, sold or archived are intentionally not shown to crawlers.
- Push notifications stay on the mobile app. The website shows alerts inside the page.

## 90% scale (updated)

The website is drawn at 90% by scaling the whole app once at the root (lib/web/web_zoom.dart, `kWebScale`), so every screen,
dialog, card, button, icon, text and input is covered. Breakpoints and MediaQuery use the enlarged logical size, so layout
matches what is drawn. `kWebCompact` is now 1.0 on purpose: scaling tokens as well would shrink the site to 81%.
Menus placed from `localToGlobal` must convert with `toScaledSpace` (see profile_menu.dart).

## University filter on the website

The "All universities" field sits in the left sidebar above Categories (icon only on the slim tablet rail). It shares one value
(`UniversityFilterState`) with Home, so picking a university filters Home, the hero, the category counts and category searches.

## Messages (toasts) on the website

Every message ("Listing deleted", "Thanks, our team will look into this", alerts) slides in at the top right under the top bar as a
small card (max 400px wide, up to 3 stacked, dismiss button, optional action) - lib/core/ui/toast.dart. Use `showAppSnack(context, ...)`
or `showAppMessage(...)` (no context needed); never call `showSnackBar` directly. Phones and native apps keep the bottom snack bar.
The category row is not repeated on Home and Browse on the website, the left sidebar has Categories.

## Scrolling on the website (one scroll, one bar)

- The page in the middle scrolls first. At its end, more scrolling slides the whole site up to show the footer,
  full width, at the very bottom. Scrolling back up hides the footer first, then scrolls the page.
- The page and the footer never scroll at the same time: `_scrollBy` in `lib/web/web_shell.dart` is the only
  place that decides, for mouse wheel, trackpad, touch drag and the window bar.
- One scroll bar, in its own strip at the right edge of the window, covering the page and the footer.
  Pages inside the content area draw no bar of their own.
- Messages and open conversations are two panes that scroll separately: there each list keeps its own bar
  and there is no footer.
