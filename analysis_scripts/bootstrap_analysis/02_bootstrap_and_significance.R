## Anna Mokhova

source("00_common.R")

input <- file.path(data_dir, "ratings_current.csv")
df <- load_ratings(input)

B <- as.integer(Sys.getenv("APPENDIX_E_BOOTSTRAPS", "1000"))
SEED <- as.integer(Sys.getenv("APPENDIX_E_SEED", "42"))
if (is.na(B) || B < 20L) stop("APPENDIX_E_BOOTSTRAPS must be >= 20")
if (is.na(SEED)) stop("APPENDIX_E_SEED must be an integer")
set.seed(SEED)

make_summary_row <- function(group, model, comparison, metric,
                             point, draws, n_valid, n_group) {
  point <- unname(as.numeric(point)[1L])
  s <- stat_summary(point, draws)

  expected <- c("estimate", "bootstrap_mean", "standard_error", "bias",
                "ci_lower", "ci_upper", "n_bootstrap_successful")
  if (!identical(names(s), expected)) {
    stop("Unexpected stat_summary() output fields: ",
         paste(names(s), collapse = ", "))
  }

  data.frame(
    group = as.character(group),
    model = as.character(model),
    comparison = as.character(comparison),
    metric = as.character(metric),
    estimate = unname(s[["estimate"]]),
    bootstrap_mean = unname(s[["bootstrap_mean"]]),
    standard_error = unname(s[["standard_error"]]),
    bias = unname(s[["bias"]]),
    ci_lower = unname(s[["ci_lower"]]),
    ci_upper = unname(s[["ci_upper"]]),
    n_bootstrap_successful = as.integer(s[["n_bootstrap_successful"]]),
    n_valid = as.integer(n_valid),
    n_group = as.integer(n_group),
    stringsAsFactors = FALSE,
    check.names = FALSE
  )
}

probe <- make_summary_row(
  "schema_test", "test_model", "Human-test_model", METRICS[1],
  point = setNames(1.5, METRICS[1]), draws = c(1.4, 1.6),
  n_valid = 2L, n_group = 2L
)
stopifnot("estimate" %in% names(probe))
stopifnot(!any(grepl("^estimate\\.", names(probe))))
rm(probe)

summary_rows <- list()
pair_rows <- list()
all_draws <- list()
groups <- groups_of(df)

