-- | The page: a Halogen component that holds all the state, draws the
-- | words, the table, the sliders, the button and the tooltip itself, and
-- | hands every chart to Hylograph (a HATS tree, drawn into a container
-- | this component renders empty).
-- |
-- | Time is the component's too. One animation-frame subscription moves
-- | everything that moves: the bars, the outlines, the tooltip, the foci
-- | of the departments view, its simulation (one tick a frame, as d3's
-- | timer ticks a layout) and the timetable of a combine or a separation.
module Simpsons.Page
  ( component
  ) where

import Prelude

import Data.Array as Array
import Data.Foldable (all, any, for_, traverse_)
import Data.Int as Int
import Data.Map (Map)
import Data.Map as Map
import Data.Maybe (Maybe(..), fromMaybe, isJust, maybe)
import Data.Traversable (for)
import Data.Tuple.Nested ((/\))
import Effect (Effect)
import Effect.Aff.Class (class MonadAff)
import Halogen as H
import Halogen.HTML as HH
import Halogen.HTML.Events as HE
import Halogen.HTML.Properties as HP
import Halogen.Query.Event (eventListener)
import Halogen.Subscription as HS
import Hylograph.HATS (Tree)
import Hylograph.HATS.InterpreterTick (rerender)
import Hylograph.Transition.RAF (requestAnimationFrame)
import Simpsons.Admissions (Department(..), EasyShare, Gender(..), Measure(..), Outcome(..), Percent, admitted, applied, clampPercent, combinedAdmitted, combinedApplied, defaultEasyShare, genderWord, paradox, percentMaximum, percentMinimum, percentValue, setShare, shareOf, wholeNumber)
import Simpsons.Berkeley (DepartmentName, Sex, departmentLetter, departmentNames, sexWord, sexes)
import Simpsons.Berkeley as Berkeley
import Simpsons.Charts (Cell(..), PointStroke(..), bar, barWidth, headlineDonuts, headlineSlices, illustrationPlot, scatterPlot, scatterSamples, tableDonut)
import Simpsons.Departments (Body, BodyFields, Formation(..), Linking(..), RatioLabel, Role(..))
import Simpsons.Departments as Departments
import Simpsons.Hover as Hover
import Simpsons.Motion (Animated, Milliseconds)
import Simpsons.Motion as Motion
import Simpsons.Palette as Palette
import Simpsons.Prose as Prose
import Simpsons.Stopgap (LayoutV3, moveFixedV3, nodesOfLayoutV3, relinkLayoutV3, startLayoutV3, tickLayoutV3)
import Web.DOM.Element as Element
import Web.Event.Event as Event
import Web.HTML (window)
import Web.HTML.HTMLElement as HTMLElement
import Web.HTML.Window as Window
import Web.UIEvent.KeyboardEvent (KeyboardEvent)
import Web.UIEvent.KeyboardEvent as KeyboardEvent
import Web.UIEvent.MouseEvent (MouseEvent)
import Web.UIEvent.MouseEvent as MouseEvent
import Web.UIEvent.MouseEvent.EventTypes (mousemove, mouseup)

-- ============================================================================
-- Timings, as the original's scripts have them
-- ============================================================================

-- | `tempo` in force-directed.js.
tempo :: Milliseconds
tempo = 500.0

-- | d3's default duration, for a transition given none.
defaultDuration :: Milliseconds
defaultDuration = 250.0

-- | The departments view shows its labels this long after the page opens.
openingDelay :: Milliseconds
openingDelay = 2000.0

-- | How often the departments view looks at whether the button has been
-- | pressed (the `setTimeout(loop, 100)` of force-directed.js).
lookEvery :: Milliseconds
lookEvery = 100.0

-- | A bar takes this long to reach its new width (barDirect.js).
barDuration :: Milliseconds
barDuration = 100.0

-- | The tooltip fades in over this, and out over that (tooltip.js).
tooltipAppears :: Milliseconds
tooltipAppears = 100.0

tooltipFades :: Milliseconds
tooltipFades = 200.0

tooltipOpacity :: Number
tooltipOpacity = 0.9

-- | The outline of a head donut's slice swells and shrinks over this.
sliceDuration :: Milliseconds
sliceDuration = 50.0

sliceOutline :: { resting :: Number, swollen :: Number }
sliceOutline = { resting: 1.0, swollen: 10.0 }

-- | A dot swells over this under the mouse, and shrinks over that.
dotSwells :: Milliseconds
dotSwells = 25.0

dotShrinks :: Milliseconds
dotShrinks = 50.0

-- ============================================================================
-- State
-- ============================================================================

data TooltipContent
  = ApplicantTip { outcome :: Outcome, department :: DepartmentName, sex :: Sex }
  | PointTip { x :: Number, y :: Number, colour :: String }
  | SliceTip { outcome :: Outcome, percent :: Int }

