# Progress Log

One or two lines per work session: what I did, what's next.

## 2026-10-20 (Tue)
- Planning finished in claude.ai: Breakdown v3 (R) + day-by-day calendar (R). Decided R over Python; working in VS Code. Moved project memory into this repo (CLAUDE.md + docs/).
- Next: Week 1 Tue box set — repo + folders, install packages, `renv::init()`, CFBD key in `.Renviron`, `.gitignore`. Then Wed: `R/loader.R`.


10/25 
- Complete columns = season, first_name, last_name, position, origin, transfer_date, eligibility 
- Columns with holes = destination, rating, stars 
- Players with no new school each year:

  | season | entries | no new school |
  |---|---|---|
  | 2022 | 2273 | 906 |
  | 2023 | 2502 | 895 |
  | 2024 | 3378 | 724 |
  | 2025 | 4499 | 729 |
  | 2026 | 4484 | 980 |

## 2026-10-25 (Sun)
- Wrote R/loader.R (get_cached) and R/01_pull.R (portal 2022–26, FBS teams 2021–26). Built R/00_counts.R.
- Usable FBS→FBS transfers (≥10 touches before AND after, name + school match):

  | season | QB | RB | TE | WR |
  |---|---|---|---|---|
  | 2022 | 35 | 39 | 3 | 58 |
  | 2023 | 37 | 46 | 12 | 62 |
  | 2024 | 53 | 64 | 21 | 76 |
  | 2025 | 44 | 77 | 20 | 93 |

Oct 25, 2026 
- Scope: RB only, because 226 usable RB transfers (well over 100) and it keeps a clean comparison to the 2025 RB Breakdown. WR (289) → Future work.
- Note: backtest test set = 77 RBs (2025) → ~19 per quartile, so the headline will be noisy. Counts are a floor; name mismatches get fixed Oct 30.
Can't use TE because not enough data (<100) 

Nov 3, 2026 
- Downloaded play-by-play 2021-2026 into cache/ (2026 frozen as of Oct 30). 2024 = 277,048 plays x 362 columns. 
- Column names I'll use: 
    - Run play? 'rush' (1 = yes) Runner: 'rusher_player_name', 'rush_player_id' Yards: 'yds_rushed' TD:  'rush_td'
    - Teams: 'pos_team' (offense), 'def_pos_team' (defense) Situation: 'down', 'distance'
    - Value: 'EPA', 'success' (1 = stayed on schedule) 
- Note: run plays include QBs (ex Jalen Milrow) -> filter RBs later.

Nov 9–10, 2026
- Built R/02_player_seasons.R → data/player_seasons.parquet (one row per player per team per season, 2021–2026).
  - Rushing: carries, EPA, EPA/carry, success rate, explosive rate (12+ yds, fixed), first downs, fumbles.
  - Receiving: catches, rec yds, rec EPA per catch. Per catch, not per target, because public PBP doesn't name the receiver on ~2/3 of incompletions.
  - Situations: early downs, passing downs (2nd & 8+, 3rd/4th & 5+), short yardage (3rd/4th & ≤2), red zone (inside 20).
  - Touch share = carries / team carries.
- Sanity checks pass: touch share ≤ 1, all rates ≤ 1, no duplicate player-seasons. Fixed a bug: some plays had the runner's ID but a blank name, which split players into 2 rows (2,918 duplicates). Now grouped by ID only.

Nov 20, 2026
- Built R/02b_transfers.R → data/transfers.parquet. Matched portal RBs to stat IDs by cleaned name (drops Jr./III, punctuation) + old school + season before; hand-fixed 7 nicknames (e.g. Cam/Cameron Wiley); ties broken by most carries.
- Portal RBs 2022–26: 1,269 · matched 869 · unmatched 400 (mostly backs with no carries the year before).
- 699 transfers landed somewhere; 605 have both before AND after stats, 94 have no after carries.
- Checked my EPA/carry vs CFBD PPA (2024, 253 backs with 100+ carries): Spearman 0.87. CFBD runs ~0.1/carry higher for everyone (different model scale), no big outliers. Added to memo → Data.
- Phase 1 done (Week 2). Next: Week 3 Mon — simple defense ratings.

