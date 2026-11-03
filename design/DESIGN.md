# Audi Sport MMI: cluster design rules

Display: NX4832K035, portrait 320x480. **Visible area is y 0-419.** Rows 420-479 are hidden by the mount, so nothing meaningful goes there. Hidden helper components (oilp, clt, knock, rpm at y >= 420) are fine where they are.
Mode: Operate. The cluster is read at a glance while driving, so every mark must carry information. The source of truth is `design/src/Design.cs`; rebuild with `design/src/build.ps1`, check with `verify.ps1`, and regenerate the preview page with `index.ps1`.

## 1. Colour tokens

Only one hue is used, red on black. Every pixel is `level x INK`, quantised to RGB565, so the art can never drift to grey, white or another hue (`verify.ps1` checks that G = 0 everywhere).

| Token | Level | RGB565 | Shows as | Use | Contrast on black |
|---|---|---|---|---|---|
| `BG` | 0 | `0x0000` | #000000 | ground, inside every value box | - |
| `INK` | 1.00 | `0xE003` | (231,0,24) ≈ #E0001B | all text, values, units, the warning field, warning icons | 4.41:1 |
| `DIM` | 0.33 | `0x4801` | (74,0,8) | rules, page-identity icons, tap chevron, preview outlines | 1.29:1 |

- `DIM` is **never used for text**. At 1.29:1 it is decoration only. It works because the information it marks is also given by position or by words.
- Font anti-aliasing produces intermediate levels of the same ramp, which is expected.
- No gradients and no glows: every fill is flat.
- Component colours for the HMI: `bco = 0` (black), `pco = 57347` (0xE003).

## 2. Grid

- Side margins are 20 px, so content runs from x 20 to x 300. The warning field is the only element that bleeds edge to edge (0-320).
- Header: "Audi Sport MMI" in font 0, cell top at y 14 (caps y 19-31). A `DIM` rule spans y 44-45, x 20-300.
- Data rows are positioned by the fixed value boxes:
  - **Value**: right-aligned in its box (xcen 2, ycen 1).
  - **Label**: left-aligned at x 20, on the same baseline as the value.
  - **Unit**: left-aligned 5 px after the box's right edge, on the same baseline.
- Baselines:
  - font-1 row in a 30 px box at y: baseline = y + 24 (cell top y-2, digit ink y+4 … y+24)
  - font-0 label: cell top = baseline - 17
  - font-2 hero in an 81 px box at y 106: digit ink y 122-170, baseline 170
- Rules sit halfway between the ink of the neighbouring rows, never inside a value box:
  - Overview group rules: y 170 and y 268. They split the rows into pressures, temperatures and mixture.
  - Detail-page section rule: y 205, between the hero and the secondary rows.
- Hero label (detail pages): font 0, baseline at y 97. That leaves 25 px above the hero digits and 51 px below the header rule, so the space above a heading is larger than the space below it.
- Page-identity icon (detail pages): right-aligned to x 300, top at y 62, in `DIM`.
- Tap mark: a 2 px `DIM` chevron with its tip at (300, 403), inside the invisible b0/b1 button (242,391,74,25).
- Spacing steps used: 2 (rule), 5 (value→unit), 14 (warning line gap), 20 (margins), 24-25 (field padding, label→hero).

## 3. Type roles

All type is Audi Type Bold. Text drawn into a background is rendered from the project's own `.zi` fonts by `design/src/ZiFont.cs` (decoder documented in that file), so baked labels and live values come from the same bitmaps.

| Role | Source | Cell / cap height | Where |
|---|---|---|---|
| Hero value | **font 2** = Audi Type 80px | 80 / 49 px digits | map, wbo, oilt hero boxes (live) |
| Value | **font 1** = Audi Type 35px | 35 / 21 px | all row values (live) |
| Warning message | Audi Type 35px (same bitmaps as font 1), uppercase, tracking +1 | 35 / 21 px | knocked out of the warning field |
| Label, header, hero unit | **font 0** = Audi Type 23px | 23 / 13 px | row labels, hero labels, "Audi Sport MMI", t0 "kPa", the C of pic 100 |
| Unit | Lettering cropped from the incumbent pic 91 (Audi Type, about 11 px cap) | - | kPa, bar, °C, λ, % after row values |

- All three fonts have tabular digits (equal advance: 13 / 19 / 43 px), so right-aligned values do not jitter.
- Labels are sentence case and written out in full ("Throttle Position", "Ethanol Content"). Uppercase is reserved for warnings.
- Units cannot come from the `.zi` files because those fonts have no ° or λ glyphs, and font 0's "kPa" (34 px) does not fit the 30 px between box and margin. If you need a new unit, crop it from `pics/orig` or `assets` as `Design.AddUnit` does.

## 4. Line weights

- Rules are 2 px, `DIM`, and full content width.
- Minimum drawn stroke is 2 px, including the chevron, the degree ring and the dead-zone dashes in the preview.
- Pixel-art warning icons are solidified: thresholded, then morphologically closed with a 3x3 element. This fills the 1 px grid seams of the incumbent art. The only strokes narrower than 2 px left are the tips of the knock spark.

## 5. Page patterns

**Data page:**
- header
- either six peer rows (overview), or a hero block followed by three rows (detail pages)
- tap mark

The hero block on a detail page has:
- a label
- the font-2 value
- a unit (t0 or pic 100)
- an identity icon in `DIM`

**Warning page (pic 95-99)**, for full-attention alerts:
1. An `INK` field from y 16 to 119 (104 px), running the full width.
2. A two-line message in black knockout, 35 px uppercase, left-aligned at x 20, vertically centred (24 px padding above and below the caps):
   - line 1: subject (OIL PRESSURE, COOLANT TEMP, OIL TEMP, KNOCK, BRAKE)
   - line 2: condition (LOW, HIGH, DETECTED, CHECK)
3. The icon in solid `INK`, centred horizontally between the field and y 391.
4. No header and no values. Tap mark at the bottom right.
- Black on `INK` gives the same 4.41:1 as `INK` on black, and the message is large bold text (3:1 rule).

## 6. Hard rules for new pages

1. Never move or resize a value box. Every box must be pure black in the background (`verify.ps1` lists the boxes; add new ones there).
2. Use `INK` for anything that must be read, and `DIM` only for structure.
3. Align label, value and unit on one baseline.
4. Use no fourth text size: the three font roles plus unit crops are enough.
5. Draw nothing below y 419 in a background.
