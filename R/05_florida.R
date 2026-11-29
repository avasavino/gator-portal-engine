# Florida's needs: where is the run game weak? 
# Reads: data/player_metrics.parquet
# Writes: data/uf_needs.json

library(dplyr)
library(arrow)
library(jsonlite)

TEAM    <- "Florida"
WEIGHT_NOW  <- 0.6
SEASON_NOW  <- 2026
SEASON_BEFORE <- 2025

# Every FBS team's running backs as a group, one row per team per season 
team_rb <- read_parquet("data/player_metrics.parquet") |>
    filter(season %in% c(SEASON_BEFORE, SEASON_NOW)) |>
    group_by(pos_team, season) |>
    summarise(
        success     = sum(ridge_success * carries) / sum(carries),     # opponent-adjusted
        explosive   = sum(ridge_explosive * carries) / sum(carries),   # opponent-adjusted
        short_yds   = sum(sy_success * sy_carries, na.rm = TRUE) / sum(sy_carries),
        receiving   = sum(rec_epa, na.rm = TRUE) / sum(catches, na.rm = TRUE),
        .groups = "drop"
    )

# Rank every team within each season (0-100). Higher = better at that skill 
team_pct <- team_rb |>
    group_by(season) |>
    mutate(across(c(success, explosive, short_yds, receiving),
                  ~ percent_rank(.x) * 100)) |>
    ungroup()

# Florida's percentiles: blend this season and last season
uf <- team_pct |>
    filter(pos_team == TEAM) |>
    mutate( w = if_else(season == SEASON_NOW, WEIGHT_NOW, 1 - WEIGHT_NOW)) |>
    summarise(across(c(success, explosive, short_yds, receiving), 
                    ~ sum(.x * w)))

# Need = 100 - percentile; then scale so the needs add up to 1 
uf_needs <- tibble(
    skill   = names(uf), 
    uf_pct  = as.numeric(uf[1, ]), 
    need    = 100 - uf_pct, 
    weight  = need / sum(need)
) |> 
    arrange(desc(weight))

print(uf_needs)
write_json(uf_needs, "data/uf_needs.json", pretty = TRUE)