What Makes a Four-Seam Fastball Miss Bats?
================
Nate Arterburn
December 19, 2026

# 1. Packages

``` r
library(car)        # vif() for checking multicollinearity later
library(tidyverse)  # data cleaning (dplyr) and plotting (ggplot2)
library(knitr)      # kable() for clean tables

# Note: car is loaded FIRST on purpose. Both car and dplyr have a function
# called recode(); whichever loads last wins, and I want dplyr's version.
```

# 2. Load the data

All data come from Baseball Savant (MLB’s public Statcast site). There
are three files:

- **Pitch Arsenal Stats (one file per season).** One row per pitcher’s
  four-seam fastball, filtered to pitchers with at least 100 plate
  appearances ending on a four-seamer. This is where the response (whiff
  %) comes from.
- **Custom Leaderboard (both seasons in one file).** One row per pitcher
  per season, with the physical characteristics of his four-seamer
  (velocity, spin, movement) plus arm angle and throwing hand.

The files are in the repo’s `data/` folder.

``` r
arsenal_2025 <- read_csv("../data/pitch-arsenal-stats-2025.csv", show_col_types = FALSE) %>%
  mutate(year = 2025)
arsenal_2026 <- read_csv("../data/pitch-arsenal-stats-2026.csv", show_col_types = FALSE) %>%
  mutate(year = 2026)

# The arsenal files have no year column, so I add one above, then stack
# the two seasons into a single data set.
arsenal <- bind_rows(arsenal_2025, arsenal_2026)

pitch_traits <- read_csv("../data/custom-leaderboard-2025-2026.csv", show_col_types = FALSE)

nrow(arsenal)       # pitcher-seasons that meet the 100 PA minimum
```

    ## [1] 413

``` r
nrow(pitch_traits)  # every pitcher-season in the custom leaderboard
```

    ## [1] 1621

# 3. Join the two sources

I join on **both** `player_id` and `year`. Joining on player alone would
match a pitcher’s 2025 whiff rate to his 2026 velocity, which is wrong.

An inner join keeps only pitcher-seasons that appear in both files, so
the 100-PA filter from the arsenal file decides the final sample.

``` r
fastballs_raw <- arsenal %>%
  inner_join(pitch_traits %>% select(-`last_name, first_name`),
             by = c("player_id", "year"))

# Check: did every arsenal row find a match? These two numbers should be equal.
nrow(arsenal)
```

    ## [1] 413

``` r
nrow(fastballs_raw)
```

    ## [1] 413

# 4. Clean and rename

Statcast’s column names are not reader friendly, so I rename the ones I
use.

**Horizontal break:** Statcast records horizontal movement from the
catcher’s view, so a right-hander’s arm-side run is negative and a
left-hander’s is positive. Since the effect of run should not depend on
which side it goes to, I use the absolute value and call it *arm-side
run*.

``` r
fastballs <- fastballs_raw %>%
  transmute(
    pitcher       = `last_name, first_name`,
    player_id,
    year,
    hand          = factor(pitch_hand, levels = c("R", "L")),  # R = baseline
    whiff_pct     = whiff_percent,          # response: misses / swings (%)
    velo          = ff_avg_speed,           # average velocity (mph)
    ivb           = ff_avg_break_z_induced, # induced vertical break / "ride" (in)
    run           = abs(ff_avg_break_x),    # arm-side run (in)
    spin          = ff_avg_spin,            # spin rate (rpm)
    arm_angle,                              # release arm angle (degrees)
    usage         = pitch_usage,            # % of pitches that are four-seamers
    pa,                                     # plate appearances ending on the pitch
    hard_hit_pct  = hard_hit_percent,       # contact quality (discussion only)
    xwoba         = est_woba                # contact quality (discussion only)
  )

# Any missing values left?
colSums(is.na(fastballs))
```

    ##      pitcher    player_id         year         hand    whiff_pct         velo 
    ##            0            0            0            0            0            0 
    ##          ivb          run         spin    arm_angle        usage           pa 
    ##            0            0            0            0            0            0 
    ## hard_hit_pct        xwoba 
    ##            0            0

``` r
# Sample size by season and by throwing hand
count(fastballs, year)
```

    ## # A tibble: 2 x 2
    ##    year     n
    ##   <dbl> <int>
    ## 1  2025   208
    ## 2  2026   205

``` r
count(fastballs, hand)
```

    ## # A tibble: 2 x 2
    ##   hand      n
    ##   <fct> <int>
    ## 1 R       298
    ## 2 L       115

