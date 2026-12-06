-- | Every chart on the page but the departments view, as functions from
-- | data to HATS trees. Each is the DOM the original's script of the same
-- | purpose builds, element for element, with its numbers.
module Simpsons.Charts
  ( PointStroke(..)
  , Sample
  , headlineSlices
  , headlineDonuts
  , scatterSamples
  , scatterPlot
  , illustrationPlot
  , bar
  , barWidth
  , tableDonut
  , Cell(..)
  , slicePercents
  , legendEntry
  ) where

import Prelude

import Data.Array as Array
import Data.Int as Int
import Data.Foldable (fold)
import Data.Maybe (Maybe(..), fromMaybe)
import Hylograph.Element.Types (ElementType(..))
import Hylograph.HATS (Attr, Tree, elem, staticStr)
import Hylograph.HATS.Friendly as F
import Hylograph.Scale (ContinuousScale, applyScale, domain, linear, range, ticks)
import Hylograph.Shape.Arc (arcPath)
import Hylograph.Shape.Pie (PieSlice, pie)
import Simpsons.Admissions (Department(..), EasyShare, Gender(..), Measure, Outcome(..), Percent, admitted, applied, combinedAdmitted, combinedApplied, count, opposite, percentValue, population, rate, shareOf)
import Simpsons.Hover as Hover
import Simpsons.Palette as Palette
import Simpsons.Stopgap (Side(..), arcCentroid, axis)

-- ============================================================================
-- Shared pieces
-- ============================================================================

text :: String -> Array Attr -> Tree
text content attributes = elem Text (attributes <> [ staticStr "textContent" content ]) []

outcomeWord :: Outcome -> String
outcomeWord = case _ of
  Accepted -> "accepted"
  Rejected -> "rejected"

outcomeColour :: Outcome -> String
outcomeColour = case _ of
  Accepted -> Palette.blue
  Rejected -> Palette.red

-- | The rejected slice first, then the accepted: the order the original
-- | hands its data to the pie layout.
type Share = { outcome :: Outcome, percent :: Number }

sliced :: Number -> Number -> Array (PieSlice Share)
sliced rejected accepted = pie _.percent
  [ { outcome: Rejected, percent: rejected }
  , { outcome: Accepted, percent: accepted }
  ]

angles :: forall a. PieSlice a -> { startAngle :: Number, endAngle :: Number }
angles piece = { startAngle: piece.startAngle, endAngle: piece.endAngle }

translate :: Number -> Number -> String
translate x y = "translate(" <> show x <> "," <> show y <> ")"

-- | A path between points: d3's `d3.svg.line` with straight segments.
polyline :: Array { x :: Number, y :: Number } -> String
polyline points = case Array.uncons points of
  Nothing -> ""
  Just { head, tail } -> "M" <> at head <> fold (map (\point -> "L" <> at point) tail)
  where
  at point = show point.x <> "," <> show point.y

-- | Ticks at d3's ten or so round values, each labelled with its number.
numberTicks :: ContinuousScale -> Array { at :: Number, label :: String, extra :: Array Tree }
numberTicks scale = ticks 10 scale <#> \tick ->
  { at: applyScale scale tick, label: show (Int.round tick), extra: [] }

-- ============================================================================
-- The two donuts at the head of the page (donut-chart.js)
-- ============================================================================

-- | The four slices in the order they are drawn: men rejected, men
-- | accepted, women rejected, women accepted.
headlineSlices :: Array { gender :: Gender, outcome :: Outcome, percent :: Int }
headlineSlices =
  [ { gender: Men, outcome: Rejected, percent: 56 }
  , { gender: Men, outcome: Accepted, percent: 44 }
  , { gender: Women, outcome: Rejected, percent: 65 }
  , { gender: Women, outcome: Accepted, percent: 35 }
  ]

