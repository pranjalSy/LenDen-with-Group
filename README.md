# LenDen

Android app for personal udhaar (money lent to and borrowed from
friends) and group bill splits. Flutter, Android only. Entries stay on the phone;
the internet is used only for ads, and the app asks for it (see "Internet").

- PRD and build plan: https://claude.ai/artifact/1vrkT3YtSSwun7U5UMYNK5
- TRD: https://claude.ai/artifact/7bEHGmpPoFWDGRZLgUDw7G
- Design system: https://claude.ai/artifact/RX5Xq75LDowgHvpXD4edSk
- Screen mock-ups: https://claude.ai/artifact/YHQ4QNTRVw3fJxbSse9vAH

## Run

```
flutter pub get
flutter test
flutter run            # with an Android phone connected (USB debugging on)
```

## Layout

```
lib/
  main.dart, app.dart     # entry, MaterialApp.router, light/dark theme
  core/
    money/                # Money (paise, never double), formatter, parsing
    router/               # go_router, app shell with the glass nav bar
    settings/             # app settings (theme, currency, number format)
    theme/                # tokens (generated) and ThemeData
  features/<feature>/ui   # home, contacts, groups, settings, lenden (forms)
  shared/widgets/         # glass, nav bar, amount text, cards, empty state
design/tokens.json        # copy of the design system tokens
tool/gen_tokens.py        # tokens.json -> lib/core/theme/ld_tokens.dart
```

Each feature later gets `data/`, `logic/` and `ui/` folders (see the build plan).

## App lock (Phase 2)

- `bootstrap.dart` opens the encrypted DB and reads settings before the app
  starts; "Reset app" closes and deletes everything and runs it again.
- `core/security/`: PIN and security answer are Argon2id hashes (19 MiB,
  2 iterations) with random salts in the Keystore; 5 wrong PINs wait 30 s,
  5 wrong answers wait 5 min, and the counts survive a restart.
- The router sends a first launch to onboarding and a locked app to `/lock`;
  coming back after 60 s in the background locks again.
- `tool/bench_argon2.dart` measures the hash time (target under 1 s).

## Personal lenden (Phase 4, first part)

- `features/lenden/data/lenden_repository.dart`: friends with balances (SQL), month lists, add/edit/delete/restore, the 10-second double-tap check.
- Lent / Borrowed form (`/entry/new?kind=gave|took&personId=`, `/entry/:id/edit`), friend picker (pick or type a new name), date sheet.
- Home and a friend's ledger (`/contacts/:personId`) list the month's entries by day; swipe left for Edit / Delete, a full swipe deletes, Undo for 5 seconds.
- Contacts tab: search, Recent (5), friends A to Z, Add by name.
- Settle up sheet on the ledger: part or full, "You owe" side, Undo; Edit on a settlement reopens it.
- Phone contacts (READ_CONTACTS, read only, kept in memory): a card asks for access (or opens app settings), then All contacts A to Z with friends matched by the last 10 digits; tapping a contact starts their first entry (number choice, rename if the name is taken). The friend picker lists contacts too.
- Period calendar (`core/period.dart`, `lenden/ui/period_sheet.dart`): tap the pill on Home or a ledger; Month mode (year + 12 months), Custom range (first day, last day), chips This month / Last month / Last 3 months / This year, dots on days and months with entries, no future. Arrows move by the period's size.
- Delete friend from the ledger's ⋯ menu: a dialog warns when money is still open and says how many entries go with them; entries, group places and bills left empty are deleted in one transaction. No Undo.
- Settings: Week starts on Monday / Sunday (`week_start`), used by both calendars. Swiping the period bar and summary sideways changes the period.

## Group split (Phase 5)

- `features/split/logic/split_engine.dart`: pure Dart split maths (TRD "Split engine"). Equal split of what the hand-typed (locked) shares leave; leftover paise go to the user, or the first open friend. Actions: set total, type a share, tick/untick, unlock, Split equally, pick a saved group, Add someone; `checkForSave`.
- Tests: all 12 TRD cases plus more PRD rules (`test/features/split_engine_test.dart`).
- Groups tab (screen 6) and New / Edit group (screen 8): emoji or icon, unique name, members from contacts or by name (new friends are made on save), Delete group (bills stay). `features/groups/data/groups_repository.dart` with each group's net from its own bills and settlements.
- Group form (screen 5, `split/ui/group_form_screen.dart`): total, title, group (or none), date, Split between with ticks, typed shares with a lock, Split equally, Add someone, "You'll get from N friends", note. `split/data/bills_repository.dart` saves the bill and one entry per friend in one transaction (entry ids kept on edit), and loads it back. The bill's title is stored in bills.note ('' if none); the form's note goes on each share.
- Swipe Edit on a bill share opens the whole bill; Delete removes that share, and the bill too when it was the last (Undo brings both back).
- Bill detail (`/bills/:id`): what you paid, each share, the note, Edit and Delete bill.
- Group detail (`/groups/:id`, screen 7): this group's net, total spent, your share, paid back, members with their group amounts, bills and group settlements; Split a bill and Settle up from there. A group settlement carries entries.group_id and is limited to what that friend owes in the group. A Bill tile on Home opens its group (or the friend).
- Home's title is the `Wordmark` (D in brand green), shared with the splash.

## Settings (Phase 6, first part)

