## Anna Mokhova

source("00_common.R")
if (!requireNamespace("ggplot2", quietly = TRUE)) {
  stop("Package 'ggplot2' is required: install.packages('ggplot2')")
}
library(ggplot2)

fig_dir <- file.path(output_dir, "figures")
dir.create(fig_dir, recursive = TRUE, showWarnings = FALSE)
summ <- utils::read.csv(file.path(output_dir, "bootstrap_metrics_all.csv"),
                        check.names = FALSE, stringsAsFactors = FALSE)
pw <- utils::read.csv(file.path(output_dir, "pairwise_model_significance_all.csv"),
                      check.names = FALSE, stringsAsFactors = FALSE)

DISPLAY_GROUPS <- c("overall", "commenting", "complexity", "modularity")
STATS <- c("bootstrap_mean", "standard_error", "bias", "ci_lower", "ci_upper")
STATS_LABEL <- c(bootstrap_mean = "Bootstrap mean", standard_error = "Standard error",
                 bias = "Bias", ci_lower = "CI lower", ci_upper = "CI upper")

# Stack heatmap panels on one page.
save_vertical_stack <- function(plots, base_name, panel_height = 7.6, width = 19) {
  stopifnot(length(plots) > 0L)
  height <- panel_height * length(plots)
  pdf_path <- file.path(fig_dir, paste0(base_name, ".pdf"))
  png_path <- file.path(fig_dir, paste0(base_name, ".png"))

  draw_stack <- function() {
    grid::grid.newpage()
    grid::pushViewport(grid::viewport(
      layout = grid::grid.layout(
        nrow = length(plots), ncol = 1L,
        heights = grid::unit(rep(1, length(plots)), "null")
      )
    ))
    on.exit(grid::upViewport(), add = TRUE)
    for (i in seq_along(plots)) {
      grid::pushViewport(grid::viewport(layout.pos.row = i, layout.pos.col = 1L))
      grid::grid.draw(ggplot2::ggplotGrob(plots[[i]]))
      grid::upViewport()
    }
    invisible(NULL)
  }

  grDevices::pdf(pdf_path, width = width, height = height,
                 onefile = FALSE, bg = "white")
  tryCatch(draw_stack(), finally = grDevices::dev.off())

  grDevices::png(png_path, width = width, height = height,
                 units = "in", res = 260, bg = "white")
  tryCatch(draw_stack(), finally = grDevices::dev.off())

  message("Wrote single stacked figure: ", png_path, " and ", pdf_path)
  invisible(c(png_path, pdf_path))
}

heatmap_stats <- function(metric, fig_number, title_text, max_per_page = 18L) {
  z <- summ[summ$metric == metric & summ$group %in% DISPLAY_GROUPS, , drop = FALSE]
  z <- z[rowSums(is.finite(as.matrix(z[, STATS, drop = FALSE]))) == length(STATS),
         , drop = FALSE]
  if (!nrow(z)) {
    warning("No valid results to plot for ", title_text)
    return(invisible(NULL))
  }
  z$group <- factor(z$group, levels = DISPLAY_GROUPS)
  ord_models <- c("Human-Human", MODELS)
  z <- z[order(z$group, match(z$model, ord_models)), , drop = FALSE]
  nice_model <- ifelse(z$model == "Human-Human", "Human-Human", model_label(z$model))
  z$col_label <- paste0(as.character(z$group), " | ", nice_model)
  columns <- unique(z$col_label)

  cells <- do.call(rbind, lapply(STATS, function(stat) {
    data.frame(col_label = z$col_label, stat = stat, value = z[[stat]],
               stringsAsFactors = FALSE)
  }))
  cells <- cells[is.finite(cells$value), , drop = FALSE]
  cells$normalized <- NA_real_
  for (stat in STATS) {
    idx <- which(cells$stat == stat)
    if (!length(idx)) next
    low <- min(cells$value[idx]); high <- max(cells$value[idx])
    cells$normalized[idx] <- if (high == low) 0.5 else
      (cells$value[idx] - low) / (high - low)
  }
  stopifnot(all(is.finite(cells$normalized)))
  cells$label <- ifelse(abs(cells$value) < 0.0001 & cells$value != 0,
                        sprintf("%.1e", cells$value), sprintf("%.3f", cells$value))
  cells$stat <- factor(cells$stat, levels = rev(STATS),
                       labels = unname(STATS_LABEL[rev(STATS)]))
  chunks <- split(columns, ceiling(seq_along(columns) / max_per_page))
  base_name <- sprintf("Figure_%02d", fig_number)
  stacked_plots <- vector("list", length(chunks))

  for (k in seq_along(chunks)) {
    panel <- cells[cells$col_label %in% chunks[[k]], , drop = FALSE]
    panel$col_label <- factor(panel$col_label, levels = chunks[[k]])
    p <- ggplot(panel, aes(x = col_label, y = stat, fill = normalized)) +
      geom_tile(color = "white", linewidth = 0.55) +
      geom_text(aes(label = label, color = normalized > 0.63), size = 3.0) +
      scale_color_manual(values = c(`TRUE` = "white", `FALSE` = "#152c40"),
                         guide = "none") +
      scale_fill_gradient(low = "#eff6fb", high = "#17669b", limits = c(0, 1),
                          name = "Row-normalized\nstatistic") +
      labs(title = NULL, subtitle = NULL, caption = NULL,
           x = NULL, y = NULL) +
      theme_minimal(base_size = 12) +
      theme(panel.grid = element_blank(),
            plot.title = element_blank(),
            plot.subtitle = element_blank(),
            plot.caption = element_blank(),
            axis.text.x = element_text(angle = 62, hjust = 1, vjust = 1, size = 9),
            axis.text.y = element_text(size = 11),
            plot.margin = margin(15, 20, 15, 10))
    stacked_plots[[k]] <- p
  }

  old_panels <- list.files(fig_dir,
                           pattern = paste0("^", base_name, "_panel_[0-9]+\\.(png|pdf)$"),
                           full.names = TRUE)
  if (length(old_panels)) file.remove(old_panels)

  save_vertical_stack(stacked_plots, base_name)
}

