## Anna Mokhova

# Settings
DATA_DIR <- "src"
OUTPUT_DIR <- NULL
B <- 500L
MAX_K <- 8L
MIN_CLUSTER_SIZE <- 5L
MIN_RATINGS_PER_AXIS <- 5L
USE_PAIR_CENTERED_SCORES <- FALSE
SEED <- 20261124L
SHOW_PROGRESS_EVERY <- 50L

args <- commandArgs(trailingOnly = TRUE)
if (length(args) >= 1L && nzchar(args[[1L]])) DATA_DIR <- args[[1L]]
if (length(args) >= 2L && nzchar(args[[2L]])) OUTPUT_DIR <- args[[2L]]
if (length(args) >= 3L && nzchar(args[[3L]])) B <- as.integer(args[[3L]])
if (!dir.exists(DATA_DIR)) {
  stop("DATA_DIR does not exist: ", DATA_DIR,
       "\nSet DATA_DIR at the top of this script or supply the path on the command line.",
       call. = FALSE)
}
if (is.null(OUTPUT_DIR)) {
  output_root <- if (DATA_DIR == "src") "clustering_output" else file.path(DATA_DIR, "..", "clustering_output")
  OUTPUT_DIR <- file.path(output_root, "coding_style_bootstrap")
}
if (!is.finite(B) || B < 20L) stop("B must be >= 20 (500+ recommended).")
if (!requireNamespace("cluster", quietly = TRUE) ||
    !requireNamespace("ggplot2", quietly = TRUE)) {
  stop("Install required R packages: install.packages(c('cluster', 'ggplot2'))")
}
set.seed(SEED)
dir.create(OUTPUT_DIR, showWarnings = FALSE, recursive = TRUE)
unlink(file.path(OUTPUT_DIR, c(
  "07_paired_silhouette_comparison.png",
  "07_paired_silhouette_comparison.pdf",
  "07_paired_silhouette_comparison.csv",
  "08_selected_clusterwise_jaccard.png",
  "08_selected_clusterwise_jaccard.pdf",
  "09_selected_clusterwise_jaccard.csv"
)))

AXES <- c("commenting", "modularity", "complexity")
message("CodePref bootstrap | input: ", DATA_DIR)
message("Output directory: ", OUTPUT_DIR)
message("Bootstrap replicates: ", B)

# Read ratings
clean_axis <- function(x) {
  x <- tolower(trimws(as.character(x)))
  x[x == "comments"] <- "commenting"
  x[x == "modules"] <- "modularity"
  x[x == "complex"] <- "complexity"
  x
}

