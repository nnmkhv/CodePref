## Anna Mokhova

library(readr)
library(readxl)
library(dplyr)
library(tidyr)
library(stringi)

out <- "output"
dir.create(out, showWarnings = FALSE)
write_result <- function(x, name) write_csv(x, file.path(out, name))
axes <- c("commenting", "modularity", "complexity", "readability")
ratings <- paste0("Annotator_Selected_", c("1st", "2nd", "3rd"))
model_ratings <- c("GPT-5-mini", "Claude", "Qwen3-Coder-30B", "Llama-3-70B", "DeepSeek-GRM-16B")

parse_rating <- function(x) {
  x <- suppressWarnings(as.numeric(x))
  x[!x %in% 0:5] <- NA_real_
  x
}

ann <- read_csv("src/combined_annotation.csv", show_col_types = FALSE) %>%
  mutate(Preference_type = tolower(trimws(Preference_type)),
         across(all_of(c(ratings, model_ratings)), parse_rating))
h <- as.matrix(ann[, ratings])
complete <- rowSums(!is.na(h)) == 3
lo <- apply(h, 1, min)
hi <- apply(h, 1, max)
ann$complete <- complete
ann$high_consensus <- complete & (hi - lo <= 1) & (hi <= 2 | lo >= 3)
ann$human_D <- (abs(h[, 1] - h[, 2]) + abs(h[, 1] - h[, 3]) + abs(h[, 2] - h[, 3])) / 3
stopifnot(nrow(ann) == 2944L, all(complete), !anyNA(ann$high_consensus))

retention <- ann %>% summarise(n_complete = sum(complete), n_retained = sum(high_consensus),
                                percent_of_complete_samples = 100 * n_retained / n_complete)
by_axis <- ann %>% group_by(Preference_type) %>%
  summarise(n_complete = sum(complete), n_low_disagreement = sum(high_consensus), .groups = "drop") %>%
  mutate(percent_low_disagreement_of_complete = round(100 * n_low_disagreement / n_complete, 2))
selection <- bind_rows(
  tibble(Preference_type = "overall", n_complete = retention$n_complete,
         n_low_disagreement = retention$n_retained,
         percent_low_disagreement_of_complete = retention$percent_of_complete_samples),
  by_axis
)
write_result(selection, "Appendix_D_high_consensus_selection.csv")
full_ann <- filter(ann, complete)
high_ann <- filter(ann, high_consensus)
write_result(tibble(dataset_key = c("full", "high_consensus"),
                    dataset = c("Full dataset", "High-consensus subset"), Preference_type = "overall",
                    n_items = c(nrow(full_ann), nrow(high_ann)),
                    human_human_D = c(mean(full_ann$human_D), mean(high_ann$human_D))),
             "Appendix_D_human_disagreement.csv")

js_distance <- function(d, model) {
  d <- d[!is.na(d[[model]]), , drop = FALSE]
  prob <- function(x) {
    n <- tabulate(as.integer(x) + 1L, nbins = 6L)
    n / sum(n)
  }
  p <- prob(unlist(d[ratings], use.names = FALSE))
  q <- prob(d[[model]])
  m <- (p + q) / 2
  kl <- function(a, b) sum(a[a > 0] * log(a[a > 0] / b[a > 0]))
  sqrt((kl(p, m) + kl(q, m)) / 2)
}
js <- bind_rows(lapply(model_ratings, function(model) {
  tibble(model = model, JSD_reported_full = js_distance(full_ann, model),
         JSD_reported_high_consensus = js_distance(high_ann, model))
})) %>% arrange(JSD_reported_full)
write_result(js, "Appendix_D_JSD.csv")

read_sheet <- function(path, sheet) {
  d <- read_excel(path, sheet = sheet, col_types = "text", .name_repair = "minimal", trim_ws = FALSE)
  nm <- names(d)
  blank <- is.na(nm) | trimws(nm) == ""
  nm[blank] <- paste0("blank_", which(blank))
  names(d) <- make.unique(nm, sep = "__dup")
  if ("Preference_type" %in% names(d)) {
    d <- d %>% mutate(Preference_type = tolower(trimws(Preference_type))) %>%
      filter(Preference_type %in% axes)
  }
  d
}

