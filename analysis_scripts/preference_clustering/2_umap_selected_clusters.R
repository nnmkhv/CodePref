## Anna Mokhova

SEED <- 20261124L
UMAP_NEIGHBORS <- 15L
UMAP_MIN_DIST <- 0.15
UMAP_SPREAD <- 1.0
UMAP_METRIC <- "euclidean"
UMAP_INIT <- "spectral"
UMAP_THREADS <- 1L
AXES <- c("commenting", "modularity", "complexity")
AXIS_DISPLAY <- c("Commenting", "Modularity", "Efficiency (lower complexity)")

# Input and output directories
DATA_DIR <- "src"
BOOT_DIR <- NULL
OUTPUT_DIR <- NULL

args <- commandArgs(trailingOnly = TRUE)
if (length(args) >= 1L && nzchar(args[[1L]])) DATA_DIR <- args[[1L]]
if (length(args) >= 2L && nzchar(args[[2L]])) BOOT_DIR <- args[[2L]]
if (length(args) >= 3L && nzchar(args[[3L]])) OUTPUT_DIR <- args[[3L]]

if (!dir.exists(DATA_DIR)) {
  stop("DATA_DIR does not exist: ", DATA_DIR,
       "\nSet DATA_DIR at the top of this script or use setwd() in RStudio.",
       call. = FALSE)
}
INPUT_DIR <- DATA_DIR
OUTPUT_ROOT <- if (INPUT_DIR == "src") "clustering_output" else file.path(INPUT_DIR, "..", "clustering_output")
if (is.null(BOOT_DIR)) BOOT_DIR <- file.path(OUTPUT_ROOT, "coding_style_bootstrap")
if (!dir.exists(BOOT_DIR)) {
  stop("Bootstrap directory not found: ", BOOT_DIR,
       "\nRun Script 1 first, or set BOOT_DIR to its output directory.",
       call. = FALSE)
}
if (is.null(OUTPUT_DIR)) OUTPUT_DIR <- file.path(OUTPUT_ROOT, "coding_style_umap")
PLOT_DIR <- file.path(OUTPUT_DIR, "plots")
FINAL_DIR <- file.path(OUTPUT_DIR, "tables")

if (!all(vapply(c("cluster", "ggplot2", "uwot"),
                requireNamespace, logical(1), quietly = TRUE))) {
  stop("Install required packages: install.packages(c('cluster','ggplot2','uwot'))")
}
suppressPackageStartupMessages(library(ggplot2))
for (dir in c(FINAL_DIR, PLOT_DIR))
  dir.create(dir, recursive = TRUE, showWarnings = FALSE)

selected_file <- file.path(BOOT_DIR, "00_selected_cluster_count.csv")
diagnostics_file <- file.path(BOOT_DIR, "01_cluster_count_bootstrap_diagnostics.csv")
if (!file.exists(selected_file) || !file.exists(diagnostics_file)) {
  stop("Step 1 results are missing. Run 1_bootstrap_cluster_selection.R first.\n",
       "Expected: ", selected_file, " and ", diagnostics_file)
}
s <- read.csv(selected_file, stringsAsFactors = FALSE)
if (nrow(s) != 1L) stop("Expected exactly one selection row.")
SELECTED_K <- as.integer(s$selected_k[[1L]])
B <- as.integer(s$bootstrap_replicates[[1L]])
MIN_CLUSTER_SIZE <- as.integer(s$min_cluster_size[[1L]])
MIN_RATINGS_PER_AXIS <- as.integer(s$min_ratings_per_axis[[1L]])
if (anyNA(c(SELECTED_K, B, MIN_CLUSTER_SIZE, MIN_RATINGS_PER_AXIS)) || SELECTED_K < 2L) {
  stop("Invalid Step 1 selection parameters.")
}
raw_path <- file.path(INPUT_DIR, "combined_annotation_am.csv")
if (!file.exists(raw_path)) stop("Input file missing: ", raw_path)
raw_md5 <- as.character(unname(tools::md5sum(raw_path)))
if (!identical(raw_md5, as.character(s$raw_input_md5[[1L]]))) {
  stop("The raw input differs from the Step 1 input (MD5 mismatch).",
       " Re-run Step 1 on this dataset before running Step 2.")
}

