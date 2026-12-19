Pitch by Pitch: Does Ride Matter More on High Fastballs?
================
Nate Arterburn
December 19, 2026

# What this part adds

Part 2 tested whether ride helps more on high fastballs using each
pitcher’s *average* ride and *average* pitch height, and found no
interaction. But an average mixes a pitcher’s high and low pitches
together, which can hide an effect that happens pitch by pitch.

This part goes down to individual swings. For each of about 145,000
swings at four-seam fastballs, the outcome is simple: **whiff (1) or
contact (0)**. A yes/no outcome calls for **logistic regression**, which
models the probability of a whiff.

Questions:

1.  Holding velocity, location, count and the matchup constant, does a
    pitch’s ride raise the chance of a whiff?
2.  Is that effect larger when the pitch is thrown high in the zone?
3.  Do the answers hold once each pitcher’s and batter’s own baseline is
    accounted for (a mixed-effects model)?

# 1. Packages

``` r
library(tidyverse)
library(lme4)   # glmer(): logistic regression with random effects
library(knitr)
```

# 2. Load the swing data

`R/03_build_swing_data.R` saved every swing at a regular-season
four-seamer in 2025 and 2026. To stay consistent with Parts 1 and 2, I
keep only swings against the same 413 pitcher-seasons (100+ plate
appearances ending on a four-seamer), and add each pitcher’s arm angle
from the leaderboard, since arm angle isn’t in the pitch-by-pitch data.

``` r
swings <- read_csv("../data/processed/ff_swings.csv.gz", show_col_types = FALSE)

sample_pitchers <- bind_rows(
  read_csv("../data/pitch-arsenal-stats-2025.csv", show_col_types = FALSE) %>%
    mutate(year = 2025),
  read_csv("../data/pitch-arsenal-stats-2026.csv", show_col_types = FALSE) %>%
    mutate(year = 2026)
) %>%
  select(player_id, year)

arm_angles <- read_csv("../data/custom-leaderboard-2025-2026.csv",
                       show_col_types = FALSE) %>%
  select(player_id, year, arm_angle)

swings <- swings %>%
  semi_join(sample_pitchers, by = c("player_id", "year")) %>%
  left_join(arm_angles, by = c("player_id", "year")) %>%
  filter(!is.na(extension))  # a handful of pitches with no extension recorded

count(swings, year)
```

    ## # A tibble: 2 x 2
    ##    year     n
    ##   <dbl> <int>
    ## 1  2025 74342
    ## 2  2026 71191

``` r
mean(swings$whiff)  # overall whiff rate per swing
```

    ## [1] 0.1855249

# 3. What the raw data shows

Before any model: split swings by where the pitch crossed (in thirds of
the batter’s zone, plus below and above it) and by the pitch’s ride
(lowest, middle and highest third of all four-seamers), and compute the
whiff rate in each group.

``` r
swings <- swings %>%
  mutate(
    height_group = cut(height_in_zone,
                       breaks = c(-Inf, 0, 1/3, 2/3, 1, 4/3, Inf),
                       labels = c("Below zone", "Bottom third", "Middle third",
                                  "Top third", "Just above", "Well above")),
    ride_group = factor(ntile(ivb, 3), labels = c("Low ride", "Medium ride",
                                                  "High ride"))
  )

raw_rates <- swings %>%
  group_by(height_group, ride_group) %>%
  summarise(whiff_rate = 100 * mean(whiff), swings = n(), .groups = "drop")

raw_rates %>%
  select(-swings) %>%
  pivot_wider(names_from = ride_group, values_from = whiff_rate) %>%
  mutate(`High minus low` = `High ride` - `Low ride`) %>%
  kable(digits = 1, caption = "Whiff rate per swing (%) by pitch height and ride")
```

| height_group | Low ride | Medium ride | High ride | High minus low |
|:-------------|---------:|------------:|----------:|---------------:|
| Below zone   |     17.9 |        15.1 |      14.1 |           -3.8 |
| Bottom third |      8.0 |         8.8 |      10.0 |            2.1 |
| Middle third |      9.5 |        11.8 |      14.5 |            5.1 |
| Top third    |     16.6 |        18.7 |      20.9 |            4.3 |
| Just above   |     31.4 |        31.6 |      33.6 |            2.1 |
| Well above   |     50.6 |        52.7 |      48.8 |           -1.8 |

