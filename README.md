# What Makes a Four-Seam Fastball Miss Bats?

An analysis of 1.4 million MLB Statcast pitches on which physical traits of a four-seam fastball explain how often hitters swing and miss at it, built up in three parts: linear regression on pitcher-season leaderboards, pitch-level location and approach-angle features, and logistic and mixed-effects models of individual swings.

**[Try the Fastball Whiff Calculator →](https://natearterburn.github.io/fastball-whiff-model/)** Set a fastball's velocity, ride, arm angle, extension, and location, or load a real pitcher, and see its predicted whiff rate.

## Key findings

- **Shape and slot matter beyond velocity.** At the same velocity, more ride and a lower arm slot each add whiffs; a 10° lower arm angle is worth about as much as 3 extra mph.
- **Location was the biggest missing piece.** Adding where the pitch crosses the plate raised the explained variation from 36% to 48%, and a fastball thrown about 2 inches higher is worth about 2.3 whiff points.
- **Ride pays off most up in the zone.** Pitch by pitch, high-ride fastballs gain about 9 whiff points over low-ride ones at the bottom of the zone and about 16 just above it.
- **The results hold up on a new season.** Every model was fit on 2025 and tested on 2026, including on pitchers it had never seen.

![Whiff rate vs. induced vertical break within arm-slot groups](figures/fig_ride_by_slot.png)

*Within each arm-slot group, fastballs with more ride get more swings and misses (2025–2026).*

## Part 1: The class model

### Question

With average fastball velocity at record highs, teams increasingly develop pitchers around a fastball's *shape*. This project asks:

- How much does velocity matter compared with movement?
- Does the value of ride depend on velocity or arm slot?
- Do relationships found in one season hold up in the next?

### Data

- **Source:** [Baseball Savant](https://baseballsavant.mlb.com) (MLB Statcast) Pitch Arsenal and Custom leaderboards, 2025 and 2026 regular seasons
- **Sample:** pitchers with at least 100 plate appearances ending on a four-seam fastball; 413 pitcher-seasons (208 in 2025, 205 in 2026)
- **Response:** four-seam whiff rate (swings and misses ÷ swings)
- **Predictors:** velocity, induced vertical break ("ride"), arm-side run, spin rate, arm angle, throwing hand

### Method

1. Multiple linear regression fit on 2025, with 2026 held out as a test season
2. Box-Cox analysis led to modeling the **square root** of whiff rate (the original residuals failed a normality test)
3. A partial F-test removed arm-side run and spin rate (F = 1.66, p = 0.19)
4. Velocity × ride and ride × arm angle interactions were tested and were not significant (p = 0.11, 0.12)
5. Residual diagnostics, multicollinearity (VIF), and influence (Cook's distance) were checked

Final model:

$$\sqrt{\widehat{\text{Whiff}}} = 4.505 + 0.126\,\text{Velo}_c + 0.118\,\text{IVB}_c - 0.035\,\text{Arm}_c + 0.277\,\text{Lefty}$$

where velocity, induced vertical break, and arm angle are centered at their 2025 averages (94.6 mph, 16.1 in, 40.0°). All four predictors have p < 0.003; R² = 0.355.

### Results

Converted back to whiff-rate percentage points, starting from an average right-hander's fastball (20.3%):

| Change (others held constant) | Whiff rate change |
| --- | --- |
| +1 mph of velocity | +1.2 points |
| +1 inch of ride | +1.1 points |
| 10° lower arm angle | +3.3 points |
| Left-handed | +2.6 points |

**Out-of-sample test (2026):** typical prediction error of 4.6 percentage points, versus 5.7 for predicting the 2025 average; 33% of 2026 variation explained. The model did nearly as well on pitchers new in 2026 (4.7) as on returning pitchers (4.6).

**The surprise:** on its own, ride had almost no relationship with whiff rate (r = 0.03). High-slot pitchers get more ride but fewer whiffs, so the two cancel out. Holding velocity and arm angle constant, the correlation rose to 0.30.

## Part 2: Adding location, extension, and approach angle

The leaderboards don't include where pitches are thrown or how far in front of the rubber they're released, so Part 2 downloads every pitch from 2025 and 2026 (about 1.4 million) and averages each pitcher's four-seamers into new variables.

![Whiff rate vs. average height in the strike zone](figures/fig_height_vs_whiff.png)

| Model (fit on 2025) | 2025 R² | 2026 prediction error | 2026 R² |
| --- | --- | --- | --- |
| Part 1 (velo, ride, arm angle, hand) | 0.355 | 4.63 pts | 0.33 |
| **+ location and extension** | **0.479** | **4.45 pts** | **0.43** |

- **Location was the biggest missing piece.** A four-seamer thrown about 2 inches higher in the zone is worth about 2.3 whiff points.
- **The Part 1 findings hold.** Velocity, ride, a lower arm slot, and left-handedness all still add whiffs with location included; ride's effect shrinks by about a third, since pitchers with more ride also tend to throw higher.
- **Vertical approach angle is the strongest single predictor** of whiff rate (r = 0.52, vs. 0.40 for velocity).
- **Ride × pitch height:** no interaction at the level of pitcher averages (p = 0.60), which led to the pitch-by-pitch test in Part 3.

Full analysis: [`analysis/02_pitch_level_features.md`](analysis/02_pitch_level_features.md)

## Part 3: Pitch by pitch, does ride matter more on high fastballs?

Part 3 models about 145,000 individual swings at four-seamers with logistic regression (whiff or contact), controlling for velocity, location, count, matchup, extension, and arm slot, plus a mixed-effects version with a separate baseline for every pitcher and batter.

![Predicted whiff chance by pitch height for high- vs. low-ride four-seamers](figures/fig_predicted_ride_height.png)

| Where the pitch crosses | Low ride | High ride | Gain from ride |
| --- | --- | --- | --- |
| Bottom third of zone | 6.7% | 15.7% | +9.0 pts |
| Middle third | 8.1% | 17.1% | +9.0 pts |
| Top third | 14.7% | 26.8% | +12.1 pts |
| Just above the zone | 35.1% | 51.0% | +15.8 pts |

*Mixed-effects model predictions for a typical pitcher and batter; low/high ride = 1 SD below/above average (about 13 vs. 19 inches).*

- **Ride's payoff grows as the fastball climbs.** In percentage points, extra ride adds the most whiffs at the top of the zone and just above it, the pitch-level support for the approach-angle idea that Part 2's averages couldn't detect.
- **The interaction depends on the scale.** In odds, ride's boost is slightly *smaller* up high (odds ratio 0.96), because high pitches already get missed so often. Both statements are true; the percentage-point version is what matters on the field.
- **The arm-slot finding holds pitch by pitch:** at the same ride, a higher slot means fewer misses.
- **Out of sample:** AUC of 0.70 on 2026 swings. Probabilities run high for very elevated pitches, because 2026 hitters missed high fastballs less often than 2025 hitters.

Full analysis: [`analysis/03_swing_level_model.md`](analysis/03_swing_level_model.md)

## Limitations

- Covers four-seam pitchers only; sinker-first pitchers aren't in the sample
- The 100-PA minimum favors pitchers good enough to keep pitching
- Pitch-level whiff models condition on the batter swinging; they don't model the decision to swing
- Observational data: associations, not causes

## Potential Next steps

- Model contact quality allowed, not just whiffs
- Extend the approach to sliders, using how different each slider is from the pitcher's own fastball

## Repository contents

| Path | What it is |
| --- | --- |
| [`docs/index.html`](docs/index.html) | The Fastball Whiff Calculator (served by GitHub Pages) |
| [`analysis/fastball_whiff_analysis.md`](analysis/fastball_whiff_analysis.md) | Part 1: full analysis with code and output (viewable on GitHub) |
| [`analysis/02_pitch_level_features.md`](analysis/02_pitch_level_features.md) | Part 2: location, extension, and approach angle |
| [`analysis/03_swing_level_model.md`](analysis/03_swing_level_model.md) | Part 3: swing-level logistic and mixed-effects models |
| `analysis/*.Rmd` | R Markdown sources for all three parts |
| [`R/01_download_statcast.R`](R/01_download_statcast.R) | Downloads every pitch from 2025–2026 Statcast |
| [`R/02_build_pitch_features.R`](R/02_build_pitch_features.R) | Builds per-pitcher four-seam features (extension, VAA, location) |
| [`R/03_build_swing_data.R`](R/03_build_swing_data.R) | Builds the swing-level data set for Part 3 |
| [`report/stat325-final-report.pdf`](report/stat325-final-report.pdf) | Part 1 written report (5 pages) |
| `data/` | Baseball Savant leaderboard exports; `data/processed/` holds the pitch-level features and swing data |
| `figures/` | Figures used in the report and this README |

## Reproduce

1. Clone this repo and open `fastball-whiff-model.Rproj` in RStudio.
2. Install the packages: `install.packages(c("tidyverse", "car", "knitr", "rmarkdown", "lme4", "baseballr"))`
3. Open any `.Rmd` in `analysis/` and click **Knit**. All three run from the files included in `data/`.
4. Optional: to rebuild the pitch-level data from scratch, run `R/01_download_statcast.R` (about 30–60 minutes), then `R/02_build_pitch_features.R` and `R/03_build_swing_data.R`.

## About

Originally completed as a final project for STAT 325 (Data Analysis and Linear Regression Models) at Case Western Reserve University, and later extended as a portfolio project.

**Nate Arterburn**: Data Science and Analytics, Case Western Reserve University

Data from Baseball Savant / MLB Advanced Media, included for reproducibility.