d <- read.csv(diagnostics_file, stringsAsFactors = FALSE)
if (!all(c("k", "original_silhouette", "bootstrap_silhouette_mean",
           "ari_mean", "mean_matched_jaccard",
           "worst_reference_cluster_mean_jaccard") %in% names(d))) {
  stop("Step 1 diagnostic CSV does not have the expected columns.")
}
selected <- d[d$k == SELECTED_K, , drop = FALSE]
if (nrow(selected) != 1L) stop("Selected k not found exactly once in diagnostic CSV.")
BEST_SIL_K <- as.integer(s$original_best_silhouette_k[[1L]])
PARISMONIOUS_K <- as.integer(s$smallest_quality_comparable_k[[1L]])
message("STEP 2: Loading selected k = ", SELECTED_K,
        " (bootstrap silhouette ", sprintf("%.4f", selected$bootstrap_silhouette_mean),
        "; mean ARI ", sprintf("%.4f", selected$ari_mean),
        "; mean Jaccard ", sprintf("%.4f", selected$mean_matched_jaccard), ")")
message("Bootstrap outputs: ", BOOT_DIR)
message("UMAP outputs: ", OUTPUT_DIR)

clean_axis <- function(x) {
  x <- tolower(trimws(as.character(x)))
  x[x == "comments"] <- "commenting"
  x[x == "modules"] <- "modularity"
  x[x == "complex"] <- "complexity"
  x
}

# Refit Ward clustering at the selected k
message("\nRefitting Ward.D2 at the automatically selected k")
raw_path <- file.path(INPUT_DIR, "combined_annotation_am.csv")
if (!file.exists(raw_path)) {
  stop("Expected the primary CodePref input: ", raw_path,
       ". Reconstructing original annotator IDs from other files is unsafe.")
}
raw <- read.csv(raw_path, check.names = FALSE, stringsAsFactors = FALSE)
required <- c("Preference_type", paste0("Annotator_ID_", c("1st", "2nd", "3rd")),
              paste0("Annotator_Selected_", c("1st", "2nd", "3rd")))
if (!all(required %in% names(raw))) stop("Required raw input columns are missing.")
raw_axes <- clean_axis(raw$Preference_type)
unknown_axes <- setdiff(unique(stats::na.omit(raw_axes)), c(AXES, "readability", ""))
if (length(unknown_axes)) {
  stop("Unexpected preference axes: ", paste(unknown_axes, collapse = ", "))
}
parts <- lapply(c("1st", "2nd", "3rd"), function(slot) {
  data.frame(
    pair_id = seq_len(nrow(raw)),
    preference_axis = raw_axes,
    annotator_id = trimws(as.character(raw[[paste0("Annotator_ID_", slot)]])),
    score = suppressWarnings(as.numeric(raw[[paste0("Annotator_Selected_", slot)]])),
    stringsAsFactors = FALSE
  )
})
long <- do.call(rbind, parts)
long <- long[long$preference_axis %in% AXES &
               !is.na(long$annotator_id) & nzchar(long$annotator_id) &
               !is.na(long$score), , drop = FALSE]
if (any(long$score < 0 | long$score > 5)) stop("Ratings outside range 0..5.")
long$preference <- (long$score - 2.5) / 2.5
all_ids <- sort(unique(long$annotator_id))
coverage <- table(factor(long$annotator_id, levels = all_ids),
                  factor(long$preference_axis, levels = AXES))
ids <- rownames(coverage)[apply(coverage, 1L, min) >= MIN_RATINGS_PER_AXIS]
long <- long[long$annotator_id %in% ids, , drop = FALSE]
axis_avg <- stats::aggregate(preference ~ annotator_id + preference_axis,
                             data = long, FUN = mean)
wide <- reshape(axis_avg, idvar = "annotator_id", timevar = "preference_axis",
                direction = "wide")