Whiff rate per swing (%) by pitch height and ride

``` r
raw_plot <- raw_rates %>%
  filter(height_group != "Below zone") %>%  # few swings, mostly in the dirt
  ggplot(aes(x = height_group, y = whiff_rate, color = ride_group,
             group = ride_group)) +
  geom_line(linewidth = 1) +
  geom_point(size = 2) +
  scale_color_manual(values = c("Low ride" = "#9DB4D3", "Medium ride" = "#4A78B0",
                                "High ride" = "#14213D")) +
  labs(x = "Where the four-seamer crossed the plate",
       y = "Whiff rate per swing (%)", color = NULL,
       title = "Higher pitches and more ride both mean more misses") +
  theme_minimal() +
  theme(legend.position = "bottom")

raw_plot
```

![](03_swing_level_model_files/figure-gfm/raw-plot-1.png)<!-- -->

``` r
ggsave("../figures/fig_ride_by_height_swings.png", raw_plot,
       width = 7, height = 4.2, dpi = 300, bg = "white")
```

Whiff rate climbs steeply with pitch height, and within most height
groups high-ride pitches get missed more often. But this table doesn’t
hold anything else constant (velocity, count, the pitcher’s arm slot),
so the models below do that.

# 4. Setting up the logistic regression

The model predicts the **log-odds** of a whiff. Its coefficients are
easiest to read after exponentiating them into **odds ratios**: an odds
ratio of 1.3 means the odds of a whiff are 30% higher.

To compare predictors on the same footing, the continuous ones are
**standardized**: each is converted to “standard deviations from the
2025 average,” so every odds ratio means “the effect of a one-SD
increase.” As before, the model is fit on 2025 and tested on 2026, using
2025’s averages and SDs for both.

Predictors:

- **Pitch traits:** velocity, ride, extension
- **Location:** height in zone (plus a squared term, since whiff rate
  rises faster at the top than at the bottom), and distance from the
  middle of the plate side to side
- **The pitcher’s arm angle** (season average)
- **Count:** balls and strikes, as categories
- **Matchup:** same-handed (righty vs. righty, lefty vs. lefty) or not

``` r
train <- swings %>% filter(year == 2025)
test  <- swings %>% filter(year == 2026)

scales_2025 <- train %>%
  summarise(across(c(velo, ivb, height_in_zone, extension, arm_angle),
                   list(mean = mean, sd = sd)))

standardize <- function(df) {
  df %>% mutate(
    velo_z     = (velo - scales_2025$velo_mean) / scales_2025$velo_sd,
    ride_z     = (ivb - scales_2025$ivb_mean) / scales_2025$ivb_sd,
    height_z   = (height_in_zone - scales_2025$height_in_zone_mean) /
                   scales_2025$height_in_zone_sd,
    ext_z      = (extension - scales_2025$extension_mean) /
                   scales_2025$extension_sd,
    arm_z      = (arm_angle - scales_2025$arm_angle_mean) /
                   scales_2025$arm_angle_sd,
    side       = abs(plate_x),               # feet from the middle of the plate
    same_side  = as.integer(p_throws == stand),
    strikes    = factor(strikes),
    balls      = factor(balls)
  )
}

train <- standardize(train)
test  <- standardize(test)

# One SD of each, in real units
scales_2025 %>% select(ends_with("_sd")) %>% kable(digits = 2)
```

| velo_sd | ivb_sd | height_in_zone_sd | extension_sd | arm_angle_sd |
|--------:|-------:|------------------:|-------------:|-------------:|
|     2.5 |   2.86 |              0.31 |         0.43 |        11.45 |

# 5. Logistic regression

First a standard logistic regression, without and then with the ride ×
height interaction.

``` r
main_formula <- whiff ~ velo_z + ride_z + height_z + I(height_z^2) + ext_z +
  arm_z + side + strikes + balls + same_side

glm_main        <- glm(main_formula, family = binomial, data = train)
glm_interaction <- update(glm_main, . ~ . + ride_z:height_z)
```

