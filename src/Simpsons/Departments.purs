-- | The departments view: of every ten applicants a dot, each tied by a
-- | spring to the focus of its department and repelled by the other dots
-- | of its row, so that every department's applicants settle into a disc.
-- | Combining walks the foci together and re-ties every dot to one focus,
-- | so that a row settles into one disc. The original's
-- | `force-directed.js`.
-- |
-- | Here: the geometry, the bodies, the layout's settings, and the picture
-- | as a HATS tree. The forces are `hylograph-simulation`'s; the tick is
-- | d3 version 3's, in `Simpsons.Stopgap`. The timing of a combine is the page's (`Simpsons.Page`).
module Simpsons.Departments
  ( Body
  , BodyFields
  , Role(..)
  , Linking(..)
  , Formation(..)
  , RatioLabel
  , Picture
  , stage
  , dotRadius
  , swollenRadius
  , settings
  , charge
  , createRow
  , linksFor
  , focusId
  , focusHome
  , focusX
  , labelPlace
  , yearLabels
  , combinedLabels
  , bodyKey
  , view
  ) where

import Prelude

import Data.Array as Array
import Data.Foldable (foldl)
import Data.Int as Int
import Data.Maybe (Maybe(..), fromMaybe)
import Data.Nullable (notNull, null)
import Data.Number (cos, pi, sin, sqrt)
import Data.String as String
import Data.Traversable (traverse)
import Effect (Effect)
import Effect.Random (random)
import Hylograph.Element.Types (ElementType(..))
import Hylograph.ForceEngine.Simulation (SimulationNode)
import Hylograph.HATS (Tree, elem, forEach, staticStr)
import Hylograph.HATS.Friendly as F
import Simpsons.Admissions (Outcome(..))
import Simpsons.Berkeley (DepartmentName(..), Sex, applicantCount, bestCombined, bestInDepartment, combinedTally, departmentIndex, departmentLetter, departmentNames, largestCell, ratioLabel, sexIndex, sexWord, sexes, tally)
import Simpsons.Charts (legendEntry)
import Simpsons.Hover as Hover
import Simpsons.Palette as Palette
import Simpsons.Stopgap (LayoutV3, LayoutV3Settings, Side(..), axis, bandScale, createLayoutV3)

-- ============================================================================
-- Geometry
-- ============================================================================

-- | The original measures the width of its column when the page loads;
-- | on its fixed 1200-pixel design that is always 770.
stage :: { width :: Number, height :: Number }
stage = { width: 770.0, height: 400.0 }

margin :: { top :: Number, right :: Number, bottom :: Number, left :: Number }
margin = { top: 30.0, right: 10.0, bottom: 40.0, left: 50.0 }

-- | Six departments and "combined", across.
columns :: { start :: Int -> Number, bandWidth :: Number }
columns = bandScale { bands: 7, from: 20.0, to: stage.width, padding: 0.5 }

-- | Women and men, down.
rows :: { start :: Int -> Number, bandWidth :: Number }
rows = bandScale { bands: 2, from: 0.0, to: stage.height, padding: 0.5 }

combinedX :: Number
combinedX = columns.start 6

-- | Dots are drawn smaller the more of them there are.
dotRadius :: Number
dotRadius = 2.0 + 100.0 / Int.toNumber applicantCount

-- | A dot under the mouse.
swollenRadius :: Number
swollenRadius = 6.0

-- ============================================================================
-- Bodies
-- ============================================================================

data Role
  -- | A fixed point that dots are tied to. Never drawn (it is in the DOM,
  -- | hidden, as it is in the original).
  = Focus
  -- | Ten applicants.
  | Dot

derive instance Eq Role

type BodyFields =
  ( role :: Role
  , outcome :: Outcome
  , department :: DepartmentName
  , charge :: Number
  )

type Body = SimulationNode BodyFields

outcomeIndex :: Outcome -> Int
outcomeIndex = case _ of
  Accepted -> 0
  Rejected -> 1

-- | Each department has two foci, one for its accepted dots and one for
-- | its rejected, at the same place except while a row is on its way to
-- | being combined or separated.
focusId :: DepartmentName -> Outcome -> Int
focusId department outcome = departmentIndex department * 2 + outcomeIndex outcome

-- | Where a row's foci for a department rest when the row is separated.
focusHome :: Sex -> DepartmentName -> { x :: Number, y :: Number }
focusHome sex department =
  { x: columns.start (departmentIndex department), y: rows.start (sexIndex sex) }