Nov 24, 2026 
- Built R/03_adjust.R: simple defense ratings (avg EPA/carry allowed per defense-season) -> each back's schedule ease -> adj_epa_simple = EPA/carry - schedule ease. 
- 2024 check (200+ carries): toughest schedules = SEC/Big Ten backs (Sampson, Wisner), adjusted UP; easiest = FCS/G5 (Illinois State, UC Davis, Boise State), adjusted DOWN. Jeanty 0.223 -> 0.189, still elite. 
- Ridge opponent adjustment: runner + defense rated together per season with cv.glmnet(alpha = 0), for EPA, success rate, and explosive rate. 17,588 player-seasons, 2021–26.
- Fixed a ridge bug: glmnet's default rescaling made 1-carry backs get the MOST extreme ratings. standardize = FALSE fixes it, so low-carry backs now shrink most toward average.
- Picked adjustment: Using ridge because it repeats best year to year (Spearman, same-team backs w/ 100+ carries, n = 296: raw 0.259, simple 0.281, ridge 0.313). Simple kept as fallback. CFBD's adjusted metric (WEPA) needs a paid key (HTTP 401), so used this test instead.
- Fixed loader.R so it refuses to save empty downloads. Saved data/adjusted_simple.parquet + data/adjusted_ridge.parquet. Memo updated.

- Split-half test (R/00_split_half.R, RB plays 2021–25): k per stat for shrinkage
  - rec EPA per catch: r = 0.11 → k ≈ 75 catches
  - short-yardage conversion: r = 0.08 → k ≈ 90 attempts
  - fumble rate: r = 0.06 → k ≈ 900 touches (fumbles ≈ luck, matches prior research)
  - EPA, success, explosive already shrunk by ridge.

- Final components (R/03_adjust.R) → data/player_metrics.parquet: FBS RBs only (~650–740 per season, 2021–26). Ridge EPA/success/explosive; shrunk rec EPA per catch (k=75), short-yardage conv (k=90), fumble rate (k=900); touch share. Percentiles within season.
- 2024 top 10 by adjusted EPA = Jordan James, RJ Harvey, Skattebo, Woody Marks, Devin Neal, Jeanty, Hampton, Kaleb Johnson (≈ 2025 NFL Draft RB class). Jeanty 98th EPA but 7th receiving: pure runner.

Nov 27, 2026
- Percentiles now compare everyone to FBS RBs with 50+ carries (pct_vs + ecdf); before, beating hundreds of 3-carry backups inflated small-sample backs.
- Shrinkage check (2024): 20–29 carry backs pulled from 100th → ~92nd pct (ratings ~0.6 → ~0.12); workhorses barely moved except for schedule (Skattebo 91 → 99, Cooper 36 → 26). Receiving: 3–7 catch backs pulled from ~2.0 → ~0.45 EPA/catch.

Nov 27, 2026 (cont.)
- Target defined: opponent-adjusted EPA/carry (ridge_epa) at new school, only for backs with 50+ carries there (MIN_CARRIES_AFTER = 50). Separate yes/no: earned_playing_time. Target is carries only (receiving is per catch, different scale) — receiving used as an input.
- Training table (R/04_tts.R): 332 FBS→FBS RB transfers 2022–25; 183 (55%) earned 50+ carries. Train 2022–24 = 116 with target; test 2025 = 67 (~17 per quartile).
- Next: baselines — raw prior EPA/carry and 247 rating vs target (Week 4 Tue box).