for (g in names(groups)) {
  dd <- groups[[g]]
  message("Bootstrapping ", g, " (", nrow(dd), " items, B=", B, ")")

  arr <- array(
    NA_real_,
    dim = c(B, length(MODELS), length(METRICS)),
    dimnames = list(NULL, MODELS, METRICS)
  )
  hh <- rep(NA_real_, B)

  # Use the same sampled rows for every model.
  for (b in seq_len(B)) {
    idx <- sample.int(nrow(dd), size = nrow(dd), replace = TRUE)
    boot <- dd[idx, , drop = FALSE]
    hh[b] <- human_human_distance(boot)
    for (m in seq_along(MODELS)) {
      arr[b, m, ] <- metric_triplet(boot, MODELS[m])
    }
  }
  all_draws[[g]] <- list(models = arr, human_human = hh)

  hh_point <- human_human_distance(dd)
  summary_rows[[length(summary_rows) + 1L]] <- make_summary_row(
    group = g,
    model = "Human-Human",
    comparison = "Human-Human",
    metric = "mean_absolute_distance",
    point = hh_point,
    draws = hh,
    n_valid = sum(stats::complete.cases(dd[, HUMANS, drop = FALSE])),
    n_group = nrow(dd)
  )

  point_by_model <- lapply(MODELS, function(model) metric_triplet(dd, model))
  names(point_by_model) <- MODELS

  for (m in seq_along(MODELS)) {
    model <- MODELS[m]
    pt <- point_by_model[[m]]
    nvalid <- sum(stats::complete.cases(dd[, HUMANS, drop = FALSE]) &
                    is.finite(dd[[model]]))
    for (metric in METRICS) {
      summary_rows[[length(summary_rows) + 1L]] <- make_summary_row(
        group = g,
        model = model,
        comparison = paste0("Human-", model),
        metric = metric,
        point = pt[[metric]],
        draws = arr[, m, metric],
        n_valid = nvalid,
        n_group = nrow(dd)
      )
    }
  }

  for (metric in METRICS) {
    for (i in seq_len(length(MODELS) - 1L)) {
      for (j in (i + 1L):length(MODELS)) {
        point_a <- point_by_model[[i]][[metric]]
        point_b <- point_by_model[[j]][[metric]]
        differences <- arr[, i, metric] - arr[, j, metric]
        good <- differences[is.finite(differences)]
        n <- length(good)

        taillo <- if (n > 0L) (sum(good <= 0) + 1) / (n + 1) else NA_real_
        tailhi <- if (n > 0L) (sum(good >= 0) + 1) / (n + 1) else NA_real_
        ci <- if (n > 0L) {
          as.numeric(stats::quantile(good, c(0.025, 0.975), names = FALSE))
        } else {
          c(NA_real_, NA_real_)
        }

        pair_rows[[length(pair_rows) + 1L]] <- data.frame(
          group = g,
          metric = metric,
          model_a = MODELS[i],
          model_b = MODELS[j],
          estimate_a = unname(point_a),
          estimate_b = unname(point_b),
          diff_a_minus_b = unname(point_a - point_b),
          bootstrap_diff_mean = if (n > 0L) mean(good) else NA_real_,
          bootstrap_diff_se = if (n > 1L) stats::sd(good) else NA_real_,
          diff_ci_lower = ci[1L],
          diff_ci_upper = ci[2L],
          p_two_sided = if (n > 0L) min(1, 2 * min(taillo, tailhi)) else NA_real_,
          n_bootstrap_successful = as.integer(n),
          stringsAsFactors = FALSE
        )
      }
    }
  }
}

res_raw <- do.call(rbind, summary_rows)
row.names(res_raw) <- NULL
res_raw$coverage <- res_raw$n_valid / res_raw$n_group

required_summary_fields <- c(
  "group", "model", "comparison", "metric", "estimate", "bootstrap_mean",
  "standard_error", "bias", "ci_lower", "ci_upper",
  "n_bootstrap_successful", "n_valid", "n_group", "coverage"
)
stopifnot(identical(names(res_raw), required_summary_fields))
stopifnot(all(res_raw$n_valid <= res_raw$n_group))

needed_numeric <- c("estimate", "bootstrap_mean", "standard_error", "bias",
                    "ci_lower", "ci_upper", "coverage")
valid_row <- res_raw$n_valid >= 3L & res_raw$n_bootstrap_successful >= 2L &
             rowSums(is.finite(as.matrix(res_raw[, needed_numeric, drop = FALSE]))) ==
               length(needed_numeric)

missing_metrics <- res_raw[!valid_row,
   c("group", "model", "metric", "n_valid", "n_bootstrap_successful"), drop = FALSE]
missing_metrics$reason <- ifelse(missing_metrics$n_valid < 3L,
  "fewer_than_three_complete_ratings",
  "undefined_metric_or_insufficient_finite_bootstrap_draws")
write_csv(missing_metrics, file.path(output_dir, "excluded_metrics_audit.csv"))
res <- res_raw[valid_row, , drop = FALSE]
row.names(res) <- NULL
if (!nrow(res)) stop("All metric rows are undefined; inspect ratings_current.csv")
write_csv(res, file.path(output_dir, "bootstrap_metrics_all.csv"))

write_csv(
  res[res$metric == "mean_absolute_distance",
    c("group", "comparison", "metric", "estimate", "bootstrap_mean",
      "standard_error", "bias", "ci_lower", "ci_upper",
      "n_bootstrap_successful", "n_valid", "coverage"), drop = FALSE],
  file.path(output_dir, "bootstrap_agreement_results.csv")
)

