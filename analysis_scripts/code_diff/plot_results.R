## Anna Mokhova

library(readr)
library(dplyr)
library(ggplot2)
library(scales)

results <- read_csv(
  "output/ablation_results.csv",
  show_col_types = FALSE
)

required_columns <- c(
  "dataset",
  "mode",
  "balanced_accuracy"
)

missing_columns <- setdiff(required_columns, colnames(results))

if (length(missing_columns) > 0) {
  stop(
    "Missing required columns: ",
    paste(missing_columns, collapse = ", ")
  )
}

plot_df <- results %>%
  mutate(
    Dataset = recode(
      dataset,
      commenting = "Commenting",
      modularity = "Modularity"
    ),
    Representation = recode(
      mode,
      raw = "Raw\ncode",
      formatted = "Common\nformatting",
      no_comments_docstrings =
        "Comments and\ndocstrings removed",
      surface_normalized_ast =
        "Surface-normalized\nAST",
      structure_only =
        "AST structure\nonly"
    ),
    Representation = factor(
      Representation,
      levels = c(
        "Raw\ncode",
        "Common\nformatting",
        "Comments and\ndocstrings removed",
        "Surface-normalized\nAST",
        "AST structure\nonly"
      )
    )
  )

p <- ggplot(
  plot_df,
  aes(
    x = Representation,
    y = balanced_accuracy,
    group = Dataset,
    colour = Dataset
  )
) +
  geom_hline(
    yintercept = 0.50,
    linetype = "dashed",
    linewidth = 0.55,
    colour = "grey45"
  ) +
  geom_line(
    linewidth = 0.9
  ) +
  geom_point(
    size = 2.8
  ) +
  geom_text(
    aes(
      label = percent(
        balanced_accuracy,
        accuracy = 0.1
      )
    ),
    vjust = -0.8,
    size = 3.1,
    show.legend = FALSE
  ) +
  facet_wrap(
    ~Dataset,
    nrow = 1
  ) +
  scale_y_continuous(
    breaks = seq(0.5, 1.0, by = 0.1),
    labels = percent_format(accuracy = 1),
    expand = expansion(mult = c(0.01, 0.06))
  ) +
  coord_cartesian(
    ylim = c(0.48, 1.03),
    clip = "off"
  ) +
  scale_colour_manual(
    values = c(
      "Commenting" = "#2C7FB8",
      "Modularity" = "#D95F0E"
    )
  ) +
  labs(
    x = NULL,
    y = "Origin-classification balanced accuracy",
    caption = "Dashed line indicates chance-level performance (50%)."
  ) +
  theme_classic(base_size = 11) +
  theme(
    legend.position = "none",
    strip.background = element_blank(),
    strip.text = element_text(
      face = "bold",
      size = 11.5
    ),
    axis.text.x = element_text(
      size = 8.5,
      lineheight = 0.9
    ),
    axis.title.y = element_text(
      margin = margin(r = 8)
    ),
    panel.spacing = grid::unit(1.1, "lines"),
    plot.caption = element_text(
      hjust = 0,
      size = 9,
      colour = "grey35"
    ),
    plot.margin = margin(
      t = 8,
      r = 12,
      b = 5,
      l = 5
    )
  )

print(p)

ggsave(
  filename = "output/origin_classifier_ablation.pdf",
  plot = p,
  width = 7.4,
  height = 3.6,
  units = "in",
  device = grDevices::pdf,
  useDingbats = FALSE
)

ggsave(
  filename = "output/origin_classifier_ablation.png",
  plot = p,
  width = 12,
  height = 3.6,
  units = "in",
  dpi = 400
)
