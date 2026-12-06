-- | The original's colours, as its scripts and stylesheets name them
-- | (the "flatui colors" at the head of each script).
module Simpsons.Palette
  ( blue
  , red
  , black
  , purple
  , green
  , silver
  , trendGrey
  , highlightGrey
  , labelSlate
  , legendGrey
  , white
  ) where

-- | Accepted.
blue :: String
blue = "#3498DB"

-- | Rejected.
red :: String
red = "#E74C3C"

-- | Text and axes.
black :: String
black = "#2C3E50"

-- | Men.
purple :: String
purple = "#9b59b6"

-- | Women.
green :: String
green = "#1abc9c"

-- | The bands behind departments B, D and F, and the outline of a bar.
silver :: String
silver = "#bdc3c7"

-- | The dashed trend line of the small scatter plot.
trendGrey :: String
trendGrey = "#999"

-- | The ring round the donut of whichever gender is admitted more often.
highlightGrey :: String
highlightGrey = "#333"

-- | The percentages inside the table's donuts.
labelSlate :: String
labelSlate = "#34495e"

-- | The one dot of the "10 applicants =" key.
legendGrey :: String
legendGrey = "grey"

white :: String
white = "white"