## Pitchers who appear in both seasons

Many pitchers show up in both 2025 and 2026. That matters for the
train/test split (Section 8), so I note how many.

``` r
fastballs %>% count(player_id) %>% filter(n == 2) %>% nrow()
```

    ## [1] 119

# 5. Table 1: Variable summary

Quantitative variables get the mean and standard deviation; the one
categorical variable (throwing hand) gets counts and proportions.

``` r
quant_summary <- fastballs %>%
  select(whiff_pct, velo, ivb, run, spin, arm_angle) %>%
  pivot_longer(everything(), names_to = "variable") %>%
  group_by(variable) %>%
  summarise(Mean = mean(value), SD = sd(value), .groups = "drop") %>%
  mutate(Variable = recode(variable,
                           whiff_pct = "Whiff rate (%)",
                           velo      = "Velocity (mph)",
                           ivb       = "Induced vertical break (in)",
                           run       = "Arm-side run (in)",
                           spin      = "Spin rate (rpm)",
                           arm_angle = "Arm angle (degrees)")) %>%
  select(Variable, Mean, SD)

kable(quant_summary, digits = 1,
      caption = "Quantitative variables (all pitcher-seasons, 2025-2026)")
```

| Variable                    |   Mean |    SD |
|:----------------------------|-------:|------:|
| Arm angle (degrees)         |   39.3 |  11.2 |
| Induced vertical break (in) |   15.8 |   2.3 |
| Arm-side run (in)           |    7.8 |   3.3 |
| Spin rate (rpm)             | 2321.2 | 135.2 |
| Velocity (mph)              |   94.7 |   2.3 |
| Whiff rate (%)              |   21.4 |   5.8 |

Quantitative variables (all pitcher-seasons, 2025-2026)

``` r
hand_summary <- fastballs %>%
  count(hand) %>%
  mutate(Proportion = n / sum(n),
         hand = recode(hand, R = "Right-handed", L = "Left-handed")) %>%
  rename(`Throwing hand` = hand, Count = n)

kable(hand_summary, digits = 3, caption = "Categorical variable")
```

| Throwing hand | Count | Proportion |
|:--------------|------:|-----------:|
| Right-handed  |   298 |      0.722 |
| Left-handed   |   115 |      0.278 |

Categorical variable

# 6. Exploratory plots

## Distribution of the response

Linear regression does not require Y itself to be normal (the residuals
are what matter), but a heavily skewed response is an early hint a
transformation might be needed.

``` r
ggplot(fastballs, aes(x = whiff_pct)) +
  geom_histogram(binwidth = 2, fill = "steelblue", color = "white") +
  labs(x = "Four-seam whiff rate (%)", y = "Number of pitcher-seasons",
       title = "Distribution of four-seam whiff rate") +
  theme_minimal()
```

![](fastball_whiff_analysis_files/figure-gfm/whiff-hist-1.png)<!-- -->

## Correlations among the variables

This checks two things: which predictors relate to whiff rate on their
own, and which predictors are strongly related to *each other*
(multicollinearity).

``` r
fastballs %>%
  select(whiff_pct, velo, ivb, run, spin, arm_angle) %>%
  cor() %>%
  round(2) %>%
  kable(caption = "Correlation matrix")
```

|           | whiff_pct | velo |   ivb |   run |  spin | arm_angle |
|:----------|----------:|-----:|------:|------:|------:|----------:|
| whiff_pct |      1.00 | 0.40 |  0.03 |  0.19 |  0.24 |     -0.25 |
| velo      |      0.40 | 1.00 |  0.08 |  0.02 |  0.30 |      0.08 |
| ivb       |      0.03 | 0.08 |  1.00 | -0.36 |  0.21 |      0.67 |
| run       |      0.19 | 0.02 | -0.36 |  1.00 | -0.04 |     -0.68 |
| spin      |      0.24 | 0.30 |  0.21 | -0.04 |  1.00 |     -0.03 |
| arm_angle |     -0.25 | 0.08 |  0.67 | -0.68 | -0.03 |      1.00 |

Correlation matrix

## Whiff rate against each predictor

