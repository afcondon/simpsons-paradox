-- | A number that moves: at rest, or on its way to a new value over a
-- | set time, as a d3 transition takes an attribute.
-- |
-- | The interpolation and the easing are `Hylograph.Transition.Engine`'s.
-- | What is added here is d3's rule for a transition that interrupts
-- | another: the new one starts from wherever the old one had got to.
module Simpsons.Motion
  ( Animated
  , Milliseconds
  , still
  , toward
  , advance
  , value
  , target
  , moving
  ) where

import Prelude

import Data.Maybe (Maybe(..))
import Hylograph.Transition.Easing (EasingType(..))
import Hylograph.Transition.Engine (TransitionState)
import Hylograph.Transition.Engine as Engine

type Milliseconds = Number

newtype Animated = Animated
  { current :: Number
  , transition :: Maybe (TransitionState Number)
  }

-- | A value at rest.
still :: Number -> Animated
still current = Animated { current, transition: Nothing }

-- | Set off for a new value, from wherever it is now, with d3's default
-- | easing (cubic in and out).
toward :: Number -> Milliseconds -> Animated -> Animated
toward to duration (Animated animated) = Animated
  { current: animated.current
  , transition: Just (Engine.start (Engine.transition { from: animated.current, to } { duration, easing: CubicInOut }))
  }

-- | Move on by the time that has passed.
advance :: Milliseconds -> Animated -> Animated
advance elapsed (Animated animated) = case animated.transition of
  Nothing -> Animated animated
  Just transition ->
    let
      next = Engine.tick elapsed transition
    in
      if Engine.isComplete next then still next.spec.to
      else Animated { current: Engine.currentValue next, transition: Just next }

value :: Animated -> Number
value (Animated animated) = animated.current

-- | Where it will come to rest.
target :: Animated -> Number
target (Animated animated) = case animated.transition of
  Nothing -> animated.current
  Just transition -> transition.spec.to

moving :: Animated -> Boolean
moving (Animated animated) = case animated.transition of
  Nothing -> false
  Just _ -> true
