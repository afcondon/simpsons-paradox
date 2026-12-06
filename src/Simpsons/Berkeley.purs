-- | The six largest departments: of every ten applicants one dot, and how
-- | many of them were accepted. The original's `data` in
-- | `force-directed.js`, and what it derives from it.
module Simpsons.Berkeley
  ( Sex(..)
  , DepartmentName(..)
  , Tally
  , sexes
  , departmentNames
  , sexWord
  , sexIndex
  , departmentLetter
  , departmentIndex
  , tally
  , combinedTally
  , ratioLabel
  , bestInDepartment
  , bestCombined
  , applicantCount
  , largestCell
  ) where

import Prelude

import Data.Foldable (foldl, maximum, sum)
import Data.Int as Int
import Data.Maybe (fromMaybe)
import Data.Number.Format (fixed, toStringWith)

-- | The rows of the view, in the original's order.
data Sex
  = Women
  | Men

derive instance Eq Sex

sexes :: Array Sex
sexes = [ Women, Men ]

sexWord :: Sex -> String
sexWord = case _ of
  Women -> "Women"
  Men -> "Men"

sexIndex :: Sex -> Int
sexIndex = case _ of
  Women -> 0
  Men -> 1

-- | "The names have been changed to protect the innocent."
data DepartmentName
  = A
  | B
  | C
  | D
  | E
  | F

derive instance Eq DepartmentName

departmentNames :: Array DepartmentName
departmentNames = [ A, B, C, D, E, F ]

departmentLetter :: DepartmentName -> String
departmentLetter = case _ of
  A -> "A"
  B -> "B"
  C -> "C"
  D -> "D"
  E -> "E"
  F -> "F"

departmentIndex :: DepartmentName -> Int
departmentIndex = case _ of
  A -> 0
  B -> 1
  C -> 2
  D -> 3
  E -> 4
  F -> 5

-- | Dots accepted, of dots that applied.
type Tally = { accepted :: Int, applied :: Int }

tally :: Sex -> DepartmentName -> Tally
tally = case _, _ of
  Women, A -> { accepted: 9, applied: 11 }
  Women, B -> { accepted: 2, applied: 3 }
  Women, C -> { accepted: 20, applied: 59 }
  Women, D -> { accepted: 13, applied: 38 }
  Women, E -> { accepted: 9, applied: 39 }
  Women, F -> { accepted: 2, applied: 34 }
  Men, A -> { accepted: 51, applied: 82 }
  Men, B -> { accepted: 35, applied: 56 }
  Men, C -> { accepted: 12, applied: 33 }
  Men, D -> { accepted: 14, applied: 42 }
  Men, E -> { accepted: 5, applied: 19 }
  Men, F -> { accepted: 2, applied: 27 }

combinedTally :: Sex -> Tally
combinedTally sex = foldl add { accepted: 0, applied: 0 } (tally sex <$> departmentNames)
  where
  add total cell = { accepted: total.accepted + cell.accepted, applied: total.applied + cell.applied }

ratio :: Tally -> Number
ratio cell = Int.toNumber cell.accepted / Int.toNumber cell.applied

-- | A tally as a label: d3's `format('.0%')`.
ratioLabel :: Tally -> String
ratioLabel cell = toStringWith (fixed 0) (ratio cell * 100.0) <> "%"

-- | Whichever sex has the higher ratio; the first, on a tie. (The
-- | original's `col_maxs`: its label is the bold one.)
best :: (Sex -> Tally) -> Sex
best cellOf = if ratio (cellOf Men) > ratio (cellOf Women) then Men else Women

bestInDepartment :: DepartmentName -> Sex
bestInDepartment department = best \sex -> tally sex department

bestCombined :: Sex
bestCombined = best combinedTally

-- | How many dots there are (443): the more, the smaller each is drawn.
applicantCount :: Int
applicantCount = sum do
  sex <- sexes
  department <- departmentNames
  pure (tally sex department).applied

-- | The most dots in any one cell (82): what the charge is scaled by.
largestCell :: Int
largestCell = fromMaybe 1 $ maximum do
  sex <- sexes
  department <- departmentNames
  pure (tally sex department).applied

