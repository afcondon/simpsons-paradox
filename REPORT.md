# Simpson's Paradox, recreated: report

A recreation in PureScript (Halogen for the page and its state, Hylograph for every chart) of "Simpson's Paradox" by Lewis Lehe and Victor Powell, vudlab.com/simpsons, 2013. Built 2026-12-06 against a local mirror of the original, which is the oracle for everything below.

## 1. The move: how to see it in both pages, side by side

```
cd ~/work/afc-work/purescript-hylograph-showcases/simpsons-paradox
make serve      # bundles, then serves both; make stop ends both
```

- recreation: http://127.0.0.1:4203/
- original (mirror): http://127.0.0.1:4201/ (it needs the network for its web font and its Twitter button)

Open each in its own window, 1200 px wide or more, and scroll to "Departments". There are three moves, in both pages alike:

1. **The fly-in**: reload the page. The dots start down the left edge (accepted) and the right edge (rejected) and fly to their departments in about 0.4 s. The percentages appear 2 s after loading.
2. **Combine**: click the green **combine** button, bottom left of the view. The labels fade (250 ms), each row's accepted and rejected dots run to the "combined" column as two groups (500 ms), merge (1000 ms), and the row's overall percentage appears.
3. **Separate**: click the same button, which now says **separate**. The disc splits into accepted and rejected (500 ms), each runs home to its department (500 ms), and the twelve percentages return a second later.

The button changes its word at once and ignores clicks while a move is under way. A move begins up to 100 ms after the click, because the original looks for a click only ten times a second; the recreation keeps that.

**What the move is made of.** Not a transition between two settled layouts. Each row is a running force layout: every dot is tied by a spring of length zero to a fixed focus and repelled by the other dots of its row. A move slides the foci (cubic in and out), re-ties every dot of a row to one pair of foci for the combined state, and restarts the layout (alpha back to 0.1) at each slide, exactly in the order `force-directed.js` does it. The tick is d3 version 3's own (springs move positions, charges move previous positions, then friction), written from hylograph-simulation's loop parts, because the library's own tick is d3-force's and does not move the same way (FINDINGS.md, finding 1).

**How close it is, measured.** `make check-page` samples every animation frame of all three moves in both pages:

| | fly-in | combine | separate |
|---|---|---|---|
| mean place of each row's accepted and rejected dots, at every frame of the first 4 s | within one frame's travel + 0.7 px | + 0.7 px | + 0.9 px |
| liveliest frame, px a dot moves (men, original / recreation) | 75.4 / 75.4 | 24.6 / 24.6 | 22.4 / 21.8 |
| last frame with any dot moving more than 0.01 px, ms | 2750 / 3060 | 4082 / 4166 | 3495 / 3627 |
| time shift needed to fit (the 100 ms look, and frame phase) | 28 ms | -16 ms | -18 ms |

Settled, each cell's dots are centred within 0.6 px of the original's and spread the same; a combined disc is centred within 0.1 px, spread 55.2 / 55.1 px (men), with the accepted dots left of the rejected by 48.6 / 48.5 px.

The move is also photographed twelve times in each direction, in both pages, at set times after its labels begin to fade: `screenshots/40-move-combine-<ms>ms-{original,recreation}.png` and `41-move-separate-…`. I looked at the pairs at 650/700 ms (combine) and 850 ms (separate): same shapes, same phase, same streaming of the groups; individual dots differ because both start from random heights.

**Where the character of the motion still differs, honestly.**
- Dot for dot it is never the same: the original draws each dot's starting height at random, and so does the recreation. Two loads of the original differ from each other in the same way.
- Timing is within about one frame (17 ms) through the fast part of a move, not exact. In the second table of the check, mid-combine, the recreation's men are 5 to 20 px behind or ahead of the original's depending on the run.
- Stillness arrives 85 to 310 ms later in the recreation in this run (last row of the table). The dots are by then moving less than a hundredth of a pixel a frame, and I do not know whether it is a real difference or run-to-run variation.
- I reproduced one consequence of d3's timer ordering (a focus whose transition was made before its layout was restarted leads the others by a frame). I verified it only in aggregate, through the traces above, and not for a click made while the layout is still cooling from the previous move.

## 2. What was built, and how to run it

