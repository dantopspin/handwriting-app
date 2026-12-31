# Handwriting app: source review (31 Dec 2026)

Status: penStroke has been downloaded and tested outside this folder (see round 2). No outside code is
in our app yet. Licences were read from each repo or dataset page. This is not legal advice.

Goal: our own app that does what Penhand does, with our own name, icon, text and code.
Nothing is taken from Penhand's site, app or model.

## Friend's rule
Code, weights AND training data must be MIT, Apache-2.0, BSD, Unlicense or CC0.
No GPL/AGPL, unlicensed, research-only or non-commercial material.

## DECIDED (31 Dec 2026): SIL Open Font License is allowed, for handwriting fonts
Rules: put each font's copyright line and licence in the app's credits; never sell the letters on their own; converted
letters stay under the OFL; do not use a Reserved Font Name for a converted hand, so every hand gets a name of our own.
Fonts under Apache-2.0 (such as Homemade Apple) were already allowed.

## DECIDED (31 Dec 2026): CC BY 4.0 is allowed
Added to the friend's list, with credit. The app needs a credits page covering penStroke's
CREDITS.md (UJI v2, Pendigits, PluColl, Omniglot's MIT notice, Hershey acknowledgement).

## Verdicts
| Source | Found by | Verdict | Why |
|---|---|---|---|
| steveruizok/perfect-freehand | Friend | USE | MIT. Port to Swift ourselves, keep the notice |
| tmarkovski/longhand InkCore, InkRender | Both | USE | MIT or Apache-2.0 |
| tmarkovski/longhand InkGraves | Friend | USE CODE ONLY | Its package target bundles graves-v2.bin: remove that resource |
| tmarkovski/longhand InkCalligrapher, all .bin | - | NEVER | Unlicensed / IAM-derived |
| breitburg/graves-handwriting-mlx | Friend | CODE/IDEAS ONLY | Unlicense, but bundled weights come from sjvasquez |
| X-rayLaser/pytorch-handwriting-synthesis-toolkit | Both | CODE ONLY | MIT; pipeline and data are IAM-OnDB |
| swechhasingh/Handwriting-synthesis | Friend | CODE ONLY | MIT; origin of bundled strokes and weights not stated |
| sleep3r/Diffusion-Handwriting-Generation.pytorch | Friend | CODE ONLY, LATER | MIT; trained on IAM |
| dailenson/SDT | Both | CODE ONLY, LATER | MIT; configs use CASIA data |
| ArshVermaGit/Handwritten | Friend | IDEAS ONLY | MIT; web app with procedural jitter |
| a-elhaag/glyphed.js | Friend | AVOID | PolyForm Shield, not on the allowed list, restricts competing products |
| overlair/perfect-freehand-swift | Friend | AVOID | No licence file |
| apple-aiml-research/ml-depth-pro-2 | Friend | SKIP | Photo depth estimation, unrelated; custom Apple licences |
| forbesjon2/penStroke | Us | TEST FIRST, WITH CREDIT | Best model found; print only, no cursive; new and unproven |
| UJI Pen Characters v2 | Us | USE, WITH CREDIT | 60 writers, single characters |
| PluColl | Us | USE, WITH CREDIT | ~45k words, 43 writers; possible cursive training data |

## Notes on the friend's architecture
- Keep: 4 layers, StrokeIR, swappable neural/procedural backends, seeds, paper, PDF/SVG/PNG.
- Inside the engine, build the procedural pen first (after the penStroke page test).
- Leave for later: Metal grain/bleed shader, PKStroke bridge, diffusion, SDT.
- "CoreML or Accelerate or pure Swift": pick one after a model is chosen and measured.
- Emoji and non-Latin scripts need their own stroke shapes; the procedural pen does not get
  them for free. Version 1 should fall back to a printed glyph for emoji.
- Script scope was left as an unfilled [INSERT] in his brief. Suggested: English/Latin first.

## Suggested success test (agree with friend)
Type a letter, see it written in your own handwriting, export it as a PDF.

## Next session, in order
1. FIRST, before any app screens: test penStroke on one full page.
   - Download the code (github.com/forbesjon2/penStroke, ~12 MB) and
     hws-v2.3-large-final.safetensors (huggingface.co/forbesjon2/penstroke, ~30 MB); PyTorch if
     missing (a few hundred MB). Use a separate folder and a Python virtual environment.
   - Write the same full-page letter in 3-4 writer styles, at a few neatness settings.
   - Look at the page: readable? do repeated letters vary? are spacing and baseline natural?
     Also record the time per page.
   - Show the pages to the user, who decides go or no-go.
2. If go: convert the model for iPhone and build HandwritingEngine (StrokeIR, layout, procedural
   pen, ink outline, animation, export).
   If no-go: procedural pen plus our own captured handwriting.
3. Build the Apple Pencil/finger capture tool.
4. App screens, reusing AfterFrame (~/Documents/Afterframe): Store, paywall, settings, design tokens.
Pro plan to mirror: $3.99 monthly, $19.99 yearly, $39.99 lifetime; writing free, export is Pro.

Still open (neither blocks step 1): languages (suggested: English/Latin first) and the success
test with the friend.

# Round 2 (31 Dec 2026)

## penStroke test: his exact "Dear Grandma" letter
Picture: pen-test-side-by-side.png. Marked by Apple's Vision reader, 16 words, ignoring capitals.
| Mode | Hands | Every word right | Median wrong | Time per page, this Mac |
|---|---|---|---|---|
| Real recorded letters ("glyph bank", no AI) | 58 | 8 | 3 | 0.08 s |
| AI model v2.3-large | 15 | 0 | 5 | 3.1 s |
Then, real letters only, after widening word gaps: 9 of 58 right at first, 37 of 58 after up to
6 rounds of rewriting the words Vision misread (levelled off after 4).
Decision: build on real recorded letters. Do not ship the AI model.
Limits: one short letter; best hands were picked; Vision makes mistakes; few recordings per letter,
so a long page will repeat shapes; no joined cursive; 2 of 60 hands lack a capital they needed.

## New repositories
| Source | Verdict | Why |
|---|---|---|
| greydanus/cursivetransformer | ASK THE AUTHOR | Real joined cursive from ~3,500 hand-drawn words, but no licence. Until then use only the published method, with our own code and words |
| google-research/inksight, peteabu/inksight-coreml | DO NOT SHIP | Photo to pen strokes on iPhone, Apache-2.0, but trained on DeepWriting (CC BY-NC-SA, extends IAM-OnDB) |
| PluColl (Zenodo, CC BY 4.0) | CHECK FOR CURSIVE | Whole English words; how much is joined is not confirmed |
| riCk97306/handwriting-font-pdf | IDEAS | MIT. Photo of a letter sheet to font; page layout ideas |
| paulz/PerspectiveTransform | MAYBE | MIT Swift. Lays a flat page onto a desk photo |
| LingDong-/hfmath | LATER | ISC per package.json. Formulas as pen strokes |
| awei669/InkFormer | CODE ONLY | MIT code; weights and data are non-commercial |
| awei669/DiffInk | NOT CHECKED | MIT code; weights and data terms not checked |
| h3nock/scriptify, znxzsy/VeriInk | AVOID | No licence for the code (scriptify also uses IAM) |

## From the user's own repositories
| Repo and file | Use here |
|---|---|
| koppiapp Services/PurchaseManager.swift | Monthly, yearly and lifetime Pro: a better fit than AfterFrame's Store |
| koppiapp Features/Snap/ScanView.swift | Document camera, for text on a page or a letter sheet |
| money-app-ios DesignSystem/DeviceTilt.swift | Paper and pens that lean and catch light as the phone tilts |
| Afterframe Features/Export, Engine/PhotoRenderer.swift | Export sheet and watermark |
| boldshift-ios DesignSystem/Dictation.swift | Speak a letter (after launch) |
| dayrailapp Core/Cutout/CutoutService.swift | Cut an object out of a photo to lay beside the page (after launch) |
Do not use boldshift-ios/Reference/Kavsoft: its README says redistribution terms are not confirmed.