## Testing the interaction

A **likelihood ratio test** plays the role the partial F-test played in
linear regression: does adding the interaction improve the fit by more
than chance?

``` r
anova(glm_main, glm_interaction, test = "Chisq")
```

    ## Analysis of Deviance Table
    ## 
    ## Model 1: whiff ~ velo_z + ride_z + height_z + I(height_z^2) + ext_z + 
    ##     arm_z + side + strikes + balls + same_side
    ## Model 2: whiff ~ velo_z + ride_z + height_z + I(height_z^2) + ext_z + 
    ##     arm_z + side + strikes + balls + same_side + ride_z:height_z
    ##   Resid. Df Resid. Dev Df Deviance Pr(>Chi)    
    ## 1     74328      65372                         
    ## 2     74327      65358  1   13.739  0.00021 ***
    ## ---
    ## Signif. codes:  0 '***' 0.001 '**' 0.01 '*' 0.05 '.' 0.1 ' ' 1

The interaction is clearly significant. Its sign is the surprising part:

``` r
odds_ratio_table <- function(estimates, std_errors, caption) {
  tibble(Term = names(estimates),
         `Odds ratio` = exp(estimates),
         `95% CI low`  = exp(estimates - 1.96 * std_errors),
         `95% CI high` = exp(estimates + 1.96 * std_errors),
         `p-value` = 2 * pnorm(-abs(estimates / std_errors))) %>%
    filter(Term != "(Intercept)") %>%
    kable(digits = 3, caption = caption)
}

odds_ratio_table(coef(glm_interaction),
                 sqrt(diag(vcov(glm_interaction))),
                 "Logistic regression odds ratios (per 1 SD for standardized terms)")
```

| Term            | Odds ratio | 95% CI low | 95% CI high | p-value |
|:----------------|-----------:|-----------:|------------:|--------:|
| velo_z          |      1.231 |      1.207 |       1.256 |   0.000 |
| ride_z          |      1.294 |      1.260 |       1.328 |   0.000 |
| height_z        |      1.721 |      1.685 |       1.757 |   0.000 |
| I(height_z^2)   |      1.178 |      1.161 |       1.196 |   0.000 |
| ext_z           |      1.021 |      1.001 |       1.041 |   0.039 |
| arm_z           |      0.760 |      0.741 |       0.779 |   0.000 |
| side            |      1.539 |      1.442 |       1.642 |   0.000 |
| strikes1        |      1.011 |      0.962 |       1.062 |   0.676 |
| strikes2        |      0.711 |      0.674 |       0.750 |   0.000 |
| balls1          |      1.057 |      1.008 |       1.108 |   0.022 |
| balls2          |      0.951 |      0.898 |       1.006 |   0.079 |
| balls3          |      0.842 |      0.782 |       0.907 |   0.000 |
| same_side       |      1.087 |      1.045 |       1.131 |   0.000 |
| ride_z:height_z |      0.962 |      0.943 |       0.982 |   0.000 |

Logistic regression odds ratios (per 1 SD for standardized terms)

The ride × height odds ratio is slightly *below* 1, which on its face
says ride matters a little *less* on high pitches. Section 7 shows why
that is not the whole story.

# 6. Mixed-effects logistic regression

Each pitcher appears in the data hundreds of times, and so does each
batter. Their pitches aren’t independent: some pitchers have deception
the model’s variables don’t capture, and some batters simply miss more.
A **mixed-effects model** gives every pitcher and every batter their own
baseline whiff tendency (a *random intercept*), so the pitch-trait
effects are estimated after accounting for who was on the mound and at
the plate.

``` r
mixed_model <- glmer(
  whiff ~ velo_z + ride_z * height_z + I(height_z^2) + ext_z + arm_z + side +
    strikes + balls + same_side + (1 | player_id) + (1 | batter),
  family = binomial, data = train,
  nAGQ = 0,  # fast approximation, standard for large data sets
  control = glmerControl(optimizer = "nloptwrap")
)

odds_ratio_table(fixef(mixed_model),
                 sqrt(diag(as.matrix(vcov(mixed_model)))),
                 "Mixed-effects odds ratios (per 1 SD for standardized terms)")
```