```
make build        # spago build: 0 warnings, 0 errors
make page         # bundle public/bundle.js
make check-page   # bundle, then the paired check (about 3.5 minutes)
make serve / make stop
```

- `src/Simpsons/` has twelve modules and no JavaScript of its own (no FFI).
  - `Page` is the Halogen component, with all state and time.
  - `Charts` and `Departments` are the HATS trees.
  - `Admissions` and `Berkeley` are the model and the data.
  - `Motion` holds values in transition, over hylograph-transitions.
  - `Hover`, `Palette`, `Prose` (the words, verbatim) and `Tribute` (the badge) are small.
  - `Stopgap` holds everything standing in for missing library code.
- `public/` holds `index.html`, `style.css` (hand-written, only the rules the page uses), `lato.css` and `fonts/` (Lato, SIL OFL, the files Google Fonts serves).
- `reference/original/` is the mirror, unmodified: 22 files fetched with plain `curl -sL` from `https://web.archive.org/web/20141223054256id_/http://vudlab.com:80/simpsons/<path>`. `reference/original-rendered-dom.html` is the DOM the original builds.
- `check.mjs`, `check-output.txt` (the last run, whole), `screenshots/` (135 files: pairs and a per-pair difference image).
- `tools/`: `motion.mjs` (the move, frame by frame, both pages), `css-coverage.mjs`, `narrow.mjs`, `probe.mjs`, `safari.mjs`, `v3-two-dots.mjs`.

Versions: package set 80.8.0 with hylograph-selection 0.7.0, hylograph-simulation 2.0.2, hylograph-forces 0.2.0, hylograph-transitions 0.1.1 (the pins of purescript-hylograph-demos).

Class names in the markup are the original's (`row`, `col-lg-6`, `ui-slider`, `btn btn-primary`, …), so that the check can use one selector for both pages. No framework is shipped; those are only names.

## 3. Controls: original against recreation

Found by reading the scripts (`slider.js`, `force-directed.js`, `tooltip.js`, `donut-chart.js`, the jQuery UI slider source).

| # | Control (source) | Original | Recreation |
|---|---|---|---|
| 1 | Women slider (`slider.js`, jQuery UI 1.10.3) | 1 to 100, step 1, opens at 60, filled from the left; handle carries "women" | the same; value read from the DOM equal at all 18 positions tried |
| 2 | Men slider | the same, opens at 40, "men" | the same |
| 1–2 | by mouse | press on track: handle jumps there; press on handle: grips it where it is; drag follows; value = 1 + round(fraction × 99) | the same (track clicks at 5 places and a drag checked) |
| 1–2 | by keyboard | arrows ±1, Home 1, End 100, PageUp/PageDown ±19.8 rounded | the same (all checked) |
| 1–2 | effect | table counts, six donuts and their rings, two balls and dashed lines, eight bars (100 ms), "Simpson's paradox? yes/no" | the same |
| 3 | Combine / separate button (`force-directed.js`) | toggles the move; word changes at once; ignored while moving; looked at every 100 ms | the same |
| 4 | Hover a slice of the two head donuts (4 slices, including their percentage and "men"/"women" texts) | tooltip "rejected \| 56%" at mouse +10, −70; fades in 100 ms to 0.9, out 200 ms; outline 1 to 10 px in 50 ms and back | the same |
| 5 | Hover a point of the scatter plot (8) | tooltip "( 2 , 7 )" on the point's colour; outline white 2 px in 25 ms; on leaving, dark 1 px in 25 ms, and it stays dark | the same, except the outline changes at once (see differences) |
| 6 | Hover a dot of the departments view (443) | tooltip Accepted? Yes/No, Department, Gender at +10, −110; radius to 6 in 25 ms; back to 2.2257 in 50 ms | the same |
| 7 | 21 links in the prose | | the same addresses |
| – | Twitter button | present | dropped, as instructed; the credit is in its place |

Not controls in the original, and not in the recreation either: the table's donuts and the illustration's balls have no hover. In the original, hovering the grey "10 applicants =" key dot throws a script error; in the recreation it does nothing.

