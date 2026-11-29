# Florida Fit: how well a back's strengths match Florida's needs 
# Used by 05_florida.R and the app. Every input is a 0-100 percentile. 

# Florida's need areas -> the matching percentile column on each back 
SKILL_COLS <- c(success     = "pct_success", 
                explosive   = "pct_explosive", 
                short_yds   = "pct_short_yds", 
                receiving   = "pct_receiving")

# Plain-English names for the profile page 
SKILL_LABELS <- c(success   = "staying on schedule", 
                  explosive = "explosive runs", 
                  short_yds = "short yardage", 
                  receiving = "receiving")

# fit_score(): 0-100. Each skill counds as much as Florida needs it. 
fit_score <- function(players, needs) {
    w <- setNames(needs$weight, needs$skill) 
    total <- 0
    for (s in names(SKILL_COLS)) {
        total <- total + w[[s]] * players[[SKILL_COLS[[s]]]]
    }
    total
}

# helps_most(): for one back, the (up to) 2 biggest-need areas where he 
#   beats Florida's current starter
helps_most <- function(player, needs, starter) {
    w   <- setNames(needs$weight, needs$skill)
    gain <- sapply(names(SKILL_COLS), function(s) {
        w[[s]] * (player[[SKILL_COLS[[s]]]] - starter[[SKILL_COLS[[s]]]])
    })
    gain <- sort(gain[gain >0], decreasing = TRUE)
    if (length(gain) == 0) return("Doesn't beat Florida's starter in any need area")
    paste("Helps Florida most in:", paste(SKILL_LABELS[names(head(gain, 2))], collapse = ", "))
}

