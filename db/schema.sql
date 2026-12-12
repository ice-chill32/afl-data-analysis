-- AFL men's results 2017-2026 (finals included), and ladders on demand.
-- Run against an existing database:  psql -d afl -f db/schema.sql
-- Safe to re-run: it drops and recreates the views and the table.

DROP VIEW IF EXISTS ladder;
DROP VIEW IF EXISTS team_games;
DROP TABLE IF EXISTS games;

-- Layer 1: one row per game. The only place data is entered or corrected.
-- round_number follows the AFL's scheme: Opening Round = 0 (2024-2026 only),
-- then R1.., then finals continue the count (2026 Wildcard Finals = 25).
CREATE TABLE games (
    year         integer NOT NULL,
    game_number  integer NOT NULL,           -- 1 = first game of that season
    stage        text    NOT NULL CHECK (stage IN ('Home & Away', 'Finals')),
    round_number integer NOT NULL CHECK (round_number >= 0),
    home_team    text    NOT NULL,
    away_team    text    NOT NULL,
    home_score   integer NOT NULL CHECK (home_score >= 0),
    away_score   integer NOT NULL CHECK (away_score >= 0),
    -- Derived from the scores, so they can never disagree with them.
    winner       text    GENERATED ALWAYS AS (
                     CASE WHEN home_score > away_score THEN home_team
                          WHEN away_score > home_score THEN away_team
                          ELSE 'Draw' END) STORED,
    margin       integer GENERATED ALWAYS AS (abs(home_score - away_score)) STORED,
    PRIMARY KEY (year, game_number),
    CHECK (home_team <> away_team)
);

-- Layer 2: one row per team per game (home and away stacked).
CREATE VIEW team_games AS
WITH sides AS (
    SELECT year, game_number, stage, round_number,
           home_team AS team, away_team AS opponent, 'Home' AS side,
           home_score AS points_for, away_score AS points_against
    FROM games
    UNION ALL
    SELECT year, game_number, stage, round_number,
           away_team, home_team, 'Away',
           away_score, home_score
    FROM games
)
SELECT *,
       CASE WHEN points_for > points_against THEN 'W'
            WHEN points_for = points_against THEN 'D'
            ELSE 'L' END AS result,
       CASE WHEN points_for > points_against THEN 4
            WHEN points_for = points_against THEN 2
            ELSE 0 END AS premiership_points
FROM sides;

-- Layer 3: the ladder for every season. Home & Away games only, ranked by
-- premiership points then percentage. Use:  SELECT * FROM ladder WHERE year = 2023;
-- (No finalist flag: the number of finalists changed over these seasons.)
CREATE VIEW ladder AS
SELECT year,
       RANK() OVER (
           PARTITION BY year
           ORDER BY SUM(premiership_points) DESC,
                    SUM(points_for)::numeric / SUM(points_against) DESC
       ) AS rank,
       team,
       COUNT(*)                                 AS played,
       COUNT(*) FILTER (WHERE result = 'W')     AS wins,
       COUNT(*) FILTER (WHERE result = 'D')     AS draws,
       COUNT(*) FILTER (WHERE result = 'L')     AS losses,
       SUM(points_for)                          AS points_for,
       SUM(points_against)                      AS points_against,
       ROUND(100.0 * SUM(points_for) / SUM(points_against), 2) AS percentage,
       SUM(premiership_points)                  AS premiership_points
FROM team_games
WHERE stage = 'Home & Away'
GROUP BY year, team
ORDER BY year, rank;