load_annotations <- function(data_dir) {
  raw_file <- file.path(data_dir, "combined_annotation_am.csv")
  long_file <- file.path(data_dir, "coding_style_clusters", "annotations_long_clean.csv")

  if (file.exists(raw_file)) {
    raw <- read.csv(raw_file, check.names = FALSE, stringsAsFactors = FALSE)
    required <- c("Preference_type", paste0("Annotator_ID_", c("1st", "2nd", "3rd")),
                  paste0("Annotator_Selected_", c("1st", "2nd", "3rd")))
    if (!all(required %in% names(raw))) {
      stop("Missing raw columns: ", paste(setdiff(required, names(raw)), collapse = ", "))
    }
    parts <- lapply(c("1st", "2nd", "3rd"), function(slot) {
      data.frame(
        pair_id = seq_len(nrow(raw)),
        preference_axis = clean_axis(raw$Preference_type),
        annotator_id = trimws(as.character(raw[[paste0("Annotator_ID_", slot)]])),
        score = suppressWarnings(as.numeric(raw[[paste0("Annotator_Selected_", slot)]])),
        stringsAsFactors = FALSE
      )
    })
    d <- do.call(rbind, parts)
    message("Using raw input: ", raw_file)
  } else if (file.exists(long_file)) {
    d <- read.csv(long_file, stringsAsFactors = FALSE)
    required <- c("pair_id", "preference_axis", "annotator_id", "score")
    if (!all(required %in% names(d))) {
      stop("Missing columns from clean long table: ",
           paste(setdiff(required, names(d)), collapse = ", "))
    }
    d <- d[, required]
    d$preference_axis <- clean_axis(d$preference_axis)
    message("Using cleaned long data: ", long_file)
  } else {
    stop("Could not find combined_annotation_am.csv or ", long_file)
  }

  unknown <- setdiff(unique(stats::na.omit(d$preference_axis)),
                     c(AXES, "readability", ""))
  if (length(unknown)) {
    stop("Unrecognized preference axis: ", paste(unknown, collapse = ", "),
         ". Inspect your input rather than silently dropping new axes.")
  }
  d <- d[d$preference_axis %in% AXES &
           !is.na(d$annotator_id) & nzchar(d$annotator_id) &
           !is.na(d$score) & !is.na(d$pair_id), , drop = FALSE]
  if (any(d$score < 0 | d$score > 5)) stop("Scores must be in [0, 5].")
  d$pair_id <- as.character(d$pair_id)
  d$preference <- (d$score - 2.5) / 2.5
  if (USE_PAIR_CENTERED_SCORES) {
    d$preference <- d$score - ave(d$score, d$pair_id, FUN = mean)
  }

  p_axes <- tapply(d$preference_axis, d$pair_id, function(a) length(unique(a)))
  if (any(p_axes != 1L)) {
    stop("At least one pair_id belongs to multiple preference axes.")
  }
  d
}

RAW_INPUT <- file.path(DATA_DIR, "combined_annotation_am.csv")
if (!file.exists(RAW_INPUT)) {
  stop("Required input not found: ", RAW_INPUT,
       ". This two-step workflow expects the raw combined CodePref file.")
}
RAW_INPUT_MD5 <- unname(tools::md5sum(RAW_INPUT))
d <- load_annotations(DATA_DIR)
all_ids <- sort(unique(d$annotator_id))
coverage <- table(factor(d$annotator_id, levels = all_ids),
                  factor(d$preference_axis, levels = AXES))
keep_ids <- rownames(coverage)[apply(coverage, 1L, min) >= MIN_RATINGS_PER_AXIS]
if (length(keep_ids) < 4L) stop("Fewer than four annotators pass coverage filtering.")
if (length(keep_ids) != length(all_ids)) {
  message("Excluded ", length(all_ids) - length(keep_ids),
          " annotators with insufficient per-axis ratings.")
}
d <- d[d$annotator_id %in% keep_ids, , drop = FALSE]
ids <- sort(keep_ids)
n_ids <- length(ids)
n_axes <- length(AXES)

id_index <- match(d$annotator_id, ids)
axis_index <- match(d$preference_axis, AXES)
group_index <- (id_index - 1L) * n_axes + axis_index
pair_levels <- unique(d$pair_id)
pair_index <- match(d$pair_id, pair_levels)
pair_axis <- d$preference_axis[match(pair_levels, d$pair_id)]
axis_pairs <- lapply(AXES, function(a) which(pair_axis == a))
n_pairs <- length(pair_levels)

message("Eligible annotators: ", n_ids, "; code pairs: ", n_pairs,
        "; ratings: ", nrow(d))
message("Pairs by axis: ", paste(paste0(AXES, "=", lengths(axis_pairs)), collapse = ", "))

# Annotator features and clustering
weighted_means <- function(pair_weights) {
  observation_weights <- pair_weights[pair_index]
  sums <- rowsum(
    cbind(weighted_score = d$preference * observation_weights,
          weight = observation_weights),
    group = group_index,
    reorder = TRUE
  )
  flat <- rep(NA_real_, n_ids * n_axes)
  group_numbers <- as.integer(rownames(sums))
  positive <- sums[, "weight"] > 0
  flat[group_numbers[positive]] <-
    sums[positive, "weighted_score"] / sums[positive, "weight"]
  mat <- matrix(flat, nrow = n_ids, ncol = n_axes, byrow = TRUE,
                dimnames = list(ids, paste0("pref_", AXES)))
  if (any(!is.finite(mat))) return(NULL)
  mat
}