``` r
fastballs %>%
  select(whiff_pct, velo, ivb, run, spin, arm_angle) %>%
  pivot_longer(-whiff_pct, names_to = "predictor") %>%
  mutate(predictor = recode(predictor,
                            velo = "Velocity (mph)",
                            ivb = "Induced vertical break (in)",
                            run = "Arm-side run (in)",
                            spin = "Spin rate (rpm)",
                            arm_angle = "Arm angle (deg)")) %>%
  ggplot(aes(x = value, y = whiff_pct)) +
  geom_point(alpha = 0.4) +
  geom_smooth(method = "lm", se = FALSE, color = "firebrick") +
  facet_wrap(~ predictor, scales = "free_x") +
  labs(x = NULL, y = "Whiff rate (%)") +
  theme_minimal()
```

![](fastball_whiff_analysis_files/figure-gfm/scatter-grid-1.png)<!-- -->

## Relationships after accounting for velocity

Velocity is the strongest single predictor, so the next question is: if
two fastballs have the same velocity, do the other traits still matter?

A *partial correlation* answers this. For each trait I:

1.  regress whiff rate on velocity and keep the residuals (the part of
    whiff rate velocity does not explain),
2.  regress the trait on velocity and keep the residuals (the part of
    the trait that is not just “throws harder”),
3.  correlate those two sets of residuals.

``` r
partial_cor <- function(trait, controls) {
  whiff_left <- resid(lm(reformulate(controls, "whiff_pct"), data = fastballs))
  trait_left <- resid(lm(reformulate(controls, trait),       data = fastballs))
  cor(whiff_left, trait_left)
}

traits <- c("ivb", "run", "spin", "arm_angle")

raw_cor <- function(trait) cor(fastballs$whiff_pct, fastballs[[trait]])

tibble(
  Trait                      = traits,
  `Raw correlation`          = sapply(traits, raw_cor),
  `Holding velocity`         = sapply(traits, partial_cor, controls = "velo"),
  `Holding velo + arm angle` = sapply(traits, partial_cor,
                                      controls = c("velo", "arm_angle"))
) %>%
  kable(digits = 2,
        caption = "Correlation with whiff rate, raw vs. holding other traits constant")
```

| Trait     | Raw correlation | Holding velocity | Holding velo + arm angle |
|:----------|----------------:|-----------------:|-------------------------:|
| ivb       |            0.03 |             0.00 |                     0.30 |
| run       |            0.19 |             0.20 |                    -0.02 |
| spin      |            0.24 |             0.14 |                     0.13 |
| arm_angle |           -0.25 |            -0.31 |                     0.00 |

Correlation with whiff rate, raw vs. holding other traits constant

The arm-angle column for arm angle itself is zero by construction (you
cannot hold a variable constant and still see its effect).

## Ride and arm angle together

Ride on its own barely relates to whiffs, but ride is strongly tied to
arm angle (high-slot pitchers naturally get more ride). This plot asks
whether ride helps *at a given arm angle*, which is the idea behind the
vertical approach angle research.

``` r
fastballs %>%
  mutate(slot = cut(arm_angle, breaks = quantile(arm_angle, c(0, 1/3, 2/3, 1)),
                    labels = c("Low slot", "Middle slot", "High slot"),
                    include.lowest = TRUE)) %>%
  ggplot(aes(x = ivb, y = whiff_pct)) +
  geom_point(alpha = 0.4) +
  geom_smooth(method = "lm", se = FALSE, color = "firebrick") +
  facet_wrap(~ slot) +
  labs(x = "Induced vertical break (in)", y = "Whiff rate (%)",
       title = "Ride vs. whiff rate within arm-slot groups") +
  theme_minimal()
```

![](fastball_whiff_analysis_files/figure-gfm/ivb-armangle-1.png)<!-- -->

# 7. Contact quality (for the discussion section)

Do fastballs that miss bats also avoid hard contact? This is one number
for the discussion, not part of the model.

``` r
cor(fastballs$whiff_pct, fastballs$hard_hit_pct)
```

    ## [1] -0.2137581

``` r
cor(fastballs$whiff_pct, fastballs$xwoba)
```

    ## [1] -0.63032

# 8. Train / test split

The model is built on 2025 only and checked on 2026. Because every
pitcher appears once in 2025, the observations used to fit the model are
independent. Some pitchers do appear in both seasons, so Section 14
checks the test results separately for returning and brand-new pitchers.

``` r
train <- fastballs %>% filter(year == 2025)
test  <- fastballs %>% filter(year == 2026)

nrow(train)
```

    ## [1] 208

``` r
nrow(test)
```

    ## [1] 205

## Centering the continuous predictors

I subtract the **2025 average** from velocity, ride, and arm angle. This
does not change the slopes, but it does two useful things:

- The intercept becomes meaningful: the predicted whiff rate for a
  right-hander with an average fastball (instead of a 0 mph, 0 inch
  pitch).