type Tooltip =
  { content :: Maybe TooltipContent
  , left :: Int
  , top :: Int
  , opacity :: Animated
  }

data LabelKind
  = YearRatios
  | CombinedRatios

derive instance Eq LabelKind

type LabelSet =
  { kind :: LabelKind
  , labels :: Array RatioLabel
  , opacity :: Animated
  , leaving :: Boolean
  }

-- | One thing a combine or a separation does. Each takes a time, after
-- | which the next is done.
data Step
  = HideLabels LabelKind
  | MoveFoci Formation Milliseconds
  | Relink Linking
  | Pause Milliseconds
  | ShowLabels LabelKind

-- | `combineNodes` in force-directed.js.
combineSteps :: Array Step
combineSteps =
  [ HideLabels YearRatios
  , MoveFoci Approaching (tempo * 1.0)
  , Relink ToFirstDepartment
  , MoveFoci Gathered (tempo * 2.0)
  , Pause (tempo * 1.0)
  , ShowLabels CombinedRatios
  ]

-- | `separateNodes` in force-directed.js.
separateSteps :: Array Step
separateSteps =
  [ HideLabels CombinedRatios
  , Relink ToOwnDepartment
  , MoveFoci Parting tempo
  , MoveFoci Home tempo
  , Pause (tempo * 2.0)
  , ShowLabels YearRatios
  ]

-- | A focus on the move. d3 runs its timers in the order they were made,
-- | and that order is part of how the original moves: a focus whose
-- | transition was made before its row's layout was (re)started is moved
-- | before the layout's tick in every frame, and the tick sees it where it
-- | is now (`leads`); any other is moved after the tick, which therefore
-- | sees it where it was a frame ago (`behind`).
type Focus =
  { department :: DepartmentName
  , outcome :: Outcome
  , x :: Animated
  , behind :: Number
  , leads :: Boolean
  }

type DepartmentRow =
  { sex :: Sex
  , layout :: LayoutV3 BodyFields
  , bodies :: Array Body
  , foci :: Array Focus
  -- | The simulation has cooled and is not being stepped.
  , resting :: Boolean
  }

type DepartmentsState =
  { rows :: Array DepartmentRow
  -- | Dots that are not their usual size, by key.
  , radii :: Map String Animated
  , labels :: Array LabelSet
  -- | Until the labels first show.
  , opening :: Maybe Milliseconds
  , shouldCombine :: Boolean
  , isCombined :: Boolean
  -- | The steps still to do, and how long until the next.
  , run :: Maybe { steps :: Array Step, wait :: Milliseconds }
  -- | Until the button's wish is next looked at: the original looks ten
  -- | times a second, not every frame.
  , look :: Milliseconds
  }

type BarCell = { measure :: Measure, gender :: Gender, department :: Department }

-- | The table's eight bars, in the order their widths are kept.
barCells :: Array BarCell
barCells = do
  department <- [ Easy, Hard ]
  measure <- [ Applied, Admitted ]
  gender <- [ Men, Women ]
  pure { measure, gender, department }

type State =
  { share :: EasyShare
  -- | A slider being dragged, and how far from the middle of its handle
  -- | it was taken hold of.
  , dragging :: Maybe { gender :: Gender, grip :: Number }
  , barWidths :: Array Animated
  , sliceOutlines :: Array Animated
  -- | Which slices the mouse has been over: d3 then writes the outline's
  -- | colour its own way.
  , slicesTouched :: Array Boolean
  , pointStrokes :: Array PointStroke
  , tooltip :: Tooltip
  , combineWord :: String
  , departments :: Maybe DepartmentsState
  -- | When the last frame was, while anything is moving.
  , lastFrame :: Maybe Number
  }

initialState :: State
initialState =
  { share: defaultEasyShare
  , dragging: Nothing
  , barWidths: barCells <#> \cell -> Motion.still (barWidth cell.measure defaultEasyShare cell.department cell.gender)
  , sliceOutlines: headlineSlices $> Motion.still sliceOutline.resting
  , slicesTouched: headlineSlices $> false
  , pointStrokes: scatterSamples $> Untouched
  , tooltip: { content: Nothing, left: 0, top: 0, opacity: Motion.still 0.0 }
  , combineWord: "combine"
  , departments: Nothing
  , lastFrame: Nothing
  }

data Action
  = Initialize
  | Frame Number
  | SliderPressed Gender MouseEvent
  | PointerMoved MouseEvent
  | PointerReleased
  | SliderKey Gender KeyboardEvent
  | HandleClicked MouseEvent
  | CombineClicked MouseEvent
  | Hovered MouseEvent
  | Unhovered MouseEvent

