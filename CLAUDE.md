## What this is

R analysis of the 2026 AFL men's season, built while working through `COURSE.md` (a Claude Code course with a progress tracker). The programming language is R. There is no build, lint or test setup; every script is run directly.

## Running things

Run scripts from the repo root, because paths such as `logos/` and the `ggsave()` outputs are relative:

```
Rscript afl_results_2026.R         # results table, then the ladder (prints a gt table)
Rscript score_worm_syd_car_v2.R    # Carlton v Sydney score worm, writes score_worm_syd_car_v2.png
```

Scripts install missing packages themselves. Main packages: fitzRoy, dplyr, gt, ggplot2, rvest, png. Style is dplyr with the `%>%` pipe.

## Structure

- `afl_results_2026.R` is the core. It builds a `results` tibble (one row per game, finals included), then derives the `ladder` from it and prints a `gt` table. It is meant to be sourced or run in RStudio, and it prints all 218 rows when run.
- `data/afl_results_2026.csv` is a one-off export of `results`. No script writes it, so re-export it by hand if the results logic changes.
- `score_worm_syd_car_v2.R` is the worked example of a score worm (Carlton v Sydney, Opening Round). It is standalone and does not use `results`. To chart another game, follow its approach and change the match filter, team names and colours. `score_worm_syd_car.R` is an earlier version that scrapes AFL Tables; keep it only for comparison.
- `logos/` holds team emblems downloaded from Squiggle on first run. It is gitignored.

## Data gotchas

- `fetch_results_afltables()` calls Opening Round "R1" and gives Wildcard Finals no round number. `afl_results_2026.R` renumbers to the AFL's scheme: Opening Round = 0, R1 to R24, Wildcard Finals = 25, then finals rounds 26 to 29. Use these numbers when someone says "Round N".
- AFL Tables writes `Footscray`; the script recodes it to `Western Bulldogs` (the AFL feed uses `Western Bulldogs`, `Sydney Swans`, `GWS GIANTS` and so on).
- The AFL ladder ranks by premiership points (win 4, draw 2), then percentage (points for ÷ points against × 100). It is not ranked by wins. Only home-and-away games count (`stage == "Home & Away"`); the top 10 make finals.
- Scoring events for a match come from `fitzRoy::fetch_score_worm_data(match_id)`. The `scoreWorm` field in `fetch_results_afl()` is empty. Find a match ID with `fetch_results_afl()` and its `match.matchId` column.
- Score worm convention, for any game: plot a step line of the running margin, with the team the user names on top (positive margin, above zero) and the other below. Time is playing time with quarter breaks removed, with dashed lines at each quarter end. If the user doesn't say which team goes on top, ask.

## Checking results

Cross-check against the AFL's own data: `fitzRoy::fetch_ladder_afl(2026, round_number = 24)` for the ladder, and `fetch_results_afl(2026)` for scores. The 2026 season has 218 games (207 home-and-away plus 11 finals), and each non-finalist plays 23.
