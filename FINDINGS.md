# Findings: what the Hylograph libraries could not do

Found while recreating "Simpson's Paradox" (d3 3.2.7 and AngularJS, 2013) against the published libraries: hylograph-selection 0.7.0, hylograph-simulation 2.0.2, hylograph-forces 0.2.0, hylograph-transitions 0.1.1 (package set 80.8.0). No library was edited. Every stop-gap that stands in for missing library code is in one module, `src/Simpsons/Stopgap.purs`, and is listed here. Two workarounds that are not library-shaped code (findings 2 and 7) live in the page and are named below.

Ordered by how much they mattered.

## 1. hylograph-simulation has one tick, d3-force's. The original's is d3 version 3's, and they do not move alike

**What was needed.** The original's departments view is a `d3.layout.force()` of d3 3.2.7. Its tick is:

```
if ((alpha *= .99) < .005) stop
for each link:  move its two ends together          (positions, at once)
for each node:  px -= the charge on it              (previous positions)
for each node:  x -= (px - (px = x)) * friction     (a fixed node: x = px)
```

A spring moves a node immediately and is then carried again in its velocity (`x - px`). A charge acts only through the velocity, and is measured after the springs have moved everything.

**What the library offers.** `Hylograph.Simulation.Stepped`, `runSimulation` and `Hylograph.Forces.tick` all make d3-force's tick (version 4 and later): every force adds to a velocity, the velocity is scaled once, the node moves once. The forces themselves (the link spring, the Barnes-Hut charge) compute what version 3's did; only the order, and what they are added to, differ. `Stepped` cannot split a tick, reorder it, or apply a force to positions, and a `Setup` has no force that is a caller's own function.

**What I tried first, and measured.** Two translations of the original's settings into the library's own tick, both through `Stepped`:

- Keep the charge, divide the link strength by the friction (2 becomes 10), velocity retention 0.2. Same resting arrangement on paper. In the page:
  - every disc was about 7% tighter than the original's (women C 24.6 px against 26.9; men A 30.7 against 32.5);
  - a combined disc slowly turned for four seconds after arriving, until the accepted dots were below or right of the rejected instead of left of them (mean x of the men's accepted dots drifted from 640 to 676; the original's stays at 643).
  - With a spring that stiff, each link drags its focus most of the way to its node inside one tick, and the later links of that tick see it there.
- Keep the link strength, multiply the charge by the friction, velocity retention `1 / (2 - friction)`. This matches the resting arrangement and the steady drift rate of both forces. In the page:
  - the combined disc stayed put and discs were 2 to 3% tighter;
  - the dots ran 50 to 100 ms behind the original's on every move;
  - the small swell a disc makes when a move starts was missing. A version 3 disc stands up to 10% wider while alpha is high, because the charge is measured after the springs have pulled the nodes in; `tools/v3-two-dots.mjs` shows it on two dots.

Neither is the original's motion, and the motion is the point of the piece.

**The stop-gap.** `Simpsons.Stopgap`, section 4 (`LayoutV3`, `createLayoutV3`, `startLayoutV3`, `relinkLayoutV3`, `moveFixedV3`, `tickLayoutV3`, `nodesOfLayoutV3`): version 3's tick, written from the parts the library publishes for building a loop.
- The forces are described with `Hylograph.ForceEngine.Setup` (`link`, `manyBody` and their `with...` builders, then `recipe`).
- They are made and applied with `Hylograph.ForceEngine.Core` (`initializeForce`, `applyForce`, `integratePositions`).
- The nodes are written with `Hylograph.Forces.Node` (`writeVelocity`, `writePosition`, `writePin`).
- The stop-gap's own part is about forty lines: the cooling rule, and the order.

It rests on one observation: the library's link force reads each node where its velocity would take it, so applied to nodes at rest it computes exactly version 3's loop over the links, and the velocities it leaves are the distances to move.

