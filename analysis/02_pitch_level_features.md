Adding Pitch-Level Features: Location, Extension, and Approach Angle
================
Nate Arterburn
December 19, 2026

# What this part adds

The class version (`fastball_whiff_analysis.Rmd`) modeled four-seam
whiff rate from velocity, ride, arm angle, and throwing hand, and
explained about 36% of the variation. Its two biggest limitations were
missing data:

- **Location:** where the pitch crosses the plate
- **Extension:** how far in front of the rubber the pitcher releases the
  ball

Neither is on the public leaderboards, so `R/01_download_statcast.R`
downloads every pitch from 2025 and 2026, and
`R/02_build_pitch_features.R` averages each pitcher’s four-seamers into
new variables. This file joins those to the original data and asks:

1.  Do location and extension improve the model, and do the original
    findings still hold once they’re included?
2.  Does ride help more on fastballs thrown high in the zone?
3.  How does vertical approach angle (VAA) compare with the traits it is
    built from?

# 1. Packages

``` r
library(car)        # vif(), ncvTest(), powerTransform(); loaded first so
library(tidyverse)  # dplyr's recode() isn't masked
library(knitr)
```

# 2. Load and join the data

The first steps repeat the class version’s loading and cleaning (same
sample: pitchers with 100+ plate appearances ending on a four-seamer),
then add the new pitch-level features by player and season.

``` r
arsenal <- bind_rows(
  read_csv("../data/pitch-arsenal-stats-2025.csv", show_col_types = FALSE) %>%
    mutate(year = 2025),
  read_csv("../data/pitch-arsenal-stats-2026.csv", show_col_types = FALSE) %>%
    mutate(year = 2026)
)

pitch_traits <- read_csv("../data/custom-leaderboard-2025-2026.csv",
                         show_col_types = FALSE)

pitch_features <- read_csv("../data/processed/ff_pitch_features.csv",
                           show_col_types = FALSE)

fastballs <- arsenal %>%
  inner_join(pitch_traits %>% select(-`last_name, first_name`),
             by = c("player_id", "year")) %>%
  transmute(
    pitcher   = `last_name, first_name`,
    player_id,
    year,
    hand      = factor(pitch_hand, levels = c("R", "L")),
    whiff_pct = whiff_percent,
    velo      = ff_avg_speed,
    ivb       = ff_avg_break_z_induced,
    arm_angle
  ) %>%
  left_join(pitch_features, by = c("player_id", "year"))

nrow(fastballs)
```

    ## [1] 413

``` r
# Did every pitcher-season find pitch-level features? Should be 0.
sum(is.na(fastballs$extension))
```

    ## [1] 0

## Check: does the pitch-level data agree with the leaderboard?

`pitch_whiff_pct` is whiff rate counted directly from the downloaded
pitches. If the download and filtering are right, it should track the
leaderboard’s whiff rate very closely.

``` r
cor(fastballs$whiff_pct, fastballs$pitch_whiff_pct)
```

    ## [1] 0.9816025

``` r
# Average difference (pitch-level minus leaderboard)
mean(fastballs$pitch_whiff_pct - fastballs$whiff_pct)
```

    ## [1] -3.111478

``` r
ggplot(fastballs, aes(x = whiff_pct, y = pitch_whiff_pct)) +
  geom_abline(slope = 1, intercept = 0, linetype = "dashed") +
  geom_point(alpha = 0.5) +
  labs(x = "Leaderboard whiff rate (%)",
       y = "Whiff rate counted from pitches (%)") +
  theme_minimal()
```

![](02_pitch_level_features_files/figure-gfm/whiff-check-1.png)<!-- -->

The two agree almost perfectly (r = 0.98). The pitch-level count runs
about 3 points lower, a consistent offset that most likely comes from
Savant counting some swing outcomes (such as foul tips) as whiffs.
Because the offset is consistent, it doesn’t affect the analysis, and
the response stays the leaderboard whiff rate used in the class version.

# 3. The new variables