- It reduces the built-in correlation between a variable and its own
  interaction term, which matters in Section 11.

The test set is centered with the **training** means, so 2026 data never
influence how the model is built.

``` r
velo_mean <- mean(train$velo)
ivb_mean  <- mean(train$ivb)
arm_mean  <- mean(train$arm_angle)

c(velo = velo_mean, ivb = ivb_mean, arm_angle = arm_mean)
```

    ##      velo       ivb arm_angle 
    ##  94.58750  16.07019  40.02452

``` r
add_centered <- function(df) {
  df %>% mutate(velo_c = velo - velo_mean,
                ivb_c  = ivb - ivb_mean,
                arm_c  = arm_angle - arm_mean)
}

train <- add_centered(train)
test  <- add_centered(test)
```

# 9. Full model

Start with every candidate predictor: velocity, ride, arm-side run,
spin, arm angle, and throwing hand.

``` r
full_model <- lm(whiff_pct ~ velo_c + ivb_c + run + spin + arm_c + hand,
                 data = train)
summary(full_model)
```

    ## 
    ## Call:
    ## lm(formula = whiff_pct ~ velo_c + ivb_c + run + spin + arm_c + 
    ##     hand, data = train)
    ## 
    ## Residuals:
    ##      Min       1Q   Median       3Q      Max 
    ## -11.6870  -3.3858  -0.2542   2.9328  13.2049 
    ## 
    ## Coefficients:
    ##              Estimate Std. Error t value Pr(>|t|)    
    ## (Intercept) 13.513233   7.046703   1.918  0.05657 .  
    ## velo_c       1.125701   0.170996   6.583 3.93e-10 ***
    ## ivb_c        0.966386   0.216854   4.456 1.38e-05 ***
    ## run         -0.135056   0.138620  -0.974  0.33109    
    ## spin         0.003496   0.002889   1.210  0.22778    
    ## arm_c       -0.335042   0.053417  -6.272 2.14e-09 ***
    ## handL        2.809522   0.842054   3.337  0.00101 ** 
    ## ---
    ## Signif. codes:  0 '***' 0.001 '**' 0.01 '*' 0.05 '.' 0.1 ' ' 1
    ## 
    ## Residual standard error: 4.824 on 201 degrees of freedom
    ## Multiple R-squared:  0.356,  Adjusted R-squared:  0.3368 
    ## F-statistic: 18.52 on 6 and 201 DF,  p-value: < 2.2e-16

## Multicollinearity

A VIF above about 5 (or 10, depending on the textbook) means a predictor
is so correlated with the others that its coefficient is unstable. Arm
angle, ride, and run are related, so this is worth checking.

``` r
vif(full_model)
```

    ##   velo_c    ivb_c      run     spin    arm_c     hand 
    ## 1.387569 2.171029 1.997117 1.343251 3.306978 1.274440

All VIFs are well under 5, so multicollinearity is not a problem.

# 10. Checking the response scale

Before choosing variables, I check whether whiff rate should be
transformed. Two checks on the full model’s residuals:

- **Shapiro-Wilk test:** a small p-value means the residuals are not
  normally distributed.
- **Box-Cox:** estimates the power transformation of Y that makes the
  residuals most normal. A power of 1 means “no transformation,” 0.5
  means square root, and 0 means log.

``` r
shapiro.test(resid(full_model))
```

    ## 
    ##  Shapiro-Wilk normality test
    ## 
    ## data:  resid(full_model)
    ## W = 0.98075, p-value = 0.006024

``` r
boxcox_result <- powerTransform(full_model)
summary(boxcox_result)
```

    ## bcPower Transformation to Normality 
    ##    Est Power Rounded Pwr Wald Lwr Bnd Wald Upr Bnd
    ## Y1    0.4254         0.5       0.0754       0.7753
    ## 
    ## Likelihood ratio test that transformation parameter is equal to 0
    ##  (log transformation)
    ##                            LRT df     pval
    ## LR test, lambda = (0) 5.919628  1 0.014973
    ## 
    ## Likelihood ratio test that no transformation is needed
    ##                            LRT df      pval
    ## LR test, lambda = (1) 9.797697  1 0.0017473

The residuals fail the normality test, and the Box-Cox confidence
interval does not include 1 (no transformation) but does include 0.5. So
I model the **square root of whiff rate**. Rates and proportions are
often right-skewed like this, and a square root is a standard fix.

