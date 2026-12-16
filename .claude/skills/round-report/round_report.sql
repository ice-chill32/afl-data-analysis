-- Round report for one AFL round, from the games data in Postgres.
-- Run from the repo root:
--   psql -h localhost -p 5433 -d afl -v year=2025 -v round=12 -f .claude/skills/round-report/round_report.sql
-- Reads only. The temp view below lives for this session and is never saved.
--
-- played_round = the round a game was ACTUALLY played, not the scheduled one.
-- games.round_number is the scheduled round. Two 2025 games were scheduled for the
-- Opening Round (0) but postponed (a cyclone, per the user) and played later. The
-- round they were played in comes from fetch_results_afl():
--   game_number  24  Brisbane Lions v Geelong  played 29 Mar 2025, Round 3
--   game_number 207  Gold Coast v Essendon     played 27 Aug 2025, Round 24
-- Every other game: played_round = round_number. Add any new postponement below.

\set QUIET on
\pset footer off
CREATE TEMP VIEW played AS
SELECT t.*, COALESCE(p.played_round, t.round_number) AS played_round
FROM team_games t
LEFT JOIN (VALUES (2025, 24, 3), (2025, 207, 24)) AS p(year, game_number, played_round)
       ON p.year = t.year AND p.game_number = t.game_number;

\echo
\echo == Results: round :round of :year ==
SELECT team AS home_team, points_for AS home_score,
       opponent AS away_team, points_against AS away_score,
       CASE result WHEN 'W' THEN team WHEN 'L' THEN opponent ELSE 'Draw' END AS winner,
       abs(points_for - points_against) AS margin
FROM played
WHERE year = :year AND played_round = :round AND side = 'Home'
ORDER BY game_number;

\echo
\echo == Biggest and smallest margins ==
WITH r AS (
  SELECT team || ' v ' || opponent AS game, points_for || '-' || points_against AS score,
         CASE result WHEN 'W' THEN team WHEN 'L' THEN opponent ELSE 'Draw' END AS winner,
         abs(points_for - points_against) AS margin
  FROM played
  WHERE year = :year AND played_round = :round AND side = 'Home'
)
SELECT 'Biggest' AS which, game, score, winner, margin FROM r WHERE margin = (SELECT MAX(margin) FROM r)
UNION ALL
SELECT 'Smallest', game, score, winner, margin FROM r WHERE margin = (SELECT MIN(margin) FROM r)
ORDER BY which DESC, game;

\echo
\echo == Ladder as at round :round of :year ==
SELECT RANK() OVER (ORDER BY SUM(premiership_points) DESC,
                             SUM(points_for)::numeric / SUM(points_against) DESC) AS pos,
       team,
       COUNT(*) AS played,
       COUNT(*) FILTER (WHERE result = 'W') AS w,
       COUNT(*) FILTER (WHERE result = 'D') AS d,
       COUNT(*) FILTER (WHERE result = 'L') AS l,
       SUM(points_for) AS pf,
       SUM(points_against) AS pa,
       ROUND(100.0 * SUM(points_for) / SUM(points_against), 2) AS pct,
       SUM(premiership_points) AS pts
FROM played
WHERE year = :year AND stage = 'Home & Away' AND played_round <= :round
GROUP BY team
ORDER BY pos, team;