| Term            | Odds ratio | 95% CI low | 95% CI high | p-value |
|:----------------|-----------:|-----------:|------------:|--------:|
| velo_z          |      1.380 |      1.330 |       1.431 |   0.000 |
| ride_z          |      1.487 |      1.438 |       1.539 |   0.000 |
| height_z        |      1.829 |      1.789 |       1.870 |   0.000 |
| I(height_z^2)   |      1.224 |      1.205 |       1.243 |   0.000 |
| ext_z           |      1.033 |      0.993 |       1.074 |   0.109 |
| arm_z           |      0.694 |      0.657 |       0.733 |   0.000 |
| side            |      1.577 |      1.474 |       1.686 |   0.000 |
| strikes1        |      0.980 |      0.931 |       1.032 |   0.443 |
| strikes2        |      0.643 |      0.607 |       0.680 |   0.000 |
| balls1          |      1.059 |      1.008 |       1.112 |   0.022 |
| balls2          |      0.975 |      0.920 |       1.034 |   0.404 |
| balls3          |      0.873 |      0.808 |       0.943 |   0.001 |
| same_side       |      1.087 |      1.033 |       1.145 |   0.001 |
| ride_z:height_z |      0.955 |      0.936 |       0.976 |   0.000 |

Mixed-effects odds ratios (per 1 SD for standardized terms)

``` r
VarCorr(mixed_model)
```

    ##  Groups    Name        Std.Dev.
    ##  batter    (Intercept) 0.59371 
    ##  player_id (Intercept) 0.34076

The conclusions match the standard model: velocity, ride and pitch
height all raise the chance of a whiff, a higher arm slot lowers it (the
Part 1 finding, now at the pitch level), and the ride × height
interaction is again slightly below 1. Ride’s effect is larger here:
once each pitcher’s baseline is set aside, the comparison is closer to
“the same kind of pitcher with more ride.”

The batter and pitcher standard deviations (on the log-odds scale) are
large, confirming that who is pitching and who is hitting matter a lot.

# 7. What the interaction means in whiff percentage

Odds ratios multiply the *odds* of a whiff. But the starting odds are
very different at different heights: a pitch at the bottom of the zone
gets missed less than 10% of the time, one just above the zone 35% or
more. The same multiplicative boost therefore adds far more percentage
points up high.

To see the effect in plain terms, predict the whiff probability for a
low-ride pitch (1 SD below average, about 13 inches) and a high-ride
pitch (1 SD above, about 19 inches) at several heights, with everything
else at typical values.

``` r
# A "typical" swing: average velocity, extension and arm slot, 0.4 ft off the
# middle of the plate, a 1-1 count, opposite-handed matchup.
make_grid <- function(heights) {
  expand_grid(ride_z = c(-1, 1), height_in_zone = heights) %>%
    mutate(height_z = (height_in_zone - scales_2025$height_in_zone_mean) /
             scales_2025$height_in_zone_sd,
           velo_z = 0, ext_z = 0, arm_z = 0, side = 0.4, same_side = 0,
           strikes = factor("1", levels = levels(train$strikes)),
           balls = factor("1", levels = levels(train$balls)))
}

add_predictions <- function(grid) {
  grid %>% mutate(
    logistic = predict(glm_interaction, grid, type = "response"),
    mixed    = predict(mixed_model, grid, type = "response",
                       re.form = NA)  # a typical pitcher and batter
  )
}

# Middle of the bottom, middle and top thirds of the zone, and just above it
add_predictions(make_grid(c(1/6, 1/2, 5/6, 7/6))) %>%
  mutate(ride = if_else(ride_z > 0, "High", "Low")) %>%
  select(height_in_zone, ride, logistic, mixed) %>%
  pivot_wider(names_from = ride, values_from = c(logistic, mixed)) %>%
  transmute(`Height in zone` = c("Bottom third", "Middle third", "Top third",
                                 "Just above zone"),
            `Low ride, mixed (%)`  = 100 * mixed_Low,
            `High ride, mixed (%)` = 100 * mixed_High,
            `Ride gain, mixed (pts)` = 100 * (mixed_High - mixed_Low),
            `Ride gain, logistic (pts)` = 100 * (logistic_High - logistic_Low)) %>%
  kable(digits = 1,
        caption = "Predicted whiff chance for high vs. low ride, by height")
```