make_scaled <- function(mat) {
  s <- apply(mat, 2L, stats::sd)
  if (any(!is.finite(s) | s <= 0)) return(NULL)
  scale(mat)
}

cluster_fit <- function(mat, candidate_k) {
  scaled <- make_scaled(mat)
  if (is.null(scaled)) return(NULL)
  dd <- stats::dist(scaled, method = "euclidean")
  hc <- stats::hclust(dd, method = "ward.D2")
  ks <- as.character(candidate_k)
  labels <- setNames(vector("list", length(candidate_k)), ks)
  silhouettes <- numeric(length(candidate_k))
  min_size <- integer(length(candidate_k))
  names(silhouettes) <- names(min_size) <- ks
  for (i in seq_along(candidate_k)) {
    k <- candidate_k[[i]]
    g <- stats::cutree(hc, k = k)
    labels[[i]] <- g
    silhouettes[[i]] <- mean(cluster::silhouette(g, dd)[, "sil_width"])
    min_size[[i]] <- min(tabulate(g, nbins = k))
  }
  list(scaled = scaled, distance = dd, hc = hc,
       labels = labels, silhouette = silhouettes, min_size = min_size)
}

adjusted_rand <- function(a, b) {
  tab <- table(a, b)
  choose2 <- function(x) x * (x - 1) / 2
  total <- choose2(sum(tab))
  row_pairs <- sum(choose2(rowSums(tab)))
  col_pairs <- sum(choose2(colSums(tab)))
  common_pairs <- sum(choose2(tab))
  expected <- row_pairs * col_pairs / total
  maximum <- (row_pairs + col_pairs) / 2
  if (abs(maximum - expected) < 1e-12) {
    return(if (identical(as.integer(a), as.integer(b))) 1 else 0)
  }
  (common_pairs - expected) / (maximum - expected)
}

matched_jaccard <- function(reference, bootstrap) {
  original <- sort(unique(reference))
  alternative <- sort(unique(bootstrap))
  vapply(original, function(i) {
    in_ref <- reference == i
    max(vapply(alternative, function(j) {
      in_boot <- bootstrap == j
      sum(in_ref & in_boot) / sum(in_ref | in_boot)
    }, numeric(1)))
  }, numeric(1))
}

ref <- cluster_fit(weighted_means(rep(1, n_pairs)),
                   seq.int(2L, min(MAX_K, n_ids - 1L)))
if (is.null(ref)) stop("Could not build reference profiles.")
ks <- as.integer(names(ref$silhouette))
knames <- as.character(ks)
original_valid <- ref$min_size >= MIN_CLUSTER_SIZE
if (!any(original_valid)) {
  stop("No full-data k meets MIN_CLUSTER_SIZE. Lower that setting only if justified.")
}
best_k <- ks[which.max(ifelse(original_valid, ref$silhouette, -Inf))]
best_name <- as.character(best_k)
message("Reference best eligible silhouette: k=", best_k, ", score=",
        sprintf("%.4f", ref$silhouette[[best_name]]))

# Bootstrap code pairs within each axis
boot_sil <- boot_ari <- boot_min_j <- boot_avg_j <- boot_min_n <-
  matrix(NA_real_, B, length(ks), dimnames = list(NULL, knames))
boot_cluster_j <- lapply(knames, function(k) {
  matrix(NA_real_, nrow = B, ncol = as.integer(k),
         dimnames = list(NULL, paste0("Cluster ", seq_len(as.integer(k)))))
})
names(boot_cluster_j) <- knames
pairwise_same <- lapply(knames, function(k) {
  matrix(0, nrow = n_ids, ncol = n_ids, dimnames = list(ids, ids))
})
names(pairwise_same) <- knames

