## Anna Mokhova

data_dir <- "data"
output_dir <- "results"
dir.create(data_dir, recursive = TRUE, showWarnings = FALSE)
dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)

AXES <- c("commenting", "complexity", "modularity")
HUMANS <- c("Annotator_Selected_1st", "Annotator_Selected_2nd", "Annotator_Selected_3rd")
MODELS <- c("Qwen3-Coder-30B", "Llama-3-70B", "DeepSeek-GRM-16B",
            "GPT-5-mini", "Claude", "Meta-Llama-3-8B-Instruct",
            "prometheus-13b-v1.0", "starcoder2-15b")
METRICS <- c("mean_absolute_distance", "jensen_shannon_divergence",
             "spearman_correlation_human_mean_vs_model")
DIRECTION <- c(mean_absolute_distance = "lower",
               jensen_shannon_divergence = "lower",
               spearman_correlation_human_mean_vs_model = "higher")
PRETTY_METRIC <- c(mean_absolute_distance = "Disagreement (D)",
                   jensen_shannon_divergence = "Jensen-Shannon divergence (JSD)",
                   spearman_correlation_human_mean_vs_model = "Spearman correlation")

safe_numeric <- function(x) {
  out <- suppressWarnings(as.numeric(as.character(x)))
  out[!is.finite(out) | out != floor(out) | out < 0 | out > 5] <- NA_real_
  out
}

load_ratings <- function(path, include_readability = FALSE) {
  if (!file.exists(path)) stop("Input not found: ", path)
  df <- utils::read.csv(path, check.names = FALSE, stringsAsFactors = FALSE,
                        fileEncoding = "UTF-8")
  required <- c("Preference_type", HUMANS, MODELS)
  missing <- setdiff(required, names(df))
  if (length(missing)) stop("Missing columns in ", basename(path), ": ",
                            paste(missing, collapse = ", "))
  df$Preference_type <- tolower(trimws(as.character(df$Preference_type)))
  keep_axes <- if (include_readability) c(AXES, "readability") else AXES
  df <- df[df$Preference_type %in% keep_axes, c("Preference_type", HUMANS, MODELS), drop = FALSE]
  for (nm in c(HUMANS, MODELS)) df[[nm]] <- safe_numeric(df[[nm]])
  if (nrow(df) == 0L) stop("No valid preference axes in ", path)
  rownames(df) <- NULL
  df
}

groups_of <- function(df) {
  gr <- list(overall = df)
  for (axis in AXES) {
    z <- df[df$Preference_type == axis, , drop = FALSE]
    if (nrow(z)) gr[[axis]] <- z
  }
  if ("readability" %in% df$Preference_type) {
    gr[["readability"]] <- df[df$Preference_type == "readability", , drop = FALSE]
  }
  gr
}

prob_0_5 <- function(x) {
  x <- x[is.finite(x) & x == floor(x) & x >= 0 & x <= 5]
  if (!length(x)) return(rep(NA_real_, 6))
  tabulate(as.integer(x) + 1L, nbins = 6L) / length(x)
}

jsd <- function(p, q, eps = 1e-12) {
  if (anyNA(c(p, q))) return(NA_real_)
  p <- (p + eps) / sum(p + eps)
  q <- (q + eps) / sum(q + eps)
  m <- (p + q) / 2
  (sum(p * log2(p / m)) + sum(q * log2(q / m))) / 2
}

human_human_distance <- function(df) {
  h <- as.matrix(df[, HUMANS, drop = FALSE])
  good <- stats::complete.cases(h)
  if (!any(good)) return(NA_real_)
  h <- h[good, , drop = FALSE]
  mean((abs(h[, 1L] - h[, 2L]) + abs(h[, 1L] - h[, 3L]) +
          abs(h[, 2L] - h[, 3L])) / 3)
}

metric_triplet <- function(df, model) {
  h <- as.matrix(df[, HUMANS, drop = FALSE])
  x <- df[[model]]
  ok <- stats::complete.cases(h) & is.finite(x)
  n <- sum(ok)
  if (n < 3L) return(setNames(rep(NA_real_, length(METRICS)), METRICS))
  h <- h[ok, , drop = FALSE]
  x <- x[ok]
  D <- mean(rowMeans(abs(h - x)))
  J <- jsd(prob_0_5(as.vector(h)), prob_0_5(x))
  hm <- rowMeans(h)
  S <- if (stats::sd(hm) == 0 || stats::sd(x) == 0) NA_real_ else
    suppressWarnings(stats::cor(hm, x, method = "spearman"))
  setNames(c(D, J, S), METRICS)
}

estimate_all <- function(df, cohort) {
  out <- list()
  for (g in names(groups_of(df))) {
    dd <- groups_of(df)[[g]]
    for (model in MODELS) {
      val <- metric_triplet(dd, model)
      n <- sum(stats::complete.cases(dd[, HUMANS, drop = FALSE]) & is.finite(dd[[model]]))
      for (metric in METRICS) out[[length(out) + 1L]] <- data.frame(
        cohort = cohort, group = g, model = model, metric = metric,
        estimate = unname(val[metric]), n_valid = n, n_group = nrow(dd),
        coverage = n / nrow(dd), stringsAsFactors = FALSE)
    }
  }
  do.call(rbind, out)
}

stat_summary <- function(point, draws) {
  good <- draws[is.finite(draws)]
  n <- length(good)
  if (!n) return(c(estimate = point, bootstrap_mean = NA_real_,
                    standard_error = NA_real_, bias = NA_real_, ci_lower = NA_real_,
                    ci_upper = NA_real_, n_bootstrap_successful = 0))
  ci <- as.numeric(stats::quantile(good, probs = c(0.025, 0.975), names = FALSE))
  c(estimate = point, bootstrap_mean = mean(good),
    standard_error = if (n > 1L) stats::sd(good) else NA_real_,
    bias = mean(good) - point, ci_lower = ci[1L], ci_upper = ci[2L],
    n_bootstrap_successful = n)
}

write_csv <- function(x, file) utils::write.csv(x, file, row.names = FALSE, na = "")

model_label <- function(x) {
  y <- c("Qwen3-Coder-30B" = "Qwen3-Coder-30B", "Llama-3-70B" = "Llama-3-70B",
         "DeepSeek-GRM-16B" = "DeepSeek-GRM-16B", "GPT-5-mini" = "GPT-5-mini",
         "Claude" = "Claude", "Meta-Llama-3-8B-Instruct" = "Llama-3-8B",
         "prometheus-13b-v1.0" = "Prometheus-13B", "starcoder2-15b" = "StarCoder2-15B")
  unname(y[x])
}
