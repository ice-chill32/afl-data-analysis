## What this is

R analysis of the 2026 AFL men's season, built while working through `COURSE.md` (a Claude Code course with a progress tracker). The programming language is R. There is no build, lint or test setup; every script is run directly.

## Running things

Run scripts from the repo root, because paths such as `logos/` and the `ggsave()` outputs are relative:

```
Rscript afl_results_2026.R         # results table, then the ladder (prints a gt table)
Rscript score_worm_syd_car_v2.R    # Carlton v Sydney score worm, writes score_worm_syd_car_v2.png
```

Database scripts (need the local Postgres server running, see "Database" below):

```
psql -d afl -f db/schema.sql          # (re)create the games table and the team_games and ladder views
Rscript db/load_games.R               # build 2017-2026 from AFL Tables, check it, replace the contents of games
Rscript db/load_games.R --dry-run     # same checks, writes nothing
Rscript db/narrow_margins_by_year.R   # queries games, writes narrow_margins_by_year.png
```

Scripts install missing packages themselves. Main packages: fitzRoy, dplyr, gt, ggplot2, rvest, png. Style is dplyr with the `%>%` pipe.

## Structure

- `afl_results_2026.R` is the core. It builds a `results` tibble (one row per game, finals included), then derives the `ladder` from it and prints a `gt` table. It is meant to be sourced or run in RStudio, and it prints all 218 rows when run.
- `data/afl_results_2026.csv` is a one-off export of `results`. No script writes it, so re-export it by hand if the results logic changes. It is 2026 only and is not the source for the database; `db/load_games.R` rebuilds from AFL Tables instead.
- `score_worm_syd_car_v2.R` is the worked example of a score worm (Carlton v Sydney, Opening Round). It is standalone and does not use `results`. To chart another game, follow its approach and change the match filter, team names and colours. `score_worm_syd_car.R` is an earlier version that scrapes AFL Tables; keep it only for comparison.
- `db/` holds the Postgres side (2017-2026, finals included):
  - `db/schema.sql` defines `games` (one row per game; `winner` and `margin` are generated from the scores, primary key `(year, game_number)`), the `team_games` view (one row per team per game) and the `ladder` view (Home & Away only, ranked by premiership points then percentage). Get any season with `SELECT * FROM ladder WHERE year = 2023;`. The ladder is a view on purpose, so a corrected result can never leave it stale. It has no finalist flag, because the number of finalists changed over these seasons.
  - `db/load_games.R` is the only thing that fills `games`. It replaces the whole table in one transaction after checking team names, duplicate keys and per-season game counts.
  - `db/narrow_margins_by_year.R` is the worked example of querying `games` and charting the result.
  - `db/ladder_queries.sql` holds example ladder queries (plain SELECTs, run with `psql -f`): the 2023 top 8, one team across seasons, and a ladder over a round range built from `team_games` rather than the `ladder` view. Use `round_number BETWEEN a AND b` for the range, with Opening Round = 0. The ladder view is reconciled against `fetch_ladder_afl()` by `db/reconcile_ladders.R`.
  - `db/reconcile_ladders.R` compares the `ladder` view with `fetch_ladder_afl()` for every season (or the seasons given as arguments, which also prints the full comparison). It joins on year and team through a name crosswalk (`name_map`) and stops if the join drops rows. Result: all 180 team-seasons, 2017-2026, match (percentage within 0.05). A second section checks the 2025 ladder after round 10 from `team_games`. It exits with status 1 if anything mismatches. It takes about 5 seconds.
  - `.claude/hooks/check_ladders.sh`, wired up in `.claude/settings.json`, runs that script after Claude edits `db/load_games.R` or `db/schema.sql` and sends any failure back to Claude. It checks the data in Postgres as it is now, so an edit to `schema.sql` or the loader only shows up once the schema is re-applied or the loader has run.
  - `db/NOTES.md` is a handoff note for the current stretch of work, not a standing rule. It is only read when asked.