``` r
sqrt_full_model <- lm(sqrt(whiff_pct) ~ velo_c + ivb_c + run + spin +
                        arm_c + hand, data = train)

par(mfrow = c(1, 2))
qqnorm(resid(full_model), main = "Original scale")
qqline(resid(full_model))
qqnorm(resid(sqrt_full_model), main = "Square-root scale")
qqline(resid(sqrt_full_model))
```

![](fastball_whiff_analysis_files/figure-gfm/qq-compare-1.png)<!-- -->

``` r
par(mfrow = c(1, 1))

shapiro.test(resid(sqrt_full_model))
```

    ## 
    ##  Shapiro-Wilk normality test
    ## 
    ## data:  resid(sqrt_full_model)
    ## W = 0.99302, p-value = 0.4314

On the square-root scale the residuals pass the normality test.

# 11. Variable selection

``` r
summary(sqrt_full_model)
```

    ## 
    ## Call:
    ## lm(formula = sqrt(whiff_pct) ~ velo_c + ivb_c + run + spin + 
    ##     arm_c + hand, data = train)
    ## 
    ## Residuals:
    ##     Min      1Q  Median      3Q     Max 
    ## -1.3902 -0.3705 -0.0003  0.3246  1.2986 
    ## 
    ## Coefficients:
    ##               Estimate Std. Error t value Pr(>|t|)    
    ## (Intercept)  3.6379179  0.7589710   4.793 3.19e-06 ***
    ## velo_c       0.1215693  0.0184173   6.601 3.56e-10 ***
    ## ivb_c        0.1098583  0.0233564   4.704 4.75e-06 ***
    ## run         -0.0143126  0.0149302  -0.959 0.338895    
    ## spin         0.0004152  0.0003112   1.334 0.183648    
    ## arm_c       -0.0369522  0.0057534  -6.423 9.48e-10 ***
    ## handL        0.3095601  0.0906941   3.413 0.000776 ***
    ## ---
    ## Signif. codes:  0 '***' 0.001 '**' 0.01 '*' 0.05 '.' 0.1 ' ' 1
    ## 
    ## Residual standard error: 0.5196 on 201 degrees of freedom
    ## Multiple R-squared:  0.3659, Adjusted R-squared:  0.347 
    ## F-statistic: 19.33 on 6 and 201 DF,  p-value: < 2.2e-16

Arm-side run and spin rate are not significant once the other variables
are in the model. Run’s raw relationship with whiffs came from arm angle
(low-slot pitchers get more run), and spin’s came mostly from velocity
(harder throwers spin it more). A **partial F-test** checks whether the
two can be dropped *together*:

- H0: the coefficients on run and spin are both 0
- Ha: at least one is not 0

``` r
reduced_model <- lm(sqrt(whiff_pct) ~ velo_c + ivb_c + arm_c + hand,
                    data = train)

anova(reduced_model, sqrt_full_model)
```

    ## Analysis of Variance Table
    ## 
    ## Model 1: sqrt(whiff_pct) ~ velo_c + ivb_c + arm_c + hand
    ## Model 2: sqrt(whiff_pct) ~ velo_c + ivb_c + run + spin + arm_c + hand
    ##   Res.Df    RSS Df Sum of Sq      F Pr(>F)
    ## 1    203 55.155                           
    ## 2    201 54.261  2   0.89378 1.6554 0.1936

The p-value is large, so I fail to reject H0 and drop run and spin.

*Note:* backward selection by AIC (`step(sqrt_full_model)`) keeps spin,
but spin is not significant (p around 0.18), and the simpler model
predicts 2026 just as well (Section 14), so I go with the smaller model.

## Interactions

Each interaction has a baseball reason to test:

- **Velocity x ride:** does extra ride help more on slower fastballs?
- **Ride x arm angle:** does ride matter more or less depending on arm
  slot? (This is the pattern in the arm-slot plot in Section 6.)
- **Velocity x arm angle:** does velocity matter more from certain
  slots?
- **Ride x hand:** does ride work differently for lefties?

Each is added to the reduced model one at a time and tested with a
partial F-test.

``` r
interaction_terms <- c("velo_c:ivb_c", "ivb_c:arm_c",
                       "velo_c:arm_c", "ivb_c:hand")

interaction_tests <- map_dfr(interaction_terms, function(term) {
  bigger_model <- update(reduced_model, as.formula(paste(". ~ . +", term)))
  test_result  <- anova(reduced_model, bigger_model)
  tibble(Interaction = term,
         F           = test_result$F[2],
         `p-value`   = test_result$`Pr(>F)`[2])
})

kable(interaction_tests, digits = 3, caption = "Partial F-tests for interactions")
```

