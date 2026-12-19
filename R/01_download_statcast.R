# 01_download_statcast.R
#
# Downloads every pitch thrown in the 2025 and 2026 MLB seasons from
# Baseball Savant, using the baseballr package.
#
# Why chunks: Savant returns at most about 25,000 rows per request, and a
# single day has about 4,000-5,000 pitches. So each request covers 4 days
# (about 17,000 rows), and each chunk is saved to its own file as soon as
# it downloads.
#
# Why that helps: if the download stops partway (internet drops, laptop
# sleeps), just run this script again. Chunks already on disk are skipped,
# so it picks up where it left off.
#
# Output: data/raw/statcast_<year>/<start date>.rds, one file per chunk.
# data/raw/ is in .gitignore: the data is too big for GitHub, but anyone
# can recreate it by running this script.
#
# Run from the project root (open fastball-whiff-model.Rproj first).
# Expect roughly 30-60 minutes for both seasons.

library(baseballr)
library(dplyr)

# Date ranges wide enough to cover each regular season. Spring training and
# postseason games inside these windows are removed later using game_type.
seasons <- list(
  "2025" = c("2025-03-15", "2025-10-01"),
  "2026" = c("2026-03-15", "2026-10-01")
)

days_per_chunk <- 4

# Only the columns later steps use, to keep the files small.
keep_cols <- c(
  "game_date", "game_type", "game_pk", "pitcher", "player_name", "p_throws",
  "batter", "stand", "pitch_type", "release_speed", "release_spin_rate",
  "release_pos_x", "release_pos_z", "release_extension", "pfx_x", "pfx_z",
  "plate_x", "plate_z", "sz_top", "sz_bot", "zone",
  "vx0", "vy0", "vz0", "ax", "ay", "az",
  "description", "balls", "strikes"
)

# Download one chunk, trying up to 3 times if the request fails.
download_chunk <- function(start, end) {
  for (attempt in 1:3) {
    result <- tryCatch(
      statcast_search(start_date = start, end_date = end,
                      player_type = "pitcher"),
      error = function(e) {
        message("  Attempt ", attempt, " failed: ", conditionMessage(e))
        NULL
      }
    )
    if (!is.null(result)) return(result)
    Sys.sleep(10)  # wait before retrying
  }
  NULL
}

for (year in names(seasons)) {
  out_dir <- file.path("data", "raw", paste0("statcast_", year))
  dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)

  starts <- seq(as.Date(seasons[[year]][1]), as.Date(seasons[[year]][2]),
                by = days_per_chunk)

  for (i in seq_along(starts)) {
    start <- starts[i]
    end   <- min(start + days_per_chunk - 1, as.Date(seasons[[year]][2]))
    out_file <- file.path(out_dir, paste0(start, ".rds"))

    if (file.exists(out_file)) next  # already downloaded

    message(year, ": chunk ", i, " of ", length(starts), " (", start, " to ", end, ")")
    chunk <- download_chunk(as.character(start), as.character(end))

    if (is.null(chunk)) {
      message("  Skipped after 3 failed attempts. Rerun the script later to retry.")
      next
    }

    # A chunk that hits the cap may be missing pitches.
    if (nrow(chunk) >= 24000) {
      warning("Chunk starting ", start, " returned ", nrow(chunk),
              " rows and may be cut off. Lower days_per_chunk and rerun.")
    }

    chunk <- chunk %>% select(any_of(keep_cols))
    saveRDS(chunk, out_file)
    message("  Saved ", nrow(chunk), " pitches")

    Sys.sleep(2)  # be polite to the Savant server
  }
}

message("Done. Rerun this script if any chunks were skipped.")