With it, `make check-page` finds each row's accepted and rejected dots where the original's are at every sampled frame of the fly-in, the combine and the separation, to within one frame's travel and a pixel more. The settled discs are centred within 0.6 px of the original's and spread the same.

**Proposed fix.**
- In hylograph-forces, a second tick beside `tick` (`Hylograph.Forces.TickV3`, say): it takes the forces in two lists, those that move positions and those that move previous positions, with `friction` in place of `velocityRetention`, and d3 3's cooling.
- In hylograph-simulation, `Setup` gains the choice of tick (`D3Force | D3LayoutV3`), and `Stepped` honours it, so that `step`, `relink`, `pin`, `snapshot` and `restore` all work for a version 3 layout as they do now. The WASM kernel would need the same order, or would refuse a V3 setup.
- A smaller fix that would have been enough here: `Stepped` exposing `applyForce name` and `integrate`, so a caller can order a tick without leaving the handle.

**Smaller things in the same area.**
- A many-body force at `theta` 0 (every pair) on 259 nodes dropped the page to about 8 frames a second in the default engine. Not needed in the end (the original uses 0.8).
- `withDistanceMin 0.0` is how to say "no least distance", which version 3 has not. It works; it is not documented as allowed.
- d3's timers run in the order they were made, and the original's motion depends on it. A focus whose transition was created before its layout's timer is moved before the tick each frame; any other is moved after it, so the tick sees it a frame late. The page reproduces this (`Focus.leads`, `Focus.behind` in `Simpsons.Page`). Not a library gap, only a thing nobody would guess.

## 2. HATS has no pointer-move behaviour, and its handlers are given no event

**What was needed.** Tooltips that follow the mouse: the original listens for `mousemove` on each dot, slice and point, and puts the tooltip at `pageX + 10`, `pageY - 70` (or `- 110`).

**What the library offers.** `ThunkedBehavior` has mouse enter, mouse leave, click, pointer down, drag, zoom, input and the coordinated highlights. None is a move, and every handler is `Effect Unit`: it cannot see where the pointer is. `onCoordinatedHighlightWithTooltip` draws the library's own tooltip in the library's own style.

**The workaround** (in the page, not in `Stopgap`). Every hoverable element carries a `data-hover` attribute (`Simpsons.Hover` encodes and decodes it). The Halogen container of each chart listens for `mousemove` and `mouseout`, reads the attribute off the event's target, and takes the coordinates from the event. Halogen then draws the tooltip.

**Proposed fix.** `onPointerMove :: (PointerPlace -> Effect Unit) -> ThunkedBehavior` with `PointerPlace = { clientX, clientY, pageX, pageY, offsetX, offsetY }`, and the same record handed to enter, leave, click and pointer down (as `onMouseEnterAt` and so on, to keep the present names working).

## 3. No axis that is d3's axis

**What was needed.** Five axes as `d3.svg.axis` draws them: a `g.tick` per tick holding a line and a label, a `path.domain` with end ticks, tick size 6 and padding 3 (or 10), on the bottom, the left and the right, with extra children hung on a tick (the departments view hangs a band on each).

**What the library offers.** `Hylograph.Components.Axis`: left and bottom only, tick length 4 and label pad 6 fixed, a plain line for the domain, colours from a theme, no classes to style by.

**The stop-gap.** `Simpsons.Stopgap.axis`.

**Proposed fix.** In hylograph-selection, `Hylograph.Axis` with d3's vocabulary: `{ side, ticks :: Array { at, label }, extent, tickSize, tickSizeOuter, tickPadding }`, all four sides, d3's class names, and a slot for extra children per tick. `Components.Axis` can then be that with a theme applied.

## 4. No band scale

**What was needed.** `d3.scale.ordinal().rangeBands([20, w], .5)`: where each of seven bands starts and how wide a band is.

**What the library offers.** `Hylograph.Scale` has the continuous scales and the colour schemes. Nothing ordinal.

**The stop-gap.** `Simpsons.Stopgap.bandScale` (four lines).