attempt <- 0L
completed <- 0L
max_attempts <- B * 10L
while (completed < B && attempt < max_attempts) {
  attempt <- attempt + 1L
  sampled_pair_indices <- unlist(lapply(axis_pairs, function(ix) {
    sample(ix, size = length(ix), replace = TRUE)
  }), use.names = FALSE)
  boot_weights <- tabulate(sampled_pair_indices, nbins = n_pairs)
  boot_features <- weighted_means(boot_weights)
  if (is.null(boot_features)) next
  fit <- cluster_fit(boot_features, ks)
  if (is.null(fit)) next

  completed <- completed + 1L
  for (key in knames) {
    g0 <- ref$labels[[key]]
    gb <- fit$labels[[key]]
    j <- matched_jaccard(g0, gb)
    boot_sil[completed, key] <- fit$silhouette[[key]]
    boot_min_n[completed, key] <- fit$min_size[[key]]
    boot_ari[completed, key] <- adjusted_rand(g0, gb)
    boot_min_j[completed, key] <- min(j)
    boot_avg_j[completed, key] <- mean(j)
    boot_cluster_j[[key]][completed, ] <- j
    pairwise_same[[key]] <- pairwise_same[[key]] + outer(gb, gb, "==")
  }
  if (completed %% SHOW_PROGRESS_EVERY == 0L || completed == B) {
    message("Successful bootstrap replicates: ", completed, "/", B)
  }
}
if (completed < B) {
  stop("Only ", completed, " successful replicates after ", attempt,
       " attempts. Check per-annotator axis coverage.")
}

# Compare silhouette quality and stability
ci95 <- function(x) stats::quantile(x, c(0.025, 0.975), na.rm = TRUE,
                                    names = FALSE)
median_ci <- function(x) c(median(x), ci95(x))

# Use the SD of paired bootstrap differences, not the SE of the mean.
boot_deltas <- sweep(boot_sil, 1L, boot_sil[, best_name], FUN = function(x, y) y - x)

diagnostics <- do.call(rbind, lapply(knames, function(key) {
  k <- as.integer(key)
  delta <- ref$silhouette[[best_name]] - ref$silhouette[[key]]
  delta_boot <- boot_deltas[, key]
  delta_ci <- ci95(delta_boot)
  sil_ci <- ci95(boot_sil[, key])
  ari_ci <- ci95(boot_ari[, key])
  jj_mean <- colMeans(boot_cluster_j[[key]])
  data.frame(
    k = k,
    original_silhouette = ref$silhouette[[key]],
    original_min_cluster_n = as.integer(ref$min_size[[key]]),
    original_passes_min_size = isTRUE(original_valid[[key]]),
    bootstrap_silhouette_mean = mean(boot_sil[, key]),
    bootstrap_silhouette_ci_low = sil_ci[1],
    bootstrap_silhouette_ci_high = sil_ci[2],
    silhouette_loss_vs_best = delta,
    paired_loss_bootstrap_mean = mean(delta_boot),
    paired_loss_bootstrap_sd = stats::sd(delta_boot),
    paired_loss_ci_low = delta_ci[1],
    paired_loss_ci_high = delta_ci[2],
    difference_not_resolved_by_95ci = delta_ci[1] <= 0 && delta_ci[2] >= 0,
    boot_fraction_min_size_ok = mean(boot_min_n[, key] >= MIN_CLUSTER_SIZE),
    ari_mean = mean(boot_ari[, key]),
    ari_median = stats::median(boot_ari[, key]),
    ari_ci_low = ari_ci[1],
    ari_ci_high = ari_ci[2],
    mean_matched_jaccard = mean(boot_avg_j[, key]),
    worst_reference_cluster_mean_jaccard = min(jj_mean),
    mean_of_worst_jaccard_per_bootstrap = mean(boot_min_j[, key]),
    stringsAsFactors = FALSE
  )
}))