``` r
new_vars <- c(extension      = "Extension (ft)",
              release_height = "Release height (ft)",
              vaa            = "Vertical approach angle (degrees)",
              height_in_zone = "Height in zone (0 = bottom, 1 = top)",
              high_pct       = "High % (top third of zone or above)")

fastballs %>%
  select(all_of(names(new_vars)), whiff_pct) %>%
  pivot_longer(-whiff_pct, names_to = "variable") %>%
  group_by(variable) %>%
  summarise(Mean = mean(value), SD = sd(value),
            `Correlation with whiff rate` = cor(value, whiff_pct),
            .groups = "drop") %>%
  mutate(variable = new_vars[variable]) %>%
  rename(Variable = variable) %>%
  kable(digits = 2, caption = "New pitch-level variables (all 413 pitcher-seasons)")
```

| Variable                             |  Mean |   SD | Correlation with whiff rate |
|:-------------------------------------|------:|-----:|----------------------------:|
| Extension (ft)                       |  6.52 | 0.39 |                        0.12 |
| Height in zone (0 = bottom, 1 = top) |  0.71 | 0.10 |                        0.36 |
| High % (top third of zone or above)  | 52.81 | 8.88 |                        0.38 |
| Release height (ft)                  |  5.80 | 0.43 |                       -0.24 |
| Vertical approach angle (degrees)    | -4.68 | 0.45 |                        0.52 |

New pitch-level variables (all 413 pitcher-seasons)

Height in zone and high % measure nearly the same thing (r = 0.98), so
only height in zone is used in the models.

``` r
fastballs %>%
  select(whiff_pct, velo, ivb, arm_angle, extension, release_height, vaa,
         height_in_zone) %>%
  cor() %>%
  round(2) %>%
  kable(caption = "Correlation matrix")
```

|                | whiff_pct |  velo |   ivb | arm_angle | extension | release_height |   vaa | height_in_zone |
|:---------------|----------:|------:|------:|----------:|----------:|---------------:|------:|---------------:|
| whiff_pct      |      1.00 |  0.40 |  0.03 |     -0.25 |      0.12 |          -0.24 |  0.52 |           0.36 |
| velo           |      0.40 |  1.00 |  0.08 |      0.08 |      0.00 |           0.11 |  0.23 |          -0.01 |
| ivb            |      0.03 |  0.08 |  1.00 |      0.67 |      0.08 |           0.53 | -0.02 |           0.05 |
| arm_angle      |     -0.25 |  0.08 |  0.67 |      1.00 |      0.05 |           0.73 | -0.44 |          -0.09 |
| extension      |      0.12 |  0.00 |  0.08 |      0.05 |      1.00 |          -0.12 |  0.12 |          -0.04 |
| release_height |     -0.24 |  0.11 |  0.53 |      0.73 |     -0.12 |           1.00 | -0.75 |          -0.04 |
| vaa            |      0.52 |  0.23 | -0.02 |     -0.44 |      0.12 |          -0.75 |  1.00 |           0.43 |
| height_in_zone |      0.36 | -0.01 |  0.05 |     -0.09 |     -0.04 |          -0.04 |  0.43 |           1.00 |

Correlation matrix

Two things stand out:

- **VAA has the strongest relationship with whiff rate of any variable**
  (r = 0.52, stronger than velocity’s 0.40). Flatter fastballs (closer
  to 0) miss more bats.
- **VAA is built from other traits.** It is strongly tied to release
  height (r = -0.75) and arm angle, and also to pitch height: a pitch
  thrown higher in the zone arrives at a flatter angle by geometry
  alone. So VAA is explored separately in Section 7 instead of being
  added on top of the traits it comes from.

## Figure: pitch height and whiff rate

``` r
height_plot <- ggplot(fastballs, aes(x = height_in_zone, y = whiff_pct)) +
  geom_point(alpha = 0.4) +
  geom_smooth(method = "lm", se = FALSE, color = "firebrick") +
  labs(x = "Average height in the strike zone (0 = bottom, 1 = top)",
       y = "Four-seam whiff rate (%)",
       title = "Pitchers who live higher in the zone get more whiffs") +
  theme_minimal()

height_plot
```

![](02_pitch_level_features_files/figure-gfm/height-plot-1.png)<!-- -->

