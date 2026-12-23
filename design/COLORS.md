# LenDen colour reference

Every colour the app uses, where it lives in code, and how to change it.

- App colours (both themes) come from [`tokens.json`](tokens.json). After editing it, run
  `python tool/gen_tokens.py` to regenerate `lib/core/theme/ld_tokens.dart`. Never edit
  `ld_tokens.dart` by hand.
- The PDF report, the logo and the Android splash or launcher have their own values (sections 5 to 7).
- Contrast figures are WCAG ratios. Body text needs 4.5:1 or more.

## 1. Lent and borrow: same depth, different hue

Lent ("You gave", "You'll get", +amount) is green; borrow ("You took", "You owe", −amount) is
orange. In each theme the two are tuned to the same depth (luminance), so neither one looks
louder than the other. The word and the + or − sign always go with the colour.

| Where       | Lent (get) | Borrow (owe) | Luminance  | Contrast on page | Contrast on card |
| ----------- | ---------- | ------------ | ---------- | ---------------- | ---------------- |
| Dark theme  | `#2B9A6A`  | `#D46A1F`    | 0.247 / 0.244 | 5.9 / 5.9 (on `#000000`) | 5.5 / 5.4 (on `#0E0E0E`) |
| Light theme | `#0D7550`  | `#9A5A08`    | 0.134 / 0.142 | 5.3 / 5.1 (on `#F6F7F5`) | 5.7 / 5.5 (on `#FFFFFF`) |
| PDF report  | `#0D7550`  | `#A15C07`    | 0.134 / 0.152 | 5.7 / 5.2 (on white) | |

The PDF used the brand green `#0F5C45` for "You'll get" until December 2026 (8.0:1, much darker
than the amber); it now uses the light theme's `get` green. The D in LenDen stays brand green.

In the entry form the amount box border, the cursor and the Save button take the lent colour
for Lent and the borrow colour for Borrowed.

## 2. Light theme (29)

| Token           | Value                       | Used for                               |
| --------------- | --------------------------- | -------------------------------------- |
| `bg`            | `#F6F7F5`                   | App background                         |
| `surface`       | `#FFFFFF`                   | Cards                                  |
| `surface2`      | `#EEF1EF`                   |                                        |
| `sheet`         | `#FFFFFF`                   | Bottom sheets and dialogs              |
| `surface3`      | `#E4E8E6`                   | Fields, chips, icon buttons            |
| `hairline`      | `#E1E5E2`                   | Card borders, dividers                 |
| `borderControl` | `#7E8782`                   | Checkbox and radio border              |
| `text`          | `#0E1411`                   | Main text                              |
| `textSecondary` | `#58625D`                   |                                        |
| `textTertiary`  | `#606964`                   | Hints, placeholders                    |
| `brand`         | `#0F5C45`                   | Main green: buttons, the D in LenDen   |
| `onBrand`       | `#FFFFFF`                   | Text on green buttons                  |
| `brandTint`     | `#0F5C45` at 12% (`0x1F0F5C45`) | Selected and pressed states       |
| `get`           | `#0D7550`                   | You'll get, +amount                    |
| `owe`           | `#9A5A08`                   | You owe, −amount                       |
| `danger`        | `#B42318`                   | Delete, errors                         |
| `dangerTint`    | `#B42318` at 10% (`0x1AB42318`) |                                    |
| `focus`         | `#0F5C45`                   | Focus ring                             |
| `glassFill`     | `#FFFFFF` at 62% (`0x9EFFFFFF`) | Nav bar glass                      |
| `glassRim`      | `#FFFFFF` at 55% (`0x8CFFFFFF`) |                                    |
| `glassRimLow`   | `#FFFFFF` at 8% (`0x14FFFFFF`)  |                                    |
| `glassContour`  | `#0E1411` at 10% (`0x1A0E1411`) |                                    |
| `navPill`       | `#FFFFFF`                   | Selected tab pill                      |
| `plusOpen`      | `#0E1411`                   | + button while its menu is open        |
| `onPlusOpen`    | `#FFFFFF`                   |                                        |
| `glassSolid`    | `#FFFFFF`                   | + menu items, nav bar at Solid level   |
| `scrim`         | `#000000` at 35% (`0x59000000`) | Behind the + menu                  |
| `snack`         | `#1C211F`                   | Undo bar                               |
| `onSnack`       | `#FFFFFF`                   |                                        |
| `snackAction`   | `#6CC79E`                   | The Undo text                          |

## 3. Dark theme, OLED (29)