diagnostics$within_paired_one_se <- with(
  diagnostics,
  original_passes_min_size &
    (silhouette_loss_vs_best <= paired_loss_bootstrap_sd + 1e-12)
)
one_se_options <- diagnostics[diagnostics$within_paired_one_se, , drop = FALSE]
one_se_k <- min(one_se_options$k)
ranked <- one_se_options[order(
  -one_se_options$worst_reference_cluster_mean_jaccard,
  -one_se_options$ari_mean,
  one_se_options$k
), , drop = FALSE]
stability_preferred_k <- ranked$k[[1L]]

write.csv(diagnostics, file.path(OUTPUT_DIR, "01_cluster_count_bootstrap_diagnostics.csv"),
          row.names = FALSE)

replicates_long <- do.call(rbind, lapply(knames, function(key) {
  data.frame(
    bootstrap_rep = seq_len(B), k = as.integer(key),
    silhouette = boot_sil[, key],
    paired_loss_vs_reference_best = boot_deltas[, key],
    reference_ari = boot_ari[, key],
    worst_jaccard = boot_min_j[, key],
    mean_jaccard = boot_avg_j[, key],
    minimum_cluster_size = boot_min_n[, key],
    stringsAsFactors = FALSE
  )
}))
write.csv(replicates_long, file.path(OUTPUT_DIR, "02_bootstrap_replicates.csv"),
          row.names = FALSE)

clusterwise <- do.call(rbind, lapply(knames, function(key) {
  j <- boot_cluster_j[[key]]
  do.call(rbind, lapply(seq_len(ncol(j)), function(i) {
    z <- j[, i]
    bounds <- ci95(z)
    data.frame(k = as.integer(key), reference_cluster = paste0("Cluster ", i),
               n_annotators = sum(ref$labels[[key]] == i),
               mean_jaccard = mean(z), median_jaccard = median(z),
               ci_low = bounds[1], ci_high = bounds[2],
               fraction_jaccard_below_0_50 = mean(z < 0.50))
  }))
}))
write.csv(clusterwise, file.path(OUTPUT_DIR, "03_clusterwise_jaccard_stability.csv"),
          row.names = FALSE)

# Save memberships for each k
export_ks <- ks

for (k in export_ks) {
  key <- as.character(k)
  labels0 <- ref$labels[[key]]
  pcs <- stats::prcomp(ref$scaled, center = FALSE, scale. = FALSE)$x[, 1L]
  order_by_pc1 <- as.integer(names(sort(tapply(pcs, labels0, mean))))
  newlabels <- match(labels0, order_by_pc1)
  dd <- cluster::silhouette(labels0, ref$distance)
  coassignment <- pairwise_same[[key]] / B
  peer_retention <- vapply(seq_len(n_ids), function(i) {
    mates <- which(labels0 == labels0[[i]])
    mates <- mates[mates != i]
    if (!length(mates)) return(NA_real_)
    mean(coassignment[i, mates])
  }, numeric(1))
  out <- data.frame(
    annotator_id = ids,
    cluster = paste0("Cluster ", newlabels),
    silhouette_width = as.numeric(dd[, "sil_width"]),
    within_reference_cluster_peer_retention = peer_retention,
    n_commenting = as.integer(coverage[ids, "commenting"]),
    n_modularity = as.integer(coverage[ids, "modularity"]),
    n_complexity = as.integer(coverage[ids, "complexity"]),
    stringsAsFactors = FALSE
  )
  write.csv(out, file.path(OUTPUT_DIR, sprintf("04_annotator_membership_k%d.csv", k)),
            row.names = FALSE)
  if (k %in% c(best_k, one_se_k, stability_preferred_k)) {
    write.csv(coassignment,
              file.path(OUTPUT_DIR, sprintf("05_coassignment_probabilities_k%d.csv", k)))
  }
}

selected_k <- as.integer(stability_preferred_k)
selected <- diagnostics[diagnostics$k == selected_k, , drop = FALSE]
diagnostics$selected <- diagnostics$k == selected_k
diagnostics$eligible_for_selection <- diagnostics$within_paired_one_se &
  diagnostics$original_passes_min_size
write.csv(diagnostics, file.path(OUTPUT_DIR, "01_cluster_count_bootstrap_diagnostics.csv"),
          row.names = FALSE)