``` r
ggsave("../figures/fig_height_vs_whiff.png", height_plot,
       width = 6.5, height = 4, dpi = 300, bg = "white")
```

# 4. Train / test split and centering

Same setup as the class version: fit on 2025, test on 2026, with the
continuous predictors centered at their 2025 averages so the intercept
describes an average right-hander’s fastball.

``` r
train <- fastballs %>% filter(year == 2025)
test  <- fastballs %>% filter(year == 2026)

centers <- train %>%
  summarise(across(c(velo, ivb, arm_angle, extension, height_in_zone, vaa),
                   mean))
centers
```

    ## # A tibble: 1 x 6
    ##    velo   ivb arm_angle extension height_in_zone   vaa
    ##   <dbl> <dbl>     <dbl>     <dbl>          <dbl> <dbl>
    ## 1  94.6  16.1      40.0      6.53          0.684 -4.70

``` r
add_centered <- function(df) {
  df %>% mutate(velo_c   = velo - centers$velo,
                ivb_c    = ivb - centers$ivb,
                arm_c    = arm_angle - centers$arm_angle,
                ext_c    = extension - centers$extension,
                height_c = height_in_zone - centers$height_in_zone,
                vaa_c    = vaa - centers$vaa)
}

train <- add_centered(train)
test  <- add_centered(test)
```

# 5. Adding location and extension

The class version’s final model is the baseline. The extended model adds
height in zone and extension.

``` r
baseline_model <- lm(sqrt(whiff_pct) ~ velo_c + ivb_c + arm_c + hand,
                     data = train)

extended_model <- lm(sqrt(whiff_pct) ~ velo_c + ivb_c + arm_c + hand +
                       ext_c + height_c, data = train)

summary(extended_model)
```

    ## 
    ## Call:
    ## lm(formula = sqrt(whiff_pct) ~ velo_c + ivb_c + arm_c + hand + 
    ##     ext_c + height_c, data = train)
    ## 
    ## Residuals:
    ##     Min      1Q  Median      3Q     Max 
    ## -1.0103 -0.3384 -0.0065  0.3017  1.6034 
    ## 
    ## Coefficients:
    ##              Estimate Std. Error t value Pr(>|t|)    
    ## (Intercept)  4.514405   0.039662 113.823  < 2e-16 ***
    ## velo_c       0.120659   0.015710   7.680 6.81e-13 ***
    ## ivb_c        0.078334   0.020682   3.787 0.000201 ***
    ## arm_c       -0.028812   0.004084  -7.054 2.75e-11 ***
    ## handL        0.243027   0.080657   3.013 0.002919 ** 
    ## ext_c        0.156063   0.082611   1.889 0.060313 .  
    ## height_c     2.514414   0.378007   6.652 2.68e-10 ***
    ## ---
    ## Signif. codes:  0 '***' 0.001 '**' 0.01 '*' 0.05 '.' 0.1 ' ' 1
    ## 
    ## Residual standard error: 0.4711 on 201 degrees of freedom
    ## Multiple R-squared:  0.4786, Adjusted R-squared:  0.463 
    ## F-statistic: 30.75 on 6 and 201 DF,  p-value: < 2.2e-16

## Is the square root still the right scale?

``` r
summary(powerTransform(lm(whiff_pct ~ velo_c + ivb_c + arm_c + hand +
                            ext_c + height_c, data = train)))
```

    ## bcPower Transformation to Normality 
    ##    Est Power Rounded Pwr Wald Lwr Bnd Wald Upr Bnd
    ## Y1    0.4091         0.5        0.069       0.7492
    ## 
    ## Likelihood ratio test that transformation parameter is equal to 0
    ##  (log transformation)
    ##                            LRT df     pval
    ## LR test, lambda = (0) 5.801461  1 0.016013
    ## 
    ## Likelihood ratio test that no transformation is needed
    ##                            LRT df       pval
    ## LR test, lambda = (1) 10.91975  1 0.00095145

The Box-Cox interval still includes 0.5, so the square root carries
over.

## Do the new variables help? Partial F-test