component :: forall query input output m. MonadAff m => H.Component query input output m
component = H.mkComponent
  { initialState: \_ -> initialState
  , render
  , eval: H.mkEval H.defaultEval { handleAction = handleAction, initialize = Just Initialize }
  }

-- ============================================================================
-- Where the charts are drawn
-- ============================================================================

genderAttribute :: Gender -> String
genderAttribute = case _ of
  Women -> "female"
  Men -> "male"

departmentAttribute :: Department -> String
departmentAttribute = case _ of
  Easy -> "easy"
  Hard -> "hard"

measureAttribute :: Measure -> String
measureAttribute = case _ of
  Applied -> "applied"
  Admitted -> "admitted"

cellAttribute :: Cell -> String
cellAttribute = case _ of
  In department -> departmentAttribute department
  Combined -> "combined"

barSelector :: BarCell -> String
barSelector cell =
  "div[bar][measure='" <> measureAttribute cell.measure <> "'][gender='" <> genderAttribute cell.gender <> "'][program='" <> departmentAttribute cell.department <> "']"

donutSelector :: Cell -> Gender -> String
donutSelector cell gender =
  "div[donut][gender='" <> genderAttribute gender <> "'][department='" <> cellAttribute cell <> "']"

draw :: String -> Tree -> Effect Unit
draw selector tree = void (rerender selector tree)

drawHeadline :: State -> Effect Unit
drawHeadline state = draw "#donut-chart" (headlineDonuts (Array.zipWith (\outline touched -> { width: Motion.value outline, touched }) state.sliceOutlines state.slicesTouched))

drawScatter :: State -> Effect Unit
drawScatter state = draw "#line-chart" (scatterPlot state.pointStrokes)

drawBars :: State -> Effect Unit
drawBars state =
  for_ (Array.zip barCells state.barWidths) \(cell /\ width) ->
    draw (barSelector cell) (bar cell.gender (Motion.value width))

-- | Everything that follows the sliders at once: the chart beside them
-- | and the table's six donuts.
drawIllustration :: State -> Effect Unit
drawIllustration state = do
  draw "div[line-chart]" (illustrationPlot state.share)
  for_ [ In Easy, In Hard, Combined ] \cell ->
    for_ [ Men, Women ] \gender ->
      draw (donutSelector cell gender) (tableDonut state.share cell gender)

drawDepartments :: DepartmentsState -> Effect Unit
drawDepartments departments =
  draw "#departments" $ Departments.view
    { rows: departments.rows <#> \row -> { sex: row.sex, bodies: row.bodies }
    , radius: \key -> maybe Departments.dotRadius Motion.value (Map.lookup key departments.radii)
    , labels: do
        set <- departments.labels
        label <- set.labels
        pure { label, opacity: Motion.value set.opacity }
    }

-- ============================================================================
-- The departments view in time
-- ============================================================================

createDepartments :: Effect DepartmentsState
createDepartments = do
  rows <- for sexes \sex -> do
    layout <- Departments.createRow sex
    bodies <- nodesOfLayoutV3 layout
    pure
      { sex
      , layout
      , bodies
      , resting: false
      , foci: do
          department <- departmentNames
          outcome <- [ Accepted, Rejected ]
          let home = Departments.focusX Home department outcome
          pure { department, outcome, x: Motion.still home, behind: home, leads: false }
      }
  pure
    { rows
    , radii: Map.empty
    , labels: []
    , opening: Just openingDelay
    , shouldCombine: false
    , isCombined: false
    , run: Nothing
    , look: 0.0
    }

departmentsBusy :: DepartmentsState -> Boolean
departmentsBusy departments =
  isJust departments.opening
    || isJust departments.run
    || departments.shouldCombine /= departments.isCombined
    || any (not <<< _.resting) departments.rows
    || not (Map.isEmpty departments.radii)
    || any (Motion.moving <<< _.opacity) departments.labels

