# Simpson's Paradox, recreated

A recreation, as a tribute, of the interactive explanation of Simpson's
paradox published in 2013 by **Lewis Lehe and Victor Powell** of the
Visualizing Urban Data ideaLab (VUDlab), UC Berkeley.

- The original, archived: <https://web.archive.org/web/20141223054256/http://vudlab.com/simpsons/>
- The original's source: <https://github.com/vicapow/simpsons-paradox>

The original was written with D3 (version 3) and Angular. This one is
written in PureScript with Halogen and the Hylograph libraries, with no D3
and no JavaScript of its own. The aim is fidelity, not adaptation: the same
page, the same charts, and above all the same move, in which the applicants
flow between one combined group and their departments and the paradox is
seen to happen.

## Whose work this is

The idea, the design, the data presentation and every word of the prose are
Lehe and Powell's. The original carries no licence, so their work remains
theirs: the prose reproduced on the page, and the mirror of their page kept
in `reference/original/` so the two can be run side by side. If you are one
of the authors and would like anything here changed or removed, please open
an issue.

The PureScript in `src/` is the recreation.

## Running it

Needs `spago` and `purs`.

    make serve    # recreation on http://127.0.0.1:4203/, original on :4201
    make stop

Under "Departments", press **combine** and then **separate**; reload to see
the dots fly in.

## How faithful it is

`make check-page` drives headless Chrome over both pages and compares them:
text, geometry, the charts' numbers, and the motion sampled frame by frame.
The last run is kept in `check-output.txt`, and the paired pictures in
`screenshots/`. (The check borrows a Puppeteer from a sibling checkout, so
it will not run from a bare clone.)

D3 version 3's force layout steps differently from the modern d3-force that
Hylograph's simulation follows, and the difference shows in how the discs
pack. `src/Simpsons/Stopgap.purs` holds version 3's step, built from the
library's parts, until the library offers it.