| Height in zone  | Low ride, mixed (%) | High ride, mixed (%) | Ride gain, mixed (pts) | Ride gain, logistic (pts) |
|:----------------|--------------------:|---------------------:|-----------------------:|--------------------------:|
| Bottom third    |                 6.7 |                 15.7 |                    9.0 |                       6.4 |
| Middle third    |                 8.1 |                 17.1 |                    9.0 |                       6.4 |
| Top third       |                14.7 |                 26.8 |                   12.1 |                       7.9 |
| Just above zone |                35.1 |                 51.0 |                   15.8 |                       9.5 |

Predicted whiff chance for high vs. low ride, by height

``` r
prediction_grid <- add_predictions(make_grid(seq(0, 1.33, by = 0.01)))
```

``` r
predicted_plot <- prediction_grid %>%
  mutate(ride = if_else(ride_z > 0, "High ride (+1 SD)", "Low ride (-1 SD)")) %>%
  ggplot(aes(x = height_in_zone, y = 100 * mixed, color = ride)) +
  geom_vline(xintercept = c(0, 1), linetype = "dotted", color = "grey50") +
  geom_line(linewidth = 1.2) +
  scale_color_manual(values = c("High ride (+1 SD)" = "#14213D",
                                "Low ride (-1 SD)" = "#9DB4D3")) +
  annotate("text", x = 0.5, y = 2, label = "strike zone", color = "grey40") +
  labs(x = "Height in the batter's zone (0 = bottom, 1 = top)",
       y = "Predicted whiff chance (%)", color = NULL,
       title = "Ride's payoff grows as the fastball climbs") +
  theme_minimal() +
  theme(legend.position = "bottom")

predicted_plot
```

![](03_swing_level_model_files/figure-gfm/predicted-plot-1.png)<!-- -->

``` r
ggsave("../figures/fig_predicted_ride_height.png", predicted_plot,
       width = 7, height = 4.2, dpi = 300, bg = "white")
```

So the answer depends on the scale, and both views are worth stating:

- **In percentage points, ride helps most on high fastballs.** The gap
  between high- and low-ride pitches widens from the bottom of the zone
  to just above it. This is what matters on the field, and it supports
  the approach-angle research.
- **In relative terms (odds), ride’s boost shrinks slightly as the pitch
  climbs**, because high pitches already get missed so often that there
  is less room for a multiplier to work.

# 8. Within a pitcher: does a better-riding fastball get more misses?

One more way to separate the pitcher from the pitch: split each pitch’s
ride into the pitcher’s season average (between-pitcher differences) and
how far that pitch is from his own average (pitch-to-pitch variation).

``` r
train_split <- train %>%
  group_by(player_id) %>%
  mutate(pitcher_avg_ride_z = (mean(ivb) - scales_2025$ivb_mean) /
           scales_2025$ivb_sd,
         ride_vs_own_avg_z = (ivb - mean(ivb)) / scales_2025$ivb_sd) %>%
  ungroup()

within_model <- glm(whiff ~ velo_z + pitcher_avg_ride_z + ride_vs_own_avg_z +
                      height_z + I(height_z^2) + ext_z + arm_z + side +
                      strikes + balls + same_side,
                    family = binomial, data = train_split)

odds_ratio_table(coef(within_model)[c("pitcher_avg_ride_z", "ride_vs_own_avg_z")],
                 sqrt(diag(vcov(within_model)))[c("pitcher_avg_ride_z",
                                                  "ride_vs_own_avg_z")],
                 "Ride between pitchers vs. within a pitcher")
```

| Term               | Odds ratio | 95% CI low | 95% CI high | p-value |
|:-------------------|-----------:|-----------:|------------:|--------:|
| pitcher_avg_ride_z |      1.091 |      1.053 |        1.13 |       0 |
| ride_vs_own_avg_z  |      1.487 |      1.437 |        1.54 |       0 |

Ride between pitchers vs. within a pitcher