| Interaction  |     F | p-value |
|:-------------|------:|--------:|
| velo_c:ivb_c | 2.520 |   0.114 |
| ivb_c:arm_c  | 2.485 |   0.116 |
| velo_c:arm_c | 0.000 |   0.992 |
| ivb_c:hand   | 0.452 |   0.502 |

Partial F-tests for interactions

None of the interactions is significant at the 0.05 level, so the final
model has main effects only. In baseball terms: velocity, ride, and arm
angle each add to whiff rate on their own, and the benefit of one does
not clearly depend on the others.

# 12. Final model

$$
\sqrt{\text{Whiff\%}} = \beta_0 + \beta_1(\text{Velo} - \overline{\text{Velo}})
+ \beta_2(\text{IVB} - \overline{\text{IVB}})
+ \beta_3(\text{ArmAngle} - \overline{\text{ArmAngle}})
+ \beta_4 \, \text{Lefty} + \varepsilon
$$

``` r
final_model <- reduced_model
summary(final_model)
```

    ## 
    ## Call:
    ## lm(formula = sqrt(whiff_pct) ~ velo_c + ivb_c + arm_c + hand, 
    ##     data = train)
    ## 
    ## Residuals:
    ##      Min       1Q   Median       3Q      Max 
    ## -1.29734 -0.34965 -0.01438  0.34783  1.30492 
    ## 
    ## Coefficients:
    ##              Estimate Std. Error t value Pr(>|t|)    
    ## (Intercept)  4.504967   0.043846 102.746  < 2e-16 ***
    ## velo_c       0.126226   0.017358   7.272 7.53e-12 ***
    ## ivb_c        0.117624   0.021994   5.348 2.39e-07 ***
    ## arm_c       -0.035191   0.004395  -8.007 8.97e-14 ***
    ## handL        0.276874   0.089021   3.110  0.00214 ** 
    ## ---
    ## Signif. codes:  0 '***' 0.001 '**' 0.01 '*' 0.05 '.' 0.1 ' ' 1
    ## 
    ## Residual standard error: 0.5212 on 203 degrees of freedom
    ## Multiple R-squared:  0.3554, Adjusted R-squared:  0.3427 
    ## F-statistic: 27.99 on 4 and 203 DF,  p-value: < 2.2e-16

``` r
confint(final_model)
```

    ##                   2.5 %      97.5 %
    ## (Intercept)  4.41851528  4.59141810
    ## velo_c       0.09200126  0.16045069
    ## ivb_c        0.07425707  0.16099100
    ## arm_c       -0.04385653 -0.02652505
    ## handL        0.10134894  0.45239927

## Table 2: Parameter estimates

``` r
final_table <- summary(final_model)$coefficients %>%
  as.data.frame() %>%
  rownames_to_column("Term") %>%
  mutate(Term = recode(Term,
                       `(Intercept)` = "Intercept",
                       velo_c        = "Velocity (mph, centered)",
                       ivb_c         = "Induced vertical break (in, centered)",
                       arm_c         = "Arm angle (deg, centered)",
                       handL         = "Left-handed")) %>%
  rename(Estimate = Estimate, SE = `Std. Error`, t = `t value`,
         `p-value` = `Pr(>|t|)`)

kable(final_table, digits = 4,
      caption = "Final model for the square root of four-seam whiff rate (2025)")
```

| Term                                  | Estimate |     SE |        t | p-value |
|:--------------------------------------|---------:|-------:|---------:|--------:|
| Intercept                             |   4.5050 | 0.0438 | 102.7459 |  0.0000 |
| Velocity (mph, centered)              |   0.1262 | 0.0174 |   7.2720 |  0.0000 |
| Induced vertical break (in, centered) |   0.1176 | 0.0220 |   5.3479 |  0.0000 |
| Arm angle (deg, centered)             |  -0.0352 | 0.0044 |  -8.0070 |  0.0000 |
| Left-handed                           |   0.2769 | 0.0890 |   3.1102 |  0.0021 |

Final model for the square root of four-seam whiff rate (2025)

``` r
# Overall fit
c(R2 = summary(final_model)$r.squared,
  adj_R2 = summary(final_model)$adj.r.squared)
```

    ##        R2    adj_R2 
    ## 0.3554353 0.3427345

## What the coefficients mean in whiff-rate points

