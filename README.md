# LenDen

Offline Android app for personal udhaar (money lent to and borrowed from
friends) and group bill splits. Flutter, Android only, no internet.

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
- Not yet: Group form, bill save, bill detail, group detail (a group tile opens Edit for now).

## Design tokens

`lib/core/theme/ld_tokens.dart` is generated. After changing
`design/tokens.json`, run:

```
python tool/gen_tokens.py
```

## Android

- Package id `com.lenden.app`, minSdk 24.
- No INTERNET permission in the release app (debug and profile keep it for
  Flutter tooling only).
- `allowBackup=false` and data-extraction rules exclude everything.
- `FLAG_SECURE`: no screenshots, content hidden in Recents.
- Database: Drift on SQLCipher, selected in `pubspec.yaml` under
  `hooks: user_defines: sqlite3: source: sqlcipher`.

## Fonts

The design uses Geist and Geist Mono (OFL). They are not bundled yet; until
then the app falls back to Roboto. To add them, put the TTF files in
`assets/fonts/` and declare the `Geist` and `GeistMono` families in
`pubspec.yaml`.