wide <- wide[match(sort(ids), wide$annotator_id), , drop = FALSE]
feature_names <- paste0("preference.", AXES)
if (anyNA(wide[, feature_names, drop = FALSE])) {
  stop("Missing annotator preference after coverage filtering.")
}
feature_mat <- as.matrix(wide[, feature_names, drop = FALSE])
rownames(feature_mat) <- wide$annotator_id
colnames(feature_mat) <- paste0("pref_", AXES)
scaled <- scale(feature_mat)
if (any(!is.finite(scaled))) stop("Non-finite values after feature standardization.")
cluster_dist <- stats::dist(scaled, method = "euclidean")
hc <- stats::hclust(cluster_dist, method = "ward.D2")
labels_raw <- stats::cutree(hc, k = SELECTED_K)
pca <- stats::prcomp(scaled, center = FALSE, scale. = FALSE)
pc1 <- pca$x[, 1L]
order_raw <- as.integer(names(sort(tapply(pc1, labels_raw, mean))))
labels_num <- match(labels_raw, order_raw)
labels <- factor(paste0("Cluster ", labels_num),
                 levels = paste0("Cluster ", seq_len(SELECTED_K)))
ref_sil <- cluster::silhouette(labels_raw, cluster_dist)[, "sil_width"]
if (abs(mean(ref_sil) - selected$original_silhouette) > 1e-6) {
  stop("Full-data Ward clustering does not reproduce bootstrap reference silhouette. ",
       "Check all feature-transformation settings.")
}

reference_membership_path <- file.path(
  BOOT_DIR, sprintf("04_annotator_membership_k%d.csv", SELECTED_K))
if (!file.exists(reference_membership_path)) {
  stop("Bootstrap stage did not export selected k membership: ", reference_membership_path)
}
ref_membership <- read.csv(reference_membership_path, stringsAsFactors = FALSE)
ref_membership <- ref_membership[match(rownames(scaled), ref_membership$annotator_id), ]
if (anyNA(ref_membership$annotator_id)) stop("Missing annotator(s) in reference membership.")
if (!all(outer(as.character(labels), as.character(labels), "==") ==
         outer(ref_membership$cluster, ref_membership$cluster, "=="))) {
  stop("Selected partition and bootstrap reference partition disagree.")
}

final_membership <- data.frame(
  annotator_id = rownames(scaled), cluster = as.character(labels),
  silhouette_width = as.numeric(ref_sil),
  commenting = feature_mat[, "pref_commenting"],
  modularity = feature_mat[, "pref_modularity"],
  complexity = feature_mat[, "pref_complexity"],
  PC1 = pca$x[, 1L], PC2 = pca$x[, 2L],
  within_cluster_peer_retention = ref_membership$within_reference_cluster_peer_retention,
  n_commenting = as.integer(coverage[rownames(scaled), "commenting"]),
  n_modularity = as.integer(coverage[rownames(scaled), "modularity"]),
  n_complexity = as.integer(coverage[rownames(scaled), "complexity"]),
  stringsAsFactors = FALSE
)
write.csv(final_membership, file.path(FINAL_DIR, "annotator_cluster_membership.csv"),
          row.names = FALSE)
write.csv(data.frame(annotator_id = rownames(scaled), feature_mat, check.names = FALSE),
          file.path(FINAL_DIR, "annotator_preference_features.csv"), row.names = FALSE)
write.csv(long, file.path(FINAL_DIR, "annotations_long_no_readability.csv"),
          row.names = FALSE)

# Summarize preferences by cluster
profile_long <- do.call(rbind, lapply(AXES, function(a) {
  data.frame(annotator_id = final_membership$annotator_id,
             cluster = final_membership$cluster,
             axis = a, value = final_membership[[a]],
             stringsAsFactors = FALSE)
}))
profile_long$axis <- factor(profile_long$axis, levels = AXES,
                            labels = AXIS_DISPLAY)
