# 03_build_swing_data.R
#
# Builds a pitch-level dataset of every SWING at a regular-season four-seam
# fastball in 2025 and 2026, for the Part 3 logistic regression:
# does a pitch's ride raise the chance of a whiff more when it's thrown high?
#
# Each row is one swing, with the outcome (whiff = 1, contact = 0) and that
# pitch's own traits: velocity, ride, location, extension, approach angle,
# and the count.
#
# Output: data/processed/ff_swings.csv.gz (compressed, a few MB, so it IS
# committed to GitHub). readr reads .csv.gz files directly.
#
# Run from the project root after 01_download_statcast.R has finished.

library(dplyr)
library(purrr)
library(readr)

# ---- 1. Load every saved chunk ----------------------------------------------

chunk_files <- list.files(file.path("data", "raw"), pattern = "\\.rds$",
                          recursive = TRUE, full.names = TRUE)

pitches <- map_dfr(chunk_files, readRDS)

# ---- 2. Regular-season four-seamers that were swung at ----------------------

swing_types <- c("swinging_strike", "swinging_strike_blocked", "foul",
                 "foul_tip", "hit_into_play")
whiff_types <- c("swinging_strike", "swinging_strike_blocked")

# Bunts are left out: a bunt attempt isn't a real swing.
swings <- pitches %>%
  filter(game_type == "R", pitch_type == "FF", description %in% swing_types)

# ---- 3. Pitch-level variables ------------------------------------------------

plate_y <- 17 / 12  # front of home plate, in feet from the back tip

swings <- swings %>%
  mutate(
    year  = as.integer(format(as.Date(game_date), "%Y")),
    whiff = as.integer(description %in% whiff_types),

    # Statcast's pfx_z is vertical movement with gravity removed, in feet,
    # so multiplying by 12 gives induced vertical break ("ride") in inches.
    ivb = pfx_z * 12,

    # Height relative to the batter's own zone: 0 = bottom, 1 = top.
    height_in_zone = (plate_z - sz_bot) / (sz_top - sz_bot),

    # Vertical approach angle (same calculation as 02_build_pitch_features.R).
    vy_plate = -sqrt(vy0^2 - 2 * ay * (50 - plate_y)),
    t_plate  = (vy_plate - vy0) / ay,
    vz_plate = vz0 + az * t_plate,
    vaa      = -atan(vz_plate / vy_plate) * 180 / pi
  ) %>%
  transmute(
    year, game_date, player_id = pitcher, batter, p_throws, stand,
    balls, strikes, whiff,
    velo = release_speed, ivb, extension = release_extension,
    release_height = release_pos_z, plate_x, plate_z, height_in_zone, vaa
  ) %>%
  filter(if_all(c(velo, ivb, plate_z, height_in_zone, vaa), ~ !is.na(.x)))

# ---- 4. Save -----------------------------------------------------------------

dir.create(file.path("data", "processed"), showWarnings = FALSE)
write_csv(swings, file.path("data", "processed", "ff_swings.csv.gz"))

message("Saved ", nrow(swings), " swings at four-seamers (",
        sum(swings$year == 2025), " in 2025, ",
        sum(swings$year == 2026), " in 2026). Overall whiff rate: ",
        round(100 * mean(swings$whiff), 1), "%.")