- H0: the coefficients on extension and height in zone are both 0
- Ha: at least one is not 0

``` r
anova(baseline_model, extended_model)
```

    ## Analysis of Variance Table
    ## 
    ## Model 1: sqrt(whiff_pct) ~ velo_c + ivb_c + arm_c + hand
    ## Model 2: sqrt(whiff_pct) ~ velo_c + ivb_c + arm_c + hand + ext_c + height_c
    ##   Res.Df    RSS Df Sum of Sq      F    Pr(>F)    
    ## 1    203 55.155                                  
    ## 2    201 44.617  2    10.538 23.737 5.567e-10 ***
    ## ---
    ## Signif. codes:  0 '***' 0.001 '**' 0.01 '*' 0.05 '.' 0.1 ' ' 1

The p-value is tiny: location and extension clearly add to the model.
Individually, height in zone is highly significant, while extension is
borderline (p around 0.06).

``` r
vif(extended_model)
```

    ##   velo_c    ivb_c    arm_c     hand    ext_c height_c 
    ## 1.227873 2.070359 2.026950 1.225848 1.008525 1.086191

All VIFs are near 1–2, so adding the new variables didn’t create
multicollinearity.

## Did the original findings hold up?

``` r
tibble(
  Term = names(coef(baseline_model)),
  `Class version` = coef(baseline_model),
  `With location + extension` = coef(extended_model)[names(coef(baseline_model))]
) %>%
  kable(digits = 3, caption = "Coefficients on the square-root scale")
```

| Term        | Class version | With location + extension |
|:------------|--------------:|--------------------------:|
| (Intercept) |         4.505 |                     4.514 |
| velo_c      |         0.126 |                     0.121 |
| ivb_c       |         0.118 |                     0.078 |
| arm_c       |        -0.035 |                    -0.029 |
| handL       |         0.277 |                     0.243 |

Coefficients on the square-root scale

Every original predictor keeps its sign and stays significant. Ride’s
coefficient shrinks by about a third once location is included: part of
what looked like a ride effect was really pitchers with more ride
throwing the pitch higher in the zone.

## Effects in whiff-rate percentage points

As in the class version, change one trait at a time from an average
right-hander’s fastball and convert the prediction back to whiff %.

``` r
average_righty <- tibble(velo_c = 0, ivb_c = 0, arm_c = 0, ext_c = 0,
                         height_c = 0,
                         hand = factor("R", levels = c("R", "L")))

predict_whiff <- function(pitch) predict(extended_model, pitch)^2
baseline <- predict_whiff(average_righty)

tibble(
  Change = c("Baseline (average righty)", "+1 mph velocity",
             "+1 inch of ride", "10 degrees lower arm angle",
             "Left-handed instead", "+0.5 ft extension",
             "0.1 higher in the zone (about 2 inches)"),
  `Predicted whiff %` = c(
    baseline,
    predict_whiff(mutate(average_righty, velo_c = 1)),
    predict_whiff(mutate(average_righty, ivb_c = 1)),
    predict_whiff(mutate(average_righty, arm_c = -10)),
    predict_whiff(mutate(average_righty, hand = factor("L", levels = c("R", "L")))),
    predict_whiff(mutate(average_righty, ext_c = 0.5)),
    predict_whiff(mutate(average_righty, height_c = 0.1))
  )
) %>%
  mutate(`Change from baseline` = `Predicted whiff %` - baseline) %>%
  kable(digits = 2, caption = "Extended model effects on the whiff-rate scale")
```

| Change                                  | Predicted whiff % | Change from baseline |
|:----------------------------------------|------------------:|---------------------:|
| Baseline (average righty)               |             20.38 |                 0.00 |
| +1 mph velocity                         |             21.48 |                 1.10 |
| +1 inch of ride                         |             21.09 |                 0.71 |
| 10 degrees lower arm angle              |             23.06 |                 2.68 |
| Left-handed instead                     |             22.63 |                 2.25 |
| +0.5 ft extension                       |             21.09 |                 0.71 |
| 0.1 higher in the zone (about 2 inches) |             22.71 |                 2.33 |

Extended model effects on the whiff-rate scale