| Token           | Value                       | Notes                                  |
| --------------- | --------------------------- | -------------------------------------- |
| `bg`            | `#000000`                   |                                        |
| `surface`       | `#0E0E0E`                   |                                        |
| `surface2`      | `#161616`                   |                                        |
| `sheet`         | `#161616`                   | One step lighter than cards            |
| `surface3`      | `#212121`                   |                                        |
| `hairline`      | `#262626`                   |                                        |
| `borderControl` | `#636363`                   |                                        |
| `text`          | `#EDEDED`                   |                                        |
| `textSecondary` | `#A3A3A3`                   |                                        |
| `textTertiary`  | `#8A8A8A`                   |                                        |
| `brand`         | `#2B9A6A`                   | Was `#6CC79E` until December 2026      |
| `onBrand`       | `#000000`                   | 5.9:1 on `brand`                       |
| `brandTint`     | `#2B9A6A` at 14% (`0x242B9A6A`) |                                    |
| `get`           | `#2B9A6A`                   | Was `#6CC79E`                          |
| `owe`           | `#D46A1F`                   | Was `#E6A85C`                          |
| `danger`        | `#F27A72`                   |                                        |
| `dangerTint`    | `#F27A72` at 14% (`0x24F27A72`) |                                    |
| `focus`         | `#2B9A6A`                   |                                        |
| `glassFill`     | `#141414` at 60% (`0x99141414`) |                                    |
| `glassRim`      | `#FFFFFF` at 16% (`0x29FFFFFF`) |                                    |
| `glassRimLow`   | `#FFFFFF` at 4% (`0x0AFFFFFF`)  |                                    |
| `glassContour`  | `#000000` at 60% (`0x99000000`) |                                    |
| `navPill`       | `#FFFFFF` at 14% (`0x24FFFFFF`) |                                    |
| `plusOpen`      | `#212121`                   |                                        |
| `onPlusOpen`    | `#EDEDED`                   |                                        |
| `glassSolid`    | `#161616`                   |                                        |
| `scrim`         | `#000000` at 55% (`0x8C000000`) |                                    |
| `snack`         | `#262626`                   |                                        |
| `onSnack`       | `#EDEDED`                   |                                        |
| `snackAction`   | `#6CC79E`                   | Kept light on purpose, see below       |

`#6CC79E` now appears only as the Undo text, in both themes. The new `#2B9A6A` would be 4.3:1
on the dark Undo bar, under the 4.5:1 that small text needs; `#6CC79E` is 7.4:1 there.

## 4. Shadows

| Theme | Token         | Colour                          | Offset and blur             |
| ----- | ------------- | ------------------------------- | --------------------------- |
| Light | `shadowFloat` | `#0E1411` at 14% (`0x240E1411`) | y 10, blur 28               |
| Light | `shadowPill`  | `#0E1411` at 18% (`0x2E0E1411`) | y 4, blur 12, spread −4     |
| Light | `shadowPlus`  | `#000000` at 16% (`0x29000000`) | y 6, blur 16, spread −6     |
| Dark  | `shadowFloat` | `#000000` at 70% (`0xB2000000`) | y 10, blur 28               |
| Dark  | `shadowPill`  | none                            |                             |
| Dark  | `shadowPlus`  | `#000000` at 50% (`0x80000000`) | y 6, blur 16, spread −6     |
| Both  | Lent/Borrowed selected segment | `#000000` at 8% | y 1, blur 6 (in `lenden_form_screen.dart`) |

## 5. Logo and app icon (same in both themes)

In `lib/shared/widgets/logo_mark.dart` and `android/app/src/main/res/drawable/`.

| Part             | Value     |
| ---------------- | --------- |
| Background green | `#0F5C45` |
| Arrows (mint)    | `#7FD8B4` |
| ₹ sign           | `#FFFFFF` |

## 6. PDF report

In `lib/features/import_export/data/pdf_report.dart`. Always light, whatever the app theme.

| Part                    | Value     |
| ----------------------- | --------- |
| Green, D in LenDen      | `#0F5C45` |
| Green, You'll get       | `#0D7550` |
| Amber (You owe)         | `#A15C07` |
| Muted text              | `#5E6762` |
| Table lines             | `#E2E6E3` |
| Table header tint       | `#EAF4EF` |

## 7. Android splash and launcher

In `android/app/src/main/res/values/colors.xml` (light) and `values-night/colors.xml` (dark).
Keep `ld_brand` equal to the theme's `brand` when that changes.

| Theme | Name             | Value     |
| ----- | ---------------- | --------- |
| Light | `ld_bg`          | `#F6F7F5` |
| Light | `ld_brand`       | `#0F5C45` |
| Light | `ld_on_brand`    | `#FFFFFF` |
| Dark  | `ld_bg`          | `#000000` |
| Dark  | `ld_brand`       | `#2B9A6A` |
| Dark  | `ld_on_brand`    | `#000000` |
| Both  | `ld_launcher_bg` | `#0F5C45` |
| Both  | `ld_logo_mint`   | `#7FD8B4` |
| Both  | `ld_logo_white`  | `#FFFFFF` |

## 8. Colour families

- Green (brand, get): `#0F5C45`, `#0D7550`, `#2B9A6A`, `#6CC79E`, `#7FD8B4`, `#EAF4EF`, plus the tints.
- Amber and orange (owe): `#9A5A08`, `#D46A1F`, `#A15C07`.
- Red (danger): `#B42318`, `#F27A72`, plus their tints.
- Light neutrals: `#F6F7F5`, `#FFFFFF`, `#EEF1EF`, `#E4E8E6`, `#E1E5E2`, `#E2E6E3`, `#7E8782`,
  `#58625D`, `#606964`, `#5E6762`, `#0E1411`, `#1C211F`.
- Dark neutrals: `#000000`, `#0E0E0E`, `#141414`, `#161616`, `#212121`, `#262626`, `#636363`,
  `#8A8A8A`, `#A3A3A3`, `#EDEDED`.
