-- | The original's words, verbatim and in its order, with its markup
-- | (its misspellings are its own and are kept).
module Simpsons.Prose
  ( title
  , opening
  , whatIsIt
  , properPooling
  , illustration
  , closing
  , tribute
  ) where

import Halogen.HTML as HH
import Halogen.HTML.Properties as HP
import Simpsons.Tribute (credit)

link :: forall w i. String -> String -> HH.HTML w i
link address words = HH.a [ HP.href address ] [ HH.text words ]

paragraph :: forall w i. Array (HH.HTML w i) -> HH.HTML w i
paragraph = HH.p_

strong :: forall w i. String -> HH.HTML w i
strong words = HH.strong_ [ HH.text words ]

emphasis :: forall w i. String -> HH.HTML w i
emphasis words = HH.em_ [ HH.text words ]

-- | Where the original had its Twitter button, the credit to the original.
tribute :: forall w i. HH.HTML w i
tribute =
  HH.div [ HP.class_ (HH.ClassName "tribute") ]
    [ HH.div [ HP.class_ (HH.ClassName "tribute-words") ]
        [ HH.text credit.lead
        , link credit.originalAddress credit.originalWords
        , HH.text credit.makers
        , HH.br_
        , HH.text credit.remake
        ]
    ]

title :: forall w i. HH.HTML w i
title =
  HH.div [ HP.class_ (HH.ClassName "title") ]
    [ HH.h1_ [ HH.text "Simpson's Paradox" ]
    , HH.p [ HP.class_ (HH.ClassName "lead") ] [ HH.text "Girls gone average. ", HH.br_, HH.text " Averages gone wild." ]
    ]

opening :: forall w i. Array (HH.HTML w i)
opening =
  [ paragraph
      [ HH.text "In 1973, the University of California-Berkeley was sued for sex discrimination. The numbers looked pretty incriminating: the graduate schools had just accepted 44% of male applicants but only 35% of female applicants. When researchers looked at the evidence, though, "
      , link "http://www.unc.edu/~nielsen/soci708/cdocs/Berkeley_admissions_bias.pdf" "they uncovered"
      , HH.text " something surprising:"
      ]
  , HH.blockquote_
      [ paragraph [ HH.text "If the data are properly pooled...there is a small but statistically significant bias in favor of women." ]
      , HH.small_ [ HH.text "(p. 403)" ]
      ]
  , paragraph [ HH.text "It was a textbook case of ", strong "Simpson's paradox", HH.text "." ]
  ]

whatIsIt :: forall w i. Array (HH.HTML w i)
whatIsIt =
  [ HH.h4_ [ HH.text "What is Simpson's paradox?" ]
  , paragraph [ HH.text "Every Simpson's paradox involves at least three variables:" ]
  , HH.ol_
      [ HH.li_ [ HH.text "the explained" ]
      , HH.li_ [ HH.text "the ", emphasis "observed", HH.text " explanatory" ]
      , HH.li_ [ HH.text "the ", emphasis "lurking", HH.text " explanatory" ]
      ]
  , paragraph [ HH.text "If the effect of the observed explanatory variable on the explained variable changes directions when you account for the lurking explanatory variable, you've got a Simpson's Paradox." ]
  , paragraph
      [ HH.text "For example, to the right, "
      , emphasis "x "
      , HH.text "appears to have a negative effect on "
      , emphasis "y"
      , HH.text ", but the opposite is true when you account for color. "
      , emphasis "y"
      , HH.text " is the explained variable, "
      , emphasis "x"
      , HH.text " the observed explanatory variable, and color the lurking explanatory variable."
      ]
  ]

properPooling :: forall w i. Array (HH.HTML w i)
properPooling =
  [ HH.h4_ [ HH.text "Proper Pooling" ]
  , paragraph [ HH.text "By \"properly pooled,\" the investigators at Berkeley meant \"broken down by department.\" Men more often applied to science departments, while women inclined towards humanities. Science departments require special technical skills but accept a large percentage of qualified applicants. In contrast, humanities departments only require a standard undergrad curriculum but have fewer slots." ]
  , paragraph [ HH.text "The authors concluded that any sexism occurred before Berkeley ever saw the applications:" ]
  , HH.blockquote_
      [ paragraph [ HH.text "Women are shunted by their socialization and education toward fields of graduate study that are generally more crowded, less productive of completed degrees, and less well funded, and that frequently offer poorer professional employment prospects." ]
      , HH.small_ [ HH.text "(p. 403)" ]
      ]
  , paragraph [ HH.text "To the right are data on the six largest departments, but the names have been changed to protect the innocent." ]
  ]

illustration :: forall w i. Array (HH.HTML w i)
illustration =
  [ HH.h4_ [ HH.text "Illustration" ]
  , paragraph [ HH.text "Suppose there are two departments: one easy, one hard ('hard' as in 'hard to get into'). The sliders below set what percentage each gender applies to the easy department. Both departments prefer women, but if too many women apply to the hard one, their acceptance rate drops below the men's." ]
  ]

