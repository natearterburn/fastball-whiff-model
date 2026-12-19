# 02_build_pitch_features.R
#
# Turns the pitch-by-pitch Statcast files from 01_download_statcast.R into
# one row per pitcher per season, describing their four-seam fastball with
# traits the public leaderboards don't have:
#
#   extension        how far in front of the rubber the ball is released (ft)
#   release_height   how high the ball is released (ft)
#   vaa              vertical approach angle: the angle the pitch crosses the
#                    plate at (degrees; closer to 0 = flatter)
#   height_in_zone   where the pitch crosses relative to the batter's zone
#                    (0 = bottom of zone, 1 = top of zone)
#   high_pct         share of four-seamers thrown in the top third of the
#                    zone or above
#
# It also counts swings and whiffs from the pitches themselves, as a check
# that this data matches the leaderboard whiff rates used in the class
# version.
#
# Output: data/processed/ff_pitch_features.csv (small, so it IS committed
# to GitHub, letting others rerun the analysis without the big download).
#
# Run from the project root after 01_download_statcast.R has finished.

library(dplyr)
library(purrr)
library(readr)

# ---- 1. Load every saved chunk ----------------------------------------------

chunk_files <- list.files(file.path("data", "raw"), pattern = "\\.rds$",
                          recursive = TRUE, full.names = TRUE)

pitches <- map_dfr(chunk_files, readRDS)

# ---- 2. Keep regular-season four-seam fastballs ------------------------------

four_seamers <- pitches %>%
  filter(game_type == "R", pitch_type == "FF") %>%
  mutate(year = as.integer(format(as.Date(game_date), "%Y")))

# ---- 3. Vertical approach angle for each pitch -------------------------------
#
# Statcast describes each pitch's flight with its velocity (vy0, vz0) and
# acceleration (ay, az) measured 50 ft from home plate. Standard physics
# gives the vertical and forward speed when the ball reaches the front of
# the plate (17/12 ft from the back tip), and the angle between them is the
# approach angle. A flatter pitch (closer to 0) tends to look like it rises.

plate_y <- 17 / 12

four_seamers <- four_seamers %>%
  mutate(
    vy_plate = -sqrt(vy0^2 - 2 * ay * (50 - plate_y)),  # forward speed at plate
    t_plate  = (vy_plate - vy0) / ay,                    # time to reach plate
    vz_plate = vz0 + az * t_plate,                       # vertical speed at plate
    vaa      = -atan(vz_plate / vy_plate) * 180 / pi
  )

# ---- 4. Location relative to the batter's strike zone ------------------------
#
# Zones differ by batter height, so height is scaled to each batter's zone:
# 0 = bottom of the zone, 1 = top. "High" = the top third of the zone or above.

four_seamers <- four_seamers %>%
  mutate(
    height_in_zone = (plate_z - sz_bot) / (sz_top - sz_bot),
    is_high        = height_in_zone >= 2 / 3
  )

# ---- 5. Swings and whiffs (to check against the leaderboard) ----------------

swing_types <- c("swinging_strike", "swinging_strike_blocked", "foul",
                 "foul_tip", "hit_into_play", "foul_bunt", "missed_bunt",
                 "bunt_foul_tip")
whiff_types <- c("swinging_strike", "swinging_strike_blocked", "missed_bunt")

four_seamers <- four_seamers %>%
  mutate(swing = description %in% swing_types,
         whiff = description %in% whiff_types)

# ---- 6. One row per pitcher per season ---------------------------------------

features <- four_seamers %>%
  group_by(player_id = pitcher, year) %>%
  summarise(
    n_four_seamers  = n(),
    extension       = mean(release_extension, na.rm = TRUE),
    release_height  = mean(release_pos_z, na.rm = TRUE),
    vaa             = mean(vaa, na.rm = TRUE),
    height_in_zone  = mean(height_in_zone, na.rm = TRUE),
    high_pct        = 100 * mean(is_high, na.rm = TRUE),
    pitch_whiff_pct = 100 * sum(whiff) / sum(swing),
    .groups = "drop"
  )

dir.create(file.path("data", "processed"), showWarnings = FALSE)
write_csv(features, file.path("data", "processed", "ff_pitch_features.csv"))

message("Saved features for ", nrow(features), " pitcher-seasons (",
        sum(features$year == 2025), " in 2025, ",
        sum(features$year == 2026), " in 2026).")