workbook <- "src/RESULTS_max_length_3.xlsx"
sheet_names <- c(baseline = "baseline", one_chat = "one_chat", few_shot = "few_shot",
                 baseline_swapped = "baseline_swapped_columns", one_chat_swapped = "one_chat_swapped_columns",
                 few_shot_swapped = "few_shot_swapped")
sheets <- lapply(sheet_names, function(s) read_sheet(workbook, s))
original <- sheets$one_chat
swapped <- sheets$one_chat_swapped
stopifnot(nrow(original) == nrow(ann), !anyNA(swapped$X), !anyDuplicated(swapped$X),
          identical(original$Preference_type, swapped$Preference_type),
          identical(original$Code_A, swapped$Code_B), identical(original$Code_B, swapped$Code_A))
for (s in c("baseline", "few_shot")) {
  stopifnot(identical(sheets[[s]]$Preference_type, original$Preference_type),
            identical(sheets[[s]]$Problem_title, original$Problem_title))
}
for (s in c("baseline_swapped", "few_shot_swapped")) {
  stopifnot(nrow(sheets[[s]]) == nrow(original))
}

normalize_code <- function(x, mode) {
  x[is.na(x)] <- ""
  x <- stri_trans_nfkc(x)
  x <- gsub("\r\n|\r", "\n", x)
  x <- gsub("[\uFFFD\u2011\u2013\u2014]", "-", x)
  x <- stri_trim_both(gsub("[ \t]+(?=\n|$)", "", x, perl = TRUE))
  if (mode == "ws") x <- stri_replace_all_regex(x, "\\s+", "")
  if (mode == "alnum") x <- gsub("[^A-Za-z0-9_]", "", x)
  x
}
pair_key <- function(d, mode) paste(d$Preference_type, normalize_code(d$Code_A, mode),
                                    normalize_code(d$Code_B, mode), sep = "\u241e")

# Match consensus by code content; accept a key only if its status is unambiguous.
high <- rep(NA, nrow(original))
for (mode in c("exact", "ws", "alnum")) {
  ref <- tibble(key = pair_key(ann, mode), high = ann$high_consensus) %>%
    group_by(key) %>% summarise(n = n_distinct(high), high = first(high), .groups = "drop") %>% filter(n == 1)
  found <- ref$high[match(pair_key(original, mode), ref$key)]
  high[is.na(high)] <- found[is.na(high)]
}
stopifnot(!anyNA(high), sum(high) == sum(ann$high_consensus))

normalize_choice <- function(x) {
  x <- gsub("[^A-Z0-9]+", "", toupper(trimws(as.character(x))))
  case_when(x %in% c("A", "0", "OPTIONA", "SNIPPETA", "CODEA", "TEXTA", "FIRST") ~ "A",
            x %in% c("B", "1", "OPTIONB", "SNIPPETB", "CODEB", "TEXTB", "SECOND") ~ "B",
            TRUE ~ NA_character_)
}
models <- c("Llama3-8B", "Llama3-70B", "Qwen3-8B", "Qwen3-32B", "DS-R1-14B", "DS-Coder-33B",
            "CodeGemma-7B", "StarCoder2-15B", "Qwen3-Coder-30B", "Prometheus-13B", "DS-GRM-16B",
            "GPT-5", "Claude-4.5", "Gemini-3")