Nov 28, 2026
- Baselines on 2025 test set (backs w/ 50+ carries after), R/04_tts.R:
  - Raw prior-year EPA/carry (67 backs): rank cor 0.07, top-vs-bottom quarter +0.025 EPA/carry
  - 247 portal rating (65 backs): rank cor 0.40, top-vs-bottom +0.052
- Raw stats barely predict; 247 rating is a strong bar for TTS. Caveats: small n (65); rating may partly reflect landing spot / own O-line, which ridge doesn't remove.
- Memo: baselines paragraph + "own blocking isn't removed" limitation added.
- Next: fit TTS weights with ridge, two versions (stats only, stats + 247 rating) — Week 4 Wed box.

- TTS weights (ridge, trained on 2022–24, 116 backs). All weights small (< 0.005): ridge isn't confident with this n. Stats-only: success > EPA > touch share/carries. Stats + rating: 247 rating strongest (~1.5x next). Odd: fumble rate +, receiving − (likely noise / per-catch limit).

Nov 28, 2026 — BACKTEST (train 2022–24, test 2025, same 65 backs for all)
- Rank cor / top-vs-bottom quarter: raw stats 0.04 / +0.019 · TTS stats 0.15 / +0.011 · TTS+rating 0.26 / +0.036 · 247 rating 0.40 / +0.052.
- Bootstrap (1,000 reshuffles): TTS+rating beats rating only 2.6% → rating truly better; adding stats adds noise. TTS stats beats raw stats 91.6% → method improves on last year's approach.
- 90% ranges: raw −0.15–0.23, TTS stats −0.05–0.33, TTS+rating 0.05–0.44, rating 0.22–0.57.
- One planned fix (decided before re-testing): learn from every RB's year-to-year change, stayers + movers (677 back-seasons, 132 transfers), with a "transferred" flag. Result on same 65 backs: rank cor 0.07, top-vs-bottom −0.002. Beat rating 0.7%, beat original TTS 9.7% → worse. Likely: stayers' next year shares the same O-line/scheme, so it doesn't carry over to transfers. Code kept in R/04_tts.R as a record.
- Decision: TTS = original stats-only model (fit_stats). Show the 247 rating next to it in the app. Memo "Does it work" written up honestly (weights, backtest table, bootstrap, fix, what it means) + 2 limitations (small test group, only backs who played are judged).