selection <- data.frame(
  selected_k = selected_k,
  original_best_silhouette_k = best_k,
  smallest_quality_comparable_k = one_se_k,
  bootstrap_replicates = B,
  bootstrap_seed = SEED,
  min_cluster_size = MIN_CLUSTER_SIZE,
  min_ratings_per_axis = MIN_RATINGS_PER_AXIS,
  max_candidate_k = MAX_K,
  original_silhouette = selected$original_silhouette,
  bootstrap_mean_silhouette = selected$bootstrap_silhouette_mean,
  mean_ari = selected$ari_mean,
  mean_clusterwise_jaccard = selected$mean_matched_jaccard,
  weakest_cluster_mean_jaccard = selected$worst_reference_cluster_mean_jaccard,
  raw_input_basename = basename(RAW_INPUT),
  raw_input_md5 = as.character(RAW_INPUT_MD5),
  input_annotators = n_ids,
  stringsAsFactors = FALSE
)
write.csv(selection, file.path(OUTPUT_DIR, "00_selected_cluster_count.csv"),
          row.names = FALSE)

# Diagnostic plots
suppressPackageStartupMessages(library(ggplot2))
plot_theme <- theme_minimal(base_size = 12) +
  theme(plot.title = element_text(face = "bold", size = 13),
        plot.subtitle = element_text(color = "gray35", size = 10),
        panel.grid.minor = element_blank(),
        plot.margin = margin(12, 14, 12, 12),
        legend.position = "bottom")
blue <- "#24749A"
orange <- "#D97732"

plot_png_pdf <- function(p, stem, width = 9, height = 6) {
  ggsave(file.path(OUTPUT_DIR, paste0(stem, ".png")), p,
         width = width, height = height, dpi = 300, bg = "white")
  ggsave(file.path(OUTPUT_DIR, paste0(stem, ".pdf")), p,
         width = width, height = height, bg = "white")
}

p_sil <- ggplot(diagnostics, aes(k)) +
  geom_vline(xintercept = selected_k, linetype = "dashed", color = orange) +
  geom_errorbar(aes(ymin = bootstrap_silhouette_ci_low,
                    ymax = bootstrap_silhouette_ci_high),
                color = blue, width = 0.14, alpha = 0.55) +
  geom_line(aes(y = bootstrap_silhouette_mean), color = blue, linewidth = 0.9) +
  geom_point(aes(y = bootstrap_silhouette_mean), color = blue, size = 2.8) +
  geom_line(aes(y = original_silhouette), color = "gray40", linetype = "dotdash") +
  geom_point(aes(y = original_silhouette), color = "gray40", size = 1.7) +
  geom_point(data = diagnostics[diagnostics$selected, , drop = FALSE],
             aes(y = bootstrap_silhouette_mean), color = orange, size = 4.4) +
  geom_text(aes(y = bootstrap_silhouette_mean,
                label = sprintf("%.3f", bootstrap_silhouette_mean)),
            color = blue, size = 2.9, vjust = -1.1, check_overlap = TRUE) +
  scale_x_continuous(breaks = ks) +
  labs(title = "A  |  Silhouette quality",
       subtitle = "Blue: bootstrap mean and 95% interval; gray: original; orange: selected k",
       x = "Number of clusters (k)", y = "Average silhouette") + plot_theme

p_ari <- ggplot(diagnostics, aes(k, ari_mean)) +
  geom_vline(xintercept = selected_k, linetype = "dashed", color = orange) +
  geom_errorbar(aes(ymin = ari_ci_low, ymax = ari_ci_high),
                color = blue, width = 0.14, alpha = 0.55) +
  geom_line(color = blue, linewidth = 0.9) + geom_point(color = blue, size = 2.8) +
  geom_point(data = diagnostics[diagnostics$selected, , drop = FALSE],
             color = orange, size = 4.4) +
  geom_text(aes(label = sprintf("%.3f", ari_mean)), size = 2.9, vjust = -1.1,
            check_overlap = TRUE) +
  coord_cartesian(ylim = c(0, 1)) + scale_x_continuous(breaks = ks) +
  labs(title = "B  |  Partition reproducibility",
       subtitle = "Mean adjusted Rand index (ARI), 95% bootstrap interval",
       x = "Number of clusters (k)", y = "Mean ARI") + plot_theme