for (metric in METRICS[2:3]) {
  filename <- if (metric == "jensen_shannon_divergence")
    "bootstrap_js_results.csv" else "bootstrap_correlation_results.csv"
  write_csv(
    res[res$metric == metric,
      c("group", "model", "metric", "estimate", "bootstrap_mean",
        "standard_error", "bias", "ci_lower", "ci_upper",
        "n_bootstrap_successful", "n_valid", "coverage"), drop = FALSE],
    file.path(output_dir, filename)
  )
}

pws_raw <- do.call(rbind, pair_rows)
row.names(pws_raw) <- NULL
pair_numeric <- c("estimate_a", "estimate_b", "diff_a_minus_b",
                  "bootstrap_diff_mean", "bootstrap_diff_se", "diff_ci_lower",
                  "diff_ci_upper", "p_two_sided")
pair_valid <- pws_raw$n_bootstrap_successful >= 2L &
  rowSums(is.finite(as.matrix(pws_raw[, pair_numeric, drop = FALSE]))) ==
    length(pair_numeric)

missing_pairs <- pws_raw[!pair_valid,
  c("group", "metric", "model_a", "model_b", "n_bootstrap_successful"),
  drop = FALSE]
missing_pairs$reason <- "undefined_model_metric_or_insufficient_finite_bootstrap_draws"
write_csv(missing_pairs, file.path(output_dir, "excluded_pairwise_tests_audit.csv"))

pws <- pws_raw[pair_valid, , drop = FALSE]
row.names(pws) <- NULL
pws$p_two_sided_bh <- NA_real_

# Adjust within each group and metric.
for (g in unique(pws$group)) {
  for (metric in METRICS) {
    idx <- which(pws$group == g & pws$metric == metric)
    if (length(idx)) {
      pws$p_two_sided_bh[idx] <- stats::p.adjust(pws$p_two_sided[idx], method = "BH")
    }
  }
}
stopifnot(all(is.finite(pws$p_two_sided_bh)))
pws$significant_05_bh <- pws$p_two_sided_bh < 0.05
pws$significant_01_bh <- pws$p_two_sided_bh < 0.01

write_csv(pws, file.path(output_dir, "pairwise_model_significance_all.csv"))
for (metric in METRICS) {
  write_csv(pws[pws$metric == metric, , drop = FALSE],
            file.path(output_dir, paste0("pairwise_", metric, ".csv")))
}

overall <- res[res$group == "overall",
  c("model", "metric", "estimate", "bootstrap_mean", "standard_error", "bias",
    "ci_lower", "ci_upper", "n_valid", "n_group", "coverage"), drop = FALSE]
write_csv(overall, file.path(output_dir, "TABLE_AppendixE_overall_metrics.csv"))

by_axis <- res[res$group != "overall",
  c("group", "model", "metric", "estimate", "bootstrap_mean", "standard_error",
    "bias", "ci_lower", "ci_upper", "n_valid", "n_group", "coverage"), drop = FALSE]
write_csv(by_axis, file.path(output_dir, "TABLE_AppendixE_by_axis_metrics.csv"))

significance_counts <- do.call(rbind, lapply(split(pws, list(pws$group, pws$metric),
                                                 drop = TRUE), function(a) {
  if (!nrow(a)) return(NULL)
  data.frame(group = a$group[1L], metric = a$metric[1L],
             n_model_pairs_tested = nrow(a),
             n_significant_BH_05 = sum(a$significant_05_bh),
             n_significant_BH_01 = sum(a$significant_01_bh))
}))
write_csv(significance_counts,
          file.path(output_dir, "TABLE_AppendixE_significance_counts.csv"))

saveRDS(all_draws, file.path(output_dir, "paired_bootstrap_draws.rds"))