significance_heatmap <- function(metric, fig_number, title_text) {
  z <- pw[pw$metric == metric & pw$group %in% DISPLAY_GROUPS &
            is.finite(pw$p_two_sided_bh) & is.finite(pw$diff_a_minus_b),
          , drop = FALSE]
  if (!nrow(z)) {
    warning("No valid paired comparisons to plot for ", title_text)
    return(invisible(NULL))
  }
  z$group <- factor(z$group, levels = DISPLAY_GROUPS)
  z$model_a <- factor(model_label(z$model_a), levels = model_label(MODELS))
  z$model_b <- factor(model_label(z$model_b), levels = model_label(MODELS))
  z <- z[!is.na(z$model_a) & !is.na(z$model_b), , drop = FALSE]
  z$logp <- -log10(pmax(z$p_two_sided_bh, 1e-5))
  z$symbol <- ifelse(z$p_two_sided_bh < .001, "***",
                     ifelse(z$p_two_sided_bh < .01, "**",
                            ifelse(z$p_two_sided_bh < .05, "*", "")))
  z$label <- paste0(sprintf("%.3f", z$p_two_sided_bh), z$symbol)
  stopifnot(all(is.finite(z$logp)), !anyNA(z$label))

  p <- ggplot(z, aes(x = model_b, y = model_a, fill = logp)) +
    geom_tile(color = "white", linewidth = 0.5) +
    geom_text(aes(label = label), size = 2.6, color = "#112a42") +
    facet_wrap(~ group, ncol = 2, scales = "free") +
    scale_fill_gradient(low = "#eff7fb", high = "#17669b",
                        name = expression(-log[10](BH~adjusted~p))) +
    scale_x_discrete(drop = TRUE) +
    scale_y_discrete(drop = TRUE) +
    labs(title = NULL, subtitle = NULL, caption = NULL,
         x = "Model B", y = "Model A") +
    theme_minimal(base_size = 11) +
    theme(panel.grid = element_blank(),
          plot.title = element_blank(),
          plot.subtitle = element_blank(),
          plot.caption = element_blank(),
          strip.text = element_text(face = "bold", size = 13),
          axis.text.x = element_text(angle = 55, hjust = 1, size = 8),
          axis.text.y = element_text(size = 8),
          panel.spacing = grid::unit(1.25, "lines"))
  base_name <- sprintf("Figure_%02d", fig_number)
  ggplot2::ggsave(file.path(fig_dir, paste0(base_name, ".pdf")), plot = p,
                  width = 16, height = 13, bg = "white")
  ggplot2::ggsave(file.path(fig_dir, paste0(base_name, ".png")), plot = p,
                  width = 16, height = 13, dpi = 230, bg = "white")
  message("Wrote ", base_name, ".{pdf,png}")
}

heatmap_stats(METRICS[[1L]], 11, "D_bootstrap")
significance_heatmap(METRICS[[1L]], 12, "D_pairwise_significance")
heatmap_stats(METRICS[[2L]], 13, "JSD_bootstrap")
significance_heatmap(METRICS[[2L]], 14, "JSD_pairwise_significance")
heatmap_stats(METRICS[[3L]], 15, "Spearman_bootstrap")
significance_heatmap(METRICS[[3L]], 16, "Spearman_pairwise_significance")
message("All available figure outputs saved to: ", fig_dir)