- Settings tab (screen 12): profile name (pencil), Security (Change PIN, fingerprint switch, Security question), Appearance (Theme), Money (Currency, Number format, Week starts on), Data (Contacts access), and Delete all data in red.
- `/settings/pin`, `/settings/question`, `/settings/delete` first ask for the current PIN (`ConfirmPinView`, same 5-tries wait as the lock). Delete all data then asks twice and resets the app.
- CSV backup (`features/import_export`): Export CSV warns that the file isn't encrypted, then shares `lenden-backup-YYYY-MM-DD.csv` (UTF-8 with BOM, TRD v1 plus title, phone, icon_kind, icon_value). Import CSV picks a file (max 10 MB), lists bad lines (nothing written), or previews a Merge (same → skip, changed → your choice, new → add, no id and same friend/day/amount → maybe duplicate) or Replace all; both run in one transaction. Hand-made CSVs with only record_type, person_name, type, amount and date work.
- PDF report (`import_export/data/pdf_report.dart`): A4, LenDen, your name, date and currency, a summary of every friend's balance with totals, then a bank-style statement per friend: oldest first, You gave and You took columns, and the balance after every entry. From Settings › Export PDF report (all friends or one) or a friend's ⋯ menu. Roboto from the Flutter SDK (Apache 2.0, has ₹) is bundled in `assets/fonts/pdf/`.
- Motion: screens move iOS style (`CupertinoPageTransitionsBuilder`; swipe from the left edge goes back). After the PIN, Home is built unseen and moves in when ready (`lib/core/router/root_pages.dart`). Vibrations for each moment are in `lib/core/feel.dart`; the app has no sounds.
- Glass level (Appearance): Frosted (default) or Solid for the nav bar. High contrast, Android 9 or lower and low-RAM phones always get Solid (`solidGlassProvider`, asked from `MainActivity.kt` at startup).
- Not yet: the Full glass level (a shader; needs profiling on a real phone).

## Polish (Phase 7)

- `test/performance_test.dart`: 10,000 entries across 200 friends; friends, totals, a month and a ledger each load in a few ms on the PC (TRD target: under 300 ms on a mid-range phone).
- `test/large_text_test.dart`: every main screen at phone size with text at 1.5x and 2x; any overflow fails. Amounts at the end of rows shrink to fit, long names and labels end in "…".

## Logo and icons

The mark is "Rupaya chakra": a rupee inside two arrows with solid heads going round (money goes out and comes back), white and mint on brand green #0F5C45.
- Android: `res/drawable/ic_launcher_foreground.xml` (adaptive), `ic_launcher_monochrome.xml` (themed icon), `splash_icon.xml`.
- In the app: `shared/widgets/logo_mark.dart` (`LogoPainter`, `LogoMark`), used on the Welcome screen.
- Splash: Android draws the mark (`splash_icon.xml`, always dark green) and the LenDen wordmark (`drawable[-night]-*/splash_branding.png`, 200 x 80 dp, 60 dp from the bottom); then `shared/widgets/splash_view.dart` shows the same picture while the database opens (at least 800 ms), fading into the app.
- PNGs (legacy `mipmap-*/ic_launcher.png`, `design/icon/play_store_512.png`, the splash wordmark) are drawn by `flutter test tool/gen_icons_test.dart`.

## Design tokens

`lib/core/theme/ld_tokens.dart` is generated. After changing
`design/tokens.json`, run:

```
python tool/gen_tokens.py
```

## Android

- Package id `com.lenden.app`, minSdk 24.
- `INTERNET` is only for ads and for checking that there is internet.
- Internet: after the PIN, the app can't be used without it (`lib/features/online`). A popup covers everything until Android reports working internet, then goes by itself; the PIN, onboarding and the database need none.
- `allowBackup=false` and data-extraction rules exclude everything.
- Back: closes the keyboard, then the + menu, then goes from a tab to Home; on Home
  a second press within 2 seconds leaves the app (`app_shell.dart`).
- Screenshots are allowed: `FLAG_SECURE` was removed on purpose, so the app's
  content also shows in Recents.
- Database: Drift on SQLCipher, selected in `pubspec.yaml` under
  `hooks: user_defines: sqlite3: source: sqlcipher`.

## Fonts

The design uses Geist and Geist Mono (OFL). They are not bundled yet; until
then the app falls back to Roboto. To add them, put the TTF files in
`assets/fonts/` and declare the `Geist` and `GeistMono` families in
`pubspec.yaml`.

## Ads

`lib/features/ads/ads.dart`: one AdMob banner at the end of Home and of Groups; never on the
lock screen, forms or a friend's ledger. Google's consent form runs first where it is needed,
requests ask for non-personalised ads, and nothing from the ledger is sent. Tests run with ads off.
Google's test IDs are used until you set your own (never tap your own live ads):

- App ID: `admobAppId=ca-app-pub-...~...` in `android/gradle.properties`
- Banner: `--dart-define=ADMOB_BANNER_ID=ca-app-pub-.../...` on the build command

## Release

1. Make the upload key once, and keep the file and passwords somewhere safe outside this folder:
   `keytool -genkeypair -v -keystore android/upload.jks -alias upload -keyalg RSA -keysize 2048 -validity 10000`
2. Create `android/key.properties` (ignored by git) with `storeFile=upload.jks`, `storePassword`,
   `keyAlias=upload` and `keyPassword`. Without it the debug key signs the build and Play refuses it.
3. `flutter build appbundle --release --dart-define=ADMOB_BANNER_ID=...`

A phone that has a debug-signed LenDen cannot update to this one: export a CSV backup first,
uninstall, install, import.

Play texts: `docs/privacy-policy.md` (also shown in the app) and `docs/play-data-safety.md`.
What is left to do for privacy and Play: `docs/legal-checklist.md`.