profile_stats <- do.call(rbind, lapply(
  split(profile_long, list(profile_long$cluster, profile_long$axis), drop = TRUE),
  function(x) {
    n <- nrow(x)
    mu <- mean(x$value)
    se <- stats::sd(x$value) / sqrt(n)
    data.frame(cluster = x$cluster[[1L]], axis = as.character(x$axis[[1L]]),
               n_annotators = n, mean_preference = mu,
               sd_preference = stats::sd(x$value),
               ci95_low = max(-1, mu - 1.96 * se),
               ci95_high = min(1, mu + 1.96 * se))
  }
))
rownames(profile_stats) <- NULL
profile_stats$axis <- factor(profile_stats$axis, levels = AXIS_DISPLAY)
write.csv(profile_stats, file.path(FINAL_DIR, "cluster_preference_profiles.csv"),
          row.names = FALSE)
cluster_sizes <- as.data.frame(table(final_membership$cluster))
names(cluster_sizes) <- c("cluster", "n_annotators")
write.csv(cluster_sizes, file.path(FINAL_DIR, "cluster_sizes.csv"), row.names = FALSE)

# UMAP projection

message("\nComputing UMAP projection")
set.seed(SEED)
n_neighbors <- min(UMAP_NEIGHBORS, nrow(scaled) - 1L)
umap <- uwot::umap(
  scaled, n_neighbors = n_neighbors,
  min_dist = UMAP_MIN_DIST, spread = UMAP_SPREAD,
  metric = UMAP_METRIC, n_components = 2L,
  init = UMAP_INIT, scale = FALSE,
  n_threads = UMAP_THREADS, verbose = FALSE
)
final_membership$UMAP1 <- umap[, 1L]
final_membership$UMAP2 <- umap[, 2L]
write.csv(final_membership[, c("annotator_id", "cluster", "UMAP1", "UMAP2",
                               "silhouette_width")],
          file.path(FINAL_DIR, "annotator_umap_coordinates.csv"), row.names = FALSE)
write.csv(final_membership, file.path(FINAL_DIR, "annotator_cluster_membership.csv"),
          row.names = FALSE)

# Plots
colors <- setNames(grDevices::hcl.colors(SELECTED_K, "Dark 3"), levels(labels))
common_theme <- theme_minimal(base_size = 12) + theme(
  plot.title = element_text(face = "bold", size = 13),
  plot.subtitle = element_text(color = "gray35", size = 10),
  panel.grid.minor = element_blank(),
  legend.position = "bottom",
  plot.margin = margin(12, 12, 10, 12)
)
plot_png_pdf <- function(plot, stem, width = 10, height = 7) {
  ggsave(file.path(PLOT_DIR, paste0(stem, ".png")), plot,
         width = width, height = height, dpi = 320, bg = "white", limitsize = FALSE)
  ggsave(file.path(PLOT_DIR, paste0(stem, ".pdf")), plot,
         width = width, height = height, bg = "white", limitsize = FALSE)
}

final_membership$cluster <- factor(final_membership$cluster, levels = levels(labels))
umap_centres <- stats::aggregate(cbind(UMAP1, UMAP2) ~ cluster,
                                 data = final_membership, FUN = median)
# Ellipses require enough non-degenerate points.
ellipse_data <- do.call(rbind, lapply(
  split(final_membership, final_membership$cluster), function(z) {
    if (nrow(z) < 4L ||
        !is.finite(det(stats::cov(z[, c("UMAP1", "UMAP2")]))) ||
        det(stats::cov(z[, c("UMAP1", "UMAP2")])) < 1e-9) return(NULL)
    z
  }
))
p_umap <- ggplot(final_membership, aes(UMAP1, UMAP2, color = cluster))
if (!is.null(ellipse_data) && nrow(ellipse_data)) {
  p_umap <- p_umap + stat_ellipse(
    data = ellipse_data, aes(fill = cluster), geom = "polygon",
    type = "norm", level = 0.80, color = NA, alpha = 0.11,
    show.legend = FALSE
  )
}
p_umap <- p_umap +
  geom_point(shape = 16, size = 3.3, alpha = 0.91, stroke = 0.9) +
  geom_label(data = umap_centres, aes(label = cluster),
             fill = "white", size = 4.2, fontface = "bold", show.legend = FALSE) +
  scale_color_manual(values = colors) + scale_fill_manual(values = colors) +
  coord_equal() +
  labs(title = sprintf("CodePref annotator preference clusters | k = %d", SELECTED_K),
       subtitle = "Ward.D2 groups on standardized three-axis means; UMAP displays those fixed assignments",
       caption = sprintf("Selection: %d pair bootstraps; bootstrap silhouette %.3f; mean ARI %.3f; mean Jaccard %.3f; worst cluster %.3f\nUMAP: neighbors=%d, min_dist=%.2f, spread=%.1f, metric=%s, init=%s, seed=%d",
                         B, selected$bootstrap_silhouette_mean, selected$ari_mean,
                         selected$mean_matched_jaccard,
                         selected$worst_reference_cluster_mean_jaccard,
                         n_neighbors, UMAP_MIN_DIST, UMAP_SPREAD, UMAP_METRIC,
                         UMAP_INIT, SEED),
       x = "UMAP 1", y = "UMAP 2", color = "Cluster") +
  common_theme + theme(legend.position = "right",
                       plot.caption = element_text(hjust = 0, size = 9))