p_jac <- ggplot(diagnostics, aes(k, mean_matched_jaccard)) +
  geom_vline(xintercept = selected_k, linetype = "dashed", color = orange) +
  geom_line(color = blue, linewidth = 0.9) + geom_point(color = blue, size = 2.8) +
  geom_point(data = diagnostics[diagnostics$selected, , drop = FALSE],
             color = orange, size = 4.4) +
  geom_text(aes(label = sprintf("%.3f", mean_matched_jaccard)),
            size = 2.9, vjust = -1.1, check_overlap = TRUE) +
  coord_cartesian(ylim = c(0, 1)) + scale_x_continuous(breaks = ks) +
  labs(title = "C  |  Clusterwise reproducibility",
       subtitle = "Average best-matched Jaccard across reference clusters",
       x = "Number of clusters (k)", y = "Mean clusterwise Jaccard") +
  plot_theme + theme(panel.grid.major.y = element_blank())

p_worst <- ggplot(diagnostics, aes(k, worst_reference_cluster_mean_jaccard)) +
  geom_vline(xintercept = selected_k, linetype = "dashed", color = orange) +
  geom_line(color = blue, linewidth = 0.9) + geom_point(color = blue, size = 2.8) +
  geom_point(data = diagnostics[diagnostics$selected, , drop = FALSE],
             color = orange, size = 4.4) +
  geom_text(aes(label = sprintf("%.3f", worst_reference_cluster_mean_jaccard)),
            size = 2.9, vjust = -1.1, check_overlap = TRUE) +
  coord_cartesian(ylim = c(0, 1)) + scale_x_continuous(breaks = ks) +
  labs(title = "D  |  Weakest cluster",
       subtitle = "Lowest mean matched Jaccard among reference clusters",
       x = "Number of clusters (k)", y = "Weakest-cluster mean Jaccard") +
  plot_theme + theme(panel.grid.major.y = element_blank())

save_dashboard <- function(filename, as_png = FALSE) {
  if (as_png) {
    grDevices::png(filename, width = 3900, height = 2850, res = 300, bg = "white")
  } else {
    grDevices::pdf(filename, width = 14, height = 10.5, bg = "white")
  }
  grid::grid.newpage()
  grid::pushViewport(grid::viewport(layout = grid::grid.layout(2, 2)))
  panels <- list(p_sil, p_ari, p_jac, p_worst)
  for (i in seq_along(panels)) {
    print(panels[[i]], newpage = FALSE,
          vp = grid::viewport(layout.pos.row = (i - 1L) %/% 2L + 1L,
                              layout.pos.col = (i - 1L) %% 2L + 1L))
  }
  grid::popViewport()
  grDevices::dev.off()
}
save_dashboard(file.path(OUTPUT_DIR, "06_bootstrap_selection_dashboard.png"), TRUE)
save_dashboard(file.path(OUTPUT_DIR, "06_bootstrap_selection_dashboard.pdf"), FALSE)

selected_clusterwise <- clusterwise[clusterwise$k == selected_k, , drop = FALSE]
# Match the PC1-based labels used in step 2.
labels_raw <- ref$labels[[as.character(selected_k)]]
pcs <- stats::prcomp(ref$scaled, center = FALSE, scale. = FALSE)$x[, 1L]
order_raw <- as.integer(names(sort(tapply(pcs, labels_raw, mean))))
selected_clusterwise$raw_id <- as.integer(sub("^Cluster ", "", selected_clusterwise$reference_cluster))
selected_clusterwise$cluster_label <- paste0("Cluster ", match(selected_clusterwise$raw_id, order_raw))
selected_clusterwise <- selected_clusterwise[order(selected_clusterwise$cluster_label), , drop = FALSE]
write.csv(selected_clusterwise,
          file.path(OUTPUT_DIR, "07_selected_clusterwise_jaccard.csv"), row.names = FALSE)