setups <- c("BL", "OC", "FS")
specs <- tribble(
  ~setup, ~model, ~original_sheet, ~code_column, ~text_column, ~swapped_sheet, ~swapped_code_column,
  "BL", "Llama3-8B", "baseline", "Llama-3-8B-Instruct_baseline", "Llama-3-8B-Instruct_baseline_text", "baseline_swapped", "Llama-3-8B_baseline",
  "BL", "Llama3-70B", "baseline", "Llama-3-70B-Instruct_baseline", "Llama-3-70B-Instruct_baseline_text", "baseline_swapped", "Llama-3-70B_baseline",
  "BL", "Prometheus-13B", "baseline", "prometheus-eval_baseline", "prometheus-eval_baseline_text", "baseline_swapped", "prometheus-13b_baseline",
  "BL", "DS-GRM-16B", "baseline", "DeepSeek-GRM-16B_baseline", "DeepSeek-GRM-16B_baseline_text", "baseline_swapped", "DeepSeek-GRM-16B_baseline",
  "BL", "Qwen3-8B", "baseline", "Qwen3-8B_baseline", "Qwen3-8B_baseline_text", "baseline_swapped", "Qwen3-8B_baseline",
  "BL", "Qwen3-Coder-30B", "baseline", "Qwen3-Coder_baseline", "Qwen3-Coder_baseline_text", "baseline_swapped", "Qwen3-Coder_baseline",
  "BL", "Qwen3-32B", "baseline", "Qwen3-32B_baseline", "Qwen3-32B_baseline_text", "baseline_swapped", "Qwen3-32B_baseline",
  "BL", "DS-Coder-33B", "baseline", "deepseek-coder-33b-instruct_baseline", "deepseek-coder-33b-instruct_baseline_text", "baseline_swapped", "deepseek-coder-33b_baseline",
  "BL", "StarCoder2-15B", "baseline", "starcoder2-15b_baseline", "starcoder2-15b_baseline_text", "baseline_swapped", "starcoder2-15b_baseline",
  "BL", "DS-R1-14B", "baseline", "DeepSeek-R1-Distill-Qwen-14B_baseline", "DeepSeek-R1-Distill-Qwen-14B_baseline_text", "baseline_swapped", "DeepSeek-R1-Distill-Qwen-14B_baseline",
  "OC", "Llama3-8B", "one_chat", "Meta-Llama-3-8B_baseline", "Meta-Llama-3-8B_baseline_text", "one_chat_swapped", "Meta-Llama-3-8B_baseline",
  "OC", "Llama3-70B", "one_chat", "Meta-Llama-3-70B_baseline", "Meta-Llama-3-70B_baseline_text", "one_chat_swapped", "Meta-Llama-3-70B_baseline",
  "OC", "Prometheus-13B", "one_chat", "prometheus-eval_baseline", "prometheus-eval_baseline_text", "one_chat_swapped", "prometheus-13b-v1.0_baseline",
  "OC", "DS-GRM-16B", "one_chat", "DeepSeek-GRM-16B_baseline", "DeepSeek-GRM-16B_baseline_text", "one_chat_swapped", "DeepSeek-GRM-16B_baseline",
  "OC", "Qwen3-8B", "one_chat", "Qwen3-8B_baseline", "Qwen3-8B_baseline_text", "one_chat_swapped", "Qwen3-8B_baseline",
  "OC", "Qwen3-Coder-30B", "one_chat", "Qwen3-Coder_baseline", "Qwen3-Coder_baseline_text", "one_chat_swapped", "Qwen3-Coder-30B_baseline",
  "OC", "DS-Coder-33B", "one_chat", "deepseek-coder-33b_baseline", "deepseek-coder-33b_baseline_text", "one_chat_swapped", "deepseek-coder-33b_baseline",
  "OC", "StarCoder2-15B", "one_chat", "starcoder2-15b_baseline", "starcoder2-15b_baseline_text", "one_chat_swapped", "starcoder2-15b_baseline",
  "OC", "DS-R1-14B", "one_chat", "DeepSeek-R1-Distill-Qwen-14B_baseline", "DeepSeek-R1-Distill-Qwen-14B_baseline_text", "one_chat_swapped", "DeepSeek-R1-Distill-Qwen-14B_baseline",
  "FS", "Llama3-8B", "few_shot", "Meta-Llama-3-8B_baseline", "Meta-Llama-3-8B_baseline_text", "few_shot_swapped", "Meta-Llama-3-8B_baseline",
  "FS", "Llama3-70B", "few_shot", "LLama-70", "LLama-70_text", "few_shot_swapped", "LLama-70",
  "FS", "Prometheus-13B", "few_shot", "prometheus-13b-v1.0_baseline", "prometheus-13b-v1.0_baseline_text", "few_shot_swapped", "prometheus-13b-v1.0_baseline",
  "FS", "DS-GRM-16B", "few_shot", "DeepSeek-GRM-16B_baseline", "DeepSeek-GRM-16B_baseline_text", "few_shot_swapped", "DeepSeek-GRM-16B_baseline",
  "FS", "Qwen3-8B", "few_shot", "Qwen3-8B_baseline", "Qwen3-8B_baseline_text", "few_shot_swapped", "Qwen3-8B_baseline",
  "FS", "Qwen3-Coder-30B", "few_shot", "Qwen3-Coder_baseline", "Qwen3-Coder_baseline_text", "few_shot_swapped", "Qwen3-Coder_baseline",
  "FS", "Qwen3-32B", "few_shot", "Qwen3-32B_baseline", "Qwen3-32B_baseline_text", "few_shot_swapped", "Qwen3-32B_baseline",
  "FS", "DS-Coder-33B", "few_shot", "deepseek-coder-33b_baseline", "deepseek-coder-33b_baseline_text", "few_shot_swapped", "deepseek-coder-33b-instruct_baseline",
  "FS", "StarCoder2-15B", "few_shot", "starcoder2-15b_baseline", "starcoder2-15b_baseline_text", "few_shot_swapped", "starcoder2-15b_baseline",
  "FS", "DS-R1-14B", "few_shot", "DeepSeek-R1-Distill-Qwen-14B_baseline", "DeepSeek-R1-Distill-Qwen-14B_baseline_text", "few_shot_swapped", "DeepSeek-R1-Distill-Qwen-14B_baseline",
  "OC", "Qwen3-32B", "one_chat", "Qwen3-32B_baseline", "Qwen3-32B_baseline_text", "one_chat_swapped", "Qwen3-32B_baseline"
)

