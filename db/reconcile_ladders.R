# Reconcile the ladders built from team_games (Postgres) with the AFL's own
# ladders from fitzRoy::fetch_ladder_afl(), for every season in the database.
#
#   Rscript db/reconcile_ladders.R           # all seasons: summary + mismatches
#   Rscript db/reconcile_ladders.R 2023      # one or more seasons: also prints the full comparison
#
# Match rule: rank, played, wins, draws, losses and premiership points must be
# equal; percentage within 0.05 (the AFL feed rounds it to one decimal).
# Joined on year AND team, via a name crosswalk. Diff = SQL minus AFL.
# Connection: same defaults as db/load_games.R (PGHOST, PGPORT, PGUSER, PGDATABASE).

packages <- c("DBI", "RPostgres", "dplyr", "purrr", "fitzRoy")
missing <- packages[!packages %in% rownames(installed.packages())]
if (length(missing) > 0) {
  install.packages(missing, repos = "https://cloud.r-project.org")
}
suppressMessages({
  library(DBI)
  library(dplyr)
  library(purrr)
  library(fitzRoy)
})
options(width = 220, tibble.width = Inf, pillar.print_max = Inf)

requested <- as.integer(commandArgs(trailingOnly = TRUE))
pct_tolerance <- 0.05

# 1. SQL ladders from team_games, all seasons ----------------------------------
con <- dbConnect(
  RPostgres::Postgres(),
  host = Sys.getenv("PGHOST", "localhost"),
  port = as.integer(Sys.getenv("PGPORT", "5433")),
  user = Sys.getenv("PGUSER", Sys.info()[["user"]]),
  dbname = Sys.getenv("PGDATABASE", "afl")
)