p_clusterwise <- ggplot(selected_clusterwise,
                        aes(cluster_label, mean_jaccard, fill = cluster_label)) +
  geom_col(width = 0.57) +
  geom_errorbar(aes(ymin = ci_low, ymax = ci_high), width = 0.12) +
  geom_text(aes(label = sprintf("%.3f", mean_jaccard)), vjust = -0.6, size = 4) +
  coord_cartesian(ylim = c(0, 1)) +
  labs(title = sprintf("Clusterwise Jaccard stability at selected k = %d", selected_k),
       subtitle = "Best-matched reference clusters across bootstrap replicates",
       x = NULL, y = "Mean matched Jaccard (95% interval)") +
  plot_theme + theme(legend.position = "none")
plot_png_pdf(p_clusterwise, "07_selected_clusterwise_jaccard", 9, 6.5)

summary_lines <- c(
  "STEP 1: CodePref bootstrap cluster-number selection",
  "====================================================",
  sprintf("Input file: %s", RAW_INPUT),
  sprintf("Input MD5: %s", RAW_INPUT_MD5),
  "Axes: commenting, modularity, complexity (readability excluded)",
  sprintf("Annotators: %d | ratings: %d | code pairs: %d", n_ids, nrow(d), n_pairs),
  sprintf("Bootstrap draws: %d | random seed: %d", B, SEED),
  sprintf("Candidate cluster count: k=2 to %d | minimum full-data group size: %d", MAX_K, MIN_CLUSTER_SIZE),
  "Bootstrap: code pairs resampled within each preference axis with all three ratings together.",
  "Clustering: z-scored annotator mean preference, Euclidean distance, Ward.D2 linkage.",
  "Selection: among full-data minimum-size eligible and paired one-SD silhouette-comparable",
  "  partitions, maximize weakest reference cluster mean Jaccard, break ties by ARI and smaller k.",
  "This paired one-SD criterion is an exploratory heuristic, not a formal hypothesis test.",
  sprintf("Best original silhouette k: %d", best_k),
  sprintf("Smallest quality-comparable k: %d", one_se_k),
  sprintf("SELECTED k: %d", selected_k),
  sprintf("Selected original silhouette: %.4f", selected$original_silhouette),
  sprintf("Selected bootstrap mean silhouette: %.4f", selected$bootstrap_silhouette_mean),
  sprintf("Selected mean ARI: %.4f", selected$ari_mean),
  sprintf("Selected mean clusterwise Jaccard: %.4f", selected$mean_matched_jaccard),
  sprintf("Selected weakest-cluster mean Jaccard: %.4f", selected$worst_reference_cluster_mean_jaccard),
  "Jaccard metrics are descriptive measures of reproducibility; no fixed cutoff is imposed.",
  "Bootstrap checks stability conditional on these annotators, not generalization to new annotators.",
  "Run 2_umap_selected_clusters.R on the same raw input and this results directory."
)
writeLines(summary_lines, file.path(OUTPUT_DIR, "00_BOOTSTRAP_METHODS_AND_RESULTS.txt"))
message("\nBOOTSTRAP COMPLETE")
message("Selected number of clusters: k = ", selected_k)
message(sprintf("Bootstrap silhouette %.3f | ARI %.3f | mean Jaccard %.3f | weakest-cluster Jaccard %.3f",
                selected$bootstrap_silhouette_mean, selected$ari_mean,
                selected$mean_matched_jaccard, selected$worst_reference_cluster_mean_jaccard))
message("Selected k saved in: ", file.path(OUTPUT_DIR, "00_selected_cluster_count.csv"))
message("Diagnostic dashboard: ", file.path(OUTPUT_DIR, "06_bootstrap_selection_dashboard.pdf"))
