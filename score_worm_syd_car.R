# Score worm: Sydney v Carlton, Opening Round 2026
# Source: scoring progression on the AFL Tables match page

library(dplyr)
library(ggplot2)
library(rvest)

url <- "https://afltables.com/afl/stats/games/2026/031620260305.html"

tables <- html_elements(read_html(url), "table")
progression <- tables[grepl("Scoring progression", html_text(tables))]
rows <- html_elements(progression, "tr")
cells <- lapply(rows, function(r) trimws(html_text(html_elements(r, "td"))))

# Scoring events are the 5-cell rows with a "goals.behinds.points - ..." score
score_pattern <- "^\\d+\\.\\d+\\.\\d+ - \\d+\\.\\d+\\.\\d+$"
cells <- Filter(function(x) length(x) == 5 && grepl(score_pattern, x[3]), cells)

events <- tibble(
  score = sapply(cells, `[`, 3),
  # Sydney's time is in column 2, Carlton's in column 4
  time = sapply(cells, function(x) if (grepl("\\d", x[2])) x[2] else x[4])
) %>%
  mutate(
    seconds = as.integer(sub("m.*", "", time)) * 60 +
      as.integer(sub(".*m (\\d+)s", "\\1", time)),
    # The clock restarts each quarter
    quarter = cumsum(seconds < lag(seconds, default = 0)) + 1,
    sydney = as.integer(sub("^\\d+\\.\\d+\\.(\\d+) - .*", "\\1", score)),
    carlton = as.integer(sub(".*\\.(\\d+)$", "\\1", score)),
    margin = carlton - sydney # positive = Carlton ahead
  )

# Quarter lengths in seconds, from the match page headings
quarter_seconds <- c(28 * 60 + 27, 29 * 60 + 28, 40 * 60 + 59, 31 * 60 + 31)
quarter_start <- c(0, cumsum(quarter_seconds))

# Playing time, leaving out the breaks
events <- events %>%
  mutate(minute = (quarter_start[quarter] + seconds) / 60)

worm <- bind_rows(
  tibble(minute = 0, margin = 0),
  select(events, minute, margin),
  tibble(minute = sum(quarter_seconds) / 60, margin = last(events$margin))
)

worm_plot <- ggplot(worm, aes(minute, margin)) +
  geom_hline(yintercept = 0, colour = "grey40") +
  geom_vline(xintercept = quarter_start[2:4] / 60, linetype = "dashed", colour = "grey70") +
  geom_step() +
  scale_y_continuous(labels = abs) +
  labs(
    title = "Sydney v Carlton, Opening Round 2026",
    subtitle = "Above zero: Carlton ahead. Below zero: Sydney ahead.",
    x = "Minutes of play (dashed lines = quarter breaks)",
    y = "Margin (points)"
  ) +
  theme_minimal()

ggsave("score_worm_syd_car.png", worm_plot, width = 10, height = 5, dpi = 150, bg = "white")
print(worm_plot)
