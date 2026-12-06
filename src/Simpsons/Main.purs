-- | A recreation of "Simpson's Paradox" (Lewis Lehe and Victor Powell,
-- | 2013, vudlab.com/simpsons) in Halogen and Hylograph.
module Simpsons.Main (main) where

import Prelude

import Effect (Effect)
import Halogen.Aff as HA
import Halogen.VDom.Driver (runUI)
import Simpsons.Page (component)

main :: Effect Unit
main = HA.runHalogenAff do
  body <- HA.awaitBody
  void (runUI component unit body)
