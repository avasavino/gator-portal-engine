# Build TTS: learn what predicts a back's production after he transfers 
# Reads: data/transfers.parquet, data/player_metrics.parquet
# Writes: model, data/tts_2026.parquet, backtest results (later this week)

library(dplyr) 
library(arrow) 

#"worked out" is only judged for backs with 50+ carries at new school 
MIN_CARRIES_AFTER <- 50

metrics <- read_parquet("data/player_metrics.parquet")

# FBS teams each season
fbs <- lapply(2021:2026, function(y) {
    read_parquet(paste0("cache/fbs_teams_", y, ".parquet")) |> mutate(season = y)
}) |>
    bind_rows() |>
    select(destination = school, season)

# What we know before the transfer - his last season at the old school
pre <- metrics |>
    transmute(rush_player_id, origin = pos_team, before_year = season, 
        carries_pre = carries, 
        epa_raw_pre = epa_per_carry, 
        ridge_epa_pre = ridge_epa, 
        ridge_success_pre = ridge_success, 
        ridge_explosive_pre = ridge_explosive, 
        rec_epa_pre = rec_epa_per_catch_shr,
        sy_success_pre = sy_success_shr, 
        fumble_rate_pre = fumble_rate_shr, 
        touch_share_pre = touch_share)

# What happened after - first season at new school
post <- metrics |>
    transmute(rush_player_id, destination = pos_team, season,
            carries_post = carries, 
            ridge_epa_post = ridge_epa)

training <- read_parquet("data/transfers.parquet") |>
    filter(season <= 2025) |>
    select(rush_player_id, player, season, before_year, origin, destination, rating, stars) |>
    semi_join(fbs, by = c("destination", "season")) |>
    inner_join(pre, by = c("rush_player_id", "origin", "before_year")) |>
    left_join(post, by = c("rush_player_id", "destination", "season")) |>
    mutate( 
        carries_post    = coalesce(carries_post, 0L), 
        earned_playing_time     = carries_post >= MIN_CARRIES_AFTER,
        starter_pre     = touch_share_pre > 0.40
    )

# --- Baselines: the simple ways TTS has to beat -------------------------------------------------
# Only backs with a real "after" number (50+ carries at new school) 
judged <- training |> filter(earned_playing_time) 
test_2025 <- judged |> filter(season == 2025) 

# score_predictor(): how well does one number predict the after-transfer result 
# rank_cor = do they put backs in the same order (1 = perfect, 0 = none) 
# top_vs_bottom = how much more EPA/carry the top quarter produced than the bottom quarter 
score_predictor <- function(data, col) {
    data <- data[!is.na(data[[col]]), ]
    data$quarter <- ntile(data[[col]], 4)
    tibble(
        predictor = col, 
        backs = nrow(data), 
        rank_cor = cor(data[[col]], data$ridge_epa_post, method = "spearman"), 
        top_vs_bottom = mean(data$ridge_epa_post[data$quarter == 4]) - 
                        mean(data$ridge_epa_post[data$quarter == 1])

    )
}

baselines <- bind_rows(
    score_predictor(test_2025, "epa_raw_pre"), 
    score_predictor(test_2025, "rating")
)
print(baselines)

# --- Learn TTS weights ---------------------------------------
library(glmnet) 

# The stats TTS gets to look at (all from last season before transfer)
STAT_INPUTS <- c("ridge_epa_pre", "ridge_success_pre", "ridge_explosive_pre", "rec_epa_pre",
                 "sy_success_pre", "fumble_rate_pre", "touch_share_pre", "starter_pre",
                 "log_carries_pre")

model_data <- training |>
    filter(earned_playing_time) |>
    mutate(starter_pre = as.numeric(starter_pre), 
            log_carries_pre = log(carries_pre))

train <- model_data |> filter(season <= 2024) 
test <- model_data |> filter(season == 2025) 

# fit_tts(): ridge finds the best weight for each input 
fit_tts <- function(data, inputs) {
    data <- data |> tidyr::drop_na(all_of(c(inputs, "ridge_epa_post")))
    x <- as.matrix(data[, inputs])
    set.seed(2026) 
    cv.glmnet(x, data$ridge_epa_post, alpha = 0)
}

