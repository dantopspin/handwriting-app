# App spec, version 1 (locked 31 Dec 2026)

SCOPE_V1.md is newer: where the two differ, it wins once the user has agreed to it.

Items marked (assumed) were not confirmed by the user yet.

## Platform
- iOS 18.0 and later. iPhone and iPad, both in 1.0 (user, 31 Dec 2026).
- Swift 6, SwiftUI. Published from the user's existing App Store Connect account.
- Apple components wherever one exists. Custom code only for the pen engine, the paper canvas,
  the letter-capture pad and the ink export.

| Need | Apple component |
|---|---|
| Navigation | NavigationStack, large titles, toolbar |
| Pages list | List / LazyVGrid, swipeActions, contextMenu, searchable |
| Style panels | sheet with presentationDetents, Form, Picker(.segmented), Slider, ColorPicker |
| Text entry | TextEditor, PhotosPicker, fileImporter |
| Letter capture | Own touch pad, whole words in letter boxes (built and working in HandTest) |
| Purchases | StoreKit 2 (reuse AfterFrame's Store.swift) |
| Sharing | ShareLink, UIPrintInteractionController |
| PDF | Core Graphics, vector ink, A4 or US Letter by region |
| Nothing to show | ContentUnavailableView |
| Storage | SwiftData |
| Icons | SF Symbols |

## In version 1
1. Type or paste text and watch the pen write it.
2. Built-in printed handwritings, with a neatness slider.
3. Your own handwriting, learned from letters you write with a finger or Apple Pencil.
4. Paper: blank, lined, grid, dots. Pens: ballpoint, fountain, gel, felt tip. Ink colours.
5. Multi-page documents saved on the device.
6. Export: Photos, PDF, share, print.
7. Pro, restore purchases, settings, privacy, credits page (required by CC BY).
Works offline. No account, no ads.

## Not in version 1
Non-Latin scripts, card for each name, Android, web. (Joined-up writing, maths, tables, imports, dictation, desk
pictures and iPad are in: see SCOPE_V1.md.) English and Latin-alphabet languages only (assumed).

## Free and Pro (same as Penhand, US prices)
- Free: writing with every handwriting, paper and pen; your own handwriting; unlimited pages.
- Free also: share a picture with the watermark (agreed 31 Dec 2026; differs from Penhand).
- Pro: no watermark, PDF, print, ink only, desk picture.
- $3.99 monthly (first month $2.99, new subscribers) / $19.99 yearly / $39.99 lifetime.

## Engine quality bar before launch
- A full page is readable without help, and repeated letters differ.
- Same text + style + seed gives the same page. Preview and export match exactly.
- No crash or blank word on emoji or unsupported characters: fall back to a printed glyph.
- Writing one page never freezes scrolling; speed target set after the penStroke test.

## Design rules (user, 31 Dec 2026: native Apple first, lightly adapted to our brand)
- Font: San Francisco through system text styles. No serif (new look, 1 Jan 2027).
- Colour: Apple's semantic colours for backgrounds, cards, labels and separators, so Dark Mode
  works. One brand tint as AccentColor: #1B55C4 light, #8FB4FF dark.
- Components: standard SwiftUI, unmodified. System bars and buttons look like Liquid Glass on
  iOS 26 and later, and classic on iOS 18; never draw our own glass.
- Brand lives in the icon (ivory nib on navy), the tint and the paper. Occasion colours appear
  on the paper only, never on the controls.
- Occasion sets: Thank you, Love, Wedding, Condolence, Study, Everyday. Every part can be changed.
- Boards, Heritage page: https://claude.ai/artifact/SbtHidLA4x7mi494wvjXAR

## Depth and texture (direction approved by the user, 31 Dec 2026: "we'll keep it", polish a little)
- Depth goes on real objects: paper stacks, pens, ink, letter tiles, and the one main button.
- Navigation bars, lists, sheets, switches and sliders stay standard SwiftUI, even where the
  boards draw them with extra depth.
- iOS 18 tools: gradients, layered shadows, ShapeStyle inner shadows, Canvas. Paper grain is one
  small tiled image. Shadows need a separate, softer version in Dark Mode.
- One light source, from above. Text stays flat and high contrast. Exports have no app shadows.
- Respect Reduce Motion and Increase Contrast. Check scrolling on a real, older iPhone.
- Boards: "With depth and texture" row on the Heritage page.

## Still to choose
Do not use Ralph Lauren's name, polo player, crest or patterns copied from it.
Cursive matters more in this direction: decide after the penStroke test.
Name: NOT DECIDED (user, 31 Dec 2026). "Escritoire" is only the internal folder name; the Home Screen says "Letters (test)". Earlier idea: Escritoire (no US App Store matches on 31 Dec 2026). Dearly, Blot and Marginal
are all used by existing apps.
Final name still needs an App Store and trademark check. Then the bundle ID.
Order: penStroke page test -> engine -> app screens -> TestFlight -> App Store.

## Built 31 Dec 2026: the new app (unnamed), in HandTest/Escritoire
- Screens: Pages, Write, Pen and ink, Your hand, plus search, a small Settings sheet and Credits.
- Same engine as Hand Test, with four pens, ruled and grid paper, and pages that redraw exactly the same.
- Three built-in hands (Easy, Upright, Quick) come from UJI Pen Characters v2 (CC BY 4.0), credited in the app.
- Your hand: 9 short phrases cover every small letter; 8 optional ones add capitals and numbers. Letters not
  written yet come from the Upright hand.
- Built: save to Photos, share as image or PDF, print, copy, ink only (clear PNG). Long letters are cut between
  lines into several sheets. The free version's mark is at the foot of each sheet.
- Not built yet: first-run introduction, app icon. Pro is built; buying is not tested yet.
- Not supported yet: Russian and other non-Latin letters, joined-up writing.
