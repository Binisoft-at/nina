# Nina icon

Since 1.7.0 the app icon is Nina, the buddy, from the Unison Buddy design system: a soft 3D green
pear with two leaves, holding a bowl of berries, on a deep emerald backdrop – the original render
from "Unison App Icons – Original Look v1.0". It is used as delivered, never redrawn or recoloured:
`AppIcon-1024.png` for iPhone and iPad, the `mac-*.png` sizes for the Mac and the watch's
`AppIcon-1024.png` are that render. Inside the app the same render is the `NinaBuddy` image set
(App/Sources/Components/NinaBuddy.swift, app targets only – the watch and the widgets don't show it).
`icon-1024.png` and `icon-mac-1024.png` here are copies for the README.

The SVGs in this folder are the round-6 icon (a progress ring that sprouts a leaf), kept for
reference; `export.sh` no longer writes any app icon.

## Colours

| Use | Hex |
|---|---|
| Icon backdrop (from the render) | deep emerald, about `#0B6250` → `#07463A` – the same values as `forest` → `forestDeep` |
| Buddy body (never text or buttons) | pear green `#AAD25B`, highlight `#D7E797`, shadow `#6DA241` |
| **Accent, light** (AccentColor) | `#126B4D`, 6.49 : 1 against white, 6.06 : 1 against the paper white `#F8F7F4` |
| **Accent, dark** (AccentColor) | `#3DBE8C`, 6.59 : 1 against the navy card `#1B2438`, 5.53 : 1 against the inner panel `#25314A` |
| **Accent, Increase Contrast** (AccentColor) | `#0B5A3E` light, `#5BD0A4` dark |
| **Accent text on tints** (`accentInk`) | `#126B4D` light, the mint `#8DDDC0` dark (6.48 : 1 on its tint over the navy card) |
| **Action fill** (white labels: buttons, chips, the toolbar's ✓ and Save) | `#126B4D` light, `#16835F` dark (white on it 6.49 / 4.72 : 1) |
| **Forest** (widget, watch and celebration backgrounds) | `#0B6250` → `#07463A`; white text 7.30 : 1, lime `#C8F25A` 5.67 : 1, the mint 4.60 : 1 |
| **Calorie ring** | `#3F8F3A` → `#126B4D` light, `#AAD25B` → `#3DBE8C` dark (the buddy's pear green to the emerald) |
| Screens, cards, inner panels (iPhone, iPad) | Unison's: `#F8F7F4` page / white cards / `#EFEEE9` light, `#111727` / `#1B2438` / `#25314A` dark – every List and Form takes them (`.ninaListSurface()`, `.ninaRowSurface()`); the Mac keeps the system's window colours, the watch black |

The accent is the emerald of Unison's Nina (its accent text and action fill `#126B4D`, brand
`#16835F`). Dark takes `#3DBE8C`, between the brand and Unison's mint: the accent is also the app's
tint, and as text it reaches 6.59 : 1 on the navy card; buttons with a white label take the action
fill instead (`.ninaFillTint()` for filled swipe actions). The toolbar's confirm buttons (Save,
Done) are green text on the glass like Cancel on iPhone and iPad – the accent, `.ninaConfirmTint()` –
and the action fill on the Mac, which fills its default button.

## Design system (in the app)

All colours, type, spacing, radii, materials, motion and haptics are tokens in
`Shared/UI/NinaTheme.swift` (app, Mac, watch and widgets); the shared gauges are in
`Shared/UI/NinaGauges.swift` and the ring in `Shared/UI/Rings.swift`; the components (cards, pills,
buttons, rows, number entry, sheets, phase timeline, celebrations, chart style) are in
`App/Sources/Components/`. The `AccentColor` colour sets of the app and the widgets carry the same
light, dark and Increase Contrast values as `NinaPalette.accent`. The watch's is the mint `#8DDDC0`
in every variant: the watch always sits on forest, where the accent green disappears, and watchOS
draws page titles and back chevrons in it (4.60 : 1 on forest). Every token and component is on
the gallery screen – open the app with `-Demo -DemoScreen gallery` (or `gallery:<section>`, e.g.
`gallery:pills`); CI screenshots it in light, dark and large text, and prints each colour's hex and
contrast there.

## Files

| File | What |
|---|---|
| `icon.svg` | iOS / iPadOS light (any) appearance, and the watchOS icon: 1024 × 1024, full bleed |
| `icon-dark.svg`, `icon-tinted.svg` | iOS dark and tinted appearances |
| `icon-mac.svg` | macOS: the same artwork in the 824 × 824 continuous-corner shape (radius 185.4) with a shadow |
| `mark.svg` | the glyph alone on transparent (`NinaMark` image set, no longer shown in the app) |
| `render.js`, `export.sh` | renderer (Playwright / headless Chromium) and the export of the mark |
| `icon-1024.png`, `icon-mac-1024.png` | copies of the current app icon (README, Mac) |
| `contact-sheet.png` | the round-6 icon's appearances and small sizes |

All five SVGs draw the same glyph with the same coordinates (ring centre 512, 556, radius 234,
134 thick, open from −20° to 46°; leaf at `translate(447.94 319.57) rotate(44)`).

## Re-render

```bash
bash design/export.sh
```

Run it from the repo root. It needs node with Playwright (headless Chromium) and ImageMagick
(`magick` or `convert`). It only rewrites the `NinaMark` image set; the app icons come from the
Unison package and are never generated. With the same Chromium and ImageMagick versions, a re-run
writes byte-identical files, so only real changes show up in git.