-- | Do one step; how long it takes.
-- | (`late`: how long ago the step fell due. A frame is the first chance
-- | to do it, and whatever it sets moving has by then been moving that long.)
act :: Milliseconds -> Step -> DepartmentsState -> Effect { took :: Milliseconds, after :: DepartmentsState }
act late step departments = case step of
  HideLabels kind ->
    pure
      { took: defaultDuration
      , after: departments
          { labels = departments.labels <#> \set ->
              if set.kind == kind then set { opacity = Motion.toward 0.0 defaultDuration set.opacity, leaving = true }
              else set
          }
      }

  -- The foci set off, and every simulation is started again (alpha back
  -- to where a start puts it), as the original's `animFoci` does.
  --
  -- `animFoci` is called once for each group of foci, and each call
  -- starts every layout. If the layouts had stopped, the first call's
  -- foci get their transitions before the layouts get their timers, and
  -- lead; every later group follows the tick. If the layouts were still
  -- running, their timers are older than every transition.
  MoveFoci formation duration -> do
    for_ departments.rows \row -> startLayoutV3 row.layout
    let
      stopped = all _.resting departments.rows
      firstCall sex focus = case formation of
        Approaching -> sex == Berkeley.Women && focus.outcome == Accepted
        _ -> sex == Berkeley.Women && focus.department == Berkeley.A && focus.outcome == Accepted
    pure
      { took: duration
      , after: departments
          { rows = departments.rows <#> \row -> row
              { resting = false
              , foci = row.foci <#> \focus -> focus
                  { x = Motion.advance late
                      (Motion.toward (Departments.focusX formation focus.department focus.outcome) duration focus.x)
                  , leads = stopped && firstCall row.sex focus
                  }
              }
          }
      }

  Relink linking -> do
    for_ departments.rows \row -> relinkLayoutV3 (Departments.linksFor linking row.bodies) row.layout
    pure { took: 1.0, after: departments }

  Pause duration -> pure { took: duration, after: departments }

  -- The labels are placed by where the dots are at this moment, and stay there.
  ShowLabels kind ->
    pure
      { took: tempo
      , after: departments
          { labels = Array.filter (\set -> set.kind /= kind) departments.labels <>
              [ { kind
                , labels: departments.rows >>= \row -> case kind of
                    YearRatios -> Departments.yearLabels row.sex row.bodies
                    CombinedRatios -> Departments.combinedLabels row.sex row.bodies
                , opacity: Motion.toward 1.0 defaultDuration (Motion.still 0.0)
                , leaving: false
                }
              ]
          }
      }

-- | Do the steps that are due.
perform :: { steps :: Array Step, wait :: Milliseconds } -> DepartmentsState -> Effect DepartmentsState
perform run departments =
  if run.wait > 0.0 then pure departments { run = Just run }
  else case Array.uncons run.steps of
    Nothing -> pure departments { run = Nothing, isCombined = departments.shouldCombine, look = lookEvery }
    Just { head, tail } -> do
      done <- act (negate run.wait) head departments
      perform { steps: tail, wait: run.wait + done.took } done.after

timetable :: Milliseconds -> DepartmentsState -> Effect DepartmentsState
timetable elapsed departments = case departments.opening of
  Just remaining
    | remaining > elapsed -> pure departments { opening = Just (remaining - elapsed) }
    | otherwise -> _.after <$> act (elapsed - remaining) (ShowLabels YearRatios) departments { opening = Nothing }
  Nothing -> case departments.run of
    Just run -> perform run { wait = run.wait - elapsed } departments
    Nothing
      | departments.look > elapsed -> pure departments { look = departments.look - elapsed }
      | departments.shouldCombine /= departments.isCombined ->
          perform { steps: if departments.shouldCombine then combineSteps else separateSteps, wait: 0.0 } departments
      | otherwise -> pure departments { look = lookEvery }

-- | Hold the foci where they have got to, and make one tick.
stepRow :: DepartmentRow -> Effect DepartmentRow
stepRow row = do
  for_ row.foci \focus ->
    moveFixedV3 (Departments.focusId focus.department focus.outcome)
      { x: if focus.leads then Motion.value focus.x else focus.behind
      , y: (Departments.focusHome row.sex focus.department).y
      }
      row.layout
  running <- tickLayoutV3 row.layout
  if running then do
    bodies <- nodesOfLayoutV3 row.layout
    pure row { bodies = bodies, resting = false }
  else pure row { resting = true }