- `logos/` holds team emblems downloaded from Squiggle on first run. It is gitignored.

## Database

The database is a private Postgres 15 server just for this project, with its data in `~/afl-pgdata` (not in the repo). It listens on `localhost:5433`, user is the Mac username (`nick`), and there is no password (trust authentication, local only). The older EDB server on port 5432 needs a password nobody has; ignore it.

```
PGBIN=/Library/PostgreSQL/15/bin
$PGBIN/pg_ctl -D ~/afl-pgdata -l ~/afl-pgdata/server.log -o "-p 5433 -c listen_addresses=localhost" start
$PGBIN/pg_ctl -D ~/afl-pgdata stop
$PGBIN/psql -h localhost -p 5433 -d afl
```

The server does not survive a reboot, so start it again with the first command. If a script fails to connect, check `pg_isready -h localhost -p 5433` first. Scripts take host, port, user and database from `PGHOST`, `PGPORT`, `PGUSER` and `PGDATABASE`, defaulting to `localhost`, `5433`, the Mac user and `afl`. Never put a password in a script or in git. In pgAdmin, register a server with host `localhost`, port `5433`, user `nick` and a blank password.

## Data gotchas

- The 2017-2026 loader numbers rounds as the AFL does, but the Opening Round (round 0) existed only in 2024, 2025 and 2026. AFL Tables calls it "R1", so `db/load_games.R` shifts home-and-away round numbers down by one for those years only. Finals continue from the last home-and-away round (2026's Wildcard Finals = 25). For 2025, AFL Tables lists 4 games in that first round but the AFL feed lists 2 in round 0; ladders match anyway, but early-2025 `round_number` values are unchecked.
- `round_number` in `games` is the scheduled round, not when the game was played. Two 2025 Opening Round games were postponed (a cyclone, per the user) and played later: Brisbane Lions v Geelong (game_number 24) was played in round 3 on 29 March, and Gold Coast v Essendon (game_number 207) in round 24 on 27 August. This is why AFL Tables lists 4 games in that first round and the AFL feed 2. A mid-season ladder or round report built from `round_number` must use the round actually played. `db/reconcile_ladders.R` excludes game 207 in its mid-season check, and the `/round-report` skill maps both games in `.claude/skills/round-report/round_report.sql`.
- `fetch_ladder_afl()` rounds percentage to one decimal, so compare ladders with a tolerance of about 0.05 rather than exact equality.

- `fetch_results_afltables()` calls Opening Round "R1" and gives Wildcard Finals no round number. `afl_results_2026.R` renumbers to the AFL's scheme: Opening Round = 0, R1 to R24, Wildcard Finals = 25, then finals rounds 26 to 29. Use these numbers when someone says "Round N".
- AFL Tables writes `Footscray`; the script recodes it to `Western Bulldogs` (the AFL feed uses `Western Bulldogs`, `Sydney Swans`, `GWS GIANTS` and so on).
- The AFL ladder ranks by premiership points (win 4, draw 2), then percentage (points for ÷ points against × 100). It is not ranked by wins. Only home-and-away games count (`stage == "Home & Away"`); the top 10 make finals.
- Scoring events for a match come from `fitzRoy::fetch_score_worm_data(match_id)`. The `scoreWorm` field in `fetch_results_afl()` is empty. Find a match ID with `fetch_results_afl()` and its `match.matchId` column.
- Score worm convention, for any game: plot a step line of the running margin, with the team the user names on top (positive margin, above zero) and the other below. Time is playing time with quarter breaks removed, with dashed lines at each quarter end. If the user doesn't say which team goes on top, ask.

## Checking results

Cross-check against the AFL's own data: `fitzRoy::fetch_ladder_afl(2026, round_number = 24)` for the ladder, and `fetch_results_afl(2026)` for scores. The 2026 season has 218 games (207 home-and-away plus 11 finals), and each non-finalist plays 23.