specs <- expand_grid(model = models, setup = setups) %>% left_join(specs, by = c("model", "setup"))
get_choice <- function(sheet, column) {
  if (is.na(sheet) || is.na(column) || !column %in% names(sheets[[sheet]])) {
    return(rep(NA_character_, nrow(original)))
  }
  normalize_choice(sheets[[sheet]][[column]])
}

valid_pair <- function(a, b) !is.na(a) & !is.na(b)
compare_choices <- function(a, b, same = TRUE) {
  ifelse(valid_pair(a, b), as.integer(if (same) a == b else a != b), NA_integer_)
}

items <- bind_rows(lapply(seq_len(nrow(specs)), function(i) {
  sp <- specs[i, ]
  code <- get_choice(sp$original_sheet, sp$code_column)
  text <- get_choice(sp$original_sheet, sp$text_column)
  swap <- get_choice(sp$swapped_sheet, sp$swapped_code_column)
  swap_text <- get_choice(sp$swapped_sheet, paste0(sp$swapped_code_column, "_text"))
  cs <- compare_choices(code, text)
  sas <- compare_choices(code, swap, same = FALSE)
  cs_swap <- compare_choices(swap, swap_text)
  four_valid <- !is.na(cs) & !is.na(cs_swap) & !is.na(sas)
  strict <- ifelse(four_valid, as.integer(cs == 1 & cs_swap == 1 & sas == 1), NA_integer_)
  # A zero is identifiable even without swapped text when no original consistent choice flips.
  if (all(is.na(swap_text)) && all(!is.na(cs) & !is.na(sas)) && !any(cs == 1 & sas == 1)) {
    strict[] <- 0L
  }
  tibble(model = sp$model, setup = sp$setup, high_consensus = high,
         CS_match = cs, SAS_match = sas, CS_swap_match = cs_swap,
         four_choices_valid = four_valid, SAS_workbook_match = strict)
}))


vendor_models <- c("GPT-5", "Claude-4.5", "Gemini-3")
vendor_specs <- tribble(
  ~model, ~setup, ~original_sheet, ~swapped_sheet, ~prefix,
  "Claude-4.5", "BL", "res_llm_Claude_baseline", "res_llm_Claude_SWAPPED_baseline", "Claude",
  "Claude-4.5", "OC", "res_llm_Claude_one_chat (1)", "res_llm_Claude_SWAPPED_one_chat", "Claude",
  "Claude-4.5", "FS", "res_llm_Claude_few_shot", "res_llm_Claude_SWAPPED_few_shot", "Claude",
  "GPT-5", "OC", "res_llm_OpenAI_one_chat", "res_llm_OpenAI_SWAPPED_one_chat", "OpenAI",
  "GPT-5", "FS", "res_llm_OpenAI_few_shot (2)", "res_llm_OpenAI_SWAPPED_few_shot", "OpenAI",
  "Gemini-3", "BL", "Gemini_baseline", "Gemini__SWAPPED_baseline", "Gemini",
  "Gemini-3", "OC", "res_llm_Gemini_one_chat (1)", "res_llm_Gemini_SWAPPED_one_chat", "Gemini",
  "Gemini-3", "FS", "res_llm_Gemini_few_shot (1)", "Лист1", "Gemini"
)