Square-root coefficients are hard to read directly, so I convert them
back. Starting from an average right-handed fastball, I change one trait
at a time and see how much the predicted whiff rate moves. Arm angle is
shown for a 10-degree change since 1 degree is tiny.

``` r
average_righty <- tibble(velo_c = 0, ivb_c = 0, arm_c = 0,
                         hand = factor("R", levels = c("R", "L")))

# predict() gives the square root, so square it to get back to whiff %
predict_whiff <- function(new_pitch) predict(final_model, new_pitch)^2

baseline <- predict_whiff(average_righty)

tibble(
  Change = c("Baseline (average righty)", "+1 mph velocity",
             "+1 inch of ride", "10 degrees lower arm angle",
             "Left-handed instead"),
  `Predicted whiff %` = c(
    baseline,
    predict_whiff(mutate(average_righty, velo_c = 1)),
    predict_whiff(mutate(average_righty, ivb_c = 1)),
    predict_whiff(mutate(average_righty, arm_c = -10)),
    predict_whiff(mutate(average_righty,
                         hand = factor("L", levels = c("R", "L"))))
  )
) %>%
  mutate(`Change from baseline` = `Predicted whiff %` - baseline) %>%
  kable(digits = 2, caption = "Effects on the original whiff-rate scale")
```

| Change                     | Predicted whiff % | Change from baseline |
|:---------------------------|------------------:|---------------------:|
| Baseline (average righty)  |             20.29 |                 0.00 |
| +1 mph velocity            |             21.45 |                 1.15 |
| +1 inch of ride            |             21.37 |                 1.07 |
| 10 degrees lower arm angle |             23.59 |                 3.29 |
| Left-handed instead        |             22.87 |                 2.57 |

Effects on the original whiff-rate scale

# 13. Residual diagnostics

These plots stay in this code file; the paper only describes them.

``` r
par(mfrow = c(2, 2))
plot(final_model)
```

![](fastball_whiff_analysis_files/figure-gfm/diagnostics-1.png)<!-- -->

``` r
par(mfrow = c(1, 1))
```

What each plot checks:

- **Residuals vs Fitted:** no curve (linearity holds) and an even band
  (constant variance).
- **Normal Q-Q:** points close to the line (normal residuals).
- **Scale-Location:** a flat trend (constant variance).
- **Residuals vs Leverage:** no point beyond the Cook’s distance lines
  (no single pitcher drives the results).

Formal tests to back up the plots:

``` r
shapiro.test(resid(final_model))  # normality
```

    ## 
    ##  Shapiro-Wilk normality test
    ## 
    ## data:  resid(final_model)
    ## W = 0.9921, p-value = 0.3237

``` r
ncvTest(final_model)               # constant variance (large p = good)
```

    ## Non-constant Variance Score Test 
    ## Variance formula: ~ fitted.values 
    ## Chisquare = 2.114095, Df = 1, p = 0.14595

``` r
# Most influential pitchers. A common rule of thumb flags Cook's D > 4/n;
# values near 1 would be a real problem.
train %>%
  mutate(cooks_d = cooks.distance(final_model)) %>%
  arrange(desc(cooks_d)) %>%
  select(pitcher, whiff_pct, velo, ivb, arm_angle, hand, cooks_d) %>%
  head(5) %>%
  kable(digits = 3, caption = "Five most influential pitcher-seasons")
```

| pitcher          | whiff_pct | velo |  ivb | arm_angle | hand | cooks_d |
|:-----------------|----------:|-----:|-----:|----------:|:-----|--------:|
| Gray, Sonny      |      19.1 | 91.7 | 10.5 |      47.6 | R    |   0.121 |
| Suter, Brent     |      18.3 | 87.3 | 14.1 |      51.0 | L    |   0.074 |
| Pallante, Andre  |      14.1 | 94.5 |  9.9 |      57.9 | R    |   0.059 |
| Chivilli, Angel  |      11.0 | 97.1 |  9.5 |      34.5 | R    |   0.054 |
| Kershaw, Clayton |       7.0 | 89.0 | 17.5 |      55.7 | L    |   0.041 |

Five most influential pitcher-seasons

``` r
4 / nrow(train)
```

    ## [1] 0.01923077

No pitcher comes anywhere near a Cook’s distance of 1. As a sensitivity
check, refitting without the most influential pitcher barely changes the
coefficients:

