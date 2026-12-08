# 2026 AFL men's season: result of every game, including finals
# Source: AFL Tables, via the fitzRoy package

# Install any missing packages
packages <- c("fitzRoy", "dplyr", "gt")
missing <- packages[!packages %in% rownames(installed.packages())]
if (length(missing) > 0) {
  install.packages(missing, repos = "https://cloud.r-project.org")
}

library(fitzRoy)
library(dplyr)

raw_results <- fetch_results_afltables(2026)

results <- raw_results %>%
  arrange(Game) %>%
  mutate(
    # AFL Tables calls Opening Round "R1" and gives Wildcard Finals no number.
    # Renumber to match the AFL: Opening Round = 0, Wildcard Finals = 25
    round_number = case_when(
      Round == "WF" ~ 25L,
      grepl("^R[0-9]+$", Round) ~ Round.Number - 1L,
      TRUE ~ Round.Number
    ),
    round = case_when(
      round_number == 0 ~ "Opening Round",
      round_number <= 24 ~ paste0("R", round_number),
      TRUE ~ Round
    ),
    stage = if_else(round_number <= 24, "Home & Away", "Finals"),
    across(
      c(Home.Team, Away.Team),
      ~ recode(.x, "Footscray" = "Western Bulldogs")
    ),
    game_number = row_number(), # 1 = first game of the season
    winner = case_when(
      Home.Points > Away.Points ~ Home.Team,
      Away.Points > Home.Points ~ Away.Team,
      TRUE ~ "Draw"
    ),
    margin = abs(Home.Points - Away.Points)
  ) %>%
  select(
    game_number,
    stage,
    round,
    round_number,
    home_team = Home.Team,
    away_team = Away.Team,
    home_score = Home.Points,
    away_score = Away.Points,
    winner,
    margin
  )

print(results, n = Inf, width = Inf)

# Ladder -----------------------------------------------------------------
library(gt)

home_and_away <- results %>%
  filter(stage == "Home & Away")

# One row per team per game
team_games <- bind_rows(
  home_and_away %>%
    transmute(team = home_team, points_for = home_score, points_against = away_score),
  home_and_away %>%
    transmute(team = away_team, points_for = away_score, points_against = home_score)
)

# Ranked as the AFL does: premiership points (win = 4, draw = 2), then percentage
ladder <- team_games %>%
  group_by(team) %>%
  summarise(
    wins = sum(points_for > points_against),
    draws = sum(points_for == points_against),
    losses = sum(points_for < points_against),
    percentage = 100 * sum(points_for) / sum(points_against)
  ) %>%
  arrange(desc(4 * wins + 2 * draws), desc(percentage)) %>%
  mutate(rank = row_number()) %>%
  select(rank, team, wins, draws, losses, percentage)

# Top 6 (gold) go straight to finals; 7th to 10th (green) play wildcard finals
ladder_table <- ladder %>%
  mutate(group = case_when(
    rank <= 6 ~ "Top 6",
    rank <= 10 ~ "Qualified for the wildcard final",
    TRUE ~ "Missed the finals"
  )) %>%
  gt(groupname_col = "group") %>%
  tab_header(title = "2026 AFL ladder") %>%
  cols_label(
    rank = "Rank", team = "Team", wins = "W", draws = "D",
    losses = "L", percentage = "%"
  ) %>%
  fmt_number(columns = percentage, decimals = 1) %>%
  tab_style(
    style = cell_fill(color = "#FFD700", alpha = 0.3),
    locations = cells_body(rows = rank <= 6)
  ) %>%
  tab_style(
    style = cell_fill(color = "#38A832", alpha = 0.2),
    locations = cells_body(rows = rank >= 7 & rank <= 10)
  ) %>%
  # Group headings act as spacers between the three blocks
  tab_style(
    style = cell_text(weight = "bold"),
    locations = cells_row_groups()
  ) %>%
  tab_options(row_group.padding = px(10))

print(ladder_table)