-- | The arrangements the foci of a row pass through.
data Formation
  -- | Each department's foci at its own column.
  = Home
  -- | Accepted foci a hundred pixels short of the combined column and
  -- | rejected foci on it: the first move of a combine ("a hack to make
  -- | the combined edges a bit smoother").
  | Approaching
  -- | Every focus on the combined column.
  | Gathered
  -- | Accepted foci two hundred pixels short of the combined column and
  -- | rejected foci on it: the first move of a separation.
  | Parting

focusX :: Formation -> DepartmentName -> Outcome -> Number
focusX = case _, _, _ of
  Home, department, _ -> columns.start (departmentIndex department)
  Approaching, _, Accepted -> combinedX - 100.0
  Approaching, _, Rejected -> combinedX
  Gathered, _, _ -> combinedX
  Parting, _, Accepted -> combinedX - 200.0
  Parting, _, Rejected -> combinedX

-- | The original's `charge`: the same for every dot, and none for a focus.
charge :: Number
charge = -1.0 * 10000.0 / Int.toNumber largestCell

-- | A row's bodies as the page opens: the foci at home, accepted dots
-- | down the left edge and rejected dots down the right, at heights
-- | drawn at random.
startingBodies :: Sex -> Effect (Array Body)
startingBodies sex = do
  dots <- traverse dot dotSpecs
  pure (foci <> Array.mapWithIndex (\place body -> body { id = Array.length foci + place }) dots)
  where
  foci = do
    department <- departmentNames
    outcome <- [ Accepted, Rejected ]
    let home = focusHome sex department
    pure
      { id: focusId department outcome
      , x: home.x
      , y: home.y
      , vx: 0.0
      , vy: 0.0
      , fx: notNull home.x
      , fy: notNull home.y
      , role: Focus
      , outcome
      , department
      , charge: 0.0
      }

  dotSpecs = do
    department <- departmentNames
    let cell = tally sex department
    place <- Array.range 0 (cell.applied - 1)
    pure { department, outcome: if place < cell.accepted then Accepted else Rejected }

  dot spec = do
    height <- random
    pure
      { id: 0
      , x: case spec.outcome of
          Accepted -> 0.0
          Rejected -> stage.width
      , y: height * stage.height
      , vx: 0.0
      , vy: 0.0
      , fx: null
      , fy: null
      , role: Dot
      , outcome: spec.outcome
      , department: spec.department
      , charge
      }

-- ============================================================================
-- Physics
-- ============================================================================

-- | Which focus a dot is tied to.
data Linking
  -- | Its own department's, of its own outcome.
  = ToOwnDepartment
  -- | The first department's, of its own outcome: a combined row has
  -- | only two groups of dots, so only two foci are used.
  | ToFirstDepartment

derive instance Eq Linking

linksFor :: Linking -> Array Body -> Array { source :: Int, target :: Int }
linksFor linking bodies = bodies # Array.mapMaybe \body -> case body.role of
  Focus -> Nothing
  Dot -> Just
    { source: body.id
    , target: case linking of
        ToOwnDepartment -> focusId body.department body.outcome
        ToFirstDepartment -> focusId A body.outcome
    }

-- | The original's settings of `d3.layout.force()`, as it writes them:
-- | `.gravity(0).linkDistance(0).linkStrength(2).friction(0.2)` and a
-- | charge read off each node; `theta` is left at d3's 0.8.
settings :: LayoutV3Settings BodyFields
settings = { linkDistance: 0.0, linkStrength: 2.0, friction: 0.2, theta: 0.8, charge: _.charge }

-- | A row's layout, started. Each row has its own, so that dots repel
-- | only the dots of their row.
createRow :: Sex -> Effect (LayoutV3 BodyFields)
createRow sex = do
  bodies <- startingBodies sex
  createLayoutV3 settings bodies (linksFor ToOwnDepartment bodies)

-- ============================================================================
-- Labels
-- ============================================================================

type RatioLabel =
  { key :: String
  , className :: String
  , x :: Number
  , y :: Number
  , text :: String
  , bold :: Boolean
  }

-- | Up and to the left of a department's dots: from its accepted focus,
-- | as far as its furthest dot, at 135 degrees.
labelPlace :: Array Body -> DepartmentName -> { x :: Number, y :: Number }
labelPlace bodies department =
  { x: focus.x + cos rotation * reach, y: focus.y - sin rotation * reach }
  where
  rotation = 3.0 / 4.0 * pi
  focus = fromMaybe { x: 0.0, y: 0.0 } do
    body <- Array.find (\body -> body.id == focusId department Accepted) bodies
    pure { x: body.x, y: body.y }
  reach = foldl max 0.0 do
    body <- Array.filter (\body -> body.department == department) bodies
    pure (sqrt ((body.x - focus.x) * (body.x - focus.x) + (body.y - focus.y) * (body.y - focus.y)))

-- | A label for each department of a row, placed by where the row's
-- | bodies are now.
yearLabels :: Sex -> Array Body -> Array RatioLabel
yearLabels sex bodies = departmentNames <#> \department ->
  let
    place = labelPlace bodies department
  in
    { key: "year-" <> sexWord sex <> "-" <> departmentLetter department
    , className: "year-ratio"
    , x: place.x
    , y: place.y
    , text: ratioLabel (tally sex department)
    , bold: bestInDepartment department == sex
    }

-- | One label for a combined row. (Placed, as the original places it, by
-- | the dots of the first department, which by now are spread through
-- | the combined disc.)
combinedLabels :: Sex -> Array Body -> Array RatioLabel
combinedLabels sex bodies =
  [ { key: "combined-" <> sexWord sex
    , className: "combined-ratio"
    , x: place.x
    , y: place.y
    , text: ratioLabel (combinedTally sex)
    , bold: bestCombined == sex
    }
  ]
  where
  place = labelPlace bodies A

-- ============================================================================
-- The picture
-- ============================================================================

type Picture =
  { rows :: Array { sex :: Sex, bodies :: Array Body }
  -- | The radius of a dot now, by its key: dots swell under the mouse.
  , radius :: String -> Number
  , labels :: Array { label :: RatioLabel, opacity :: Number }
  }

-- | A body's name: its row and its place in the row.
bodyKey :: Sex -> Body -> String
bodyKey sex body = Hover.encode (Hover.Applicant (sexIndex sex) body.id)

view :: Picture -> Tree
view picture =
  elem SVG [ F.width (stage.width + margin.left + margin.right), F.height stage.height, F.class_ "force-directed" ]
    [ elem Group [ F.class_ "x-axis-force" ]
        ( axis
            { side: Bottom
            , ticks: Array.mapWithIndex columnTick ((departmentLetter <$> departmentNames) <> [ "combined" ])
            , extent: { from: 20.0, to: stage.width }
            , tickSize: 6.0
            , tickPadding: 10.0
            }
        )
    , elem Group [ F.class_ "y-axis-force" ]
        ( axis
            { side: Right
            , ticks: sexes <#> \sex -> { at: rows.start (sexIndex sex) + rows.bandWidth / 2.0, label: sexWord sex, extra: [] }
            , extent: { from: 0.0, to: stage.height }
            , tickSize: 6.0
            , tickPadding: 3.0
            }
        )
    , elem Group [ F.class_ "main", F.transform ("translate(30," <> show margin.top <> ")") ]
        [ forEach "bodies" Circle bodies _.key \body ->
            elem Circle
              [ F.class_ body.classes
              , F.cx body.x
              , F.cy body.y
              , F.r body.radius
              , F.style ("fill: " <> body.fill <> ";")
              , F.attr Hover.attributeName body.hover
              ]
              []
        , forEach "ratios" Text picture.labels _.label.key \entry ->
            elem Text
              [ F.class_ entry.label.className
              , F.x entry.label.x
              , F.y entry.label.y
              , F.style ("opacity: " <> show entry.opacity <> "; font-weight: " <> (if entry.label.bold then "bold" else "normal") <> ";")
              , staticStr "textContent" entry.label.text
              ]
              []
        ]
    , elem Text
        [ F.x (stage.width - 12.0)
        , F.y (stage.height - 13.0)
        , F.class_ "legend-item1"
        , F.style "text-anchor: end;"
        , staticStr "textContent" "10 applicants ="
        ]
        []
    , elem Circle
        [ F.class_ "node"
        , F.r dotRadius
        , F.cx (stage.width - 2.0)
        , F.cy (stage.height - 18.0)
        , F.style ("fill: " <> Palette.legendGrey <> ";")
        ]
        []
    , legend 0 Accepted
    , legend 1 Rejected
    ]
  where
  columnTick place label =
    { at: columns.start place + columns.bandWidth / 2.0
    , label
    , extra:
        [ elem Rect
            [ F.class_ "band"
            , F.width (2.0 * columns.bandWidth)
            , F.height (stage.height - margin.bottom)
            , F.fill (if place `mod` 2 == 1 then Palette.silver else "none")
            , F.transform ("translate(" <> show (negate columns.bandWidth) <> "," <> show margin.top <> ")")
            , F.opacity "0.4"
            ]
            []
        ]
    }

  legend place outcome =
    elem Group
      [ F.class_ "legend"
      , F.transform ("translate(" <> show (stage.width - 10.0) <> "," <> show (stage.height - 68.0 + Int.toNumber place * 20.0) <> ")")
      ]
      (legendEntry outcome)

  bodies = do
    row <- picture.rows
    body <- row.bodies
    let key = bodyKey row.sex body
    pure
      { key
      , x: body.x
      , y: body.y
      , radius: case body.role of
          Focus -> dotRadius
          Dot -> picture.radius key
      , fill: case body.outcome of
          Accepted -> Palette.blue
          Rejected -> Palette.red
      , hover: case body.role of
          Focus -> ""
          Dot -> key
      , classes: String.joinWith " "
          ( [ "node"
            , "row-" <> String.toLower (sexWord row.sex)
            , "col-" <> String.toLower (departmentLetter body.department)
            ]
              <> case body.role, body.outcome of
                Focus, Accepted -> [ "foci", "foci-0" ]
                Focus, Rejected -> [ "foci", "foci-1" ]
                Dot, Accepted -> [ "num" ]
                Dot, Rejected -> [ "denom" ]
          )
      }