``` r
most_influential <- which.max(cooks.distance(final_model))
without_top <- lm(formula(final_model), data = train[-most_influential, ])

round(cbind(with_all = coef(final_model), without_top = coef(without_top)), 4)
```

    ##             with_all without_top
    ## (Intercept)   4.5050      4.4932
    ## velo_c        0.1262      0.1311
    ## ivb_c         0.1176      0.1326
    ## arm_c        -0.0352     -0.0377
    ## handL         0.2769      0.2971

# 14. Testing on 2026

The real check: does a model built only on 2025 fastballs predict 2026
whiff rates?

- **RMSE** (root mean squared error): the typical prediction miss, in
  whiff-rate points.
- **Baseline:** guessing the 2025 average for everyone. The model should
  beat this.

``` r
test <- test %>%
  mutate(predicted = predict(final_model, test)^2,  # back to whiff %
         returning = player_id %in% train$player_id)

rmse <- function(actual, predicted) sqrt(mean((actual - predicted)^2))

tibble(
  Measure = c("Model RMSE on 2026", "Baseline RMSE (guess the 2025 mean)",
              "R-squared on 2026 (squared correlation)"),
  Value = c(rmse(test$whiff_pct, test$predicted),
            rmse(test$whiff_pct, mean(train$whiff_pct)),
            cor(test$whiff_pct, test$predicted)^2)
) %>%
  kable(digits = 3, caption = "Out-of-sample performance")
```

| Measure                                 | Value |
|:----------------------------------------|------:|
| Model RMSE on 2026                      | 4.631 |
| Baseline RMSE (guess the 2025 mean)     | 5.664 |
| R-squared on 2026 (squared correlation) | 0.333 |

Out-of-sample performance

## Returning vs. new pitchers

If the model only worked because returning pitchers look the same both
years, it would do much worse on pitchers it has never seen.

``` r
test %>%
  group_by(Pitchers = if_else(returning, "Also in 2025", "New in 2026")) %>%
  summarise(n = n(),
            RMSE = rmse(whiff_pct, predicted),
            Correlation = cor(whiff_pct, predicted)) %>%
  kable(digits = 3,
        caption = "2026 accuracy by whether the pitcher was in the training data")
```

| Pitchers     |   n |  RMSE | Correlation |
|:-------------|----:|------:|------------:|
| Also in 2025 | 119 | 4.587 |       0.612 |
| New in 2026  |  86 | 4.691 |       0.534 |

2026 accuracy by whether the pitcher was in the training data

## Figure: predicted vs. actual whiff rate (2026)

Points on the dashed line are perfect predictions. This is saved as a
PNG so it can be inserted into the paper.

``` r
test <- test %>%
  mutate(group = if_else(returning, "Also in 2025", "New in 2026"))

pred_plot <- ggplot(test, aes(x = predicted, y = whiff_pct, color = group)) +
  geom_abline(slope = 1, intercept = 0, linetype = "dashed") +
  geom_point(alpha = 0.7) +
  scale_color_manual(values = c("Also in 2025" = "steelblue",
                                "New in 2026" = "darkorange")) +
  coord_equal(xlim = c(5, 42), ylim = c(5, 42)) +
  labs(x = "Predicted whiff rate (%)", y = "Actual whiff rate (%)",
       color = NULL,
       title = "2026 four-seam whiff rate: predicted vs. actual") +
  theme_minimal() +
  theme(legend.position = "bottom")

pred_plot
```

![](fastball_whiff_analysis_files/figure-gfm/pred-vs-actual-1.png)<!-- -->

``` r
ggsave("../figures/fig_pred_vs_actual.png", pred_plot, width = 6, height = 6, dpi = 300, bg = "white")
```

## Figure: ride vs. whiff rate by arm slot

The exploratory plot from Section 6, saved for the paper. It shows the
main story: ride only looks useful once you account for arm slot.

``` r
slot_plot <- fastballs %>%
  mutate(slot = cut(arm_angle, breaks = quantile(arm_angle, c(0, 1/3, 2/3, 1)),
                    labels = c("Low slot", "Middle slot", "High slot"),
                    include.lowest = TRUE)) %>%
  ggplot(aes(x = ivb, y = whiff_pct)) +
  geom_point(alpha = 0.4) +
  geom_smooth(method = "lm", se = FALSE, color = "firebrick") +
  facet_wrap(~ slot) +
  labs(x = "Induced vertical break (in)", y = "Whiff rate (%)") +
  theme_minimal()

ggsave("../figures/fig_ride_by_slot.png", slot_plot, width = 7, height = 3.2, dpi = 300, bg = "white")
```

# Session info

The R and package versions used to produce these results.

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
