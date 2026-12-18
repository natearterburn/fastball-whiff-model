# What Makes a Four-Seam Fastball Miss Bats?

A regression analysis of MLB Statcast data on which physical traits of a four-seam fastball explain how often hitters swing and miss at it.

**Main finding:** velocity matters most on its own, but among fastballs with the *same* velocity, more ride and a lower arm slot each add whiffs. In this model, a 10° lower arm angle is worth about as much as 3 extra mph.

![Whiff rate vs. induced vertical break within arm-slot groups](figures/fig_ride_by_slot.png)

*Within each arm-slot group, fastballs with more ride get more swings and misses (2025–2026).*

## Question

With average fastball velocity at record highs, teams increasingly develop pitchers around a fastball's *shape*. This project asks:

- How much does velocity matter compared with movement?
- Does the value of ride depend on velocity or arm slot?
- Do relationships found in one season hold up in the next?

## Data

- **Source:** [Baseball Savant](https://baseballsavant.mlb.com) (MLB Statcast) Pitch Arsenal and Custom leaderboards, 2025 and 2026 regular seasons
- **Sample:** pitchers with at least 100 plate appearances ending on a four-seam fastball; 413 pitcher-seasons (208 in 2025, 205 in 2026)
- **Response:** four-seam whiff rate (swings and misses ÷ swings)
- **Predictors:** velocity, induced vertical break ("ride"), arm-side run, spin rate, arm angle, throwing hand

## Method

1. Multiple linear regression fit on 2025, with 2026 held out as a test season
2. Box-Cox analysis led to modeling the **square root** of whiff rate (the original residuals failed a normality test)
3. A partial F-test removed arm-side run and spin rate (F = 1.66, p = 0.19)
4. Velocity × ride and ride × arm angle interactions were tested and were not significant (p = 0.11, 0.12)
5. Residual diagnostics, multicollinearity (VIF), and influence (Cook's distance) were checked

Final model:

$$\sqrt{\widehat{\text{Whiff}}} = 4.505 + 0.126\,\text{Velo}_c + 0.118\,\text{IVB}_c - 0.035\,\text{Arm}_c + 0.277\,\text{Lefty}$$

where velocity, induced vertical break, and arm angle are centered at their 2025 averages (94.6 mph, 16.1 in, 40.0°). All four predictors have p < 0.003; R² = 0.355.

## Results

Converted back to whiff-rate percentage points, starting from an average right-hander's fastball (20.3%):

| Change (others held constant) | Whiff rate change |
| --- | --- |
| +1 mph of velocity | +1.2 points |
| +1 inch of ride | +1.1 points |
| 10° lower arm angle | +3.3 points |
| Left-handed | +2.6 points |

**Out-of-sample test (2026):** typical prediction error of 4.6 percentage points, versus 5.7 for predicting the 2025 average; 33% of 2026 variation explained. The model did nearly as well on pitchers new in 2026 (4.7) as on returning pitchers (4.6).

**The surprise:** on its own, ride had almost no relationship with whiff rate (r = 0.03). High-slot pitchers get more ride but fewer whiffs, so the two cancel out. Holding velocity and arm angle constant, the correlation rose to 0.30.

## Limitations

- No pitch location or extension data (not on the public leaderboards)
- Covers four-seam pitchers only; sinker-first pitchers aren't in the sample
- The 100-PA minimum favors pitchers good enough to keep pitching
- Observational data: associations, not causes
- Explains about a third of the variation in whiff rate

## Next steps

- Pull pitch-by-pitch Statcast data to add location, extension, and vertical approach angle
- Test whether ride helps most on fastballs thrown high in the zone
- Model contact quality allowed, not just whiffs

## Repository contents

| Path | What it is |
| --- | --- |
| [`analysis/fastball_whiff_analysis.md`](analysis/fastball_whiff_analysis.md) | Full analysis with code and output (viewable on GitHub) |
| [`analysis/fastball_whiff_analysis.Rmd`](analysis/fastball_whiff_analysis.Rmd) | R Markdown source |
| [`report/stat325-final-report.pdf`](report/stat325-final-report.pdf) | Written report (5 pages) |
| `data/` | Baseball Savant CSV exports |
| `figures/` | Figures used in the report and this README |

## Reproduce

1. Clone this repo and open `fastball-whiff-model.Rproj` in RStudio.
2. Install the packages: `install.packages(c("tidyverse", "car", "knitr", "rmarkdown"))`
3. Open `analysis/fastball_whiff_analysis.Rmd` and click **Knit**.

## About

Originally completed as a final project for STAT 325 (Data Analysis and Linear Regression Models) at Case Western Reserve University, and being extended as a portfolio project.

**Nate Arterburn**: Data Science and Analytics, Case Western Reserve University

Data from Baseball Savant / MLB Advanced Media, included for reproducibility.