# 6. Does ride help more on high fastballs?

The vertical approach angle research suggests ride should be most
valuable at the top of the zone. If so, the ride × height interaction
should be positive and significant.

``` r
interaction_model <- update(extended_model, . ~ . + ivb_c:height_c)

anova(extended_model, interaction_model)
```

    ## Analysis of Variance Table
    ## 
    ## Model 1: sqrt(whiff_pct) ~ velo_c + ivb_c + arm_c + hand + ext_c + height_c
    ## Model 2: sqrt(whiff_pct) ~ velo_c + ivb_c + arm_c + hand + ext_c + height_c + 
    ##     ivb_c:height_c
    ##   Res.Df    RSS Df Sum of Sq      F Pr(>F)
    ## 1    201 44.617                           
    ## 2    200 44.555  1   0.06268 0.2814 0.5964

``` r
summary(interaction_model)$coefficients["ivb_c:height_c", ]
```

    ##   Estimate Std. Error    t value   Pr(>|t|) 
    ## 0.07861451 0.14820741 0.53043578 0.59639827

The interaction is nowhere near significant (p around 0.6). At the level
of pitcher *averages*, ride and pitch height add to whiff rate
independently.

This is a blunt test, though. Each pitcher’s average height mixes high
and low pitches together, which can hide an interaction that happens
pitch by pitch. The sharper test is to model individual swings: for each
swing at a four-seamer, did a pitch with more ride get missed more often
when it was thrown high? That is the next step in this project.

# 7. Vertical approach angle

VAA combines velocity, ride, release height, and location into one
number. This model swaps ride and arm angle for VAA, keeping height in
zone so that VAA isn’t just standing in for location.

``` r
vaa_model <- lm(sqrt(whiff_pct) ~ velo_c + vaa_c + height_c + ext_c + hand,
                data = train)

summary(vaa_model)
```

    ## 
    ## Call:
    ## lm(formula = sqrt(whiff_pct) ~ velo_c + vaa_c + height_c + ext_c + 
    ##     hand, data = train)
    ## 
    ## Residuals:
    ##      Min       1Q   Median       3Q      Max 
    ## -0.99155 -0.37058  0.02133  0.30539  1.65325 
    ## 
    ## Coefficients:
    ##             Estimate Std. Error t value Pr(>|t|)    
    ## (Intercept)  4.51704    0.04087 110.530  < 2e-16 ***
    ## velo_c       0.09139    0.01651   5.534 9.65e-08 ***
    ## vaa_c        0.55107    0.09084   6.066 6.35e-09 ***
    ## height_c     1.81676    0.42539   4.271 3.00e-05 ***
    ## ext_c        0.07671    0.08572   0.895  0.37189    
    ## handL        0.23358    0.08308   2.812  0.00541 ** 
    ## ---
    ## Signif. codes:  0 '***' 0.001 '**' 0.01 '*' 0.05 '.' 0.1 ' ' 1
    ## 
    ## Residual standard error: 0.4856 on 202 degrees of freedom
    ## Multiple R-squared:  0.4434, Adjusted R-squared:  0.4297 
    ## F-statistic: 32.19 on 5 and 202 DF,  p-value: < 2.2e-16

``` r
# Whiff-rate change from making an average righty's fastball 1 degree flatter
predict(vaa_model, tibble(velo_c = 0, vaa_c = 1, height_c = 0, ext_c = 0,
                          hand = factor("R", levels = c("R", "L"))))^2 -
  predict(vaa_model, tibble(velo_c = 0, vaa_c = 0, height_c = 0, ext_c = 0,
                            hand = factor("R", levels = c("R", "L"))))^2
```

    ##        1 
    ## 5.282045

``` r
sd(train$vaa)
```

    ## [1] 0.4383969

Even holding pitch height constant, a flatter approach angle is strongly
associated with more whiffs: one degree flatter is worth roughly 5 whiff
points. Since VAA varies by about half a degree between typical
pitchers, a realistic difference (one standard deviation) is worth
around 2–3 points. Velocity’s coefficient is smaller here because
velocity is one of the ingredients of VAA.

