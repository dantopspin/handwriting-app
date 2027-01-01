# Plan to beat Penhand (proposal, 31 Dec 2026)

APP_SPEC.md is unchanged until the user approves this.

## Direction (the user's decision, 1 Jan 2027)
Offer most of what Penhand offers, so nobody leaves for a missing feature, and get near its numbers without chasing
them. Win on speed, clear screens and ease of use. Ideas only: never its drawings, wording or code. This replaces
"Do not compete on" below where the two differ.

Order proposed by Claude, not decided yet:
1. Add: a card for each name; lists, titles and alignment; crossed-out words; pencil; photo of the user's own paper;
   undo; PowerPoint import.
2. Add, more work: filling in a photographed worksheet; drawing on the page, with circles and arrows; paper that looks used;
   export to Word.
3. Already planned: page sizes, desk pictures, size of the writing, more languages.
4. Leave out: 1,000+ hands, 70+ languages, Android, marking homework.
A new feature goes inside an existing step or sheet. It never adds a row of buttons over the page.

## What we saw
Source: his 27.5 s promo video and five website screenshots. We have not used the app itself.
- Typed "Grandma" and "Thank"; the pen wrote what looks like "Grondma" and "Thonk" (5.0 s).
- Apple's on-device Vision reader, run on that frame, also read "Grondma" and "Thonk".
  It took 0.13-0.20 s per image on this Mac. iPhone speed not tested.
- Same frame: the w's look like N's to the eye, but Vision read them correctly.
- Vision is not a perfect judge: on the physics page it misread "Physics" and the formula.
- The editor panel stacks five tabs, sub-tabs, chips and tool rows with very small labels.
- Strong points: realistic ink and paper, desk scenes, paper wear, 1,215 hands, cursive, math,
  many languages, own handwriting from six words.

## Do not compete on
Number of hands (1,215), number of papers (138), non-Latin scripts, Android. (Math was on this list; the user put it in 1.0 on 31 Dec 2026.)

## Where we win
1. Spelling: read every word back on the device, rewrite words that fail, and fall back to a
   clean letter shape after a few tries. Vision flags problems; it does not prove a word is right.
2. Your own hand: use the letters you really wrote, several versions of each, with joins added.
3. Occasion first: "What is it for?" gives paper, ink and hand already matched.
4. Calm screens: one choice at a time, normal text sizes, real depth, Dark Mode.

## Proposed changes to version 1
- Add: read-back check, one good cursive hand, highlighter and underline, envelopes,
  5 excellent desk scenes (original or properly licensed photos), light paper wear.
- Keep out: the "Do not compete on" list, card per name. (PDF and Word import are now in 1.0.)
- Skip: fake teacher marks and scores.

## Scorecard (agree with the friend before building)
Same three texts in both apps: his "Dear Grandma" letter, a page of study notes, a love letter.
About 10 people who don't know which app made which page answer:
1. Which looks more like a real person wrote it?
2. Are there any misspelled or unreadable words?
3. Which would you send?
4. (Own hand) Which looks more like this person's real writing?
Plus: time from opening the app to a finished thank-you note.
We win by taking most of the five. No feature counting.

## First test (go or no-go)
penStroke writes his exact letter in several styles, next to his video frame. Count wrong words,
judge the look, and record the time. If it loses, build on captured real letters instead.

Result (31 Dec 2026): GO, using real recorded letters instead of the AI model. Details in REVIEW.md.
Next: a full page (repeated letters), then the pad that captures the user's own letters.

## Using the real app: Penhand 2.6.1 on an iPhone 16 Pro Max (31 Dec 2026)
Source: the user's 2:35 screen recording and notes. Times are read from half-second frames.

### Problems we saw
| When | What happened | Our answer |
|---|---|---|
| 0:36 | Own hand, three samples: "handwniting", "owndwriting handwriting", "tonding" instead of "own handwriting" | Real letters, plus the spelling check before the user sees the page |
| 0:44-0:55 | Built-in hands add marks: "birthday,. Alex!", "friends,."; "your" looks like "youn" | Same |
| 0:31-0:36 | About 4.5 s of "Reading your handwriting" | No learning step: letters are used as written |
| 0:44-0:52 | The button is stuck on "Writing..." after each change of hand | Never block; the last page stays until the new one is ready |
| 0:56-0:59 | Paywall: about 1.5 s without prices, close button only after about 3 s | Prices and close button there from the start |
| 0:58-1:00 | Price changes from $19.99 with 3 free days to tenge; at 2:34 yearly is 11,990 tenge, no trial shown | Show only the App Store's own price, and nothing until it has loaded |
| 0:59-1:03 | A gold strip marked "Regular" covers the prices, "No watermark" labels fall over them, a countdown runs | Three plain rows; no countdown, nothing moving |
| 1:06 on | Five tabs, a second row of chips, size, zoom, rotate, undo, export: about 15 controls at once, over the page | One question at a time; the page stays visible |
| 1:26 | Template previews use a font, not the handwriting | Previews drawn by the same pen |
| 1:52 | Choosing a Hindi hand for an English letter changes nothing, with no message | Offer only hands that can write the text |
| 2:10 | The page is mostly hidden behind the panel; the hint sits under the Dynamic Island | - |
| Whole | User: slow, warm phone. Battery 23% to 21% in 2.5 min, screen recording included | Speed budget below |

### Slowness, measured from the same recording (31 Dec 2026)
The file has 30 pictures a second, so only freezes of 67 ms or more show. Taps are not visible, so the delay from
finger to reaction can't be measured. Screen recording itself can also cause a few freezes.
- Fast scrolling: 18 freezes in about 430 moving pictures (4%), mostly in Templates and Papers. Usually one lost picture.
- Library (84 s and 112 s): "New blank page" and search appear about 0.4 s after the screen is already up. Both times.
- Changing the hand: the page is wiped and the main button says "Writing..." for about 0.8-1 s, each time.
- App size (131 MB, from the user) does not slow taps by itself; stored files only take space. More likely causes, not
  proven: many detailed pictures, blur and shadows drawn while scrolling, and work done on the same thread as touches.
Our answer: the speed limits in SCOPE_V1.md. Our test build is 5.2 MB with 3 hands.

### Good ideas to match in our own way
"What will you write?" at the start; trying it with real words before paying; own hand in the first minute;
templates by occasion; all eight export choices; undo; iCloud.

### Amounts seen
1,192 hands, 103 papers, 107 templates, about 20 scripts. Many numbered hands look alike.
We don't match these. Every hand and paper of ours is picked by eye.

### Speed budget
Update 31 Dec 2026: the page is now checked during typing pauses. Simulator, tap on "Write it" to pen moving:
about 0.1 s after a few seconds' pause; over 2 s when tapped about 2 s after pasting a whole letter. The check
itself takes 0.1-0.3 s on the Mac and 1-6 s in the simulator for normal pages. A real iPhone is not measured yet.

First measurements (simulator on this Mac, so only a guide): spelling check plus drawing about 4 s of work at
the start of a page, about 25% of one core while the pen writes, 0% when it stops, 140 MB of memory.
Must be measured again on the iPhone. Targets: nothing moves when the user isn't doing anything; the pen
starts within 1 s; no warm phone after 10 minutes.

## Next screens
See SCOPE_V1.md.
