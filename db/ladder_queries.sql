-- Ladder queries from Module 6 (Sessions A and B).
-- Run with:  psql -h localhost -p 5433 -d afl -f db/ladder_queries.sql
-- Nothing here creates a view or changes data; every statement is a plain SELECT.

-- 1. 2023 top 8, from the ladder view.
SELECT rank AS position, team, wins, draws, losses,
       points_for AS score_for, points_against AS score_against, percentage
FROM ladder
WHERE year = 2023
ORDER BY rank
LIMIT 8;

-- 2. One team across seasons (change the team name).
SELECT year, rank AS position, wins, draws, losses,
       points_for AS score_for, points_against AS score_against, percentage
FROM ladder
WHERE team = 'Brisbane Lions'
ORDER BY year;

-- 3. A ladder over a range of rounds, built from team_games (not the ladder view).
--    Change the year and the BETWEEN range. Opening Round = round 0 (2024-2026 only).
--    Rounds 10 to 24 of 2026 shown; for the start of the season use BETWEEN 0 AND 8.
SELECT RANK() OVER (ORDER BY SUM(premiership_points) DESC,
                             SUM(points_for)::numeric / SUM(points_against) DESC) AS position,
       team,
       COUNT(*) AS played,
       COUNT(*) FILTER (WHERE result = 'W') AS wins,
       COUNT(*) FILTER (WHERE result = 'D') AS draws,
       COUNT(*) FILTER (WHERE result = 'L') AS losses,
       SUM(points_for) AS score_for,
       SUM(points_against) AS score_against,
       ROUND(100.0 * SUM(points_for) / SUM(points_against), 2) AS percentage,
       SUM(premiership_points) AS premiership_points
FROM team_games
WHERE year = 2026
  AND stage = 'Home & Away'
  AND round_number BETWEEN 10 AND 24
GROUP BY team
ORDER BY position;
