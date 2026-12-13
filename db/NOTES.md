# Handoff note: ladder queries (Module 6 complete)

Project rules and the database layout are in `CLAUDE.md` and `db/schema.sql`. This note covers only the state of the work.

## Built
- `db/ladder_queries.sql`: the 2023 top 8, one team across seasons (Brisbane Lions and Carlton were run), and a 2026 ladder over a round range from `team_games` (rounds 10-24 and 0-8 were run). Not saved as views.
- Layers, from `db/schema.sql`: `games` (table) -> `team_games` (view) -> `ladder` (view, Home & Away only).

## Verified
- Results look right from memory only. NOT yet reconciled against `fetch_ladder_afl()`. That is Module 7.

## Setup
- Postgres is not running after a reboot. Start it with the command in `CLAUDE.md`, then check with `pg_isready -h localhost -p 5433`.
- `psql` is at `/Library/PostgreSQL/15/bin/psql` (not on PATH).

## Preference
- The user's real workflow runs SQL first (filter and aggregate in Postgres), then R for modelling and charts. Prefer that direction for new work. `db/narrow_margins_by_year.R` is the existing example, and the Module 16 capstone should follow it.

## Next
- Module 7: reconcile the `ladder` view (2023, then other seasons) with `fetch_ladder_afl()`, using a tolerance of about 0.05 on percentage.