stepDepartments :: Milliseconds -> DepartmentsState -> Effect DepartmentsState
stepDepartments elapsed before = do
  -- The foci move on; then whatever is due is done (which may set them
  -- off again); then each layout ticks.
  timed <- timetable elapsed before
    { rows = before.rows <#> \row -> row
        { foci = row.foci <#> \focus -> focus { x = Motion.advance elapsed focus.x, behind = Motion.value focus.x } }
    }
  rows <- for timed.rows stepRow
  pure timed
    { rows = rows
    , radii = Map.filter (\radius -> Motion.moving radius || Motion.value radius /= Departments.dotRadius)
        (Motion.advance elapsed <$> timed.radii)
    , labels = Array.filter (\set -> not (set.leaving && not (Motion.moving set.opacity)))
        (timed.labels <#> \set -> set { opacity = Motion.advance elapsed set.opacity })
    }

-- ============================================================================
-- A frame
-- ============================================================================

busy :: State -> Boolean
busy state =
  any Motion.moving state.barWidths
    || any Motion.moving state.sliceOutlines
    || Motion.moving state.tooltip.opacity
    || maybe false departmentsBusy state.departments

-- | Move everything on by the time that has passed, and draw what moved.
frame :: Milliseconds -> State -> Effect State
frame elapsed state = do
  departments <- for state.departments \departments ->
    if departmentsBusy departments then do
      next <- stepDepartments elapsed departments
      drawDepartments next
      pure next
    else pure departments
  let
    next = state
      { barWidths = Motion.advance elapsed <$> state.barWidths
      , sliceOutlines = Motion.advance elapsed <$> state.sliceOutlines
      , tooltip = state.tooltip { opacity = Motion.advance elapsed state.tooltip.opacity }
      , departments = departments
      }
  when (any Motion.moving state.barWidths) (drawBars next)
  when (any Motion.moving state.sliceOutlines) (drawHeadline next)
  pure next

frames :: Effect (HS.Emitter Number)
frames = do
  { emitter, listener } <- HS.create
  let
    loop timestamp = do
      HS.notify listener timestamp
      void (requestAnimationFrame loop)
  void (requestAnimationFrame loop)
  pure emitter

-- ============================================================================
-- Actions
-- ============================================================================

sliderRef :: Gender -> H.RefLabel
sliderRef gender = H.RefLabel ("slider-" <> genderAttribute gender)

handleRef :: Gender -> H.RefLabel
handleRef gender = H.RefLabel ("handle-" <> genderAttribute gender)

-- | How far along a slider a value is, from 0 to 1.
fraction :: Percent -> Number
fraction percent =
  Int.toNumber (percentValue percent - percentValue percentMinimum)
    / Int.toNumber (percentValue percentMaximum - percentValue percentMinimum)

-- | Set a slider. Everything that depends on it follows: the bars set
-- | off for their new widths, and the chart and the donuts are redrawn.
slide :: forall output m. MonadAff m => Gender -> Percent -> H.HalogenM State Action () output m Unit
slide gender percent = do
  state <- H.get
  when (shareOf gender state.share /= percent) do
    let
      share = setShare gender percent state.share
      next = state
        { share = share
        , barWidths = Array.zipWith
            (\cell width -> Motion.toward (barWidth cell.measure share cell.department cell.gender) barDuration width)
            barCells
            state.barWidths
        }
    H.put next
    H.liftEffect (drawIllustration next)

-- | The value under the mouse: jQuery UI's `_normValueFromMouse`.
valueUnder :: forall output m. MonadAff m => Gender -> Number -> MouseEvent -> H.HalogenM State Action () output m (Maybe Percent)
valueUnder gender grip event = do
  slider <- H.getRef (sliderRef gender)
  for slider \element -> do
    box <- H.liftEffect (Element.getBoundingClientRect element)
    let
      along = clamp 0.0 1.0 ((Int.toNumber (MouseEvent.clientX event) - box.left - grip) / box.width)
      span = Int.toNumber (percentValue percentMaximum - percentValue percentMinimum)
    pure (clampPercent (percentValue percentMinimum + Int.round (along * span)))

handleAction :: forall output m. MonadAff m => Action -> H.HalogenM State Action () output m Unit
handleAction = case _ of
  Initialize -> do
    departments <- H.liftEffect createDepartments
    H.modify_ _ { departments = Just departments }
    state <- H.get
    H.liftEffect do
      drawHeadline state
      drawScatter state
      drawBars state
      drawIllustration state
      drawDepartments departments
    everyFrame <- H.liftEffect frames
    void (H.subscribe (Frame <$> everyFrame))
    target <- H.liftEffect (Window.toEventTarget <$> window)
    void (H.subscribe (eventListener mousemove target (map PointerMoved <<< MouseEvent.fromEvent)))
    void (H.subscribe (eventListener mouseup target (\_ -> Just PointerReleased)))

  Frame timestamp -> do
    state <- H.get
    when (busy state || isJust state.lastFrame) do
      let elapsed = maybe 0.0 (\last -> max 0.0 (timestamp - last)) state.lastFrame
      next <- H.liftEffect (frame elapsed state)
      H.put next { lastFrame = if busy next then Just timestamp else Nothing }

  -- Pressing the track brings the handle to the mouse; pressing the
  -- handle takes hold of it where it is. Either way a drag has begun.
  SliderPressed gender event -> do
    H.liftEffect (Event.preventDefault (MouseEvent.toEvent event))
    state <- H.get
    onHandle <- H.liftEffect (pressedHandle event)
    slider <- H.getRef (sliderRef gender)
    grip <-
      if onHandle then fromMaybe 0.0 <$> for slider \element -> do
        box <- H.liftEffect (Element.getBoundingClientRect element)
        pure (Int.toNumber (MouseEvent.clientX event) - (box.left + box.width * fraction (shareOf gender state.share)))
      else pure 0.0
    H.modify_ _ { dragging = Just { gender, grip } }
    H.getHTMLElementRef (handleRef gender) >>= traverse_ (H.liftEffect <<< HTMLElement.focus)
    unless onHandle do
      valueUnder gender 0.0 event >>= traverse_ (slide gender)

  PointerMoved event -> do
    state <- H.get
    for_ state.dragging \held ->
      valueUnder held.gender held.grip event >>= traverse_ (slide held.gender)

  PointerReleased -> H.modify_ _ { dragging = Nothing }

  -- The keys jQuery UI gives a slider's handle.
  SliderKey gender event -> do
    state <- H.get
    let
      now = percentValue (shareOf gender state.share)
      page = Int.toNumber (percentValue percentMaximum - percentValue percentMinimum) / 5.0
      wanted = case KeyboardEvent.key event of
        "Home" -> Just (percentValue percentMinimum)
        "End" -> Just (percentValue percentMaximum)
        "PageUp" -> Just (Int.round (Int.toNumber now + page))
        "PageDown" -> Just (Int.round (Int.toNumber now - page))
        "ArrowUp" -> Just (now + 1)
        "ArrowRight" -> Just (now + 1)
        "ArrowDown" -> Just (now - 1)
        "ArrowLeft" -> Just (now - 1)
        _ -> Nothing
    for_ wanted \value -> do
      H.liftEffect (Event.preventDefault (KeyboardEvent.toEvent event))
      slide gender (clampPercent value)

  HandleClicked event -> H.liftEffect (Event.preventDefault (MouseEvent.toEvent event))

  -- Ignored while a combine or a separation is under way.
  CombineClicked event -> do
    H.liftEffect (Event.preventDefault (MouseEvent.toEvent event))
    H.modify_ \state -> case state.departments of
      Just departments | not (isJust departments.run) ->
        let
          shouldCombine = not departments.shouldCombine
        in
          state
            { departments = Just departments { shouldCombine = shouldCombine }
            , combineWord = if shouldCombine then "separate" else "combine"
            }
      _ -> state

  Hovered event -> do
    target <- H.liftEffect (hoverTarget event)
    for_ target \over -> do
      state <- H.get
      let
        showing content lift = state.tooltip
          { content = Just content
          , left = MouseEvent.pageX event + 10
          , top = MouseEvent.pageY event - lift
          , opacity = Motion.toward tooltipOpacity tooltipAppears state.tooltip.opacity
          }
      case over of
        Hover.Slice place ->
          for_ (Array.index headlineSlices place) \slice ->
            H.put state
              { tooltip = showing (SliceTip { outcome: slice.outcome, percent: slice.percent }) 70
              , sliceOutlines = fromMaybe state.sliceOutlines
                  (Array.modifyAt place (Motion.toward sliceOutline.swollen sliceDuration) state.sliceOutlines)
              , slicesTouched = fromMaybe state.slicesTouched (Array.updateAt place true state.slicesTouched)
              }
        Hover.Point place ->
          for_ (Array.index scatterSamples place) \sample -> do
            let
              next = state
                { tooltip = showing (PointTip sample) 70
                , pointStrokes = fromMaybe state.pointStrokes (Array.updateAt place UnderMouse state.pointStrokes)
                }
            H.put next
            H.liftEffect (drawScatter next)
        Hover.Applicant rowPlace bodyId ->
          for_ state.departments \departments ->
            for_ (applicantAt rowPlace bodyId departments) \found ->
              H.put state
                { tooltip = showing (ApplicantTip found) 110
                , departments = Just departments
                    { radii = Map.alter
                        (Just <<< Motion.toward Departments.swollenRadius dotSwells <<< fromMaybe (Motion.still Departments.dotRadius))
                        (Hover.encode over)
                        departments.radii
                    }
                }

  Unhovered event -> do
    target <- H.liftEffect (hoverTarget event)
    for_ target \over -> do
      state <- H.get
      let fading = state.tooltip { opacity = Motion.toward 0.0 tooltipFades state.tooltip.opacity }
      case over of
        Hover.Slice place ->
          H.put state
            { tooltip = fading
            , sliceOutlines = fromMaybe state.sliceOutlines
                (Array.modifyAt place (Motion.toward sliceOutline.resting sliceDuration) state.sliceOutlines)
            }
        Hover.Point place -> do
          let
            next = state
              { tooltip = fading
              , pointStrokes = fromMaybe state.pointStrokes (Array.updateAt place Visited state.pointStrokes)
              }
          H.put next
          H.liftEffect (drawScatter next)
        Hover.Applicant _ _ ->
          H.put state
            { tooltip = fading
            , departments = state.departments <#> \departments -> departments
                { radii = Map.alter (map (Motion.toward Departments.dotRadius dotShrinks)) (Hover.encode over) departments.radii }
            }

applicantAt :: Int -> Int -> DepartmentsState -> Maybe { outcome :: Outcome, department :: DepartmentName, sex :: Sex }
applicantAt rowPlace bodyId departments = do
  row <- Array.index departments.rows rowPlace
  body <- Array.find (\body -> body.id == bodyId && body.role == Dot) row.bodies
  pure { outcome: body.outcome, department: body.department, sex: row.sex }

-- | What the mouse is over, if it is something that has a tooltip.
hoverTarget :: MouseEvent -> Effect (Maybe Hover.Target)
hoverTarget event = case Event.target (MouseEvent.toEvent event) >>= Element.fromEventTarget of
  Nothing -> pure Nothing
  Just element -> (_ >>= Hover.decode) <$> Element.getAttribute Hover.attributeName element

-- | Was the press on a slider's handle (or the word on it)?
pressedHandle :: MouseEvent -> Effect Boolean
pressedHandle event = case Event.target (MouseEvent.toEvent event) >>= Element.fromEventTarget of
  Nothing -> pure false
  Just element -> (_ == Just "handle") <$> Element.getAttribute "data-grip" element

-- ============================================================================
-- Rendering
-- ============================================================================

classed :: forall r i. String -> HH.IProp (class :: String | r) i
classed = HP.class_ <<< HH.ClassName

attribute :: forall r i. String -> String -> HH.IProp r i
attribute name = HP.attr (HH.AttrName name)

render :: forall m. State -> H.ComponentHTML Action () m
render state =
  HH.div [ classed "page" ]
    [ HH.div [ classed "container" ]
        [ Prose.tribute
        , Prose.title
        , HH.div [ classed "row" ]
            [ HH.div [ classed "col-lg-6" ] Prose.opening
            , HH.div [ classed "col-lg-2" ] [ chart "donut-chart" ]
            ]
        , HH.div [ classed "row" ]
            [ HH.div [ classed "col-lg-6" ] Prose.whatIsIt
            , HH.div [ classed "col-lg-4" ] [ chart "line-chart" ]
            ]
        , HH.br_
        , HH.div [ classed "row" ]
            [ HH.div [ classed "col-lg-4" ] Prose.properPooling
            , HH.div [ classed "force-directed-container vis col-lg-8" ]
                [ HH.h4_ [ HH.text " Departments " ]
                , chart "departments"
                , HH.a
                    [ classed "btn btn-primary combine-button", HP.href "#", HE.onClick CombineClicked ]
                    [ HH.text state.combineWord ]
                ]
            ]
        , HH.div [ classed "row" ]
            [ HH.div [ classed "col-lg-6" ] Prose.illustration ]
        , HH.div_ [ renderTable state ]
        , HH.div [ classed "row" ] Prose.closing
        ]
    , renderTooltip state.tooltip
    ]
  where
  chart name =
    HH.div [ HP.id name, HE.onMouseMove Hovered, HE.onMouseOut Unhovered ] []

renderTable :: forall m. State -> H.ComponentHTML Action () m
renderTable state =
  HH.div [ classed "row" ]
    [ HH.div [ classed "col-lg-4" ]
        [ HH.div [ attribute "line-chart" "" ] []
        , renderSlider state Women
        , renderSlider state Men
        ]
    , HH.div [ classed "col-lg-8" ]
        [ HH.table [ classed "table table-striped" ]
            [ HH.thead_
                [ HH.tr_
                    [ HH.th [ HP.colSpan 1 ] []
                    , HH.th [ HP.colSpan 2 ] [ HH.text "# applied" ]
                    , HH.th [ HP.colSpan 2 ] [ HH.text "# admitted" ]
                    , HH.th [ HP.colSpan 2 ] [ HH.text "% admitted" ]
                    ]
                , HH.tr_
                    ( [ "departments", "men", "women", "men", "women", "men", "women" ] <#> \heading ->
                        HH.th [ HP.colSpan 1 ] [ HH.text heading ]
                    )
                ]
            , HH.tbody_
                [ departmentRow "\"Easy\"" Easy
                , departmentRow "\"Hard\"" Hard
                , HH.tr_
                    [ HH.td_ [ HH.text "Combined" ]
                    , HH.td_ [ HH.text (wholeNumber (combinedApplied share Men)) ]
                    , HH.td_ [ HH.text (wholeNumber (combinedApplied share Women)) ]
                    , HH.td_ [ HH.text (wholeNumber (combinedAdmitted share Men)) ]
                    , HH.td_ [ HH.text (wholeNumber (combinedAdmitted share Women)) ]
                    , HH.td_ [ donut Combined Men ]
                    , HH.td_ [ donut Combined Women ]
                    ]
                , HH.tr_
                    [ HH.td [ HP.colSpan 7 ]
                        [ HH.h3 [ HP.id "declaration" ]
                            [ HH.text ("Simpson's paradox? " <> (if paradox share then "yes" else "no")) ]
                        ]
                    ]
                ]
            ]
        ]
    ]
  where
  share = state.share

  departmentRow name department =
    HH.tr_
      [ HH.td_ [ HH.text name ]
      , counted Applied Men department
      , counted Applied Women department
      , counted Admitted Men department
      , counted Admitted Women department
      , HH.td_ [ donut (In department) Men ]
      , HH.td_ [ donut (In department) Women ]
      ]

  counted measure gender department =
    HH.td_
      [ HH.text
          ( wholeNumber case measure of
              Applied -> applied share department gender
              Admitted -> admitted share department gender
          )
      , HH.text " "
      , HH.br_
      , HH.div
          [ attribute "bar" ""
          , attribute "measure" (measureAttribute measure)
          , attribute "gender" (genderAttribute gender)
          , attribute "program" (departmentAttribute department)
          ]
          []
      ]

  donut cell gender =
    HH.div
      [ attribute "donut" ""
      , attribute "gender" (genderAttribute gender)
      , attribute "department" (cellAttribute cell)
      ]
      []

-- | A slider as jQuery UI builds one: a track, the filled part of it, and
-- | a handle that carries its gender's name.
renderSlider :: forall m. State -> Gender -> H.ComponentHTML Action () m
renderSlider state gender =
  HH.div
    [ classed ("ui-slider " <> genderAttribute gender)
    , attribute "slider" ""
    , attribute "gender" (genderAttribute gender)
    , HP.style "position: relative; left: 45px; width: 235px"
    , HP.ref (sliderRef gender)
    , HE.onMouseDown (SliderPressed gender)
    ]
    [ HH.div [ classed "ui-slider-range", HP.style ("width: " <> along <> "%;") ] []
    , HH.a
        [ classed "ui-slider-handle"
        , HP.href "#"
        , HP.style ("left: " <> along <> "%;")
        , HP.ref (handleRef gender)
        , attribute "data-grip" "handle"
        , attribute "data-value" (show (percentValue (shareOf gender state.share)))
        , HE.onKeyDown (SliderKey gender)
        , HE.onClick HandleClicked
        ]
        [ HH.div [ classed "slider-label ", attribute "data-grip" "handle" ] [ HH.text (genderWord gender) ] ]
    ]
  where
  along = show (fraction (shareOf gender state.share) * 100.0)

renderTooltip :: forall m. Tooltip -> H.ComponentHTML Action () m
renderTooltip tooltip =
  HH.div
    [ classed "custom-tooltip"
    , HP.style
        ( "opacity: " <> show (Motion.value tooltip.opacity) <> ";"
            <> case tooltip.content of
              Nothing -> ""
              Just _ -> " left: " <> show tooltip.left <> "px; top: " <> show tooltip.top <> "px;"
        )
    ]
    case tooltip.content of
      Nothing -> []
      Just (ApplicantTip applicant) ->
        [ tipTable ""
            [ HH.tr_
                [ HH.td_ [ HH.text "Accepted?" ]
                , HH.td
                    [ HP.style
                        ( "border-radius: 2px; background-color:"
                            <> ( case applicant.outcome of
                                  Accepted -> Palette.blue
                                  Rejected -> Palette.red
                              )
                            <> ";"
                        )
                    ]
                    [ HH.text case applicant.outcome of
                        Accepted -> "Yes"
                        Rejected -> "No"
                    ]
                ]
            , HH.tr_ [ HH.td_ [ HH.text "Department: " ], HH.td_ [ HH.text (departmentLetter applicant.department) ] ]
            , HH.tr_ [ HH.td_ [ HH.text "Gender: " ], HH.td_ [ HH.text (sexWord applicant.sex) ] ]
            ]
        ]
      Just (PointTip point) ->
        [ tipTable "margin-bottom: 5px;"
            [ HH.tr [ HP.style ("background-color:" <> point.colour <> ";") ]
                [ HH.td [ HP.style "border-radius: 2px;" ]
                    [ HH.text ("( " <> show (Int.round point.x) <> " , " <> show (Int.round point.y) <> " )") ]
                ]
            ]
        ]
      Just (SliceTip slice) ->
        [ tipTable "margin-bottom: 5px;"
            [ HH.tr_
                [ HH.td
                    [ HP.style
                        ( "border-radius: 2px; font-weight: bold; background-color:"
                            <> ( case slice.outcome of
                                  Accepted -> Palette.blue
                                  Rejected -> Palette.red
                              )
                            <> ";"
                        )
                    ]
                    [ HH.text case slice.outcome of
                        Accepted -> "accepted"
                        Rejected -> "rejected"
                    ]
                , HH.td_ [ HH.text (show slice.percent <> "%") ]
                ]
            ]
        ]
  where
  tipTable style rows =
    HH.table
      ( [ attribute "border" "0", attribute "align" "center", attribute "cellpadding" "5", attribute "cellspacing" "3" ]
          <> (if style == "" then [] else [ HP.style style ])
      )
      [ HH.tbody_ rows ]