-- | Given the width of each slice's outline, which swells under the mouse,
-- | and whether the mouse has ever been over it. (The outline is white
-- | either way: the stylesheet says so, over whatever the attribute says.
-- | The attribute is kept as the original has it: its dark colour until
-- | the first time the mouse arrives, and white from then on.)
headlineDonuts :: Array { width :: Number, touched :: Boolean } -> Tree
headlineDonuts outlines =
  elem SVG [ F.width width, F.height height ]
    [ elem Group [ F.transform (translate radius radius) ]
        ( donut Men 0 0.0 44.0
            <> donut Women 2 (radius * 3.0) 35.0
            <> Array.mapWithIndex legend [ Accepted, Rejected ]
        )
    ]
  where
  width = 450.0
  height = 155.0
  radius = 70.0
  ring = { outerRadius: radius - 10.0, innerRadius: radius - 30.0 }
  labelRing = { outerRadius: radius - 30.0, innerRadius: radius - 65.0 }

  donut gender firstPlace shift accepted =
    Array.mapWithIndex (slice gender firstPlace shift) (sliced (100.0 - accepted) accepted)

  slice gender firstPlace shift place piece =
    let
      name = Hover.encode (Hover.Slice (firstPlace + place))
      centre = arcCentroid labelRing (angles piece)
      outline = fromMaybe { width: 1.0, touched: false } (Array.index outlines (firstPlace + place))
    in
      elem Group [ F.class_ "arc", F.transform (translate shift 0.0) ]
        [ elem Path
            [ F.d (arcPath ring (angles piece))
            , F.stroke (if outline.touched then "#ffffff" else Palette.black)
            , F.attr "stroke-width" (show outline.width <> "px")
            , F.style ("fill: " <> outcomeColour piece.data.outcome <> ";")
            , F.attr Hover.attributeName name
            ]
            []
        , text (show (Int.round piece.data.percent) <> "%")
            [ F.transform (translate centre.x centre.y)
            , F.attr "dy" ".35em"
            , F.style "text-anchor: middle;"
            , F.attr Hover.attributeName name
            ]
        , text (genderName gender)
            [ F.attr "dy" ".35em"
            , F.fill Palette.black
            , F.textAnchor "middle"
            , F.transform (translate 0.0 (height / 2.0 - 5.0))
            , F.attr Hover.attributeName name
            ]
        ]

  genderName = case _ of
    Men -> "men"
    Women -> "women"

  legend place outcome =
    elem Group [ F.class_ "legend", F.transform (translate (4.0 * width / 5.0 - 16.0) (Int.toNumber place * 20.0)) ]
      (legendEntry outcome)

-- | A colour's square and its name: the key of both the head donuts and
-- | the departments view.
legendEntry :: Outcome -> Array Tree
legendEntry outcome =
  [ elem Rect [ F.x 0.0, F.width 18.0, F.height 18.0, F.style ("fill: " <> outcomeColour outcome <> ";") ] []
  , text (outcomeWord outcome) [ F.x (-6.0), F.y 9.0, F.attr "dy" ".35em", F.style "text-anchor: end;" ]
  ]

-- ============================================================================
-- The small scatter plot (line-chart.js)
-- ============================================================================

type Sample = { x :: Number, y :: Number, colour :: String }

-- | The eight points, green then purple.
scatterSamples :: Array Sample
scatterSamples =
  [ { x: 1.0, y: 6.0, colour: Palette.green }
  , { x: 2.0, y: 7.0, colour: Palette.green }
  , { x: 3.0, y: 8.0, colour: Palette.green }
  , { x: 4.0, y: 9.0, colour: Palette.green }
  , { x: 8.0, y: 1.0, colour: Palette.purple }
  , { x: 9.0, y: 2.0, colour: Palette.purple }
  , { x: 10.0, y: 3.0, colour: Palette.purple }
  , { x: 11.0, y: 4.0, colour: Palette.purple }
  ]

-- | A point's outline. It starts white; under the mouse it is white and
-- | two pixels; and once the mouse has left, it is dark and stays dark
-- | (the original never puts the white back).
data PointStroke
  = Untouched
  | UnderMouse
  | Visited

derive instance Eq PointStroke