Nov 28, 2026 (cont.) — DECISION
- Dropped TTS from the app's main pages: the 247 rating beats it and TTS's 90% range nearly includes 0. App = lean profile engine: Portal Board (247 rating, Florida fit, key percentiles, confidence from carries) · Player Profile (rating, percentile bars, Florida Fit box) · Florida Needs · Methodology (backtest = where TTS lives).
- Cut: game log, schedule/usage panels, complement/overlap, per-game impact, overall/Florida toggle, 0–100 TTS score + ranges + flags, 2026 TTS scoring. Florida Fit built from percentiles, not TTS predictions.
- Skipped Week 4 Fri box + Sat "score 2026" box. Memo "What this means" updated to match.
- Next: backtest chart → memo/backtest.png (Week 4 Sat box), then remove the failed fix code from R/04_tts.R (commit first so it's saved in git history).
- DECISION (Option A): Florida Fit is the headline metric. TTS appears nowhere in the app. Memo keeps one short section, "Why there's no transfer-prediction score" (one paragraph + backtest chart), so the headline sentence still holds. R/04_tts.R stays in the repo as the record.
- Memo restructured: title → "Gator Portal Evaluation Engine: Methods Memo"; new "What the tool does" intro; TTS wording removed from Data / How it was built; Data now reports the final 332 transfers; detailed backtest (weights, table, fix) condensed to one paragraph (details stay in this log + git); dropped the two backtest-only limitations.
- Next: remove the failed fix code from R/04_tts.R (commit first), add the backtest chart (memo/backtest.png, the memo already points to it), then Week 5: Florida's needs.
- Removed the failed fix code from R/04_tts.R (saved in git history, commit b3bf99b). Added the backtest chart → memo/backtest.png (dot = rank cor, bar = 90% bootstrap range, dashed line = guessing). Memo's "Why there's no transfer-prediction score" section shows it. Week 4 done.
- Next: Week 5 — Florida's needs (UF percentile by situation → need weights → data/uf_needs.json).

Nov 28, 2026 (cont.) — WEEK 5 START
- R/05_florida.R → data/uf_needs.json. TEAM <- "Florida"; blend 60% 2026 (thru Oct 30) / 40% 2025. Team RB percentiles vs FBS on 4 skills; success + explosive use ridge (opponent-adjusted) values so SEC schedule doesn't penalize UF.
- Florida pct / need weight: receiving 35 / 0.58 · explosive 81 / 0.18 · success 82 / 0.17 · short yardage 92 / 0.07.
- Dropped ball security from needs: fumbles ≈ luck (k = 900) and it was coming out as UF's biggest "need" (21st pct, weight 0.36) — misleading.
- Checked receiving need holds up: 2025 = 7th pct on 41 catches (3rd after shrinkage), 2026 = 54th on 22 catches. Real gap, mostly last season. Shrinking team stats barely moves percentiles, so no change to code.
- Memo: Florida fit → "Where Florida is weak" + needs table.
- Next: Florida's current RBs (uf_roster) for the depth chart (Week 5 Tue box), then the Florida Fit score.
- R/05_florida.R → data/uf_roster.parquet: UF backs with a 2026 carry, percentiles blended 60% 2026 / 40% 2025 (2025 can be at another school). Depth by 2026 carries: 1 Jadan Baugh (129, starter) · 2 Duke Clark (36) · 3 Evan Pryor (17) · 4 London Montgomery (13) · 5 Byron Louis (6) · 6 Anthony Rubio (3).
- Baugh: 96th adj EPA, 97th success, 93rd explosive, 3rd receiving → matches UF's receiving need; fit should favor backs who complement him.
- BUG FIXED: 2026 PBP leaves rusher_player_name blank (92% of rows; 13% in 2025) and stores the name in rush_player. 02_player_seasons.R now uses coalesce(rusher_player_name, rush_player). Reran 02 → 02b → 03 → 04 → 05. Names now 0% blank every season; transfers 699 → 708 (extra matches are 2026 portal class). Backtest numbers unchanged.
- Memo: Florida fit → "Who Florida has."
- Next: the Florida Fit score (R/fit.R) — need-weighted fit 0–100 + "helps most in" (Week 5 Wed box).
- CORRECTION: Tuesday's depth-chart run only reflected 2025 percentiles, not the 60/40 blend (memo had Baugh at 97th success / 3rd receiving). Correct blended values (checked by hand, metrics file unchanged since Nov 27): Baugh 92 adj EPA, 87 success, 75 explosive, 75 short yds, 37 receiving (3rd in 2025 → 59th in 2026). Memo fixed.
- Florida Fit (R/fit.R): fit_score() = need-weighted average of 4 percentiles (0–100); helps_most() = up to 2 biggest-need areas where a back beats UF's starter. 05_florida.R reworked: blends percentiles for EVERY back with a 2026 carry → data/backs_2026.parquet (app's main table); uf_roster is now a filter of it (no repeated code).
- UF Fits: Baugh 55 · Clark 61 · Pryor 36 · Montgomery 42 · Louis 60 · Rubio 51. Top Fits (50+ carries): Wayshawn Parker (Utah) 92 · Jamal Rule (Nebraska) 91 · Caleb Hawkins (Okla St) 89 · Fluff Bothwell (Miss St) 85 · D.J. Crowther (USF) 80 — strong receivers who also run well.
- Memo: Florida fit → "The Florida Fit score" + note that Fit describes fit, doesn't predict.
- Next: check helps_most() on the top back, then Week 5 Thu: app skeleton + Player Profile header.
