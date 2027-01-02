# Version 1 scope (drafted 31 Dec 2026, waiting for the user's yes)

Counts beside Penhand: COMPARISON.md (keep it current).

Drawings: version1-screens-light.png, version1-screens-dark.png, and the "Version 1" page of the canvas.
**Changed 31 Dec 2026: no rush, one launch, only when it is better than Penhand (user's decision).**
This replaces "After launch" below for joined-up writing, Russian, Korean and Japanese. Proposed, not locked:
- 8 occasions (adds Birthday and Holidays), 48 ready texts, 12 hands plus your own, 24 papers, 4 pens, 6 inks, 5 page
  sizes, 5 desks. English, Spanish, French, German, Italian, Portuguese, Russian, Korean, Japanese. Joined-up writing
- Order: joined-up writing and accents first (hardest, could change the pen), then collecting Russian and Korean, then
  Japanese, while the screens are built. Then private testing, then a blind test against Penhand, then launch
- Anything that fails its quality check is improved or left out, never shipped weak
- New handwriting needs the writer's written permission

**Design tokens (LOCKED by the user, 31 Dec 2026):** design/tokens.json is the one source; HandTest/Escritoire/Tokens.swift
is made from it. Seven spaces, all multiples of 4, named by relationship: bind 4, pair 8, item 12, inset 16, group 24, section 32,
scene 48. New code uses these names, never loose numbers. Name and logo have empty slots.

Newer: user-flow.png and new-look.png ("Flow and new look" page of the canvas). The user rated the earlier look 5 of 10;
this one waits for their view. If they like it, it replaces the looks above and adds to the list below:
- Desk as the home screen, stationery for each occasion with a matching envelope, the pen writing full screen
- "Send the pen writing it": a short video of the letter being written
- First run: occasion, stationery, words, pen. Own handwriting is offered after the first letter, not before
- User's view of this look: "much better", with more of a typography feel asked for. No tick lists anywhere: the user found them cheap and off-brand, so
  points are shown as small stationery objects (card, envelope, sheets, desk, seal). Added (brand-details.png): 21 icons
  with thick and thin pen strokes, New York (Apple's own serif) for titles, buttons and names, writing lines behind big
  titles, one pen flourish, and a hand-drawn "&" as our mark (stamp, wax seal, settings). No name needed for it.
  Reading text and list rows stay in Apple's normal font
- Wood and cloth are drawn once and kept as still pictures, so they cost nothing while scrolling

Once locked, nothing is added before launch. New ideas go to "After launch".

## Already built
Pages, writing with the pen, spelling check, your own hand, pens and inks, neatness, search, basic settings and
credits, save to Photos, share as image or PDF, print, copy, ink only.

## Still to build, in this order
| | Screen | What it does |
|---|---|---|
| 1 | Hand | 12 handwritings, each shown with the letter's own first words. Adjust: neatness, size, slant |
| 2 | Paper | 24 papers drawn by the app: 7 plain, 5 lined, 4 grids, 8 cards |
| 3 | Page | Five labelled tools: Text, Hand, Paper, Pen, Rewrite |
| 4 | Starting texts | 5 for each of the 6 occasions, 30 in all, shown in real handwriting |
| 5 | Pro | Yearly, monthly, lifetime on one still screen. Close button there from the start |
| 6 | Free version | Small "Written with [app name]" on the page. Sharing a picture is free with that mark; removing it, PDF, print, ink only and desk picture open Pro |
| 7 | First run | Choose an occasion, see your words written, offer your own hand. No prices here |
| 8 | On a desk | 5 surfaces drawn by the app. Dropped first if time runs short |
| 9 | Settings | Pro, restore, your handwriting, default hand, help, privacy, terms, credits |

## Prices (same as Penhand)
$19.99 a year, $3.99 a month (first month $2.99), $39.99 once. Free: write everything, share a picture with the mark. Pro: no mark, PDF, print, ink only, desk picture.
The app shows only the price the App Store returns.

## Why 12 hands and not 24
All 58 free handwritings were drawn side by side: only about a dozen look clearly different. Readable on 3 of 3 test
letters: Easy, Upright, Quick, Slender, Flowing, Tidy, Small, Narrow. Need small fixes first: Round (capital I),
Wide, Bookish, Lively (a word now and then). A hand that still fails is left out.

## Speed limits every screen must pass, on the user's iPhone
- A tap shows a reaction at once (within 0.1 s). A screen opens complete: no buttons arriving later.
- No button ever waits for the pen. The user can always go on.
- Lists scroll without visible stutter: small ready-made pictures, no blur or live shadows on moving rows.
- The pen starts within 1 s. Nothing runs when the user does nothing. No warm phone after 10 minutes.
- Download under 25 MB. Papers and desks are drawn by code, not stored as pictures.

## After launch
Russian and other alphabets, iCloud, more hands, more papers, a card for each name.

## In 1.0 by the user's decision (LOCKED, 31 Dec 2026)
- **Highlighter, bold, underline**, drawn by the pen, not as straight computer lines.
- **Maths and tables:** fractions, powers, roots, symbols, hand-ruled tables. The hands have + - = / < > ( ) [ ] { } ^ % |.
  Missing in all eight: x and division signs, plus-minus, not-equal, less/greater-or-equal, root, sum, integral, pi and Greek letters, degree, arrows.
  These have to be written by hand (by the user, or a writer with written permission) or drawn by us in each hand's style.
- **Import and dictation:** PDF, Word, photo of a page, dictation. PowerPoint: proposed to leave out, not decided.
- **iPad**, tested on the user's own iPad: its own layouts, both orientations, Apple Pencil for "your own handwriting".
  Today the app is iPhone only and portrait only; the writing pad already reads every pen point.
- Proposed with these, not decided: a pencil as the fifth pen.
- Order still holds: draw, get a yes, then build.

## Still open
A trademark check of the name Penery, and reserving it in App Store Connect. Then the bundle ID.
Decided 2 Jan 2027: the name is Penery, and the icon is an open envelope with a pen. No app of that name was found in the US, UK and German App Store.

**Joined-up writing test (31 Dec 2026): works.** Letters of a word are tied into one pen line; dots and bars come last. 12 hands, one letter, 3 versions each (1,944 words): 17 words still misread after rewriting, against 9 with separate letters. Eight hands join well (easy, upright, quick, slender, flowing, tidy, narrow, lively: 1 misread word of 1,296); small, round, wide and bookish need more work or stay unjoined. By eye, lively is not good enough either ("brave" looks like "braie") although the reader accepts it, and pairs like "ak", "lk" and "pe" are still tight in several hands. 

**Tight pairs fixed (31 Dec 2026):** the pen lifts before tall stems ("k", "h"), a tail and the next upstroke are one stroke, and a word still misread after three joined tries is written with separate letters. Same check: 12 misread of 1,944. The eight launch candidates (flowing, easy, tidy, upright, quick, slender, narrow, small): 3 of 1,296, against 5 with separate letters. Lively, round, wide and bookish are left out for now. Still open: flowing's open "b" looks like "f" in "been"; upright's "birthday!" is misread by the checker.
Off by default in the engine (`PageStyle.isJoined`). Not yet tried on the iPhone, with accents, or with the user's own hand.

## Finding customers (proposed, not agreed yet)
- Rough need, from RevenueCat 2026 medians per download after 60 days: about 39,000 downloads at $0.38 (free app with upgrades), about 4,900 at $3.09 (pay first).
- Germany first beside English: Conwrite has 1,729 ratings in Germany against 24 in the US; Writely 57 against 1. Ratings show use, not revenue.
- Homework and notes as a use beside letters. Launch so that the 3 months include Mother's Day (9 May 2027).

**Licence check of the pasted repositories**
- kamalmostafa/hershey-fonts: code is GPLv2+, not permissive: do not use the code. apshu/HersheyFonts: MIT.
- mirodn/hangul-writer: MIT, code and Hangul data. dailenson/SDT: code MIT, terms of its datasets and weights not confirmed.
- Hilokal: code MIT, data and weights CC BY-SA 4.0 (do not ship).
- cyrillic-stroke-font-for-inkscape: no licence, derived from the MADE Likes Script font: do not use.

**Pricing (LOCKED by the user, 31 Dec 2026): match Penhand.** All writing is free with a watermark; Pro removes it. One agreed difference: free users can also share a picture with the watermark, so sent letters advertise the app. Prices as above. So plan for the free-app figure: about 39,000 downloads, or about 440 a day over 90 days.

**Languages tested (31 Dec 2026): English, German, French, Spanish, Italian, Portuguese.** One letter each in the eight launch hands (saved in HandTest/Hands): 6 words misread of 1,816. Accented letters are built from the hand's own letter and mark, so È, À, Ô, œ, ç and « » now exist in every hand. The checker reads the accent itself in 517 of 568 accented words; 28 of the 51 it missed are capitals (Ä, Ö, Á, Ê) and œ, which look right by eye. The spelling check now knows the six languages. Still open: a native reader for each language (above all the German ß), iPhone test, speed with the longer check. Russian, Korean and Japanese wait.

**New features drawn (approved by the user, 31 Dec 2026):** new-features-iphone-light/dark.png, new-features-ipad-light/dark.png and the canvas page "New in 1.0". 9 iPhone and 8 iPad screens.
- One "Add" button (dictate, photo of a page, PDF or Word file, formula, table, ready text) replaces "Ready texts". No new button on the written page
- Choosing words on the page swaps the toolbar for Highlight, Underline, Bold, Rewrite. Highlighter colours, approved and in the tokens: sun FFE264, mint B5E8B8, rose FFBFCB, sky B4DAFA
- iPad sideways: typing on the left, written page always in view. Upright: choices sit in a strip under the page
- In the drawings the signs ±, ×, √ and the fraction bar are drawn by us; everything else is the hand Easy
- Found: the "4" of Tidy and Slender looks like a "y". Fix before launch

**Pages on iPad drawn (approved by the user, 1 Jan 2027):** pages-ipad-light/dark.png. Not built yet.
- Sideways: the latest page and "New page" on the left, all eight envelopes and "Earlier" on the right
- Upright: the page, eight envelopes in one row, "Earlier", "New page" in the middle below. With no pages yet, the envelopes lie in two rows
- No ruled lines behind the title, on iPhone too. Older drawings still show them

**Writing screen on iPad drawn, approved and built (user, 1 Jan 2027):** ipad-writing-screen.png. It replaces the iPad writing screen in new-features-ipad-*.png.
- Sideways: Hand, Ink and Paper always open beside the page. Upright: the same panel under it. The whole sheet stays in view
- The panel goes while on-screen keys are up, and stays with a connected keyboard. Tools for a word open at the word. "Add" is a small list at its button
- In a small window (Split View) it works like the iPhone. Code: PadRoom.swift
- Different from the drawing: the top bar spans the whole window, so Send is above the side panel and not beside it; the tools in the top bar have their names beside the pictures
- The editor for a stack of cards (CardsView) still has the iPhone layout
- Tried on an iPad simulator, 2 Jan 2027, upright and sideways: first letters, panels, tools for a word, "Add", rotating and renaming. What is measured in SwiftUI shrinks with the keyboard, so the size of the window is read from UIKit (`WindowReader`); old text that comes back late from SwiftUI is ignored (`Echo` in PageText.swift). Not tried on a real iPad. The keyboard watch is off on iPhone

**Recently deleted and the sound of the pen drawn, approved and built (user, 2 Jan 2027):** recently-deleted-and-pen-sound.png
- Deleting asks nothing any more: "Letter deleted" with Undo for 5 seconds, then 30 days in "Recently deleted" at the end of All letters. Only "Empty" and deleting there ask. Code: RecentlyDeleted.swift
- Not in the drawing: with few letters nothing leads to All letters, so a button with a trash can stands beside Settings while there is something in it
- The first sound, made from filtered noise, was turned down by the user ("doesn't sound like a pen"). Now real pens: three recordings from freesound.org, all CC0 (checked on their pages, 2 Jan 2027): fountain 397282 by black_trillium, ballpoint and gel 565206 by khenshom, felt tip 118621 by krb21. The pencil is the pen played slower: 513938 by magnus1906 was too quiet to use. Made from the MP3 previews; the originals need a Freesound account. Cleaned and cut to 14 seconds each (Escritoire/Sounds, 0.45 MB together)
- The recorded strokes are laid along the lines while the page is written, with the sound of the room in the pauses. One switch in Settings and in the "..." menu of a film. Typing is silent on purpose. Code: PenSound.swift
- The recorded pens were approved by the user (2 Jan 2027). Speed, 2 Jan 2027, after the user tried it on an iPhone 16 Pro Max: 30 seconds for a page felt too slow, so a page takes up to 15 seconds, and short notes are written at about 5 letters a second (`Page.pace` in PageFilm.swift). The sound and the pen had their own rhythms and felt out of step, so now every recorded stroke begins with one on the page and is played about 8% slower (`PenSound.pieces`): off by about 15 ms instead of about 140 in a short note, measured on the Mac. A film of 39 words is 17 seconds and 9 MB. A tap still shows the finished page at once.

**First run and launch screen (user, 2 Jan 2027):**
- The first screen explains the app with an animation (approved by the user and built, 2 Jan 2027: `WelcomeView`): type, ink, a hand with paper and ink, envelope, about 15 seconds, silent. "Get started" is there from the first moment. It names only what is free (no PDF). With Reduce Motion: four still pictures
- After it (`FirstRun`): a name, the occasion, the pen writes, sign, done. Eight short letters of our own in `Occasion.firstWords`, because the ready texts often need more than two names. Own handwriting is offered once, after the first letter: a card on iPhone, one line at the top on iPad
- "Show the welcome again" in Settings is there for testing. Decide before launch whether it stays
- The page on the signing screen ignores the keyboard on purpose: every change of its height sent the page back to the top
- Launch screen: only the icon on a background that matches it. Later, once the icon is decided
- Fixed after the user tried the app on an iPhone 16 Pro Max: a gap at the foot of the Pro panel with larger text, and lists that could be pulled although everything fit

**All pages, search and settings on iPad drawn (approved by the user, 1 Jan 2027):** more-screens-ipad-light/dark.png. Not built yet.
- All pages: page pictures on the desk, newest first, four across sideways and three upright. No "Today" headings; the date stands under each page. Delete by holding a page
- Search: the same pictures with the matching line below, the word in FFE066 with black letters, in dark too
- Settings: a panel over the desk. On iPad it must say "Your handwriting stays on this iPad"; the app still says iPhone

**Eleven new features drawn for iPhone (approved by the user, 1 Jan 2027):** penhand-features-first/next-iphone-light/dark.png.
- Add sheet: "Worksheet" is new, and "PDF, Word or PowerPoint" replaces "PDF or Word file"
- "Aa" beside Add: Title, Text, Bullets, Numbers and left, middle, right for the line you are on
- Words chosen: Highlight, Underline, Bold, Cross out, Rewrite. A round Undo beside Send, only when there is something to undo
- Pen sheet: Pencil is the fifth pen; "Draw on the page" opens pen, circle, box, arrow and eraser
- Paper sheet: two new groups, "Yours" (a photo of your own paper) and "New or used" (new, folded, creased, old)
- Send sheet: "A card for each name", and "PDF, Word, ink only"
- Worksheet: a photo, its blanks outlined, tap one and type
- iPad versions are not drawn yet
- Built 1 Jan 2027, not yet seen running: titles, lists and alignment; your own paper; a card for each name (up to 60 at a time; needs a greeting like "Dear Alex,"; the row is in the old share sheet until the new Send screen is built)
- Ł and other letters a hand lacks are left out of a name. That card comes to the top with a note
- Built 1 Jan 2027, not yet seen running: Cross out, Undo, Pencil, PowerPoint. "Draw on the page" is not in the Pen sheet until drawing is built

**Pen engine, 31 Dec 2026:** marks, formulas and tables are built and tested in all eight hands; no app screens yet.
- Pages are made of blocks: text, formula, table. Marks point at words by their position.
- Formulas are typed on one line ("(1/2 + 3)/√x") or built from parts. Long ones continue before "=", then shrink.
- Tables write a little smaller when that saves lines, and always fit the page. Long tables are cut after 14 lines.
- Formulas are not checked by the reader; words beside a sign such as "4x − 6" are not judged either.
- When the app screens are built: draw `Page.highlights` under the ink, use `PlacedStroke.weight`, skip `PlacedStroke.noWord` when words are chosen, and keep `Page.blocks` on one sheet in PDFs.
- Redrawn numbers: "4" in Tidy and Slender, "8" in Small. The recorded ones are in HandTest/Hands/originals.
- Clear letters, 31 Dec 2026: 73 letters, numbers and signs in each of all eight hands checked by eye; 36 changed. HandTest/Hands/redraw.py makes the changes, the recorded ones are in Hands/originals/letters.json. The app's Easy, Quick and Upright are updated.
- Marks in the app, 31 Dec 2026: tap a word, drag the handles, then Highlight, Underline, Bold or Rewrite. Saved with the page, kept on their words when the text changes, and in pictures, PDFs and ink only. The bar is new; the wood desk and the rest of the new look are not built yet. Tested in the iPhone simulator only.
- The reader on iOS is stricter than on the Mac, so check handwriting in the simulator too. It found an "n" that read as "m" in Narrow and Slender; fixed there and in Small (39 letters changed in all).
- Still to look at: joined "va" can read as "vu" in Slender and Tidy.
- Maths and tables in the app, 31 Dec 2026: "Add" beside "Write it" offers Formula and Table; the other rows of the drawing come with their features. Added to the drawn maths keys: y, and a row with ABC, back, next and delete. Up to 6 columns and 40 rows typed. Autocorrect is off in cells ("Wed" became "We'd"). CellField.swift hands the keyboard straight to the next cell, because SwiftUI's own field lost letters. Tested in the iPhone simulator only, light and dark, with picture and PDF.
- Eight hands in the app, 31 Dec 2026: HandSheet.swift, as drawn, without the "Adjust" tab (size and slant come later; neatness is in the Pen sheet). Reading test in the iPhone simulator, 8 hands, English, German and French, 2 versions each: 18 of 1,248 words flagged (Slender 7, Small 6, Easy 2, Flowing 2, Tidy 1; Upright, Quick, Narrow 0). Then fixed: Slender "y", "I", "J", Small "m", "i", Flowing "I" (45 letters changed in all). Slender, Small and Flowing now have 0 of 468 flagged.
- Import and dictation in the app, 31 Dec 2026: TextImport.swift, PhotoReader.swift, Dictation.swift. Limits: one import keeps the first 1,500 words; bold, underline and highlight in a Word file are not carried over; numbered lists keep their numbers (since 1 Jan 2027; old .doc files get dots); no PowerPoint. Speech stays on the iPhone when it can, otherwise Apple's service does it.
- Long pages: the pen no longer waits for the spelling check beyond 0.6 seconds. The check goes on behind it and unclear words are written again at the end.
- Not tested yet: camera, real microphone, US English dictation (its speech model does not load in the simulator), French, Spanish, Italian and Portuguese dictation. All need the iPhone.

**Fonts turned into pen strokes (test, 31 Dec 2026): works.** font-test/trace.swift finds the middle line of each letter
and the order a pen would draw it. All 134 characters came out of all three fonts. Reading test in the iPhone simulator,
English, German and French, 2 versions each, 156 words per hand: Caveat 0 flagged, Cedarville Cursive 2, Homemade Apple 16
("r" reads as "n" or "x", "I" as "It"). Cursive hands use the font's own spacing so letters touch; that needs the engine change in
font-test/engine-own-spacing.patch (59 of 59 engine tests pass in a copy). Not in the app yet. To do: the "D" of
Cedarville is open at the top, "r" and "I" of Homemade Apple, signs and accents by eye, writing animation in the app.

**65 fonts converted (31 Dec 2026).** Sheet: handwriting-sheet.png; fonts, licences, hands and scores: font-test/.
My sorting: 42 good, 16 worth repairing, 7 left out. Mac reading test, English, German, French, 78 words, one version each.
Waiting for the user's choice; nothing is in the app. Before any goes in: iPhone reading test, all signs and accents by
eye, writing animation, our own names. Known: Shadows Into Light "!" joins the y, Cedarville "D" open at the top, Neucha has no
ì ò ã õ, Covered By Your Grace no %.
- 50 hands in the app, 31 Dec 2026: 42 made from open fonts (HandTest/HandFonts: fonts, licences, trace.swift, make.py with the hand repairs), under our own names, with credits and both licences in Settings > Credits. Groups: Flowing, Quick and everyday, Clear and friendly. All signs, accents, digits, maths and tables checked in every one (62 engine tests pass; letter maps, digits and one formula looked at by eye). iPhone simulator reading test, 6 languages, 2 pages each: 121 of 11,676 words misread (1.0%); 19 hands had none, Recess (21) and Meadow (16) had the most.
- Ready texts in the app, 31 Dec 2026: an occasion opens a grid (blank page first), as in the approved drawing; also "Ready text" on the Add sheet. Texts are in Escritoire/ReadyTexts.json, made from ready-texts.md. Words in [brackets] are blanks: the first is selected, "Next blank" goes on, and "Write it" asks about open ones (fill in, or leave dots). Not drawn before: "Next blank", that question, and the paper, ink, pen and hand of Birthday (warm cream, blue gel, Journal) and Holidays (pale green, bottle green, Academy). English only; the other five languages still need texts and native readers.
- Papers (31 Dec 2026): 139 = 24 approved earlier + 115 patterns, all approved. Screen approved (paper-screen-*.jpg, source in papers/) and built for iPhone; the iPad layout waits: a sheet over the letter, papers that suit the occasion first, one row of 12 group names to jump with, three across. iPad: beside the page, or in a row under it. Pattern Monster's MIT notice is in the credits. Papers are in Escritoire/Papers.json, made by papers/make_app.py. Pattern shading is mixed into solid colours, because PDFs drop see-through gradients.
- New look, 1 Jan 2027, approved by the user (drawings/apple-style-*.png). It replaces the wooden desk, the serif titles and the old blue: system type, plain ground, blue #1B55C4. In the code: home as a pile, first letter, new letter, ready letters with fields, writing in ink while typing, one panel for hand, ink and paper, cards as a grid, settings. Each paper has one fixed writing size, so nothing moves while typing. Not yet: birthday reminders. To draw first: iPad. First checked on the Mac only; for the simulator see below.
- Send screen, 1 Jan 2027, in the code: the letter in its envelope, then Film, Picture or Print and one button. The film is an MP4 of the pen writing (at most about 17 seconds, about 10 MB, made in 2 to 3 seconds on the Mac). Save, copy, PDF, ink only and a card for each name are in the "..." menu. Home: letters that don't fit the pile are behind an "n more" edge. Checked on the Mac only.
- Your handwriting, 1 Jan 2027, in the code: one large box for each letter, the next one ringed in blue. Each box is kept as its own letter (letters.json); handwriting saved before as rows (words.json) is still read and never changed. Any phrase can be written again from the overview. Checked on the Mac with made-up strokes only.
- Pro, 1 Jan 2027, approved by the user (drawings/pro-page-stamps.png) and in the code: three stamps in a panel over the letter being sent, with words for what was tapped. Free: film and picture, with "Written with Letters" at the foot of each page (the name is a stand-in, `PageExport.mark`). Pro: no mark, PDF, print, ink only, and the same for a card for each name. After paying the envelope turns over and gets the stamp; so does every letter sent with Pro. Product ids: pro.year, pro.month (first month cheaper), pro.good. `Pro.storekit` holds pretend prices for running from Xcode. Buying, backing out, cancelling, refunds and restoring were tested on the iPhone 18 Pro simulator with Apple's pretend purchases; real ones need App Store Connect. Before launch: the three products in App Store Connect, and a privacy page on the web. Desk picture is not built.
- Cosmetic polish, 1 Jan 2027, in the code: every line icon is now an Apple symbol in one size and weight (`LineIcon` in ToolBar.swift); the 24 hand-drawn ones and the old desk picture were deleted. Sheets of paper share one corner, things fade out behind the buttons at the foot (`fadesIntoDesk`), and envelopes have paper grain.
- iPhone 18 Pro simulator, 1 Jan 2027: the new look, buying Pro, typing, sending, saving to Photos, a card for each name and the letter boxes (first three phrases) were gone through by automatic taps. Found and fixed: fast typing lost letters (29 of 154; now none), a darker band across the page after the keyboard opened, the first question was under the Settings button, pages of only dots had dots as their title, and Pro was not checked again on coming back to the app. Not tried: a real phone, real money, sending to another app, print and PDF with Pro, the iPad.
- iPhone 18 Pro simulator, 2 Jan 2027: deleting, Undo, "Put back" and "Empty", the pen sound switch, fast typing, sizes and colors, and smaller writing for a long file were gone through by automatic taps. Found and fixed: a new letter is now kept on going back or leaving the app before "Done" (LetterView `save()`); an empty one and an unchanged ready text are still not kept.
- iPad Air 11-inch simulator, 2 Jan 2027, upright and sideways: the same for deleting, pen sound, keeping new letters and fast typing. Found and fixed: the "Letter deleted" bar lay on the "New letter" button, and the newest letter was cut off at its edges when held. Now only its sheet is lifted; such a preview needs `.environment(hands)` itself, or the app stops.
- Inks, sizes and page breaks, 1 Jan 2027, approved by the user (drawings/inks-sizes-colors-page-breaks.png) and in the code: 11 inks or any colour, a colour for one word, small, normal or large lines, six page sizes, "New page" on the Add sheet. Pages are now real sheets: what doesn't fit goes on to the next one, and pictures, PDFs and films have one image or page for each sheet. The page also follows the cursor when the keyboard comes up.
- Safety, 2 Jan 2027, in the code. Import: words at one height, and damaged sheets, no longer stop the app (about 56,000 files damaged at random on the Mac; only a few damaged RTF files still keep Apple's own reader busy for over a minute). Long text: each part of a page is compared only with its own words; beyond 10,000 words there is no spelling check, and the page says so. Your handwriting: every version is kept in Application Support/Handwriting, each letter remembers its own (`Letter.handVersion`), and a damaged file is put aside and replaced by the last good one. Send waits for the drawing of what is chosen now. New letters are kept after one second without typing, and a failed save says so (Saving.swift). A word longer than a line goes on in the next one. Privacy manifest: only UserDefaults.
- Letters a hand lacks, 2 Jan 2027, approved by the user (left-out-line.png) and in the code and seen in both simulators: the note comes back each time the letter is opened, and the Send screen has one line, "Left out: …".
- Tests, 2 Jan 2027: `swift test` in HandwritingEngine (84), AppTests (import, handwriting, cursor) and ScreenTests (taps; they leave letters behind, so not on a simulator with your own) in the Escritoire scheme. GitHub runs the first two with Xcode 27.2.
- Full storage, 2 Jan 2027, tried with the database on a tiny full disk: the message comes, and comes again while there is no room. Found and fixed: a failed SwiftData save leaves its row open, and the next good save stored the letter two or more times. `ModelContext.keep()` now reads once after a failure, which throws that row away; don't take that out.
- Old letters, 2 Jan 2027: a letter in your own handwriting made with commit 0661700 looked the same to the dot after the update and after writing "Dear" again; only Rewrite takes the new letters, and Undo brings the old page back. iPhone 18 Pro simulator. The tap tests pass there and on the iPad Air 11-inch, upright and sideways (TEST_RUNNER_SIDEWAYS=1).
- Adjust, 2 Jan 2027, in the code: a fourth tab with size, lines, margins, slant and neatness. Tried on the iPhone and iPad simulators, the iPad upright and sideways.
- Safety, second round, 2 Jan 2027, in the code. Your handwriting: strokes stay in their boxes when saving fails, with "Try again". Own papers: a deleted one can't be chosen any more, but letters written on it keep it; its picture goes when no letter needs it; a damaged list is put aside and made again from the pictures. Every letter keeps its page size, also when the phone's region changes. A handwriting that can't be found is said on the page and when sending. Files to send carry what they were made for, and no others are sent.
- Your handwriting, 2 Jan 2027, in the code (drawing approved the same day): a menu with "Save a copy", "Bring back a copy" and "Delete handwriting", free for everybody. The copy is a plain file (`HandCopy`) with the handwriting only, no letters or papers. It is checked before it is used. Changing a phrase starts with the letters there are, and a tap empties one box. After deleting, a handwriting stays only for the letters written with it (`HandStore.removeDeleted`). "I have a saved copy" stands on the first phrase while nothing is written.
- Launch screen, 2 Jan 2027, in the code (drawing A approved the same day): the envelope from the dark icon on the app's own ground, in light and dark (`Info.plist`, `LaunchEnvelope`, `LaunchGround`). `LaunchTests` keeps its colour the same as `Brand.Colors.ground`. Seen on iPhone and iPad simulators, not on a sideways iPad. `Opening` keeps the envelope for half a second more, until the icon has finished opening, and lets it go before the letters come. The first screen is built only when the icon stands still. Without it, iOS showed the envelope through the letters on a fast iPhone.
