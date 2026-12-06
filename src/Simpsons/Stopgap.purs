-- | STOP-GAPS. Everything in this module is something the original needs
-- | that the Hylograph libraries, as published, do not offer. Each is
-- | written up in FINDINGS.md with a proposed home in a library; when the
-- | libraries have them, this module should go.
-- |
-- | 1. `axis`: an axis as d3 draws one (tick groups, a domain path with
-- |    end ticks, any of four sides, settable tick size and padding).
-- | 2. `bandScale`: d3's ordinal scale with `rangeBands`.
-- | 3. `arcCentroid`: the middle of an arc, where its label goes.
-- | 4. `LayoutV3`: the tick of d3 version 3's `d3.layout.force`, which is
-- |    not the tick of d3-force (version 4 and later) that
-- |    `hylograph-simulation` has. The forces are the library's; the order
-- |    in which a tick uses them is written here.
module Simpsons.Stopgap
  ( Side(..)
  , Tick
  , AxisSpec
  , axis
  , BandScale
  , bandScale
  , arcCentroid
  , LayoutV3Settings
  , LayoutV3
  , createLayoutV3
  , startLayoutV3
  , relinkLayoutV3
  , moveFixedV3
  , nodesOfLayoutV3
  , tickLayoutV3
  ) where

import Prelude

import Data.Array as Array
import Data.Either (Either, either)
import Data.Foldable (for_)
import Data.Int as Int
import Data.Nullable (notNull)
import Data.Number (cos, pi, sin)
import Data.Tuple (Tuple(..))
import Effect (Effect, foreachE)
import Effect.Exception (throw)
import Effect.Ref (Ref)
import Effect.Ref as Ref
import Effect.Uncurried (runEffectFn3)
import Hylograph.ForceEngine.Core (ForceHandle, ForceRecipe, Links, RandomSource, applyForce, initializeForce, integratePositions, randomSource)
import Hylograph.ForceEngine.Setup (dynamic, link, manyBody, recipe, static, withDistance, withDistanceMin, withLinkStrength, withStrength, withTheta)
import Hylograph.ForceEngine.Simulation (SimulationNode)
import Hylograph.Forces.Node (pinnedX, writePin, writePosition, writeVelocity)
import Hylograph.Element.Types (ElementType(..))
import Hylograph.HATS (Tree, elem, staticStr)
import Hylograph.HATS.Friendly as F

-- ============================================================================
-- 1. The axis
-- ============================================================================

-- | Which side of the chart the axis is on, and so which way its ticks point.
data Side
  = Bottom
  | Left
  | Right

-- | One tick: where it is along the axis, what it says, and anything
-- | else drawn with it (the departments view hangs a band on each).
type Tick = { at :: Number, label :: String, extra :: Array Tree }