``` r
# Typical pitch-to-pitch spread in ride (inches)
sd(train_split$ivb - ave(train_split$ivb, train_split$player_id))
```

    ## [1] 1.652596

Both matter, but the within-pitcher effect is much larger: when a
pitcher throws a four-seamer with more ride than his own average, it is
noticeably more likely to be missed. Part of that may reflect pitch
quality in the moment (a fastball that is “on”), so it shouldn’t be read
as purely the effect of movement, but it shows ride matters for
individual pitches, not just as a trait of the pitcher.

# 9. Testing on 2026

Two standard checks for a probability model:

- **AUC:** the chance that a randomly chosen whiff gets a higher
  predicted probability than a randomly chosen contact. 0.5 is a coin
  flip, 1 is perfect.
- **Brier score:** the average squared gap between the predicted
  probability and what happened (0 or 1). Lower is better; the baseline
  is predicting the 2025 whiff rate for every swing.

``` r
auc <- function(outcome, predicted) {
  ranks <- rank(predicted)
  n_whiff <- sum(outcome)
  n_contact <- length(outcome) - n_whiff
  (sum(ranks[outcome == 1]) - n_whiff * (n_whiff + 1) / 2) /
    (n_whiff * n_contact)
}

test <- test %>%
  mutate(p_logistic = predict(glm_interaction, test, type = "response"),
         p_mixed    = predict(mixed_model, test, type = "response",
                              re.form = NA, allow.new.levels = TRUE))

tibble(
  Model = c("Logistic regression", "Mixed-effects (typical pitcher and batter)",
            "Baseline: 2025 whiff rate for every swing"),
  AUC = c(auc(test$whiff, test$p_logistic), auc(test$whiff, test$p_mixed), 0.5),
  `Brier score` = c(mean((test$whiff - test$p_logistic)^2),
                    mean((test$whiff - test$p_mixed)^2),
                    mean((test$whiff - mean(train$whiff))^2))
) %>%
  kable(digits = 3, caption = "2026 performance (models fit on 2025)")
```

| Model                                      |   AUC | Brier score |
|:-------------------------------------------|------:|------------:|
| Logistic regression                        | 0.703 |       0.140 |
| Mixed-effects (typical pitcher and batter) | 0.703 |       0.142 |
| Baseline: 2025 whiff rate for every swing  | 0.500 |       0.153 |

2026 performance (models fit on 2025)

## Calibration: are the probabilities honest?

Group 2026 swings into tenths by predicted probability and compare the
average prediction with the actual whiff rate in each group. A
well-calibrated model has the two close together.

``` r
test %>%
  mutate(decile = ntile(p_logistic, 10)) %>%
  group_by(decile) %>%
  summarise(`Predicted whiff %` = 100 * mean(p_logistic),
            `Actual whiff %` = 100 * mean(whiff),
            Swings = n()) %>%
  kable(digits = 1, caption = "Calibration on 2026 (logistic regression)")
```

| decile | Predicted whiff % | Actual whiff % | Swings |
|-------:|------------------:|---------------:|-------:|
|      1 |               6.6 |            6.2 |   7120 |
|      2 |               9.4 |            8.3 |   7119 |
|      3 |              11.5 |            9.7 |   7119 |
|      4 |              13.5 |           12.3 |   7119 |
|      5 |              15.7 |           14.4 |   7119 |
|      6 |              18.3 |           16.7 |   7119 |
|      7 |              21.7 |           19.6 |   7119 |
|      8 |              26.6 |           24.8 |   7119 |
|      9 |              34.5 |           31.1 |   7119 |
|     10 |              53.6 |           45.2 |   7119 |

Calibration on 2026 (logistic regression)

The model ranks swings well, but its 2026 probabilities run high, by 1–2
points in most groups and about 8 points in the top tenth. The cause is
in where the 2026 pitches were thrown:

``` r
bind_rows(train, test) %>%
  group_by(year, height_group) %>%
  summarise(swings = n(), whiff_rate = 100 * mean(whiff), .groups = "drop") %>%
  pivot_wider(names_from = year, values_from = c(swings, whiff_rate)) %>%
  kable(digits = 1, caption = "Swings and whiff rate by height, 2025 vs. 2026")
```

