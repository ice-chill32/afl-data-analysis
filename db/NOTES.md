# Handoff note: ladder queries (Module 6, Session A)

Project rules and the database layout are in `CLAUDE.md` and `db/schema.sql`. This note covers only the state of this session.

## Built
- A 2023 top-8 query on the `ladder` view: position, team, wins, draws, losses, points for, points against, percentage.

```sql
SELECT rank AS position, team, wins, draws, losses,
       points_for AS score_for, points_against AS score_against, percentage
FROM ladder
WHERE year = 2023
ORDER BY rank
LIMIT 8;
```

- Layers, from `db/schema.sql`: `games` (table) -> `team_games` (view, one row per team per game) -> `ladder` (view, Home & Away only).

## Verified
- Result looks right from memory: Collingwood 1st (18-0-5, 126.97%), Brisbane Lions, Port Adelaide and Melbourne in the top four, Carlton and Sydney one draw each.
- NOT yet reconciled against `fetch_ladder_afl(2023, ...)`. That is Module 7.

## Setup
- Postgres is not running after a reboot. Start it with the command in `CLAUDE.md`, then check with `pg_isready -h localhost -p 5433`.
- `psql` is at `/Library/PostgreSQL/15/bin/psql` (not on PATH).

## Next (Session B)
- Extend the query: a season-over-season comparison for one team (the user picks the team).
