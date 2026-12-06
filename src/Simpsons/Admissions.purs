-- | The illustration's arithmetic: two departments, two genders, and the
-- | share of each gender that applies to the easy one.
-- |
-- | This is the original's `controller.js`, expression for expression: the
-- | products are taken in the same order, so the numbers are the same
-- | floating-point numbers and round the same way.
module Simpsons.Admissions
  ( Gender(..)
  , Department(..)
  , Measure(..)
  , Percent(..)
  , EasyShare
  , Outcome(..)
  , genders
  , opposite
  , genderWord
  , percentMinimum
  , percentMaximum
  , clampPercent
  , percentValue
  , defaultEasyShare
  , shareOf
  , setShare
  , rate
  , population
  , proportion
  , applied
  , admitted
  , count
  , combinedApplied
  , combinedAdmitted
  , combinedAcceptance
  , paradox
  , wholeNumber
  ) where

import Prelude

import Data.Array as Array
import Data.Int as Int
import Data.String as String
import Data.String.CodeUnits as CodeUnits

data Gender
  = Women
  | Men

derive instance Eq Gender

genders :: Array Gender
genders = [ Women, Men ]

opposite :: Gender -> Gender
opposite = case _ of
  Women -> Men
  Men -> Women

-- | The word on a slider's handle.
genderWord :: Gender -> String
genderWord = case _ of
  Women -> "women"
  Men -> "men"

data Department
  = Easy
  | Hard

derive instance Eq Department

-- | What a bar of the table measures.
data Measure
  = Applied
  | Admitted

derive instance Eq Measure

data Outcome
  = Accepted
  | Rejected

derive instance Eq Outcome

-- | A slider's value: the percentage of a gender that applies to the easy
-- | department. The sliders run from 1 to 100 in whole steps.
newtype Percent = Percent Int

derive newtype instance Eq Percent
derive newtype instance Ord Percent

percentMinimum :: Percent
percentMinimum = Percent 1

percentMaximum :: Percent
percentMaximum = Percent 100

clampPercent :: Int -> Percent
clampPercent = Percent <<< clamp 1 100

percentValue :: Percent -> Int
percentValue (Percent value) = value

-- | What the two sliders say.
type EasyShare = { women :: Percent, men :: Percent }

-- | The page opens with 60% of women and 40% of men applying to the easy
-- | department.
defaultEasyShare :: EasyShare
defaultEasyShare = { women: Percent 60, men: Percent 40 }

shareOf :: Gender -> EasyShare -> Percent
shareOf = case _ of
  Women -> _.women
  Men -> _.men

setShare :: Gender -> Percent -> EasyShare -> EasyShare
setShare gender percent share = case gender of
  Women -> share { women = percent }
  Men -> share { men = percent }

-- | The acceptance rate of a gender at a department. Constant.
rate :: Gender -> Department -> Number
rate = case _, _ of
  Men, Hard -> 0.256
  Men, Easy -> 0.624
  Women, Hard -> 0.265
  Women, Easy -> 0.797

-- | Total applicants of a gender. Constant.
population :: Gender -> Number
population = case _ of
  Men -> 2691.0
  Women -> 1835.0

-- | The share of a gender applying to a department: `p / 100` to the easy
-- | one and `1 - p / 100` to the hard one.
proportion :: Department -> Percent -> Number
proportion department (Percent percent) = case department of
  Easy -> easy
  Hard -> 1.0 - easy
  where
  easy = Int.toNumber percent / 100.0

applied :: EasyShare -> Department -> Gender -> Number
applied share department gender =
  population gender * proportion department (shareOf gender share)

admitted :: EasyShare -> Department -> Gender -> Number
admitted share department gender =
  population gender * proportion department (shareOf gender share) * rate gender department

count :: Measure -> EasyShare -> Department -> Gender -> Number
count = case _ of
  Applied -> applied
  Admitted -> admitted

-- | Hard first, then easy: the order the original's table adds them in.
combinedApplied :: EasyShare -> Gender -> Number
combinedApplied share gender = applied share Hard gender + applied share Easy gender

combinedAdmitted :: EasyShare -> Gender -> Number
combinedAdmitted share gender = admitted share Hard gender + admitted share Easy gender

-- | A gender's acceptance rate over both departments.
combinedAcceptance :: EasyShare -> Gender -> Number
combinedAcceptance share gender =
  (admitted share Easy gender + admitted share Hard gender) / population gender

-- | Both departments prefer women. It is Simpson's paradox when men are
-- | nevertheless admitted more often overall.
paradox :: EasyShare -> Boolean
paradox share = combinedAcceptance share Men > combinedAcceptance share Women

-- | A number as the table prints it: rounded to a whole number (halves
-- | up), with a comma between thousands. AngularJS's `number:0` filter.
wholeNumber :: Number -> String
wholeNumber value = sign <> grouped
  where
  rounded = Int.round value
  sign = if rounded < 0 then "-" else ""
  digits = CodeUnits.toCharArray (show (if rounded < 0 then negate rounded else rounded))
  lead = Array.length digits `mod` 3
  groups rest = case rest of
    [] -> []
    _ -> [ Array.take 3 rest ] <> groups (Array.drop 3 rest)
  grouped = String.joinWith ","
    ( map CodeUnits.fromCharArray
        ((if lead == 0 then [] else [ Array.take lead digits ]) <> groups (Array.drop lead digits))
    )