# 8. Residual diagnostics (extended model)

``` r
par(mfrow = c(2, 2))
plot(extended_model)
```

![](02_pitch_level_features_files/figure-gfm/diagnostics-1.png)<!-- -->

``` r
par(mfrow = c(1, 1))

shapiro.test(resid(extended_model))
```

    ## 
    ##  Shapiro-Wilk normality test
    ## 
    ## data:  resid(extended_model)
    ## W = 0.98786, p-value = 0.07372

``` r
ncvTest(extended_model)
```

    ## Non-constant Variance Score Test 
    ## Variance formula: ~ fitted.values 
    ## Chisquare = 3.859418, Df = 1, p = 0.049467

``` r
max(cooks.distance(extended_model))
```

    ## [1] 0.1080865

The residuals pass the normality test and no pitcher is overly
influential. The constant-variance test is borderline (p just under
0.05), so as a check I recompute the standard errors with a method that
doesn’t assume constant variance (heteroskedasticity-consistent, “HC3”,
standard errors). If the conclusions are the same, the borderline result
doesn’t matter.

``` r
robust_se <- sqrt(diag(hccm(extended_model, type = "hc3")))

tibble(
  Term        = names(coef(extended_model)),
  Estimate    = coef(extended_model),
  `Usual SE`  = sqrt(diag(vcov(extended_model))),
  `Robust SE` = robust_se,
  `Robust p-value` = 2 * pt(-abs(coef(extended_model) / robust_se),
                            df.residual(extended_model))
) %>%
  kable(digits = 4, caption = "Usual vs. robust standard errors")
```

| Term        | Estimate | Usual SE | Robust SE | Robust p-value |
|:------------|---------:|---------:|----------:|---------------:|
| (Intercept) |   4.5144 |   0.0397 |    0.0400 |         0.0000 |
| velo_c      |   0.1207 |   0.0157 |    0.0162 |         0.0000 |
| ivb_c       |   0.0783 |   0.0207 |    0.0269 |         0.0040 |
| arm_c       |  -0.0288 |   0.0041 |    0.0053 |         0.0000 |
| handL       |   0.2430 |   0.0807 |    0.0796 |         0.0026 |
| ext_c       |   0.1561 |   0.0826 |    0.0819 |         0.0581 |
| height_c    |   2.5144 |   0.3780 |    0.3820 |         0.0000 |

Usual vs. robust standard errors

Every predictor that was significant stays significant with robust
standard errors (ride’s p-value rises to about 0.004), and extension
stays borderline. The conclusions don’t depend on the constant-variance
assumption.

# 9. Testing on 2026

``` r
rmse <- function(actual, predicted) sqrt(mean((actual - predicted)^2))

compare_models <- function(model, name) {
  predicted <- predict(model, test)^2
  tibble(Model = name,
         `2025 R-squared` = summary(model)$r.squared,
         `2025 adj. R-squared` = summary(model)$adj.r.squared,
         `2026 RMSE` = rmse(test$whiff_pct, predicted),
         `2026 R-squared` = cor(test$whiff_pct, predicted)^2)
}

bind_rows(
  compare_models(baseline_model, "Class version"),
  compare_models(extended_model, "+ location and extension"),
  compare_models(vaa_model, "VAA version"),
  tibble(Model = "Guess the 2025 average",
         `2026 RMSE` = rmse(test$whiff_pct, mean(train$whiff_pct)))
) %>%
  kable(digits = 3, caption = "Model comparison (fit on 2025, tested on 2026)")
```

| Model                     | 2025 R-squared | 2025 adj. R-squared | 2026 RMSE | 2026 R-squared |
|:--------------------------|---------------:|--------------------:|----------:|---------------:|
| Class version             |          0.355 |               0.343 |     4.631 |          0.333 |
| \+ location and extension |          0.479 |               0.463 |     4.448 |          0.426 |
| VAA version               |          0.443 |               0.430 |     4.447 |          0.415 |
| Guess the 2025 average    |             NA |                  NA |     5.664 |             NA |

Model comparison (fit on 2025, tested on 2026)

## Returning vs. new pitchers

