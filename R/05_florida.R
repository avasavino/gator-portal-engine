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

# --- Every back's blended percentiles + Florida Fit  --------------
source("R/fit.R")

PCT_COLS <- c("pct_epa", "pct_success", "pct_explosive", "pct_receiving",
              "pct_short_yds", "pct_touch")

metrics <- read_parquet("data/player_metrics.parquet")

# Every back with a carry this season: his team and carries this season
backs_now <- metrics |>
    filter(season == SEASON_NOW) |>
    group_by(rush_player_id) |>
    slice_max(carries, n = 1, with_ties = FALSE) |>
    ungroup() |>
    select(rush_player_id, rusher_player_name, team = pos_team, carries_now = carries)

# Blend each back's percentiles: this season 60%, last season 40% (any school)
backs <- metrics |>
    filter(season %in% c(SEASON_BEFORE, SEASON_NOW)) |>
    semi_join(backs_now, by = "rush_player_id") |>
    group_by(rush_player_id, season) |>
    slice_max(carries, n = 1, with_ties = FALSE) |>
    ungroup() |>
    mutate(w = if_else(season == SEASON_NOW, WEIGHT_NOW, 1 - WEIGHT_NOW)) |>
    group_by(rush_player_id) |>
    summarise(across(all_of(PCT_COLS), ~ sum(.x * w) / sum(w)), .groups = "drop") |>
    left_join(backs_now, by = "rush_player_id")

# Florida Fit for every back
backs$florida_fit <- fit_score(backs, uf_needs)

# Florida's depth chart: Florida's backs, most carries first
uf_roster <- backs |>
    filter(team == TEAM) |>
    arrange(desc(carries_now)) |>
    mutate(depth = row_number(), starter = depth == 1)

print(uf_roster |> select(depth, rusher_player_name, carries_now, florida_fit))
print(backs |>
          filter(carries_now >= 50) |>
          arrange(desc(florida_fit)) |>
          select(rusher_player_name, team, carries_now, florida_fit) |>
          head(10))

write_parquet(uf_roster, "data/uf_roster.parquet")
write_parquet(backs, "data/backs_2026.parquet")