-- | The foot of the page: two columns.
closing :: forall w i. Array (HH.HTML w i)
closing =
  [ HH.div [ HP.class_ (HH.ClassName "col-lg-6 ") ]
      [ HH.h4_ [ HH.text "What Simpson's paradox is ", emphasis "not" ]
      , paragraph
          [ strong "Simpson's:"
          , HH.text " It was "
          , link "http://www.jstor.org/discover/10.2307/2331677?uid=2&uid=4&sid=21102567680247" "first mentioned"
          , HH.text " by British statistician "
          , link "http://en.wikipedia.org/wiki/Udny_Yule" "Udny Yule"
          , HH.text " in 1903."
          ]
      , paragraph
          [ strong "A paradox:"
          , HH.text " Simpson's paradox is just a special case of "
          , link "http://en.wikipedia.org/wiki/Omitted-variable_bias" "ommitted variable bias"
          , HH.text ". W.V. Quine would call it a "
          , link "http://en.wikipedia.org/wiki/Paradox#Quine.27s_classification_of_paradoxes" "veridical paradox"
          , HH.text "."
          ]
      , paragraph
          [ strong "Every ommitted variable problem:"
          , HH.text " Women earn only 77 percent of what men do, but according to Cornell economists "
          , link "http://digitalcommons.ilr.cornell.edu/cgi/viewcontent.cgi?article=1248&context=ilrreview" "Francine Blau and Lawrence Kahn"
          , HH.text ", accounting for work experience, education, industry, and unionization shrinks the gap to 91 percent (p. 52). So, discrimination matters less than the `77 percent` stat would lead you to believe. But is this Simpson's paradox? No, because the correction isn't large enough for the effect of gender to change sign."
          ]
      , HH.h4_ [ HH.text "Why it matters" ]
      , paragraph
          [ HH.text "Simpson's paradox usually fools us on tests of performance. In a "
          , link "http://en.wikipedia.org/wiki/Simpson's_paradox#Kidney_stone_treatment" "famous example"
          , HH.text ", researchers concluded that a newer treatment for kidney stones was more effective than traditional surgery, but it was "
          , link "http://www.bmj.com/content/309/6967/1480" "later revealed"
          , HH.text " that the newer treatment was more often being used on small kidney stones. More recently, "
          , link "http://educationnext.org/are-wisconsin-schools-better-than-those-in-texas/" "on elementary school tests"
          , HH.text ", minority students in Texas outperform their peers in Wisconsin, but Texas has so many minority students that Wisconsin beats it in state rankings. It would be a shame if Simpson's paradox led doctors to prescribe ineffective treatments or Texas schools to waste money copying Wisconsin."
          ]
      ]
  , HH.div [ HP.class_ (HH.ClassName "col-lg-6") ]
      [ HH.h4_ [ HH.text "More information" ]
      , HH.ul_
          [ HH.li_ [ link "http://en.wikipedia.org/wiki/Simpson's_paradox" "Wikipedia" ]
          , HH.li_
              [ HH.text "This project drew on the "
              , link "http://www.math.usu.edu/~schneit/CTIS/SP/" "Simpson's Paradox Java Applet"
              , HH.text " by Dr. Kady Schneiter at Utah State University, who has a "
              , link "http://www.math.usu.edu/~schneit/CTIS/" "bunch"
              , HH.text " of neat illustrative Java applets."
              ]
          , HH.li_ [ link "http://plato.stanford.edu/entries/paradox-simpson/" "Stanford Encyclopedia of Philosophy" ]
          , HH.li_ [ link "http://www.stat.osu.edu/~biostat/newsletters/volume2_2/article_vol2_2.html" "Smoking Example" ]
          , HH.li_ [ link "http://www.unc.edu/~nielsen/soci708/cdocs/Berkeley_admissions_bias.pdf" "Sex Bias in Graduate Admissions: Data from Berkeley" ]
          , HH.li_ [ link "http://www.bmj.com/content/309/6967/1480" "Counfounding and Simpson's Paradox", HH.text " from the British Medical Journal" ]
          ]
      , HH.h4_ [ HH.text "Makers" ]
      , paragraph
          [ HH.text "A project of the "
          , link "http://vudlab.com/#/" "Visualizing Urban Data ideaLab"
          , HH.text " at UC Berkeley. Created in "
          , link "http://d3js.org/" "d3.js"
          , HH.text " and "
          , link "http://angularjs.org/" "AngularJS"
          , HH.text " by "
          , link "https://twitter.com/LewisLehe" "Lewis Lehe"
          , HH.text " and "
          , link "http://vctr.me/" "Victor Powell."
          , HH.text " Lewis Lehe is a PhD student in Transportation Engineering at UC Berkeley, and Victor Powell is a freelance developer, JavaScript instructor and yinzer."
          ]
      ]
  ]