type AxisSpec =
  { side :: Side
  , ticks :: Array Tick
  -- | The ends of the axis line.
  , extent :: { from :: Number, to :: Number }
  -- | The length of a tick (d3's default is 6).
  , tickSize :: Number
  -- | The gap between a tick and its label (d3's default is 3).
  , tickPadding :: Number
  }

-- | The children of an axis group, as d3 version 3's `d3.svg.axis` makes
-- | them: a `g.tick.major` for each tick, holding a line and a label, then
-- | the `path.domain`.
axis :: AxisSpec -> Array Tree
axis spec = map tick spec.ticks <> [ domain ]
  where
  reach = spec.tickSize + spec.tickPadding

  tick mark =
    elem Group
      [ F.class_ "tick major"
      , F.transform case spec.side of
          Bottom -> "translate(" <> show mark.at <> ",0)"
          Left -> "translate(0," <> show mark.at <> ")"
          Right -> "translate(0," <> show mark.at <> ")"
      , F.style "opacity: 1;"
      ]
      ( [ elem Line
            case spec.side of
              Bottom -> [ F.y2 spec.tickSize, F.x2 0.0 ]
              Left -> [ F.x2 (negate spec.tickSize), F.y2 0.0 ]
              Right -> [ F.x2 spec.tickSize, F.y2 0.0 ]
            []
        , elem Text
            ( case spec.side of
                Bottom -> [ F.y reach, F.x 0.0, F.attr "dy" ".71em", F.style "text-anchor: middle;" ]
                Left -> [ F.x (negate reach), F.y 0.0, F.attr "dy" ".32em", F.style "text-anchor: end;" ]
                Right -> [ F.x reach, F.y 0.0, F.attr "dy" ".32em", F.style "text-anchor: start;" ]
                <> [ staticStr "textContent" mark.label ]
            )
            []
        ]
          <> mark.extra
      )

  domain =
    elem Path
      [ F.class_ "domain"
      , F.d case spec.side of
          Bottom -> "M" <> show spec.extent.from <> "," <> show spec.tickSize <> "V0H" <> show spec.extent.to <> "V" <> show spec.tickSize
          Left -> "M" <> show (negate spec.tickSize) <> "," <> show spec.extent.from <> "H0V" <> show spec.extent.to <> "H" <> show (negate spec.tickSize)
          Right -> "M" <> show spec.tickSize <> "," <> show spec.extent.from <> "H0V" <> show spec.extent.to <> "H" <> show spec.tickSize
      ]
      []

-- ============================================================================
-- 2. The band scale
-- ============================================================================

-- | Where each of a row of equal bands starts, and how wide a band is.
type BandScale = { start :: Int -> Number, bandWidth :: Number }

-- | d3 version 3's `d3.scale.ordinal().rangeBands([from, to], padding)`
-- | for this many bands: `padding` is the share of a step left empty
-- | between bands, and the same again at each end.
bandScale :: { bands :: Int, from :: Number, to :: Number, padding :: Number } -> BandScale
bandScale spec =
  { start: \place -> spec.from + step * spec.padding + step * Int.toNumber place
  , bandWidth: step * (1.0 - spec.padding)
  }
  where
  step = (spec.to - spec.from) / (Int.toNumber spec.bands - spec.padding + 2.0 * spec.padding)

-- ============================================================================
-- 3. The middle of an arc
-- ============================================================================

-- | d3's `arc.centroid`: the point half way round an arc and half way
-- | between its radii. Angles as `Hylograph.Shape.Arc` has them (zero at
-- | twelve o'clock, clockwise).
arcCentroid
  :: { innerRadius :: Number, outerRadius :: Number }
  -> { startAngle :: Number, endAngle :: Number }
  -> { x :: Number, y :: Number }
arcCentroid radii angles = { x: cos angle * radius, y: sin angle * radius }
  where
  radius = (radii.innerRadius + radii.outerRadius) / 2.0
  angle = (angles.startAngle + angles.endAngle) / 2.0 - pi / 2.0

-- ============================================================================
-- 4. A version 3 force layout
-- ============================================================================

-- | What the original sets on `d3.layout.force()` (d3 3.2.7). Gravity is
-- | left out: the original sets it to zero, which is no force at all, and
-- | `size` only says where gravity pulls to.
type LayoutV3Settings row =
  { linkDistance :: Number
  , linkStrength :: Number
  , friction :: Number
  , theta :: Number
  , charge :: SimulationNode row -> Number
  }

-- | A running version 3 layout. Its nodes are its own records, moved in
-- | place; `nodesOfLayoutV3` hands out copies.
newtype LayoutV3 row = LayoutV3
  { settings :: LayoutV3Settings row
  , nodes :: Array (SimulationNode row)
  , random :: RandomSource
  , charges :: ForceHandle row
  , springs :: Ref (ForceHandle row)
  , links :: Ref Links
  , alpha :: Ref Number
  }

-- | `d3.layout.force().nodes(...).links(...)` and the settings, then
-- | `start()`. Links name their ends by node `id`; a fixed node is one
-- | with `fx` and `fy` set. Throws if a link names a node that is not there.
createLayoutV3
  :: forall row
   . LayoutV3Settings row
  -> Array (SimulationNode row)
  -> Links
  -> Effect (LayoutV3 row)
createLayoutV3 settings given links = do
  let nodes = given <#> \node -> node { x = node.x }
  random <- randomSource
  charges <- made $ initializeForce random nodes links $ recipe
    -- No least distance: version 3 has none.
    (manyBody "charges" # withStrength (dynamic settings.charge) # withTheta settings.theta # withDistanceMin 0.0)
  firstSprings <- made (initializeForce random nodes links (springsRecipe settings))
  springs <- Ref.new firstSprings
  kept <- Ref.new links
  alpha <- Ref.new startingAlpha
  pure (LayoutV3 { settings, nodes, random, charges, springs, links: kept, alpha })

springsRecipe :: forall row. LayoutV3Settings row -> ForceRecipe row
springsRecipe settings = recipe
  (link "springs" # withDistance (static settings.linkDistance) # withLinkStrength (static settings.linkStrength))

made :: forall a. Either String a -> Effect a
made = either (\problem -> throw ("Simpsons.Stopgap: " <> problem)) pure

-- | Where `force.start()` puts alpha.
startingAlpha :: Number
startingAlpha = 0.1

-- | `force.start()`: alpha back to 0.1, and the springs made again, which
-- | counts each node's links afresh (a spring is shared between its ends
-- | by those counts).
startLayoutV3 :: forall row. LayoutV3 row -> Effect Unit
startLayoutV3 (LayoutV3 layout) = do
  links <- Ref.read layout.links
  springs <- made (initializeForce layout.random layout.nodes links (springsRecipe layout.settings))
  Ref.write springs layout.springs
  Ref.write startingAlpha layout.alpha

-- | Other links between the same nodes (the original splices its link
-- | array in place). Alpha is left as it is.
relinkLayoutV3 :: forall row. Links -> LayoutV3 row -> Effect Unit
relinkLayoutV3 links (LayoutV3 layout) = do
  springs <- made (initializeForce layout.random layout.nodes links (springsRecipe layout.settings))
  Ref.write springs layout.springs
  Ref.write links layout.links

-- | Put the fixed node with this id somewhere else (the original writes
-- | its `x` and `px` from a transition's tween).
moveFixedV3 :: forall row. Int -> { x :: Number, y :: Number } -> LayoutV3 row -> Effect Unit
moveFixedV3 id place (LayoutV3 layout) =
  for_ (Array.find (\node -> node.id == id) layout.nodes) \node -> do
    runEffectFn3 writePin node (notNull place.x) (notNull place.y)
    runEffectFn3 writePosition node place.x place.y

-- | The nodes where the last tick left them: copies.
nodesOfLayoutV3 :: forall row. LayoutV3 row -> Effect (Array (SimulationNode row))
nodesOfLayoutV3 (LayoutV3 layout) = pure (layout.nodes <#> \node -> node { x = node.x })

-- | One tick of `d3.layout.force` as d3 3.2.7 has it; false once the
-- | layout has cooled and stopped (until it is started again).
-- |
-- | The forces are `hylograph-simulation`'s (which are `hylograph-forces`'
-- | ports of d3-force's): the spring and the Barnes-Hut charge compute
-- | what version 3's did. What is version 3's own, and is written here
-- | from the simulation's loop parts, is what a tick does with them:
-- |
-- | ```
-- | if ((alpha *= .99) < .005) stop
-- | for each link:  move its two ends together          (positions)
-- | for each node:  px -= the charge on it              (previous positions)
-- | for each node:  x -= (px - (px = x)) * friction     (fixed nodes: x = px)
-- | ```
-- |
-- | A spring moves a node at once and is then carried in its velocity
-- | (`x - px`) as well; a charge acts only through the velocity, and is
-- | measured after the springs have moved everything. d3-force (version 4
-- | and later), and so `hylograph-simulation`'s own tick, adds every
-- | force to a velocity and moves nothing until all are in; it gives the
-- | same resting arrangement only after rescaling, and not the same motion.
-- |
-- | Here a node's `vx, vy` holds version 3's `x - px` between ticks.
tickLayoutV3 :: forall row. LayoutV3 row -> Effect Boolean
tickLayoutV3 (LayoutV3 layout) = do
  before <- Ref.read layout.alpha
  let alpha = before * 0.99
  if before <= 0.0 then pure false
  else if alpha < 0.005 then do
    Ref.write 0.0 layout.alpha
    pure false
  else do
    Ref.write alpha layout.alpha
    springs <- Ref.read layout.springs
    -- The springs. The link force adds to velocities and reads each node
    -- where its velocity would take it, so from rest it computes exactly
    -- version 3's loop over the links, each seeing what the ones before it
    -- moved. The velocities it leaves are the distances to move.
    let carried = layout.nodes <#> \node -> { vx: node.vx, vy: node.vy }
    foreachE layout.nodes \node -> runEffectFn3 writeVelocity node 0.0 0.0
    applyForce springs alpha
    foreachE (Array.zip layout.nodes carried) \(Tuple node was) ->
      if pinnedX node then runEffectFn3 writeVelocity node 0.0 0.0
      else do
        runEffectFn3 writePosition node (node.x + node.vx) (node.y + node.vy)
        runEffectFn3 writeVelocity node (was.vx + node.vx) (was.vy + node.vy)
    -- The charges, measured where the springs have put the nodes.
    applyForce layout.charges alpha
    -- x += (x - px) * friction; a fixed node goes back to its pin.
    integratePositions layout.nodes layout.settings.friction
    pure true
