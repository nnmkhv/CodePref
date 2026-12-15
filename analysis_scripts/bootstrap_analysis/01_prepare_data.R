## Anna Mokhova

source("00_common.R")
src_dir <- "src"
main_file <- file.path(src_dir, "combined_annotation_filtered.csv")
current <- load_ratings(main_file, include_readability = FALSE)

# Check code pairs without assuming matching row order.
read_pair_multiset <- function(path) {
  d <- utils::read.csv(path, check.names = FALSE, stringsAsFactors = FALSE,
                       fileEncoding = "UTF-8")
  necessary <- c("Preference_type", "Code_A", "Code_B")
  if (!all(necessary %in% names(d))) {
    stop("Source file is missing code-pair columns: ", basename(path))
  }
  d$Preference_type <- tolower(trimws(as.character(d$Preference_type)))
  d <- d[d$Preference_type %in% AXES, necessary, drop = FALSE]
  key <- function(x) {
    x <- as.character(x)
    x[is.na(x)] <- "<MISSING-CODE>"
    enc2utf8(x)
  }
  sort(paste(key(d$Preference_type), key(d$Code_A), key(d$Code_B),
             sep = "\u241e"), method = "radix")
}

names_to_check <- c("combined_annotation_filtered.csv", "CodePref_filtered.csv",
                    "CodePref-annotated_filtered.csv",
                    "combined_annotation_am_filtered.csv")
reference_keys <- read_pair_multiset(main_file)
checks <- lapply(names_to_check, function(filename) {
  path <- file.path(src_dir, filename)
  keys <- read_pair_multiset(path)
  same <- identical(keys, reference_keys)
  if (!same) stop("Code-pair multiset mismatch in ", filename,
                  ". Inspect filtered CSV files before continuing.")
  data.frame(file = filename, n_rows = length(keys), matches_main = same,
             stringsAsFactors = FALSE)
})
write_csv(do.call(rbind, checks), file.path(output_dir, "code_pair_crosscheck.csv"))

write_csv(current, file.path(data_dir, "ratings_current.csv"))
counts <- as.data.frame(table(current$Preference_type), stringsAsFactors = FALSE)
names(counts) <- c("preference_axis", "n_examples")
counts <- rbind(counts, data.frame(preference_axis = "overall", n_examples = nrow(current)))
write_csv(counts, file.path(output_dir, "dataset_counts.csv"))

groups <- groups_of(current)
coverage <- do.call(rbind, lapply(MODELS, function(model) {
  do.call(rbind, lapply(names(groups), function(group_name) {
    d <- groups[[group_name]]
    ok <- stats::complete.cases(d[, HUMANS, drop = FALSE]) & is.finite(d[[model]])
    data.frame(group = group_name, model = model, n_total = nrow(d),
               n_complete = sum(ok), n_missing = sum(!ok),
               coverage = mean(ok), stringsAsFactors = FALSE)
  }))
}))
write_csv(coverage, file.path(output_dir, "model_coverage.csv"))

cat("Prepared current filtered dataset from: ", main_file, "\n", sep = "")
cat("Rows: ", nrow(current), "; models: ", length(MODELS), "\n", sep = "")
print(counts, row.names = FALSE)
