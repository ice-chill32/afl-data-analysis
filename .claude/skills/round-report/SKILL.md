---
name: round-report
description: Report on one AFL round from the local Postgres data. Lists who played whom with scores and margins, the biggest and smallest margin games, and the ladder as at that round. Use when asked who played in a round, for a round's results, or for the ladder at a point in a season.
argument-hint: "<round number> [year]"
---

Report on one round of the AFL season. Arguments: `$ARGUMENTS` (a round number, then optionally a year).

## Inputs
- **Round:** use the AFL numbering from CLAUDE.md. Opening Round = 0 (only 2024-2026), then R1 to R24, finals continue from 25.
- **Year:** if the user gives none, use the latest season in the database (`SELECT MAX(year) FROM games`) and say which year you used.

## Steps
1. Check the server: `/Library/PostgreSQL/15/bin/pg_isready -h localhost -p 5433`. If it is not accepting connections, start it with the `pg_ctl` command in CLAUDE.md, then check again.
2. From the repo root, run:
   `/Library/PostgreSQL/15/bin/psql -h localhost -p 5433 -d afl -v year=<year> -v round=<round> -f .claude/skills/round-report/round_report.sql`
3. Print the output in the terminal as three sections: results with margins, biggest and smallest margins (name the games), and the ladder as at that round. Do not write files or change the database.
4. If the results table is empty, the round does not exist for that year (for example round 0 in 2023). Say so, and list the rounds that do exist.

## Only games actually played
The report uses the round a game was **played**, not the round it was scheduled. `games.round_number` is the scheduled round, so the SQL maps the known exceptions in its `played` view. Two 2025 games were scheduled for the Opening Round (round 0) but postponed: Brisbane Lions v Geelong (game_number 24) was played in round 3, and Gold Coast v Essendon (game_number 207) in round 24. They are left out of round 0 and appear in the round they were played. If another postponement turns up, add it to the `VALUES` list in `round_report.sql`, using `fetch_results_afl()` for the round it was played in.

## Notes
- The `ladder` view only holds the final home-and-away ladder, so the as-at-round ladder is built from `team_games`. For the last home-and-away round it should equal the `ladder` view.
- The ladder lists only teams that have played by that round. The AFL's own ladder also shows teams yet to play, with zeros (for example, 14 extra rows at round 0), but the teams that have played agree.
- Ladder rules (premiership points, then percentage) are in CLAUDE.md. Do not restate them here.