Timings read from the scripts and used unchanged (all d3's default cubic-in-out):
- bars 100; tooltip 100 / 200; slices 50; dots 25 / 50; labels 250 in and out.
- foci 500, 1000, 500, 500; pauses 500 and 1000; first labels at 2000.
- layout: alpha 0.1 at each start, × 0.99 a tick, stops below 0.005; friction 0.2, link strength 2, link distance 0, charge −10000/82 per dot, theta 0.8, no gravity.
- 443 dots of radius 2 + 100/443.

## 4. `make check-page`, last run

Exit 0, "all checks passed", 66 ok, 0 FAIL. Whole output: `check-output.txt`. Condensed:

```
-- The words and the fixed drawings
ok   the words are the original's, all 4799 characters (credit and Tweet button set aside)
ok   the same 21 links to the same addresses
ok   headline / scatter / departments: the same texts, ticks, lines, circles and bands   (3 checks)
-- Where everything is on the page (at load, 1280 wide)
ok   the same 98 blocks
ok   every block is where the original has it, to within a pixel (the furthest is 0.00 px off)
-- The numbers, at every slider position tried                                           (18 checks, all ok)
ok   default … women 1 (Home) … women 100 (End) … men 1 … men 100 … women 1, men 100: "yes"
ok   seven ArrowLefts; three Ups and a Down; PageUp / PageDown; five track clicks each; a drag; back to 60 / 40
-- The departments view
ok   separated: same dots in every cell; every focus in place; same labels, same ones bold; button "combine"
ok   separated: cells centred within 0.6 px, spread as far; labels within 1.0 px
ok   combined: same dots; foci in place; labels 30% *46%*; button "separate"
ok   combined, women: 184 dots, centred 0.0 px off, spread 46.3 / 46.3, accepted left of rejected by 41.6 / 41.5
ok   combined, men:   259 dots, centred 0.0 px off, spread 55.2 / 55.1, accepted left of rejected by 48.6 / 48.5
ok   separated again: as at load (centres within 0.5 px, labels within 0.7 px)
ok   the button changes its word the moment it is pressed, in both
ok   a combine takes 2400 / 2361 ms to its labels; a separation 2315 / 2367 ms
-- The move, in motion                                                                   (3 checks, section 1)
-- The tooltips and what the mouse does                                                  (10 checks, all ok)
-- The screenshots, pixel by pixel (informational)
     0 pixels differ in 16 pairs: head donuts, scatter plot (before and after hovering), illustration chart,
     table, opening words, closing words, six slider states, two tooltips
     title 5.4% (the credit); page on load 0.9% (credit and dots); departments and move frames 2.6 to 4.1% (dots)
-- The recreation itself
ok   no console errors or warnings
ok   none of d3, angular, jQuery, $ or _ is defined in the page
ok   one script (bundle.js) and its own stylesheets (lato.css, style.css)
ok   public/bundle.js, index.html, style.css: nothing of D3, Angular, jQuery, Bootstrap, Flat UI or Underscore
```

Tolerances are stated in `check.mjs` where they are used. The numbers the page prints have none: they must be equal.

## 5. Remaining visible differences

1. **The credit where the Twitter button was** (`09-title`). Its box is the button's size, so the title is centred exactly as before.
2. **Every dot's exact place** (`04`, `31`, `32`, all `40-`, `41-`). Random starting heights, as in the original.
3. **Ratio labels within about 1 px** of the original's (same pairs). They are placed by the furthest dot at one moment.
4. **A move starts up to 100 ms sooner or later after the click** than the original's did on the same click. The original varies against itself the same way.
5. **Scatter-plot points change their outline at once**, not over 25 ms (1.5 frames). The end states are the same, including the original's quirk that a visited point stays dark (`22`).
6. **Narrower windows.** The original measures the departments view's width when it loads, so below 1200 px its drawing is narrower; the recreation always draws it for 770 px. Everything else reflows identically at 1440, 1100, 1000 and 800 px (`tools/narrow.mjs`). At 600 px every block is 66 px off; I did not chase it.
7. **The grey key dot**: hovering it in the original raises a script error (visible only in the console); nothing happens in the recreation.
8. **The console**: the original logs "LOG: hello" or "goodbye" on every slider change; the recreation logs nothing.
9. **The font files**: the original fetches Lato from Google at run time; the recreation ships the Latin subset Google serves today. Identical pixels now; not guaranteed if Google changes the files.
10. **In the DOM, not on screen**: numbers written "200.0" where d3 writes "200"; arc paths spelt differently; the departments drawing inside a `display: contents` div; `data-hover` attributes; a wrapper div round the page; none of jQuery UI's state classes on the sliders.

## 6. Authorship, licence, and the badge

**Authors: Lewis Lehe and Victor Powell**, for the Visualizing Urban Data ideaLab (VUDlab) at UC Berkeley. Evidence:
- The page's own "Makers" paragraph (`reference/original/views/bottom.html`): "Created in d3.js and AngularJS by Lewis Lehe and Victor Powell."
- The source repository, https://github.com/vicapow/simpsons-paradox: Victor Powell's account, created 2013-07-24, first commit 2013-07-21, last push 2013-08-29. Contributors are vicapow and lewis500; it carries the same paragraph.
- VUDlab's portfolio page, archived 2015-02-06: "Simpson's Paradox Illustrated — Lewis Lehe and Victor Powell". https://web.archive.org/web/20150206005131/http://vudlab.com/views/portfolio.html
- FlowingData, Nathan Yau, 2013-09-19: "Lewis Lehe and Victor Powell explain in a series of small, interactive charts". https://flowingdata.com/2013/09/19/a-visual-explanation-of-simpsons-paradox/ (read from the archive's copy of 2013-12-31; the live page refused the fetch).
- Nobody else is credited in any of these. The page itself thanks Dr. Kady Schneiter's Java applet as a source it "drew on".

**Date: 2013**, not 2013-14. The earliest capture of the page is 2013-09-02.

**Licence: none found.** GitHub reports `license: null` for the repository; there is no LICENSE file and no licence or copyright line in the project's own files. The only rights statement is VUDlab's site footer, "Copyright © Visualizing Urban Data 2014", which is not on this page. So the code and the text are all rights reserved by default. The recreation reproduces the text verbatim and ports the scripts' logic. That is a question for Andrew before this is published anywhere public, and asking the two authors would settle it.

**The archived original to link to:** https://web.archive.org/web/20141223054256/http://vudlab.com/simpsons/ . The domain is now a parked page, and captures from late 2021 on are of that, so the bare "latest" archive link must not be used.

**Badge wording, proposed** (one place to change it: `src/Simpsons/Tribute.purs`):

> A tribute to [the 2013 original] by Lewis Lehe and Victor Powell, Visualizing Urban Data ideaLab, UC Berkeley.
> Recreated in PureScript with Halogen and Hylograph.

It is 11 px grey text, right-aligned at the top right, with "the 2013 original" linking to the archive address above.

**Not verified:** no announcement by the authors themselves was found; their own sites (vctr.me, lewislehe.com, setosa.io) as archived in 2015 do not mention the piece; whether permission was ever given anywhere is unknown.

**Requests that went out.**
- Archive.org and GitHub were fetched with plain curl or the fetch tool, with nothing identifying.
- The research subagent sent one request to the live vudlab.com with the user agent "Mozilla/5.0", after plain curl got an empty reply.
- I fetched the Google Fonts stylesheet once with a generic Chrome user agent, which is how one is given the woff2 files.

## 7. Library gaps

In FINDINGS.md, eight of them, with proposed fixes. The one that matters: hylograph-simulation has only d3-force's tick, and the original's move is d3 version 3's. Stop-gaps are confined to `src/Simpsons/Stopgap.purs` (axis, band scale, arc centroid, the version 3 tick). Two workarounds live in the page: event delegation for mouse-move tooltips, and `Simpsons.Motion`.

## 8. Not done, not verified

- **Safari: not tested.** Enabling its remote automation is a change to Andrew's browser, so I left it. To test: enable "Allow remote automation" in Safari's Developer settings, `make serve`, `safaridriver -p 4210`, `node tools/safari.mjs`. It loads both pages in Safari, combines, sets the sliders, compares what they print, and saves screenshots. Reading the shipped page for anything Chrome-only I found nothing: positions and radii are set as attributes, not CSS geometry; `display: contents`, `KeyboardEvent.key`, ES modules and woff2 are all in Safari. That is reading, not a test.
- **The departments view does not measure its column** (difference 6).
- **A click made while the layout is still cooling** from the previous move is handled, but not compared with the original.
- **Touch**: neither page's sliders answer to touch (jQuery UI's did not). Not tested.
- **`API-INDEX.md` is stale** for this directory: it lists the archived attempt's modules. It needs `make api-index`; I did not run it, since it writes outside this directory.