plot_png_pdf(p_umap, "01_umap_selected_clusters", 11, 8)

p_prof <- ggplot(profile_stats, aes(axis, mean_preference, group = cluster,
                                    color = cluster)) +
  geom_hline(yintercept = 0, linetype = "dashed", color = "gray50") +
  geom_line(linewidth = 0.9) + geom_point(size = 3.3) +
  geom_errorbar(aes(ymin = ci95_low, ymax = ci95_high), width = 0.10) +
  scale_color_manual(values = colors) +
  scale_y_continuous(limits = c(-1, 1), breaks = seq(-1, 1, 0.25)) +
  labs(title = "Coding-style preference profiles after bootstrap selection",
       subtitle = sprintf("k=%d; point = annotator-level cluster mean; error bar = approximate 95%% CI", SELECTED_K),
       x = NULL, y = "Preference (-1 = A side; +1 = B side)", color = "Cluster") +
  common_theme + theme(axis.text.x = element_text(angle = 12, hjust = 1))
plot_png_pdf(p_prof, "02_selected_cluster_preference_profiles", 10.5, 6.5)

hm <- final_membership[order(final_membership$cluster, final_membership$PC1), ]
hm_data <- do.call(rbind, lapply(seq_along(AXES), function(i) {
  data.frame(annotator_id = hm$annotator_id, cluster = hm$cluster,
             annotator_order = seq_len(nrow(hm)), axis = AXIS_DISPLAY[[i]],
             score = hm[[AXES[[i]]]])
}))
hm_data$axis <- factor(hm_data$axis, levels = AXIS_DISPLAY)
p_heat <- ggplot(hm_data, aes(axis, annotator_order, fill = score)) +
  geom_tile(color = "white", linewidth = 0.12) +
  scale_fill_gradient2(low = "#3B4CC0", mid = "#F7F7F7", high = "#B40426",
                       midpoint = 0, limits = c(-1, 1), name = "Preference") +
  scale_y_reverse(expand = c(0, 0)) +
  scale_x_discrete(expand = c(0, 0)) +
  labs(title = sprintf("Annotator preference heatmap | k = %d", SELECTED_K),
       subtitle = "Each row is one annotator, grouped by selected Ward cluster and ordered by PC1",
       x = NULL, y = "Annotators (cluster/PC1 order)") +
  common_theme + theme(panel.grid = element_blank(),
                       axis.text.y = element_blank(), axis.ticks.y = element_blank())
plot_png_pdf(p_heat, "03_selected_annotator_heatmap", 9, 12)