| height_group | swings_2025 | swings_2026 | whiff_rate_2025 | whiff_rate_2026 |
|:-------------|------------:|------------:|----------------:|----------------:|
| Below zone   |         923 |        1193 |            17.6 |            14.7 |
| Bottom third |        8783 |        8028 |             8.8 |             8.9 |
| Middle third |       25181 |       20647 |            12.0 |            11.8 |
| Top third    |       27409 |       24733 |            19.3 |            18.1 |
| Just above   |       10974 |       13792 |            34.4 |            30.6 |
| Well above   |        1072 |        2798 |            53.4 |            49.4 |

Swings and whiff rate by height, 2025 vs. 2026

In 2026 far more swings came on four-seamers well above the zone, and
hitters missed those high pitches less often than in 2025. A model fit
on 2025 expects the 2025 whiff rates up there, so it over-predicts.
Possible reasons include hitters adjusting to the league-wide shift
toward elevated fastballs, or a change in how the batter’s zone is
measured; this data can’t separate them. Either way, the relationships
the model found still rank 2026 swings well, but the exact probabilities
for very high pitches would need recalibrating each season.

# 10. Summary

- **Ride raises the chance of a whiff on individual swings**, even
  holding velocity, location, count, matchup and arm slot constant.
- **In percentage points, ride helps most on high fastballs**: the gap
  between high- and low-ride four-seamers widens as the pitch climbs to
  the top of the zone and just above it. This is the pitch-level support
  for the approach-angle idea that Part 2’s averages couldn’t detect.
- **In odds, the interaction is slightly negative**: a reminder that
  “does the effect depend on X?” can have different answers on different
  scales, so the scale should always be stated.
- **The Part 1 arm-slot finding holds pitch by pitch**: at the same
  ride, a higher slot means fewer misses.
- **The mixed-effects model agrees** with the standard model, and shows
  that pitcher and batter identity explain a lot of whiff variation.
- **Out of sample**, the model ranks 2026 swings well above chance (AUC
  about 0.70), but its probabilities run high for very elevated pitches,
  because 2026 hitters missed high fastballs less often than 2025
  hitters.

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
    ##  [1] knitr_1.45      lme4_1.1-35.1   Matrix_1.6-5    lubridate_1.9.3
    ##  [5] forcats_1.0.0   stringr_1.5.1   dplyr_1.1.4     purrr_1.0.2    
    ##  [9] readr_2.1.5     tidyr_1.3.1     tibble_3.2.1    ggplot2_3.4.4  
    ## [13] tidyverse_2.0.0
    ## 
    ## loaded via a namespace (and not attached):
    ##  [1] utf8_1.2.4        generics_0.1.3    stringi_1.8.3     lattice_0.22-5   
    ##  [5] hms_1.1.3         digest_0.6.34     magrittr_2.0.3    evaluate_0.23    
    ##  [9] grid_4.3.3        timechange_0.3.0  fastmap_1.1.1     fansi_1.0.5      
    ## [13] scales_1.3.0      textshaping_0.3.7 cli_3.6.2         crayon_1.5.2     
    ## [17] rlang_1.1.3       bit64_4.0.5       munsell_0.5.0     splines_4.3.3    
    ## [21] withr_2.5.0       yaml_2.3.8        parallel_4.3.3    tools_4.3.3      
    ## [25] tzdb_0.4.0        nloptr_2.0.3      minqa_1.2.6       colorspace_2.1-0 
    ## [29] boot_1.3-30       vctrs_0.6.5       R6_2.5.1          lifecycle_1.0.4  
    ## [33] bit_4.0.5         vroom_1.6.5       MASS_7.3-60.0.1   ragg_1.2.7       
    ## [37] pkgconfig_2.0.3   pillar_1.9.0      gtable_0.3.4      glue_1.7.0       
    ## [41] Rcpp_1.0.12       systemfonts_1.0.5 highr_0.10        xfun_0.41        
    ## [45] tidyselect_1.2.0  farver_2.1.1      htmltools_0.5.7   nlme_3.1-164     
    ## [49] labeling_0.4.3    rmarkdown_2.25    compiler_4.3.3