read_vendor <- function(sheet) {
  d <- read_sheet("src/venodr_models.xlsx", sheet)
  stopifnot(nrow(d) == nrow(original), !anyNA(d$X), !anyDuplicated(d$X))
  ix <- match(as.numeric(swapped$X), as.numeric(d$X))
  stopifnot(!anyNA(ix), !anyDuplicated(ix))
  d[ix, , drop = FALSE]
}
same_field <- function(a, b) {
  a <- normalize_code(a, "exact")
  b <- normalize_code(b, "exact")
  identical(a, b)
}
vendor_items <- bind_rows(lapply(seq_len(nrow(vendor_specs)), function(i) {
  sp <- vendor_specs[i, ]
  a <- read_vendor(sp$original_sheet)
  b <- read_vendor(sp$swapped_sheet)
  stopifnot(identical(a$Preference_type, original$Preference_type),
            identical(b$Preference_type, original$Preference_type),
            same_field(a$Code_A, original$Code_A), same_field(a$Code_B, original$Code_B),
            same_field(a$Text_A, original$Text_A), same_field(a$Text_B, original$Text_B),
            same_field(a$Code_A, b$Code_B), same_field(a$Code_B, b$Code_A),
            same_field(a$Text_A, b$Text_B), same_field(a$Text_B, b$Text_A))
  code <- normalize_choice(a[[paste0(sp$prefix, "_baseline")]])
  text <- normalize_choice(a[[paste0(sp$prefix, "_baseline_text")]])
  swap <- normalize_choice(b[[paste0(sp$prefix, "_SWAPPED_baseline")]])
  swap_text <- normalize_choice(b[[paste0(sp$prefix, "_SWAPPED_baseline_text")]])
  cs <- compare_choices(code, text)
  sas <- compare_choices(code, swap, same = FALSE)
  cs_swap <- compare_choices(swap, swap_text)
  four_valid <- !is.na(cs) & !is.na(cs_swap) & !is.na(sas)
  strict <- ifelse(four_valid, as.integer(cs == 1 & cs_swap == 1 & sas == 1), NA_integer_)
  tibble(model = sp$model, setup = sp$setup, high_consensus = high,
         CS_match = cs, SAS_match = sas, CS_swap_match = cs_swap,
         four_choices_valid = four_valid, SAS_workbook_match = strict)
}))
items <- bind_rows(
  filter(items, !model %in% vendor_models | (model == "GPT-5" & setup == "BL")),
  vendor_items
)
safe_mean <- function(x) if (all(is.na(x))) NA_real_ else mean(x, na.rm = TRUE)
# The workbook counts invalid responses as unsuccessful, not as missing denominator rows.
workbook_mean <- function(x) if (all(is.na(x))) NA_real_ else sum(x, na.rm = TRUE) / length(x)
score <- function(d) d %>% group_by(model, setup) %>%
  summarise(CS = safe_mean(CS_match), SAS = safe_mean(SAS_match),
            CS_workbook = if (first(model) %in% vendor_models) safe_mean(1 - CS_match) else workbook_mean(CS_match),
            SAS_workbook = if (first(model) %in% vendor_models) safe_mean(SAS_workbook_match) else workbook_mean(SAS_workbook_match),
            .groups = "drop")
wide_table <- function(d) d %>% select(model, setup, CS, SAS) %>%
  mutate(model = factor(model, levels = models), setup = factor(setup, levels = setups)) %>%
  arrange(model, setup) %>% pivot_wider(names_from = setup, values_from = c(CS, SAS),
                                      names_glue = "{setup}_{.value}") %>%
  select(model, BL_CS, BL_SAS, OC_CS, OC_SAS, FS_CS, FS_SAS)
workbook_table <- function(d) wide_table(d %>% transmute(model, setup, CS = CS_workbook, SAS = SAS_workbook))

full_scores <- score(items)
subset_scores <- score(filter(items, high_consensus))
write_result(workbook_table(full_scores), "TABLE_3_CS_SAS.csv")