**Proposed fix.** `Hylograph.Scale.Band`: `band`, `paddingInner`, `paddingOuter`, `align`, `bandwidth`, `step`, with d3 version 3's `rangeBands(interval, padding)` as the documented special case (inner and outer padding equal).

## 5. No arc centroid

**What was needed.** `arc.centroid(d)`, where a slice's label goes.

**What the library offers.** `Hylograph.Shape.Arc.arcPath` and `Hylograph.Shape.Pie.pie`, both of which matched d3 to the pixel here. No centroid.

**The stop-gap.** `Simpsons.Stopgap.arcCentroid`.

**Proposed fix.** `arcCentroid :: ArcConfig -> ArcDatum -> { x, y }` in `Hylograph.Shape.Arc`. Also: `arcPath` takes a closed `ArcDatum`, so a `PieSlice a` cannot be passed to it without rebuilding the record. Making it row-polymorphic (`{ startAngle, endAngle | r }`) would let the two modules be used together as d3's are.

## 6. A HATS rerender reuses whatever element is at a position, whatever its tag, and never removes an attribute

**What I saw.** This is from reading `Hylograph.HATS.InterpreterTick.rerenderTree`, not from a failure: I arranged the charts so as not to trigger it. For a plain `elem`, a rerender takes the existing child at the same position and applies the new attributes to it. It does not check that the child is the same kind of element, and it does not remove attributes the new tree no longer has. So a tree whose shape changes between renders (a `Path` where a `Circle` was, an attribute that is sometimes absent) keeps the old element and the old attribute.

**What I did.** Every chart keeps the same shape from render to render, every attribute is always present, and anything that comes and goes (the ratio labels, the dots) is a keyed `forEach`.

**Proposed fix.** On reuse, compare tag names and replace the element when they differ; record the attribute names an element was given and remove those missing from the next render.

## 7. Transitions: no "set off from where you are now"

**What was needed.** d3's rule for a transition that interrupts another: the new one starts from the value the old one had reached. The tooltip, the slice outlines, the dots' radii, the bars and the foci all rely on it (the original restarts a 100 ms fade on every `mousemove`).

**What the library offers.** `Hylograph.Transition.Engine` has the interpolation, the easing and `tick`, and they are what the page uses. HATS's own enter, update and exit transitions are for numeric attributes of a fold's elements and are ticked by the caller. They do not fit values that Halogen also draws (the tooltip) or that feed a simulation (the foci).

**The workaround.** `Simpsons.Motion` (`Animated`, `toward`, `advance`): thirty lines over `Hylograph.Transition.Engine`. It is in its own module and not in `Stopgap` because it is used everywhere; it belongs in the library.

**Proposed fix.** In hylograph-transitions: `retarget :: a -> { duration, easing } -> TransitionState a -> TransitionState a`, and a value type like `Animated` that is "at rest or on its way".

## 8. Hylograph.Tooltip cannot be the original's tooltip

It owns its element, its style and its position. The original's is a `div.custom-tooltip` holding a small HTML table, positioned from the pointer, faded by a transition. Halogen draws it. If finding 2 is fixed, a tooltip whose content is a HATS tree and whose position is the caller's would close this.

## Not gaps: things that simply worked

- `Hylograph.Scale` (`linear`, `domain`, `range`, `ticks`), `Shape.Arc` and `Shape.Pie` reproduced d3 3's numbers exactly. The head donuts, the scatter plot, the illustration's chart, the bars and the table's donuts are pixel for pixel the original's in the paired screenshots.
- `Hylograph.Transition.Easing.CubicInOut` is d3's default easing.
- HATS redraws 467 keyed circles a frame without dropping frames.
- No D3 anywhere: the bundle has none, and the libraries' foreign code imports no npm package.

## Outside the libraries

- `~/work/afc-work/API-INDEX.md` still lists the modules of the archived attempt (`Simpsons.Pie` and others) under `purescript-hylograph-showcases/simpsons-paradox/src/`. The index is generated; it needs `make api-index` run. I did not run it, since it writes outside this directory.

