-- | The credit to the original and its makers. THE ONE PLACE TO CHANGE
-- | ITS WORDING: the page draws exactly what is here.
module Simpsons.Tribute
  ( Credit
  , credit
  ) where

type Credit =
  { -- | Before the link to the original.
    lead :: String
  -- | The words that link to the archived original.
  , originalWords :: String
  , originalAddress :: String
  -- | After the link.
  , makers :: String
  -- | A second line: what this page is.
  , remake :: String
  }

credit :: Credit
credit =
  { lead: "A tribute to "
  , originalWords: "the 2013 original"
  , originalAddress: "https://web.archive.org/web/20141223054256/http://vudlab.com/simpsons/"
  , makers: " by Lewis Lehe and Victor Powell, Visualizing Urban Data ideaLab, UC Berkeley."
  , remake: "Recreated in PureScript with Halogen and Hylograph."
  }