scatterPlot :: Array PointStroke -> Tree
scatterPlot strokes =
  elem SVG [ F.width (width + margin.left + margin.right), F.height (height + margin.top + margin.bottom), F.class_ "svg-line" ]
    [ elem Group [ F.transform (translate margin.left margin.top) ]
        [ elem Group [ F.class_ "y-axis" ]
            ( axis { side: Left, ticks: numberTicks y, extent: { from: 0.0, to: height }, tickSize: 6.0, tickPadding: 3.0 }
                <> [ text "y" [ F.transform (" translate(-28," <> show (height / 2.0) <> ") rotate(-90)"), F.style "text-anchor: middle;" ] ]
            )
        , elem Group [ F.class_ "x-axis", F.transform (translate 0.0 height) ]
            ( axis { side: Bottom, ticks: numberTicks x, extent: { from: 0.0, to: width }, tickSize: 6.0, tickPadding: 3.0 }
                <> [ text "x" [ F.transform (" translate(" <> show (width / 2.0) <> ",35)"), F.style "text-anchor: middle;" ] ]
            )
        , trend "line" Palette.purple [ { x: 7.0, y: 0.0 }, { x: 13.0, y: 6.0 } ] []
        , trend "trend-line" Palette.trendGrey [ { x: 0.0, y: 8.2 }, { x: 13.0, y: 1.0 } ] [ F.attr "stroke-dasharray" "4, 3" ]
        , trend "line" Palette.green [ { x: 0.0, y: 5.0 }, { x: 6.0, y: 11.0 } ] []
        , elem Group [ F.class_ "g-blue-circles" ] (Array.mapWithIndex (point 0) (Array.take 4 scatterSamples))
        , elem Group [ F.class_ "g-red-circles" ] (Array.mapWithIndex (point 4) (Array.drop 4 scatterSamples))
        ]
    ]
  where
  margin = { top: 20.0, right: 10.0, bottom: 40.0, left: 40.0 }
  width = 380.0 - margin.left - margin.right
  height = 260.0 - margin.top - margin.bottom
  x = linear # domain [ 0.0, 12.0 ] # range [ 0.0, width ]
  y = linear # domain [ 0.0, 10.0 ] # range [ height, 0.0 ]

  trend className colour ends extra =
    elem Path
      ( [ F.class_ className
        , F.d (polyline (ends <#> \end -> { x: applyScale x end.x, y: applyScale y end.y }))
        , F.stroke colour
        , F.attr "stroke-width" "1.5px"
        ]
          <> extra
      )
      []

  point firstPlace place sample =
    let
      outline = case fromMaybe Untouched (Array.index strokes (firstPlace + place)) of
        Untouched -> { colour: Palette.white, width: "1px" }
        UnderMouse -> { colour: Palette.white, width: "2px" }
        -- (In lower case, as d3 writes a colour it has interpolated.)
        Visited -> { colour: "#2c3e50", width: "1px" }
    in
      elem Circle
        [ F.r 6.0
        , F.cx (applyScale x sample.x)
        , F.cy (applyScale y sample.y)
        , F.fill sample.colour
        , F.stroke outline.colour
        , F.attr "stroke-width" outline.width
        , F.attr Hover.attributeName (Hover.encode (Hover.Point (firstPlace + place)))
        ]
        []

-- ============================================================================
-- The illustration's chart (lineDirect.js)
-- ============================================================================

-- | Each gender's line runs from its acceptance rate at the hard
-- | department (nobody applying to the easy one) to its rate at the easy
-- | one (everybody). Its ball sits where the slider puts it.
illustrationPlot :: EasyShare -> Tree
illustrationPlot share =
  elem SVG [ F.width (width + margin.left + margin.right), F.height (height + margin.top + margin.bottom), F.class_ "svg-line" ]
    [ elem Group [ F.transform (translate margin.left margin.top) ]
        [ elem Group [ F.class_ "y-axis" ]
            ( axis { side: Left, ticks: numberTicks y, extent: { from: 0.0, to: height }, tickSize: 6.0, tickPadding: 3.0 }
                <> [ text "% admitted" [ F.transform (" translate(-35," <> show (height / 2.0) <> ") rotate(-90)"), F.style "text-anchor: middle;" ] ]
            )
        , elem Group [ F.class_ "x-axis", F.transform (translate 0.0 height) ]
            ( axis { side: Bottom, ticks: numberTicks x, extent: { from: 0.0, to: width }, tickSize: 6.0, tickPadding: 3.0 }
                <> [ text "% applied to easy department" [ F.transform (" translate(" <> show (width / 2.0) <> ",40)"), F.style "text-anchor: middle;" ] ]
            )
        , dashed (ball Women)
        , dashed (ball Men)
        , rateLine Women Palette.green
        , rateLine Men Palette.purple
        , elem Group [ F.class_ "g-blue-circles" ] [ circle "blue-circles" Palette.purple (ball Men) ]
        , elem Group [ F.class_ "g-red-circles" ] [ circle "red-circles" Palette.green (ball Women) ]
        ]
    ]
  where
  margin = { top: 40.0, right: 20.0, bottom: 55.0, left: 45.0 }
  width = 320.0 - margin.left - margin.right
  height = 300.0 - margin.top - margin.bottom
  x = linear # domain [ 0.0, 100.0 ] # range [ 0.0, width ]
  y = linear # domain [ 0.0, 100.0 ] # range [ height, 0.0 ]
  place point = { x: applyScale x point.x, y: applyScale y point.y }

  ball gender =
    { x: easyProportion (shareOf gender share) * 100.0
    , y: combinedAdmitted share gender / combinedApplied share gender * 100.0
    }

  dashed at =
    elem Path
      [ F.class_ "line"
      , F.d (polyline [ place { x: 0.0, y: at.y }, place at ])
      , F.stroke Palette.black
      , F.attr "stroke-width" "1.5px"
      , F.attr "stroke-dasharray" "5,5"
      ]
      []

  rateLine gender colour =
    elem Path
      [ F.class_ "line"
      , F.d (polyline [ place { x: 0.0, y: rate gender Hard * 100.0 }, place { x: 100.0, y: rate gender Easy * 100.0 } ])
      , F.stroke colour
      , F.attr "stroke-width" "1.5px"
      ]
      []

  circle className colour at =
    elem Circle
      [ F.class_ className
      , F.r 6.0
      , F.fill colour
      , F.stroke Palette.white
      , F.cx (place at).x
      , F.cy (place at).y
      ]
      []

easyProportion :: Percent -> Number
easyProportion percent = Int.toNumber (percentValue percent) / 100.0

-- ============================================================================
-- A bar of the table (barDirect.js)
-- ============================================================================

-- | How wide a bar is when it has finished moving: the count, on a scale
-- | from nobody to everybody of that gender.
barWidth :: Measure -> EasyShare -> Department -> Gender -> Number
barWidth measure share department gender =
  applyScale (linear # domain [ 0.0, population gender ] # range [ 0.0, 50.0 ]) (count measure share department gender)

-- | Given its width now.
bar :: Gender -> Number -> Tree
bar gender width =
  elem SVG [ F.width 50.0, F.height 20.0 ]
    [ elem Group [ F.transform "translate(0,0)" ]
        [ elem Rect [ F.width 50.0, F.height 20.0, F.fill "none", F.stroke Palette.silver, F.attr "stroke-width" "2px" ] []
        , elem Rect
            [ F.width width
            , F.height 20.0
            , F.fill case gender of
                Women -> Palette.green
                Men -> Palette.purple
            ]
            []
        ]
    ]

-- ============================================================================
-- A donut of the table (donutDirect.js)
-- ============================================================================

-- | Which cell of the "% admitted" columns.
data Cell
  = In Department
  | Combined

-- | Admitted and applied, for a gender in a cell. A department's donut
-- | shows its fixed rate; the combined one, the totals.
admission :: EasyShare -> Cell -> Gender -> { admitted :: Number, applied :: Number }
admission share cell gender = case cell of
  In department -> { admitted: rate gender department, applied: 1.0 }
  Combined ->
    { admitted: admitted share Easy gender + admitted share Hard gender
    , applied: applied share Easy gender + applied share Hard gender
    }

-- | The two percentages a donut prints, each rounded to a whole number.
slicePercents :: EasyShare -> Cell -> Gender -> { rejected :: Int, accepted :: Int }
slicePercents share cell gender =
  { rejected: Int.round ((own.applied - own.admitted) / own.applied * 100.0)
  , accepted: Int.round (own.admitted / own.applied * 100.0)
  }
  where
  own = admission share cell gender

tableDonut :: EasyShare -> Cell -> Gender -> Tree
tableDonut share cell gender =
  elem SVG [ F.width width, F.height height ]
    [ elem Group [ F.transform (translate (width / 2.0) (height / 2.0)) ]
        ( [ elem Circle
              [ F.r highlightRadius
              , F.style ("opacity: " <> highlight <> "; fill: none; stroke: " <> Palette.highlightGrey <> "; stroke-width: 4px;")
              ]
              []
          ]
            <> map slice (sliced ((own.applied - own.admitted) / own.applied * 100.0) (own.admitted / own.applied * 100.0))
        )
    ]
  where
  width = 85.0
  height = 85.0
  radius = width / 2.3
  highlightRadius = width / 2.1
  ring = { outerRadius: radius, innerRadius: radius - 10.0 }
  labelRing = { outerRadius: radius - 10.0, innerRadius: radius - 35.0 }
  own = admission share cell gender
  other = admission share cell (opposite gender)
  -- The ring goes round whichever gender is admitted more often.
  highlight = if own.admitted / own.applied > other.admitted / other.applied then "0.6" else "0"

  slice piece =
    let
      centre = arcCentroid labelRing (angles piece)
    in
      elem Group [ F.class_ "arc" ]
        [ elem Path
            [ F.d (arcPath ring (angles piece))
            , F.stroke Palette.black
            , F.style ("fill: " <> outcomeColour piece.data.outcome <> ";")
            ]
            []
        , text (show (Int.round piece.data.percent) <> "%")
            [ F.transform (translate centre.x centre.y)
            , F.attr "dy" ".35em"
            , F.fill Palette.labelSlate
            , F.attr "font-size" "12"
            , F.style "text-anchor: middle;"
            ]
        ]
