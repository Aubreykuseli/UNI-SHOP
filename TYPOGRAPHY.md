# UNI-SHOP typography

One font (Nunito), one scale, three weights, for the mobile app, the website, the web loading page, the
download pages and the emails.

| Role (theme)                    | Size | Weight | Used for                                   |
|---------------------------------|------|--------|--------------------------------------------|
| displayLarge/Medium/Small       | 32   | 800    | hero numbers, big titles                   |
| headlineLarge/Medium            | 24   | 800    | screen titles                              |
| headlineSmall                   | 20   | 800    | section titles, dialog titles              |
| titleLarge                      | 18   | 800    | card and sheet titles                      |
| titleMedium                     | 16   | 700    | list items, names                          |
| titleSmall                      | 14   | 700    | small headings, tabs, listing card title   |
| bodyLarge                       | 14   | 500    | inputs, reading text                       |
| bodyMedium                      | 14   | 500    | secondary text                             |
| bodySmall                       | 12   | 500    | meta, helper text, errors, timestamps      |
| labelLarge                      | 14   | 800    | buttons, tabs, nav and menu items          |
| labelMedium                     | 12   | 700    | chips, tags, badges, nav labels            |
| labelSmall                      | 11   | 700    | counters on icons and photos only          |

Rules

- Never write a raw `fontSize` in a widget. Pick the role: `context.text.bodyMedium`.
- Weights are 500, 700 or 800 only. `TextStyleX.strong` and `.heavy` give 700 and 800.
- Small uppercase section captions use `labelMedium` with `letterSpacing: AppType.caps`.
- Text scaling from phone settings is capped once, at the root, by `kMaxTextScale` (1.3).
- Logo wordmark: `AppType.brand` (22) in bars and footer, `AppType.brandLarge` (32) on About.
- Allowed exceptions: splash wordmark, avatar initials, emoji glyphs. `test/typography_guard_test.dart` enforces the rest.

Controls (added)

- Buttons, tabs, top bar items, sidebar items, menu items and pills are all 14. Selected or primary is 800, the rest 700.
- Inputs and body text are 14 too, on the app and the website, so a form never shows a bigger input next to a smaller button.
- Only badges, chips, counters and captions are smaller (12 and 11).

Icons (added)

| Size | Used beside |
|------|-------------|
| 16   | captions, chips, badges, counters |
| 20   | buttons, tabs, menu rows, inputs, body text |
| 24   | icon-only buttons, app bars, bottom bar |
| 32   | cards, empty states, feature tiles |

`AppIcon` snaps any size to this scale (see `AppIconSize` in tokens.dart). Sizes above 32 are decoration.

Spinners and built-in icons (added)

- Every spinner is `AppSpinner` (lib/core/ui/app_spinner.dart). Sizes follow the icon scale (16, 20, 24, 32) and the
  stroke is derived from the size. Never write `CircularProgressIndicator` in a widget.
- The theme sets the size of Flutter's own icons: icon buttons, date picker and menu arrows 24, chip icons 16.
- `test/spinner_guard_test.dart` fails on raw progress indicators, Material `Icons.*`, `Icon(` and dropdowns
  without `iconSize`.
- Not controllable from the theme: the checkbox tick and radio dot are drawn inside Flutter at a fixed size
  relative to the box.

Pop ups and toasts (added)

- Bottom sheets use `AppSheetHandle` (20 high) instead of Flutter's 48 high drag handle. On the website the close
  button floats in the corner, so the gap above a pop up is only the content's own padding.
- Toasts and snack bars take their colours from `ToastStyle.of(context, isError:)`, so light and dark both work.

Dates and times (added)

- One set of helpers in `lib/core/utils/formatters.dart`: `timeAgo` (Just now, 5 minutes ago, 1 hour ago, Yesterday,
  3 days ago, 2 weeks ago, 4 months ago, 2 years ago), `chatListTime`, `dayLabel`, `dayAtTime`, `dateLabel`,
  `dateTimeLabel`, `shortDate`, `clockTime`. Times are 24 hour. The year is shown only when it is not the current one.

Capital letters (added)

- Listing titles use Title Case and names use proper-name case, applied when saved (`lib/core/utils/text_case.dart`:
  `titleCase`, `properName`). Not ALL CAPS. Brand spellings (iPhone) and short acronyms (HP, USB) are kept.

- The same rules run in the database (`supabase/migrations/0040_text_case.sql`, triggers on listings.title,
  profiles.full_name and profiles.seller_display_name), so any client is cleaned the same way. Keep the SQL and
  `text_case.dart` in step; shared cases are in `supabase/tests/text_case.sql` and `test/text_case_test.dart`.
- Mc and Mac surnames: a fixed list of Western names (McDonald, MacKenzie). Malawian Mc- names (Mchenga) are never
  recased.

Social proof (added)

- Website home, guests only: a numbers strip under the hero and a "Why students trust UNI-SHOP" band with three real
  reviews, safety cues (no Create account button: the top bar and sidebars already have one) (`lib/web/web_social_proof.dart`). Data: `social_proof` function in
  `supabase/migrations/0041_social_proof.sql`. Thresholds are in `lib/features/home/data/social_proof.dart`
  (figures under 20 listings, 5 verified sellers, 2 universities or 10 deals stay hidden; reviews need 3).

Sign in and Create account (added)

- `requireAuth` opens Sign in and Create account on the ROOT navigator (full screen). On the website, pages open in a
  nested content navigator, so pushing there would put the sign in screen inside the page that asked.

- Anything that shows a person uses `UserAvatar`: the photo when one is uploaded, the initials (AK) when not. Review
  cards (listing, profile, home social proof) now do too.
- Never write `setState(() => _future = ...)`: an arrow body returns the Future and Flutter throws. Use a block body.
