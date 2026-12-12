# Load every AFL men's game 2017-2026 (finals included) into the Postgres
# table `games`. Source: AFL Tables, via the fitzRoy package.
#
#   Rscript db/load_games.R --dry-run   # build and check the data, write nothing
#   Rscript db/load_games.R             # check, then replace the contents of `games`
#
# Run from the repo root. Create the table first: psql -d afl -f db/schema.sql
# Connection: database "afl" (override with PGDATABASE). Host, user and password
# come from the usual PG* environment variables or ~/.pgpass, never from this file.

packages <- c("fitzRoy", "dplyr", "DBI", "RPostgres")
missing <- packages[!packages %in% rownames(installed.packages())]
if (length(missing) > 0) {
  install.packages(missing, repos = "https://cloud.r-project.org")
}
suppressMessages({
  library(fitzRoy)
  library(dplyr)
  library(DBI)
})

dry_run <- "--dry-run" %in% commandArgs(trailingOnly = TRUE)
seasons <- 2017:2026

# The AFL's Opening Round (round 0) existed in these seasons only. AFL Tables
# calls it "R1", so every home-and-away round number is shifted down by one.
# (Checked against fetch_results_afl(): round 0 exists for 2024 and 2025, not 2023.)
opening_round_seasons <- 2024:2026

# Finals weeks in order. QF and EF are played in the same week.
finals_week <- c(WF = 1, QF = 2, EF = 2, SF = 3, PF = 4, GF = 5)

raw <- fetch_results_afltables(seasons)

home_and_away <- raw %>%
  filter(grepl("^R[0-9]+$", Round)) %>%
  mutate(round_number = as.integer(Round.Number) - as.integer(Season %in% opening_round_seasons))

# Finals continue the count from the last home-and-away round. Seasons without a
# Wildcard Finals week start at QF/EF one week earlier.
last_ha_round <- home_and_away %>%
  group_by(Season) %>%
  summarise(last_ha = max(round_number), .groups = "drop")

finals <- raw %>%
  filter(!grepl("^R[0-9]+$", Round)) %>%
  group_by(Season) %>%
  mutate(week = unname(finals_week[Round]) - as.integer(!any(Round == "WF"))) %>%
  ungroup() %>%
  left_join(last_ha_round, by = "Season") %>%
  mutate(round_number = as.integer(last_ha + week))

games <- bind_rows(
  home_and_away %>% mutate(stage = "Home & Away"),
  finals %>% mutate(stage = "Finals")
) %>%
  mutate(across(c(Home.Team, Away.Team), ~ recode(.x, "Footscray" = "Western Bulldogs"))) %>%
  group_by(Season) %>%
  arrange(Game, .by_group = TRUE) %>%
  mutate(game_number = row_number()) %>%
  ungroup() %>%
  transmute(
    year = as.integer(Season),
    game_number = as.integer(game_number),
    stage,
    round_number,
    home_team = Home.Team,
    away_team = Away.Team,
    home_score = as.integer(Home.Points),
    away_score = as.integer(Away.Points)
  ) %>%
  arrange(year, game_number)

# Checks: stop before writing anything if the data looks wrong -------------------

expected_teams <- c(
  "Adelaide", "Brisbane Lions", "Carlton", "Collingwood", "Essendon",
  "Fremantle", "Geelong", "Gold Coast", "GWS", "Hawthorn", "Melbourne",
  "North Melbourne", "Port Adelaide", "Richmond", "St Kilda", "Sydney",
  "West Coast", "Western Bulldogs"
)
unexpected <- setdiff(unique(c(games$home_team, games$away_team)), expected_teams)
if (length(unexpected) > 0) stop("Unexpected team names: ", paste(unexpected, collapse = ", "))

if (anyNA(games)) stop("Missing values in games")
if (anyDuplicated(games[c("year", "game_number")]) > 0) stop("Duplicate (year, game_number)")

# 2020 was shortened (153 home-and-away + 9 finals); 2023-2025 had 207 + 9; 2026 has 218
expected_games <- c(
  "2017" = 207, "2018" = 207, "2019" = 207, "2020" = 162, "2021" = 207,
  "2022" = 207, "2023" = 216, "2024" = 216, "2025" = 216, "2026" = 218
)
counts <- table(games$year)
if (!identical(as.integer(counts), as.integer(expected_games[names(counts)]))) {
  print(counts)
  stop("Game counts per season do not match the expected totals")
}

cat("Games per season (stage split) and last round number:\n")
games %>%
  group_by(year) %>%
  summarise(
    games = n(),
    home_and_away = sum(stage == "Home & Away"),
    finals = sum(stage == "Finals"),
    first_round = min(round_number),
    last_round = max(round_number),
    .groups = "drop"
  ) %>%
  print(n = Inf)

if (dry_run) {
  cat("\nDry run: nothing written.\n")
  quit(save = "no")
}

# Write: replace the whole table inside one transaction --------------------------

con <- dbConnect(RPostgres::Postgres(), dbname = Sys.getenv("PGDATABASE", "afl"))
on.exit(dbDisconnect(con))
invisible(dbWithTransaction(con, {
  dbExecute(con, "DELETE FROM games")
  dbAppendTable(con, "games", as.data.frame(games))
}))
cat("\nLoaded", dbGetQuery(con, "SELECT COUNT(*)::integer AS n FROM games")$n, "games.\n")