# Appendix D uses the model/setup scope of the original robustness analysis.
cs_scope <- bind_rows(
  tibble(setup = "BL", model = c("DS-GRM-16B", "Llama3-70B", "Llama3-8B", "Prometheus-13B", "Qwen3-8B", "Qwen3-Coder-30B")),
  tibble(setup = "OC", model = c("DS-Coder-33B", "DS-GRM-16B", "DS-R1-14B", "Llama3-70B", "Llama3-8B", "Prometheus-13B", "Qwen3-8B", "Qwen3-Coder-30B")),
  tibble(setup = "FS", model = c("DS-Coder-33B", "DS-GRM-16B", "DS-R1-14B", "Llama3-70B", "Llama3-8B", "Prometheus-13B", "Qwen3-32B", "Qwen3-8B", "Qwen3-Coder-30B", "StarCoder2-15B"))
)
sas_scope <- bind_rows(
  tibble(setup = "FS", model = "DS-R1-14B"),
  tibble(setup = "OC", model = "Llama3-70B"),
  tibble(setup = "OC", model = "Qwen3-8B")
)
changes <- inner_join(full_scores, subset_scores, by = c("model", "setup"),
                      suffix = c("_full", "_subset"))
cs_changes <- semi_join(changes, cs_scope, by = c("model", "setup"))
sas_changes <- semi_join(changes, sas_scope, by = c("model", "setup"))
stopifnot(nrow(cs_changes) == 24L, nrow(sas_changes) == 3L,
          all(!is.na(cs_changes$CS_full)), all(!is.na(cs_changes$CS_subset)),
          all(!is.na(sas_changes$SAS_full)), all(!is.na(sas_changes$SAS_subset)))
summarise_change <- function(d, metric) {
  delta <- abs(d[[paste0(metric, "_subset")]] - d[[paste0(metric, "_full")]])
  i <- which.max(delta)
  tibble(metric = metric, n_model_setups = length(delta),
         mean_absolute_change = mean(delta), min_absolute_change = min(delta),
         max_absolute_change = max(delta), maximum_change_model = d$model[i],
         maximum_change_setup = d$setup[i])
}
robustness <- bind_rows(summarise_change(cs_changes, "CS"),
                        summarise_change(sas_changes, "SAS"))
for (st in setups) {
  r <- filter(cs_changes, setup == st)
  robustness[[paste0("CS_rank_Spearman_", st)]] <- c(
    cor(r$CS_full, r$CS_subset, method = "spearman"), NA_real_)
}
write_result(robustness, "Appendix_D_CS_SAS_robustness.csv")

metric_rows <- function(d, axis) {
  H <- as.matrix(d[, ratings])
  valid_h <- rowSums(!is.na(H)) == 3
  hd <- (abs(H[, 1] - H[, 2]) + abs(H[, 1] - H[, 3]) + abs(H[, 2] - H[, 3])) / 3
  human <- tibble(Preference_type = axis, model = "Human", N = sum(valid_h),
                  D = safe_mean(hd[valid_h]), JSD = NA_real_)
  bind_rows(human, bind_rows(lapply(model_ratings, function(m) {
    keep <- valid_h & !is.na(d[[m]])
    hm <- H[keep, , drop = FALSE]
    v <- d[[m]][keep]
    tibble(Preference_type = axis, model = m, N = sum(keep),
           D = safe_mean(as.numeric(abs(hm - v))),
           JSD = if (any(keep)) js_distance(d[keep, , drop = FALSE], m) else NA_real_)
  })))
}
main_axes <- c("commenting", "modularity", "complexity")
metrics <- bind_rows(lapply(main_axes, function(a) metric_rows(filter(full_ann, Preference_type == a), a)),
                     metric_rows(full_ann, "overall"))
write_result(metrics, "TABLE_4_D_JSD.csv")
figure_data <- bind_rows(lapply(main_axes, function(a) {
  d <- filter(full_ann, Preference_type == a)
  bind_rows(lapply(c("Human", model_ratings), function(m) {
    v <- if (m == "Human") unlist(d[ratings], use.names = FALSE) else d[[m]]
    n <- tabulate(as.integer(v) + 1L, nbins = 6L)
    tibble(Preference_type = a, model = m, rating = 0:5, count = n,
           proportion = if (sum(n)) n / sum(n) else NA_real_)
  }))
}))
write_result(figure_data, "Figure_5_preference_distributions.csv")
print(retention)
print(js)
print(robustness)
message("Seven result tables saved in output/.")