``` r
test %>%
  mutate(predicted = predict(extended_model, test)^2,
         group = if_else(player_id %in% train$player_id,
                         "Also in 2025", "New in 2026")) %>%
  group_by(group) %>%
  summarise(n = n(), RMSE = rmse(whiff_pct, predicted),
            Correlation = cor(whiff_pct, predicted)) %>%
  kable(digits = 3, caption = "Extended model, 2026 accuracy by group")
```

| group        |   n |  RMSE | Correlation |
|:-------------|----:|------:|------------:|
| Also in 2025 | 119 | 4.364 |       0.711 |
| New in 2026  |  86 | 4.562 |       0.571 |

Extended model, 2026 accuracy by group

# 10. Summary

- **Location is the biggest missing piece.** Adding height in zone (and
  extension) raised the explained variation from about 36% to 48% in
  2025, and cut 2026 prediction error from 4.6 to 4.4 points. A fastball
  thrown about 2 inches higher in the zone is worth about 2.3 whiff
  points.
- **The class version’s findings hold.** Velocity, ride, a lower arm
  slot, and left-handedness all still add whiffs with location included,
  though ride’s effect is smaller.
- **Extension helps a little**, but the evidence is borderline.
- **No ride × height interaction at the pitcher level.** The
  pitch-by-pitch test is next.
- **VAA is the single strongest predictor**, and a model built around it
  performs about as well as one using the traits that make it up.

# Session info

``` r
sessionInfo()
```

    ## R version 4.3.3 (2024-02-29)
    ## Platform: x86_64-pc-linux-gnu (64-bit)
    ## Running under: Ubuntu 24.04.5 LTS
    ## 
    ## Matrix products: default
    ## BLAS:   /usr/lib/x86_64-linux-gnu/blas/libblas.so.3.12.0 
    ## LAPACK: /usr/lib/x86_64-linux-gnu/lapack/liblapack.so.3.12.0
    ## 
    ## locale:
    ## [1] C
    ## 
    ## time zone: America/New_York
    ## tzcode source: system (glibc)
    ## 
    ## attached base packages:
    ## [1] stats     graphics  grDevices utils     datasets  methods   base     
    ## 
    ## other attached packages:
    ##  [1] knitr_1.45      lubridate_1.9.3 forcats_1.0.0   stringr_1.5.1  
    ##  [5] dplyr_1.1.4     purrr_1.0.2     readr_2.1.5     tidyr_1.3.1    
    ##  [9] tibble_3.2.1    ggplot2_3.4.4   tidyverse_2.0.0 car_3.1-2      
    ## [13] carData_3.0-5  
    ## 
    ## loaded via a namespace (and not attached):
    ##  [1] utf8_1.2.4        generics_0.1.3    lattice_0.22-5    stringi_1.8.3    
    ##  [5] hms_1.1.3         digest_0.6.34     magrittr_2.0.3    evaluate_0.23    
    ##  [9] grid_4.3.3        timechange_0.3.0  fastmap_1.1.1     Matrix_1.6-5     
    ## [13] mgcv_1.9-1        fansi_1.0.5       scales_1.3.0      textshaping_0.3.7
    ## [17] abind_1.4-5       cli_3.6.2         rlang_1.1.3       crayon_1.5.2     
    ## [21] splines_4.3.3     bit64_4.0.5       munsell_0.5.0     withr_2.5.0      
    ## [25] yaml_2.3.8        tools_4.3.3       parallel_4.3.3    tzdb_0.4.0       
    ## [29] colorspace_2.1-0  vctrs_0.6.5       R6_2.5.1          lifecycle_1.0.4  
    ## [33] bit_4.0.5         vroom_1.6.5       ragg_1.2.7        pkgconfig_2.0.3  
    ## [37] pillar_1.9.0      gtable_0.3.4      glue_1.7.0        systemfonts_1.0.5
    ## [41] xfun_0.41         tidyselect_1.2.0  highr_0.10        farver_2.1.1     
    ## [45] nlme_3.1-164      htmltools_0.5.7   rmarkdown_2.25    labeling_0.4.3   
    ## [49] compiler_4.3.3