fit_stats <- fit_tts(train, STAT_INPUTS) 
fit_rating <- fit_tts(train, c(STAT_INPUTS, "rating"))

# weight_table(): each input's weight, put on the same scale so they're comparable 
weight_table <- function(fit, data, inputs) {
    b <- as.matrix(coef(fit, s = "lambda.min"))[inputs, 1]
    sds <- sapply(data[, inputs], sd, na.rm = TRUE)
    tibble(input = inputs, weight = b * sds) |>
        arrange(desc(abs(weight)))
}

print(weight_table(fit_stats, train, STAT_INPUTS))
print(weight_table(fit_rating, train, c(STAT_INPUTS, "rating")))

# --- THE BACKTEST -------------------------------------------
# Models trained on 2022-24 only. Predict the hidden 2025 transfers and 
#    compare to what actually happened. 

#predict_tts(): use a trained model to predict new backs 
predict_tts <- function(fit, data, inputs) {
    x <- as.matrix(data[, inputs])
    as.numeric(predict(fit, newx = x, s = "lambda.min"))
}

# Same backs for every predictor: 2025 transfers with all stats and a 247 rating 
bt <- test|> tidyr::drop_na(all_of(c(STAT_INPUTS, "rating")))
bt$tts_stats <- predict_tts(fit_stats, bt, STAT_INPUTS)
bt$tts_rating <- predict_tts(fit_rating, bt, c(STAT_INPUTS, "rating"))

backtest <- bind_rows(
    score_predictor(bt, "epa_raw_pre"),
    score_predictor(bt, "rating"),
    score_predictor(bt, "tts_stats"),
    score_predictor(bt, "tts_rating")
)
print(backtest)


# --- Real difference or a tie? (bootstrap) ----------------------------------
# Reshuffle the 65 test backs 1,000 times (drawing with repeats allowed)
# and recompute each predictor's rank agreement every time
set.seed(2026)
boot <- replicate(1000, {
    s <- bt[sample(nrow(bt), replace = TRUE), ]
    sapply(c("epa_raw_pre", "rating", "tts_stats", "tts_rating"),
           function(col) cor(s[[col]], s$ridge_epa_post, method = "spearman"))
})
boot <- as.data.frame(t(boot))

# Middle 90% of results for each predictor
print(tibble(
    predictor = names(boot),
    low_90    = sapply(boot, quantile, 0.05),
    high_90   = sapply(boot, quantile, 0.95)
))

cat("TTS + rating beats rating in", mean(boot$tts_rating > boot$rating) * 100, "% of reshuffles\n")
cat("TTS (stats) beats raw stats in", mean(boot$tts_stats > boot$epa_raw_pre) * 100, "% of reshuffles\n")


# --- Backtest chart (for the memo) ---------------------------------------------
library(ggplot2)

chart_data <- tibble(
    predictor = c("Raw prior-year stats", "TTS (stats only)", "TTS + 247 rating", "247 rating"),
    col       = c("epa_raw_pre", "tts_stats", "tts_rating", "rating")
) |>
    mutate(
        rank_cor  = sapply(col, function(c) cor(bt[[c]], bt$ridge_epa_post, method = "spearman")),
        low_90    = sapply(col, function(c) quantile(boot[[c]], 0.05)),
        high_90   = sapply(col, function(c) quantile(boot[[c]], 0.95)),
        predictor = factor(predictor, levels = predictor)
    )

backtest_plot <- ggplot(chart_data, aes(x = rank_cor, y = predictor)) +
    geom_vline(xintercept = 0, linetype = "dashed", colour = "grey60") +
    geom_errorbar(aes(xmin = low_90, xmax = high_90), width = 0.2,
                  orientation = "y", colour = "#0021A5") +
    geom_point(size = 3, colour = "#FA4616") +
    labs(title    = "How well each approach predicted 2025 RB transfers",
         subtitle = "Rank correlation with actual adjusted EPA/carry after transferring (n = 65). Bars = 90% range.",
         x = "Rank correlation (0 = no better than guessing, 1 = perfect)", y = NULL) +
    theme_minimal()

ggsave("memo/backtest.png", backtest_plot, width = 7, height = 3.5, dpi = 200)