#    Reads the `ladder` view itself (not a copy of its SQL), so a broken view
#    definition in db/schema.sql is caught here.
sql_ladder <- dbGetQuery(con, "
  SELECT year::integer AS year,
         rank::integer AS rank,
         team,
         played::integer          AS played,
         wins::integer            AS wins,
         draws::integer           AS draws,
         losses::integer          AS losses,
         points_for::integer      AS points_for,
         points_against::integer  AS points_against,
         percentage::float8       AS percentage,
         premiership_points::integer AS premiership_points
  FROM ladder
  ORDER BY year, rank
")

# Final home-and-away round of each season, read from the data (2020 was short).
last_round <- dbGetQuery(con, "
  SELECT year::integer AS year, MAX(round_number)::integer AS last_round
  FROM games WHERE stage = 'Home & Away' GROUP BY year ORDER BY year
")
dbDisconnect(con)

seasons <- if (length(requested) > 0) requested else last_round$year
stopifnot("requested season not in database" = all(seasons %in% last_round$year))

# 2. Official ladders from the AFL feed ----------------------------------------
fetch_one <- function(season) {
  rnd <- last_round$last_round[last_round$year == season]
  fetch_ladder_afl(season, round_number = rnd) %>%
    transmute(
      year               = as.integer(season),
      team               = team.name,
      rank               = as.integer(position),
      played             = as.integer(thisSeasonRecord.winLossRecord.played),
      wins               = as.integer(thisSeasonRecord.winLossRecord.wins),
      draws              = as.integer(thisSeasonRecord.winLossRecord.draws),
      losses             = as.integer(thisSeasonRecord.winLossRecord.losses),
      premiership_points = as.integer(thisSeasonRecord.aggregatePoints),
      percentage         = thisSeasonRecord.percentage
    )
}
afl_ladder <- map_dfr(seasons, fetch_one)
sql_ladder <- filter(sql_ladder, year %in% seasons)

# 3. Name crosswalk -------------------------------------------------------------
# One row per team: the AFL feed name and the name used in games/team_games.
name_map <- tribble(
  ~afl_team,           ~sql_team,
  "Adelaide Crows",    "Adelaide",
  "Brisbane Lions",    "Brisbane Lions",
  "Carlton",           "Carlton",
  "Collingwood",       "Collingwood",
  "Essendon",          "Essendon",
  "Fremantle",         "Fremantle",
  "Geelong Cats",      "Geelong",
  "Gold Coast SUNS",   "Gold Coast",
  "GWS GIANTS",        "GWS",
  "Hawthorn",          "Hawthorn",
  "Melbourne",         "Melbourne",
  "North Melbourne",   "North Melbourne",
  "Port Adelaide",     "Port Adelaide",
  "Richmond",          "Richmond",
  "St Kilda",          "St Kilda",
  "Sydney Swans",      "Sydney",
  "West Coast Eagles", "West Coast",
  "Western Bulldogs",  "Western Bulldogs"
)

# Stop if either source has a team the map doesn't know, so a rename can never
# silently drop a row from the comparison.
stopifnot(
  "AFL team missing from name_map" = all(afl_ladder$team %in% name_map$afl_team),
  "SQL team missing from name_map" = all(sql_ladder$team %in% name_map$sql_team)
)

afl_mapped <- afl_ladder %>%
  inner_join(name_map, by = c("team" = "afl_team")) %>%
  select(year, team = sql_team, rank, played, wins, draws, losses,
         premiership_points, percentage)

# 4. Inner join on year AND team, with diffs ---------------------------------------
joined <- sql_ladder %>%
  select(year, team, rank, played, wins, draws, losses, premiership_points, percentage) %>%
  inner_join(afl_mapped, by = c("year", "team"), suffix = c("_sql", "_afl")) %>%
  transmute(
    year, team,
    rank_sql, rank_afl, rank_diff = rank_sql - rank_afl,
    played_sql, played_afl, played_diff = played_sql - played_afl,
    wins_sql, wins_afl, wins_diff = wins_sql - wins_afl,
    draws_sql, draws_afl, draws_diff = draws_sql - draws_afl,
    losses_sql, losses_afl, losses_diff = losses_sql - losses_afl,
    pts_sql = premiership_points_sql, pts_afl = premiership_points_afl,
    pts_diff = pts_sql - pts_afl,
    pct_sql = percentage_sql, pct_afl = percentage_afl,
    pct_diff = round(pct_sql - pct_afl, 3)
  ) %>%
  mutate(match = rank_diff == 0 & played_diff == 0 & wins_diff == 0 &
                 draws_diff == 0 & losses_diff == 0 & pts_diff == 0 &
                 abs(pct_diff) <= pct_tolerance + 1e-9)

# 5. Report ------------------------------------------------------------------------
if (length(requested) > 0) {
  cat("\n== Full comparison (diff = SQL - AFL) ==\n")
  print(joined)
}

summary_by_year <- sql_ladder %>% count(year, name = "sql_rows") %>%
  left_join(count(afl_ladder, year, name = "afl_rows"), by = "year") %>%
  left_join(joined %>% group_by(year) %>%
              summarise(joined_rows = n(), mismatched = sum(!match),
                        max_abs_pct_diff = max(abs(pct_diff)), .groups = "drop"),
            by = "year")
cat("\n== Summary by season ==\n")
print(summary_by_year)

bad <- filter(joined, !match)
cat(sprintf("\nTotal team-seasons compared: %d. Mismatches: %d.\n", nrow(joined), nrow(bad)))
if (nrow(bad) > 0) {
  cat("\n== Mismatches ==\n")
  print(bad)
}

# A join that quietly drops rows must fail loudly, not look like a pass.
stopifnot("join dropped rows" = nrow(joined) == nrow(sql_ladder),
          "AFL ladder has extra rows" = nrow(afl_ladder) == nrow(sql_ladder))

# 6. Mid-season check: one season, at a given round -------------------------------
# The sections above only check final ladders. This checks the ladder after
# round `mid_round` of `mid_season`, counting every Home & Away game from the
# Opening Round (round 0) up to and including that round. It tests the
# round_number values in games, which the final-ladder check can't see.
mid_season <- 2025L
mid_round  <- 10L
# Known exception: the 2025 Opening Round game Gold Coast v Essendon (game_number
# 207, round 0 in games) was postponed (a cyclone, per the user) and played on
# 27 Aug 2025 in Round 24. games keeps its scheduled round, so it must be left out
# of a mid-season ladder at round 10. The final-ladder check above is unaffected.
postponed_game <- 207L

con <- dbConnect(
  RPostgres::Postgres(),
  host = Sys.getenv("PGHOST", "localhost"),
  port = as.integer(Sys.getenv("PGPORT", "5433")),
  user = Sys.getenv("PGUSER", Sys.info()[["user"]]),
  dbname = Sys.getenv("PGDATABASE", "afl")
)
mid_sql <- dbGetQuery(con, "
  SELECT (RANK() OVER (ORDER BY SUM(premiership_points) DESC,
                                SUM(points_for)::numeric / SUM(points_against) DESC))::integer AS rank,
         team,
         COUNT(*)::integer                               AS played,
         (COUNT(*) FILTER (WHERE result = 'W'))::integer AS wins,
         (COUNT(*) FILTER (WHERE result = 'D'))::integer AS draws,
         (COUNT(*) FILTER (WHERE result = 'L'))::integer AS losses,
         SUM(premiership_points)::integer                AS premiership_points,
         ROUND(100.0 * SUM(points_for) / SUM(points_against), 2)::float8 AS percentage
  FROM team_games
  WHERE year = $1 AND stage = 'Home & Away' AND round_number BETWEEN 0 AND $2
    AND game_number <> $3
  GROUP BY team
  ORDER BY rank
", params = list(mid_season, mid_round, postponed_game))
dbDisconnect(con)

mid_afl <- fetch_ladder_afl(mid_season, round_number = mid_round) %>%
  transmute(
    team               = team.name,
    rank               = as.integer(position),
    played             = as.integer(thisSeasonRecord.winLossRecord.played),
    wins               = as.integer(thisSeasonRecord.winLossRecord.wins),
    draws              = as.integer(thisSeasonRecord.winLossRecord.draws),
    losses             = as.integer(thisSeasonRecord.winLossRecord.losses),
    premiership_points = as.integer(thisSeasonRecord.aggregatePoints),
    percentage         = thisSeasonRecord.percentage
  )
stopifnot("AFL team missing from name_map" = all(mid_afl$team %in% name_map$afl_team),
          "SQL team missing from name_map" = all(mid_sql$team %in% name_map$sql_team))
mid_afl <- mid_afl %>%
  inner_join(name_map, by = c("team" = "afl_team")) %>%
  select(team = sql_team, rank, played, wins, draws, losses, premiership_points, percentage)

mid_joined <- inner_join(mid_sql, mid_afl, by = "team", suffix = c("_sql", "_afl")) %>%
  mutate(rank_diff = rank_sql - rank_afl, played_diff = played_sql - played_afl,
         wins_diff = wins_sql - wins_afl, draws_diff = draws_sql - draws_afl,
         losses_diff = losses_sql - losses_afl,
         pts_diff = premiership_points_sql - premiership_points_afl,
         pct_diff = round(percentage_sql - percentage_afl, 3),
         match = rank_diff == 0 & played_diff == 0 & wins_diff == 0 &
                 draws_diff == 0 & losses_diff == 0 & pts_diff == 0 &
                 abs(pct_diff) <= pct_tolerance + 1e-9)

cat(sprintf("\n== Mid-season check: %d, Opening Round to round %d (diff = SQL - AFL) ==\n",
            mid_season, mid_round))
print(mid_joined %>% select(team, rank_sql, rank_afl, played_sql, played_afl,
                            pts_sql = premiership_points_sql, pts_afl = premiership_points_afl,
                            pct_sql = percentage_sql, pct_afl = percentage_afl, pct_diff, match))
cat(sprintf("\nMid-season teams compared: %d. Mismatches: %d.\n",
            nrow(mid_joined), sum(!mid_joined$match)))
stopifnot("mid-season join dropped rows" = nrow(mid_joined) == nrow(mid_sql),
          "mid-season AFL ladder has extra rows" = nrow(mid_afl) == nrow(mid_sql))

# 7. Exit status ---------------------------------------------------------------------
# Exit 1 if anything mismatched, so a hook or CI job can tell a pass from a fail.
if (nrow(bad) > 0 || any(!mid_joined$match)) {
  cat("\nRECONCILIATION FAILED: the ladder view does not match the AFL feed.\n")
  quit(status = 1)
}
cat("\nReconciliation passed.\n")
