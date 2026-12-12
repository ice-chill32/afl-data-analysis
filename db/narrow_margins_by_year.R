# Share of home-and-away games won by a narrow margin, by year (2017-2026).
# Reads the `games` table in the Postgres `afl` database, then draws a line chart.
#
#   Rscript db/narrow_margins_by_year.R     # run from the repo root
#
# Connection: database "afl" on localhost:5433 as your Mac user, no password
# (see db/load_games.R). Override with PGHOST, PGPORT, PGUSER, PGDATABASE.
# Writes narrow_margins_by_year.png.

packages <- c("DBI", "RPostgres", "dplyr", "ggplot2")
missing <- packages[!packages %in% rownames(installed.packages())]
if (length(missing) > 0) {
  install.packages(missing, repos = "https://cloud.r-project.org")
}
suppressMessages({
  library(DBI)
  library(dplyr)
  library(ggplot2)
})

# Query ----------------------------------------------------------------------
# Under 1 goal = margin of 1-5 points; under 2 goals = 1-11 points (so it
# includes the first group). Draws are not wins: left out of the numerators,
# kept in the denominator. Home & Away games only.

con <- dbConnect(
  RPostgres::Postgres(),
  host = Sys.getenv("PGHOST", "localhost"),
  port = as.integer(Sys.getenv("PGPORT", "5433")),
  user = Sys.getenv("PGUSER", Sys.info()[["user"]]),
  dbname = Sys.getenv("PGDATABASE", "afl")
)

narrow <- dbGetQuery(con, "
  SELECT year::integer AS year,
         COUNT(*)::integer AS games,
         COUNT(*) FILTER (WHERE margin BETWEEN 1 AND 5)::integer  AS under_1_goal,
         COUNT(*) FILTER (WHERE margin BETWEEN 1 AND 11)::integer AS under_2_goals
  FROM games
  WHERE stage = 'Home & Away'
  GROUP BY year
  ORDER BY year
")
dbDisconnect(con)

print(narrow)

# Chart ----------------------------------------------------------------------

proportions <- bind_rows(
  narrow %>% transmute(year, measure = "Under 1 goal",  proportion = under_1_goal / games),
  narrow %>% transmute(year, measure = "Under 2 goals", proportion = under_2_goals / games)
)

p <- ggplot(proportions, aes(year, proportion, colour = measure)) +
  geom_line(linewidth = 1) +
  geom_point(size = 2.5) +
  scale_colour_manual(values = c("Under 1 goal" = "#0072B2", "Under 2 goals" = "#E69F00")) +
  scale_x_continuous(breaks = unique(proportions$year)) +
  scale_y_continuous(
    labels = scales::percent_format(accuracy = 1),
    limits = c(0, NA),
    expand = expansion(mult = c(0, 0.08))
  ) +
  labs(
    title = "Share of home-and-away games won by a narrow margin",
    subtitle = "AFL men's, 2017-2026. Under 1 goal = margin of 1-5 points; under 2 goals = 1-11 points.",
    x = NULL,
    y = "Proportion of games",
    colour = NULL,
    caption = "Draws are not counted as wins. 2020 was a shortened season (153 games)."
  ) +
  theme_minimal(base_size = 12) +
  theme(
    legend.position = "top",
    legend.justification = "left",
    panel.grid.minor = element_blank(),
    plot.title = element_text(face = "bold"),
    plot.caption = element_text(colour = "grey40")
  )

ggsave("narrow_margins_by_year.png", p, width = 9, height = 5.5, dpi = 150, bg = "white")
cat("Saved narrow_margins_by_year.png\n")
