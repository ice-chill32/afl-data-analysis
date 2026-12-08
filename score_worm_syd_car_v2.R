# Score worm: Carlton v Sydney, Opening Round 2026
# Source: AFL, via the fitzRoy package

library(fitzRoy)
library(dplyr)
library(ggplot2)

# Find the match, then get every score in it
match <- fetch_results_afl(2026, round_number = 0) %>%
  filter(match.homeTeam.name == "Sydney Swans", match.awayTeam.name == "Carlton")

scores <- fetch_score_worm_data(match$match.matchId)

# Sydney is the home team. Positive margin = Carlton ahead
worm <- scores %>%
  transmute(
    quarter = periodNumber,
    minute = cumulativeSeconds / 60, # playing time, breaks excluded
    margin = aggregateAwayScore - aggregateHomeScore
  )

quarters <- scores %>%
  distinct(quarter = periodNumber, seconds = TotalPeriodSeconds) %>%
  arrange(quarter) %>%
  mutate(
    end = cumsum(seconds) / 60,
    middle = end - seconds / 120,
    label = paste0("Q", quarter)
  )

# One shaded rectangle from each score to the next
shading <- worm %>%
  mutate(next_minute = lead(minute)) %>%
  filter(!is.na(next_minute), margin != 0) %>%
  mutate(leader = if_else(margin > 0, "Carlton", "Sydney"))

label_height <- max(worm$margin) + 8

# Team emblems from Squiggle, downloaded once into logos/
dir.create("logos", showWarnings = FALSE)
emblem <- function(team) {
  file <- file.path("logos", paste0(team, ".png"))
  if (!file.exists(file)) {
    url <- paste0("https://squiggle.com.au/wp-content/themes/squiggle/assets/images/", team, ".png")
    download.file(url, file, mode = "wb", quiet = TRUE)
  }
  grid::rasterGrob(png::readPNG(file), interpolate = TRUE)
}

# Place an emblem left of the chart, centred on a given margin value
place_emblem <- function(team, centre) {
  annotation_custom(
    emblem(team),
    xmin = -16, xmax = -6,
    ymin = centre - 8, ymax = centre + 8
  )
}

worm_plot <- ggplot(worm, aes(minute, margin)) +
  geom_rect(
    data = shading,
    aes(
      xmin = minute, xmax = next_minute,
      ymin = pmin(margin, 0), ymax = pmax(margin, 0),
      fill = leader
    ),
    inherit.aes = FALSE, alpha = 0.35
  ) +
  geom_hline(yintercept = 0, colour = "grey30") +
  geom_vline(xintercept = quarters$end, linetype = "dashed", colour = "grey55") +
  geom_step(linewidth = 1) +
  geom_text(
    data = quarters,
    aes(x = middle, y = label_height, label = label),
    fontface = "bold"
  ) +
  place_emblem("Carlton", label_height / 2) +
  place_emblem("Sydney", min(worm$margin) / 2) +
  coord_cartesian(clip = "off") + # allow drawing outside the plot area
  scale_fill_manual(values = c(Carlton = "#001F5B", Sydney = "#8A0303"), guide = "none") +
  scale_x_continuous(breaks = NULL, expand = expansion(mult = c(0, 0.01))) +
  scale_y_continuous(breaks = seq(-60, 40, 20), labels = abs) +
  labs(
    title = "Score worm: Carlton vs Sydney, Opening Round, season 2026",
    x = NULL,
    y = "Margin (points)"
  ) +
  theme_minimal() +
  theme(
    plot.title = element_text(hjust = 0.5, face = "bold"),
    plot.title.position = "plot", # centre on the whole image
    axis.title.y = element_text(margin = margin(r = 75)) # room for emblems
  )

ggsave("score_worm_syd_car_v2.png", worm_plot, width = 10, height = 5.5, dpi = 150, bg = "white")
print(worm_plot)