# Save methods and settings
cluster_sizes <- cluster_sizes[order(cluster_sizes$cluster), , drop = FALSE]
method_lines <- c(
  "STEP 2: CodePref selected Ward clustering and UMAP projection",
  "============================================================",
  sprintf("Input file: %s", raw_path),
  sprintf("Input MD5: %s", raw_md5),
  sprintf("Bootstrap selection file: %s", selected_file),
  sprintf("Bootstrap iterations: %d", B),
  "Preference dimensions: commenting, modularity, complexity. Readability excluded.",
  "Ratings 0..5 mapped to (score - 2.5)/2.5, mean per annotator per dimension.",
  "Each feature standardized across annotators; Euclidean distance + Ward.D2 linkage.",
  sprintf("SELECTED cluster count (from Step 1): %d", SELECTED_K),
  sprintf("Full-data silhouette: %.5f", selected$original_silhouette),
  sprintf("Bootstrap mean silhouette: %.5f", selected$bootstrap_silhouette_mean),
  sprintf("Bootstrap mean ARI: %.5f", selected$ari_mean),
  sprintf("Bootstrap mean matched Jaccard: %.5f", selected$mean_matched_jaccard),
  sprintf("Weakest-cluster mean Jaccard: %.5f", selected$worst_reference_cluster_mean_jaccard),
  "Stability assessed via mean ARI and clusterwise matched Jaccard; no fixed Jaccard cutoff.",
  sprintf("Annotators: %d | Cluster sizes: %s", nrow(final_membership),
          paste(paste(cluster_sizes$cluster, cluster_sizes$n_annotators, sep = "="),
                collapse = "; ")),
  "UMAP is used only for visualization; selected Ward cluster labels do not come from UMAP.",
  sprintf("UMAP: n_neighbors=%d; min_dist=%.2f; spread=%.2f; metric=%s; init=%s",
          n_neighbors, UMAP_MIN_DIST, UMAP_SPREAD, UMAP_METRIC, UMAP_INIT),
  sprintf("UMAP: n_components=2; pre-standardized features; scale=FALSE; n_threads=%d; seed=%d",
          UMAP_THREADS, SEED),
  "Silhouette widths computed in original three-dimensional standardized feature space.",
  "The bootstrap measures code-pair sampling variability conditional on original annotators.",
  "High-quality UMAP separation alone is not proof of distinct annotator populations."
)
writeLines(method_lines, file.path(OUTPUT_DIR, "00_UMAP_METHODS_AND_RESULTS.txt"))
params <- data.frame(parameter = c("selected_k", "bootstrap_replicates",
                                   "original_silhouette", "bootstrap_mean_silhouette",
                                   "mean_ari", "mean_clusterwise_jaccard",
                                   "weakest_cluster_mean_jaccard",
                                   "cluster_distance", "cluster_linkage", "feature_axes",
                                   "umap_n_neighbors", "umap_min_dist", "umap_spread",
                                   "umap_metric", "umap_init", "umap_dimensions",
                                   "umap_threads", "umap_seed"),
                     value = as.character(c(SELECTED_K, B, selected$original_silhouette,
                                            selected$bootstrap_silhouette_mean, selected$ari_mean,
                                            selected$mean_matched_jaccard,
                                            selected$worst_reference_cluster_mean_jaccard,
                                            "euclidean", "ward.D2", paste(AXES, collapse = "+"),
                                            n_neighbors, UMAP_MIN_DIST, UMAP_SPREAD, UMAP_METRIC,
                                            UMAP_INIT, 2, UMAP_THREADS, SEED)),
                     stringsAsFactors = FALSE)
write.csv(params, file.path(OUTPUT_DIR, "00_UMAP_PARAMETERS.csv"), row.names = FALSE)

grDevices::pdf(file.path(PLOT_DIR, "04_ward_dendrogram_selected_k.pdf"),
               width = 13, height = 7.5, bg = "white")
plot(hc, labels = rownames(scaled), hang = -1, cex = 0.58,
     main = sprintf("Ward.D2 annotator dendrogram (selected k=%d)", SELECTED_K),
     xlab = "Annotators", sub = "", ylab = "Ward fusion height")
rect.hclust(hc, k = SELECTED_K, border = seq_len(SELECTED_K) + 1L)
grDevices::dev.off()

message("\nUMAP STAGE COMPLETE")
message("Selected k from Step 1: ", SELECTED_K)
message("UMAP plot: ", file.path(PLOT_DIR, "01_umap_selected_clusters.pdf"))
message("Cluster assignments: ", file.path(FINAL_DIR, "annotator_cluster_membership.csv"))
