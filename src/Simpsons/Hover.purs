-- | The things on the page that answer to the mouse with a tooltip, and
-- | the name each carries in the DOM (`data-hover`) so that a mouse event
-- | can say which it was over.
module Simpsons.Hover
  ( Target(..)
  , attributeName
  , encode
  , decode
  ) where

import Prelude

import Data.Int as Int
import Data.Maybe (Maybe(..))
import Data.String (Pattern(..))
import Data.String as String

data Target
  -- | A slice of the two donuts at the top of the page, counted in the
  -- | order they are drawn.
  = Slice Int
  -- | A point of the small scatter plot.
  | Point Int
  -- | A dot of the departments view: which row, and which of its bodies.
  | Applicant Int Int

derive instance Eq Target

attributeName :: String
attributeName = "data-hover"

encode :: Target -> String
encode = case _ of
  Slice place -> "slice-" <> show place
  Point place -> "point-" <> show place
  Applicant row body -> "applicant-" <> show row <> "-" <> show body

decode :: String -> Maybe Target
decode name = case String.split (Pattern "-") name of
  [ "slice", place ] -> Slice <$> Int.fromString place
  [ "point", place ] -> Point <$> Int.fromString place
  [ "applicant", row, body ] -> Applicant <$> Int.fromString row <*> Int.fromString body
  _ -> Nothing
