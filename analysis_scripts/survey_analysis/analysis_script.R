library(readxl)
library(ggplot2)
library(gridExtra)
library(grid)

survey_results <- read.csv("src/Coding_Styles_of_Software_Engineers_Ответы_на_форму_1.csv")
survey_results[, 3] <- as.character(survey_results[, 3])
survey_results[, 4] <- as.character(survey_results[, 4])
survey_results[, 5] <- as.character(survey_results[, 5])
survey_results[, 6] <- as.character(survey_results[, 6])
survey_results[, 7] <- as.character(survey_results[, 7])

wrap_text <- function(text, words_per_line = 10) {
  words <- strsplit(text, " ")[[1]]
  lines <- split(words, ceiling(seq_along(words) / words_per_line))
  wrapped <- sapply(lines, paste, collapse = " ")
  paste(wrapped, collapse = "\n")
}


#### Q1
question <- gsub(pattern = ".", replacement = " ", x = colnames(survey_results)[7], fixed = TRUE)
question <- "To what extent do you agree with the following statement regarding the use of coding comments: Using different degree of comments in code  i.e.  low or high  depends on the habits of a particular developer"

df <- matrix(data = , nrow = nrow(survey_results), ncol = 6)
df[, 1] <- survey_results[, 3]
df[, 2] <- survey_results[, 4]
df[, 3] <- survey_results[, 5]
df[, 4] <- survey_results[, 6]
df[, 5] <- survey_results[, 7]
ind <- which(df[, 5] == "Strongly disagree")
if(length(ind) > 0){df[ind, 6] <- "0"}
ind <- which(df[, 5] == "Disagree")
if(length(ind) > 0){df[ind, 6] <- "1"}
ind <- which(df[, 5] == "Slightly disagree")
if(length(ind) > 0){df[ind, 6] <- "2"}
ind <- which(df[, 5] == "Neutral")
if(length(ind) > 0){df[ind, 6] <- "3"}
ind <- which(df[, 5] == "Slightly agree")
if(length(ind) > 0){df[ind, 6] <- "4"}
ind <- which(df[, 5] == "Agree")
if(length(ind) > 0){df[ind, 6] <- "5"}
ind <- which(df[, 5] == "Strongly agree")
if(length(ind) > 0){df[ind, 6] <- "6"}

colnames(df) <- c("Experience", "Dev", "Environment", "Workload", "Response", "Value")
df <- as.data.frame(df)
df$Experience <- factor(df$Experience, levels = c("1-3 years", "4-6 years", "7-9 years"))
df$Environment <- factor(df$Environment)
df$Workload <- factor(x = df$Workload, levels = c("1-3 hours", "3-5 hours", "5-8 hours"))
df$Response <- factor(x = df$Response, levels = c("Strongly disagree", "Disagree", "Slightly disagree", "Neutral",
                                                  "Slightly agree", "Agree", "Strongly agree"))
df$Value <- as.numeric(df$Value)

# Common plot theme
common_theme <- theme_minimal(base_size = 12) +
  theme(
    axis.title.y = element_blank(),
    axis.title.x = element_blank(),
    plot.title = element_text(face = "bold", hjust = 0.5),
    panel.grid.major.y = element_line(color = "grey80")
  )

# Function to add numeric scale and plot
make_boxplot <- function(data, facet_var = NULL, title = "All") {
  data$Response_numeric <- as.numeric(data$Response) - 1  # convert to 0–6 scale
  
  p <- ggplot(data, aes(x = "", y = Response_numeric)) +
    geom_boxplot(fill = "gold", color = "black", width = 0.3) +
    geom_hline(yintercept = 3, color = "red", linetype = "dashed", size = 1) +
    scale_y_continuous(
      breaks = 0:6,
      labels = levels(df$Response),
      limits = c(0, 6)
    ) +
    labs(title = title) +
    theme_minimal(base_size = 12) +
    theme(
      axis.text.x = element_blank(),
      axis.title.y = element_blank(),
      axis.title.x = element_blank(),
      plot.title = element_text(face = "bold", hjust = 0.5),
      panel.grid.major.y = element_line(color = "grey80")
    )
  
  if (!is.null(facet_var)) {
    p <- p + facet_wrap(facet_var)
  }
  
  return(p)
}

# Create all plots
plot1 <- make_boxplot(df, title = "All")
plot2 <- make_boxplot(df, facet_var = vars(Experience), title = "By Experience")
plot3 <- make_boxplot(df, facet_var = vars(Environment), title = "By Environment")
plot4 <- make_boxplot(df, facet_var = vars(Workload), title = "By Workload")

# Create top title
wrapped_question <- wrap_text(question, words_per_line = 14)
main_title <- textGrob(wrapped_question, gp = gpar(fontsize = 16, fontface = "bold"))

# Combine everything into 2x2 grid
pdf(file = "question_1.pdf", width = 20, height = 14)
grid.arrange(
  main_title,
  arrangeGrob(plot1, plot2, plot3, plot4, ncol = 2),
  heights = unit(c(0.8, 10), "null")
)
dev.off()




#### Q2
question <- gsub(pattern = ".", replacement = " ", x = colnames(survey_results)[8], fixed = TRUE)
question <- "To what extent do you agree with the following statement regarding the use of coding comments: In my daily coding activity I personally choose different degree of comments  i.e.  low or high  depending on the specific project task"

df <- matrix(data = , nrow = nrow(survey_results), ncol = 6)
df[, 1] <- survey_results[, 3]
df[, 2] <- survey_results[, 4]
df[, 3] <- survey_results[, 5]
df[, 4] <- survey_results[, 6]
df[, 5] <- survey_results[, 8]
ind <- which(df[, 5] == "Strongly disagree")
if(length(ind) > 0){df[ind, 6] <- "0"}
ind <- which(df[, 5] == "Disagree")
if(length(ind) > 0){df[ind, 6] <- "1"}
ind <- which(df[, 5] == "Slightly disagree")
if(length(ind) > 0){df[ind, 6] <- "2"}
ind <- which(df[, 5] == "Neutral")
if(length(ind) > 0){df[ind, 6] <- "3"}
ind <- which(df[, 5] == "Slightly agree")
if(length(ind) > 0){df[ind, 6] <- "4"}
ind <- which(df[, 5] == "Agree")
if(length(ind) > 0){df[ind, 6] <- "5"}
ind <- which(df[, 5] == "Strongly agree")
if(length(ind) > 0){df[ind, 6] <- "6"}

colnames(df) <- c("Experience", "Dev", "Environment", "Workload", "Response", "Value")
df <- as.data.frame(df)
df$Experience <- factor(df$Experience, levels = c("1-3 years", "4-6 years", "7-9 years"))
df$Environment <- factor(df$Environment)
df$Workload <- factor(x = df$Workload, levels = c("1-3 hours", "3-5 hours", "5-8 hours"))
df$Response <- factor(x = df$Response, levels = c("Strongly disagree", "Disagree", "Slightly disagree", "Neutral",
                                                  "Slightly agree", "Agree", "Strongly agree"))
df$Value <- as.numeric(df$Value)

# Common plot theme
common_theme <- theme_minimal(base_size = 12) +
  theme(
    axis.title.y = element_blank(),
    axis.title.x = element_blank(),
    plot.title = element_text(face = "bold", hjust = 0.5),
    panel.grid.major.y = element_line(color = "grey80")
  )

# Function to add numeric scale and plot
make_boxplot <- function(data, facet_var = NULL, title = "All") {
  data$Response_numeric <- as.numeric(data$Response) - 1  # convert to 0–6 scale
  
  p <- ggplot(data, aes(x = "", y = Response_numeric)) +
    geom_boxplot(fill = "gold", color = "black", width = 0.3) +
    geom_hline(yintercept = 3, color = "red", linetype = "dashed", size = 1) +
    scale_y_continuous(
      breaks = 0:6,
      labels = levels(df$Response),
      limits = c(0, 6)
    ) +
    labs(title = title) +
    theme_minimal(base_size = 12) +
    theme(
      axis.text.x = element_blank(),
      axis.title.y = element_blank(),
      axis.title.x = element_blank(),
      plot.title = element_text(face = "bold", hjust = 0.5),
      panel.grid.major.y = element_line(color = "grey80")
    )
  
  if (!is.null(facet_var)) {
    p <- p + facet_wrap(facet_var)
  }
  
  return(p)
}

# Create all plots
plot1 <- make_boxplot(df, title = "All")
plot2 <- make_boxplot(df, facet_var = vars(Experience), title = "By Experience")
plot3 <- make_boxplot(df, facet_var = vars(Environment), title = "By Environment")
plot4 <- make_boxplot(df, facet_var = vars(Workload), title = "By Workload")

# Create top title
wrapped_question <- wrap_text(question, words_per_line = 14)
main_title <- textGrob(wrapped_question, gp = gpar(fontsize = 16, fontface = "bold"))

# Combine everything into 2x2 grid
pdf(file = "question_2.pdf", width = 20, height = 14)
grid.arrange(
  main_title,
  arrangeGrob(plot1, plot2, plot3, plot4, ncol = 2),
  heights = unit(c(0.8, 10), "null")
)
dev.off()



#### Q3
question <- gsub(pattern = ".", replacement = " ", x = colnames(survey_results)[9], fixed = TRUE)
question <- "To what extent do you agree with the following statement regarding the use of coding comments: Using different degree of comments in code depends on the requirements and or computational limitations of the specific project "

df <- matrix(data = , nrow = nrow(survey_results), ncol = 6)
df[, 1] <- survey_results[, 3]
df[, 2] <- survey_results[, 4]
df[, 3] <- survey_results[, 5]
df[, 4] <- survey_results[, 6]
df[, 5] <- survey_results[, 9]
ind <- which(df[, 5] == "Strongly disagree")
if(length(ind) > 0){df[ind, 6] <- "0"}
ind <- which(df[, 5] == "Disagree")
if(length(ind) > 0){df[ind, 6] <- "1"}
ind <- which(df[, 5] == "Slightly disagree")
if(length(ind) > 0){df[ind, 6] <- "2"}
ind <- which(df[, 5] == "Neutral")
if(length(ind) > 0){df[ind, 6] <- "3"}
ind <- which(df[, 5] == "Slightly agree")
if(length(ind) > 0){df[ind, 6] <- "4"}
ind <- which(df[, 5] == "Agree")
if(length(ind) > 0){df[ind, 6] <- "5"}
ind <- which(df[, 5] == "Strongly agree")
if(length(ind) > 0){df[ind, 6] <- "6"}

colnames(df) <- c("Experience", "Dev", "Environment", "Workload", "Response", "Value")
df <- as.data.frame(df)
df$Experience <- factor(df$Experience, levels = c("1-3 years", "4-6 years", "7-9 years"))
df$Environment <- factor(df$Environment)
df$Workload <- factor(x = df$Workload, levels = c("1-3 hours", "3-5 hours", "5-8 hours"))
df$Response <- factor(x = df$Response, levels = c("Strongly disagree", "Disagree", "Slightly disagree", "Neutral",
                                                  "Slightly agree", "Agree", "Strongly agree"))
df$Value <- as.numeric(df$Value)

# Common plot theme
common_theme <- theme_minimal(base_size = 12) +
  theme(
    axis.title.y = element_blank(),
    axis.title.x = element_blank(),
    plot.title = element_text(face = "bold", hjust = 0.5),
    panel.grid.major.y = element_line(color = "grey80")
  )

# Function to add numeric scale and plot
make_boxplot <- function(data, facet_var = NULL, title = "All") {
  data$Response_numeric <- as.numeric(data$Response) - 1  # convert to 0–6 scale
  
  p <- ggplot(data, aes(x = "", y = Response_numeric)) +
    geom_boxplot(fill = "gold", color = "black", width = 0.3) +
    geom_hline(yintercept = 3, color = "red", linetype = "dashed", size = 1) +
    scale_y_continuous(
      breaks = 0:6,
      labels = levels(df$Response),
      limits = c(0, 6)
    ) +
    labs(title = title) +
    theme_minimal(base_size = 12) +
    theme(
      axis.text.x = element_blank(),
      axis.title.y = element_blank(),
      axis.title.x = element_blank(),
      plot.title = element_text(face = "bold", hjust = 0.5),
      panel.grid.major.y = element_line(color = "grey80")
    )
  
  if (!is.null(facet_var)) {
    p <- p + facet_wrap(facet_var)
  }
  
  return(p)
}

# Create all plots
plot1 <- make_boxplot(df, title = "All")
plot2 <- make_boxplot(df, facet_var = vars(Experience), title = "By Experience")
plot3 <- make_boxplot(df, facet_var = vars(Environment), title = "By Environment")
plot4 <- make_boxplot(df, facet_var = vars(Workload), title = "By Workload")

# Create top title
wrapped_question <- wrap_text(question, words_per_line = 14)
main_title <- textGrob(wrapped_question, gp = gpar(fontsize = 16, fontface = "bold"))

# Combine everything into 2x2 grid
pdf(file = "question_3.pdf", width = 20, height = 14)
grid.arrange(
  main_title,
  arrangeGrob(plot1, plot2, plot3, plot4, ncol = 2),
  heights = unit(c(0.8, 10), "null")
)
dev.off()




#### Q4
question <- gsub(pattern = ".", replacement = " ", x = colnames(survey_results)[10], fixed = TRUE)
question <- "To what extent do you agree with the following statement regarding the use of coding comments: Using different degree of comments in code  i.e.  low or high  doesn't depend on the habits of a particular developer"

df <- matrix(data = , nrow = nrow(survey_results), ncol = 6)
df[, 1] <- survey_results[, 3]
df[, 2] <- survey_results[, 4]
df[, 3] <- survey_results[, 5]
df[, 4] <- survey_results[, 6]
df[, 5] <- survey_results[, 10]
ind <- which(df[, 5] == "Strongly disagree")
if(length(ind) > 0){df[ind, 6] <- "0"}
ind <- which(df[, 5] == "Disagree")
if(length(ind) > 0){df[ind, 6] <- "1"}
ind <- which(df[, 5] == "Slightly disagree")
if(length(ind) > 0){df[ind, 6] <- "2"}
ind <- which(df[, 5] == "Neutral")
if(length(ind) > 0){df[ind, 6] <- "3"}
ind <- which(df[, 5] == "Slightly agree")
if(length(ind) > 0){df[ind, 6] <- "4"}
ind <- which(df[, 5] == "Agree")
if(length(ind) > 0){df[ind, 6] <- "5"}
ind <- which(df[, 5] == "Strongly agree")
if(length(ind) > 0){df[ind, 6] <- "6"}

colnames(df) <- c("Experience", "Dev", "Environment", "Workload", "Response", "Value")
df <- as.data.frame(df)
df$Experience <- factor(df$Experience, levels = c("1-3 years", "4-6 years", "7-9 years"))
df$Environment <- factor(df$Environment)
df$Workload <- factor(x = df$Workload, levels = c("1-3 hours", "3-5 hours", "5-8 hours"))
df$Response <- factor(x = df$Response, levels = c("Strongly disagree", "Disagree", "Slightly disagree", "Neutral",
                                                  "Slightly agree", "Agree", "Strongly agree"))
df$Value <- as.numeric(df$Value)

# Common plot theme
common_theme <- theme_minimal(base_size = 12) +
  theme(
    axis.title.y = element_blank(),
    axis.title.x = element_blank(),
    plot.title = element_text(face = "bold", hjust = 0.5),
    panel.grid.major.y = element_line(color = "grey80")
  )

# Function to add numeric scale and plot
make_boxplot <- function(data, facet_var = NULL, title = "All") {
  data$Response_numeric <- as.numeric(data$Response) - 1  # convert to 0–6 scale
  
  p <- ggplot(data, aes(x = "", y = Response_numeric)) +
    geom_boxplot(fill = "gold", color = "black", width = 0.3) +
    geom_hline(yintercept = 3, color = "red", linetype = "dashed", size = 1) +
    scale_y_continuous(
      breaks = 0:6,
      labels = levels(df$Response),
      limits = c(0, 6)
    ) +
    labs(title = title) +
    theme_minimal(base_size = 12) +
    theme(
      axis.text.x = element_blank(),
      axis.title.y = element_blank(),
      axis.title.x = element_blank(),
      plot.title = element_text(face = "bold", hjust = 0.5),
      panel.grid.major.y = element_line(color = "grey80")
    )
  
  if (!is.null(facet_var)) {
    p <- p + facet_wrap(facet_var)
  }
  
  return(p)
}

# Create all plots
plot1 <- make_boxplot(df, title = "All")
plot2 <- make_boxplot(df, facet_var = vars(Experience), title = "By Experience")
plot3 <- make_boxplot(df, facet_var = vars(Environment), title = "By Environment")
plot4 <- make_boxplot(df, facet_var = vars(Workload), title = "By Workload")

# Create top title
wrapped_question <- wrap_text(question, words_per_line = 14)
main_title <- textGrob(wrapped_question, gp = gpar(fontsize = 16, fontface = "bold"))

# Combine everything into 2x2 grid
pdf(file = "question_4.pdf", width = 20, height = 14)
grid.arrange(
  main_title,
  arrangeGrob(plot1, plot2, plot3, plot4, ncol = 2),
  heights = unit(c(0.8, 10), "null")
)
dev.off()




#### Q5
question <- gsub(pattern = ".", replacement = " ", x = colnames(survey_results)[13], fixed = TRUE)
question <- "To what extent do you agree with the following statement regarding the use of coding modularity: Modularity in code depends on the requirements and or computational limitations of the specific project"

df <- matrix(data = , nrow = nrow(survey_results), ncol = 6)
df[, 1] <- survey_results[, 3]
df[, 2] <- survey_results[, 4]
df[, 3] <- survey_results[, 5]
df[, 4] <- survey_results[, 6]
df[, 5] <- survey_results[, 13]
ind <- which(df[, 5] == "Strongly disagree")
if(length(ind) > 0){df[ind, 6] <- "0"}
ind <- which(df[, 5] == "Disagree")
if(length(ind) > 0){df[ind, 6] <- "1"}
ind <- which(df[, 5] == "Slightly disagree")
if(length(ind) > 0){df[ind, 6] <- "2"}
ind <- which(df[, 5] == "Neutral")
if(length(ind) > 0){df[ind, 6] <- "3"}
ind <- which(df[, 5] == "Slightly agree")
if(length(ind) > 0){df[ind, 6] <- "4"}
ind <- which(df[, 5] == "Agree")
if(length(ind) > 0){df[ind, 6] <- "5"}
ind <- which(df[, 5] == "Strongly agree")
if(length(ind) > 0){df[ind, 6] <- "6"}

colnames(df) <- c("Experience", "Dev", "Environment", "Workload", "Response", "Value")
df <- as.data.frame(df)
df$Experience <- factor(df$Experience, levels = c("1-3 years", "4-6 years", "7-9 years"))
df$Environment <- factor(df$Environment)
df$Workload <- factor(x = df$Workload, levels = c("1-3 hours", "3-5 hours", "5-8 hours"))
df$Response <- factor(x = df$Response, levels = c("Strongly disagree", "Disagree", "Slightly disagree", "Neutral",
                                                  "Slightly agree", "Agree", "Strongly agree"))
df$Value <- as.numeric(df$Value)

# Common plot theme
common_theme <- theme_minimal(base_size = 12) +
  theme(
    axis.title.y = element_blank(),
    axis.title.x = element_blank(),
    plot.title = element_text(face = "bold", hjust = 0.5),
    panel.grid.major.y = element_line(color = "grey80")
  )

# Function to add numeric scale and plot
make_boxplot <- function(data, facet_var = NULL, title = "All") {
  data$Response_numeric <- as.numeric(data$Response) - 1  # convert to 0–6 scale
  
  p <- ggplot(data, aes(x = "", y = Response_numeric)) +
    geom_boxplot(fill = "gold", color = "black", width = 0.3) +
    geom_hline(yintercept = 3, color = "red", linetype = "dashed", size = 1) +
    scale_y_continuous(
      breaks = 0:6,
      labels = levels(df$Response),
      limits = c(0, 6)
    ) +
    labs(title = title) +
    theme_minimal(base_size = 12) +
    theme(
      axis.text.x = element_blank(),
      axis.title.y = element_blank(),
      axis.title.x = element_blank(),
      plot.title = element_text(face = "bold", hjust = 0.5),
      panel.grid.major.y = element_line(color = "grey80")
    )
  
  if (!is.null(facet_var)) {
    p <- p + facet_wrap(facet_var)
  }
  
  return(p)
}

# Create all plots
plot1 <- make_boxplot(df, title = "All")
plot2 <- make_boxplot(df, facet_var = vars(Experience), title = "By Experience")
plot3 <- make_boxplot(df, facet_var = vars(Environment), title = "By Environment")
plot4 <- make_boxplot(df, facet_var = vars(Workload), title = "By Workload")

# Create top title
wrapped_question <- wrap_text(question, words_per_line = 14)
main_title <- textGrob(wrapped_question, gp = gpar(fontsize = 16, fontface = "bold"))

# Combine everything into 2x2 grid
pdf(file = "question_5.pdf", width = 20, height = 14)
grid.arrange(
  main_title,
  arrangeGrob(plot1, plot2, plot3, plot4, ncol = 2),
  heights = unit(c(0.8, 10), "null")
)
dev.off()




#### Q6
question <- gsub(pattern = ".", replacement = " ", x = colnames(survey_results)[14], fixed = TRUE)
question <- "To what extent do you agree with the following statement regarding the use of coding modularity: Modularity in code doesn't depend on the habits of a particular developer"

df <- matrix(data = , nrow = nrow(survey_results), ncol = 6)
df[, 1] <- survey_results[, 3]
df[, 2] <- survey_results[, 4]
df[, 3] <- survey_results[, 5]
df[, 4] <- survey_results[, 6]
df[, 5] <- survey_results[, 14]
ind <- which(df[, 5] == "Strongly disagree")
if(length(ind) > 0){df[ind, 6] <- "0"}
ind <- which(df[, 5] == "Disagree")
if(length(ind) > 0){df[ind, 6] <- "1"}
ind <- which(df[, 5] == "Slightly disagree")
if(length(ind) > 0){df[ind, 6] <- "2"}
ind <- which(df[, 5] == "Neutral")
if(length(ind) > 0){df[ind, 6] <- "3"}
ind <- which(df[, 5] == "Slightly agree")
if(length(ind) > 0){df[ind, 6] <- "4"}
ind <- which(df[, 5] == "Agree")
if(length(ind) > 0){df[ind, 6] <- "5"}
ind <- which(df[, 5] == "Strongly agree")
if(length(ind) > 0){df[ind, 6] <- "6"}

colnames(df) <- c("Experience", "Dev", "Environment", "Workload", "Response", "Value")
df <- as.data.frame(df)
df$Experience <- factor(df$Experience, levels = c("1-3 years", "4-6 years", "7-9 years"))
df$Environment <- factor(df$Environment)
df$Workload <- factor(x = df$Workload, levels = c("1-3 hours", "3-5 hours", "5-8 hours"))
df$Response <- factor(x = df$Response, levels = c("Strongly disagree", "Disagree", "Slightly disagree", "Neutral",
                                                  "Slightly agree", "Agree", "Strongly agree"))
df$Value <- as.numeric(df$Value)

# Common plot theme
common_theme <- theme_minimal(base_size = 12) +
  theme(
    axis.title.y = element_blank(),
    axis.title.x = element_blank(),
    plot.title = element_text(face = "bold", hjust = 0.5),
    panel.grid.major.y = element_line(color = "grey80")
  )

# Function to add numeric scale and plot
make_boxplot <- function(data, facet_var = NULL, title = "All") {
  data$Response_numeric <- as.numeric(data$Response) - 1  # convert to 0–6 scale
  
  p <- ggplot(data, aes(x = "", y = Response_numeric)) +
    geom_boxplot(fill = "gold", color = "black", width = 0.3) +
    geom_hline(yintercept = 3, color = "red", linetype = "dashed", size = 1) +
    scale_y_continuous(
      breaks = 0:6,
      labels = levels(df$Response),
      limits = c(0, 6)
    ) +
    labs(title = title) +
    theme_minimal(base_size = 12) +
    theme(
      axis.text.x = element_blank(),
      axis.title.y = element_blank(),
      axis.title.x = element_blank(),
      plot.title = element_text(face = "bold", hjust = 0.5),
      panel.grid.major.y = element_line(color = "grey80")
    )
  
  if (!is.null(facet_var)) {
    p <- p + facet_wrap(facet_var)
  }
  
  return(p)
}

# Create all plots
plot1 <- make_boxplot(df, title = "All")
plot2 <- make_boxplot(df, facet_var = vars(Experience), title = "By Experience")
plot3 <- make_boxplot(df, facet_var = vars(Environment), title = "By Environment")
plot4 <- make_boxplot(df, facet_var = vars(Workload), title = "By Workload")

# Create top title
wrapped_question <- wrap_text(question, words_per_line = 14)
main_title <- textGrob(wrapped_question, gp = gpar(fontsize = 16, fontface = "bold"))

# Combine everything into 2x2 grid
pdf(file = "question_6.pdf", width = 20, height = 14)
grid.arrange(
  main_title,
  arrangeGrob(plot1, plot2, plot3, plot4, ncol = 2),
  heights = unit(c(0.8, 10), "null")
)
dev.off()




#### Q7
question <- gsub(pattern = ".", replacement = " ", x = colnames(survey_results)[15], fixed = TRUE)
question <- "To what extent do you agree with the following statement regarding the use of coding modularity: In my daily coding activity I personally choose different degree of modularity depending on the specific project task"

df <- matrix(data = , nrow = nrow(survey_results), ncol = 6)
df[, 1] <- survey_results[, 3]
df[, 2] <- survey_results[, 4]
df[, 3] <- survey_results[, 5]
df[, 4] <- survey_results[, 6]
df[, 5] <- survey_results[, 15]
ind <- which(df[, 5] == "Strongly disagree")
if(length(ind) > 0){df[ind, 6] <- "0"}
ind <- which(df[, 5] == "Disagree")
if(length(ind) > 0){df[ind, 6] <- "1"}
ind <- which(df[, 5] == "Slightly disagree")
if(length(ind) > 0){df[ind, 6] <- "2"}
ind <- which(df[, 5] == "Neutral")
if(length(ind) > 0){df[ind, 6] <- "3"}
ind <- which(df[, 5] == "Slightly agree")
if(length(ind) > 0){df[ind, 6] <- "4"}
ind <- which(df[, 5] == "Agree")
if(length(ind) > 0){df[ind, 6] <- "5"}
ind <- which(df[, 5] == "Strongly agree")
if(length(ind) > 0){df[ind, 6] <- "6"}

colnames(df) <- c("Experience", "Dev", "Environment", "Workload", "Response", "Value")
df <- as.data.frame(df)
df$Experience <- factor(df$Experience, levels = c("1-3 years", "4-6 years", "7-9 years"))
df$Environment <- factor(df$Environment)
df$Workload <- factor(x = df$Workload, levels = c("1-3 hours", "3-5 hours", "5-8 hours"))
df$Response <- factor(x = df$Response, levels = c("Strongly disagree", "Disagree", "Slightly disagree", "Neutral",
                                                  "Slightly agree", "Agree", "Strongly agree"))
df$Value <- as.numeric(df$Value)

# Common plot theme
common_theme <- theme_minimal(base_size = 12) +
  theme(
    axis.title.y = element_blank(),
    axis.title.x = element_blank(),
    plot.title = element_text(face = "bold", hjust = 0.5),
    panel.grid.major.y = element_line(color = "grey80")
  )

# Function to add numeric scale and plot
make_boxplot <- function(data, facet_var = NULL, title = "All") {
  data$Response_numeric <- as.numeric(data$Response) - 1  # convert to 0–6 scale
  
  p <- ggplot(data, aes(x = "", y = Response_numeric)) +
    geom_boxplot(fill = "gold", color = "black", width = 0.3) +
    geom_hline(yintercept = 3, color = "red", linetype = "dashed", size = 1) +
    scale_y_continuous(
      breaks = 0:6,
      labels = levels(df$Response),
      limits = c(0, 6)
    ) +
    labs(title = title) +
    theme_minimal(base_size = 12) +
    theme(
      axis.text.x = element_blank(),
      axis.title.y = element_blank(),
      axis.title.x = element_blank(),
      plot.title = element_text(face = "bold", hjust = 0.5),
      panel.grid.major.y = element_line(color = "grey80")
    )
  
  if (!is.null(facet_var)) {
    p <- p + facet_wrap(facet_var)
  }
  
  return(p)
}

# Create all plots
plot1 <- make_boxplot(df, title = "All")
plot2 <- make_boxplot(df, facet_var = vars(Experience), title = "By Experience")
plot3 <- make_boxplot(df, facet_var = vars(Environment), title = "By Environment")
plot4 <- make_boxplot(df, facet_var = vars(Workload), title = "By Workload")

# Create top title
wrapped_question <- wrap_text(question, words_per_line = 14)
main_title <- textGrob(wrapped_question, gp = gpar(fontsize = 16, fontface = "bold"))

# Combine everything into 2x2 grid
pdf(file = "question_7.pdf", width = 20, height = 14)
grid.arrange(
  main_title,
  arrangeGrob(plot1, plot2, plot3, plot4, ncol = 2),
  heights = unit(c(0.8, 10), "null")
)
dev.off()



#### Q8
question <- gsub(pattern = ".", replacement = " ", x = colnames(survey_results)[16], fixed = TRUE)
question <- "To what extent do you agree with the following statement regarding the use of coding modularity: Modularity in code depends on the habits of a particular developer"

df <- matrix(data = , nrow = nrow(survey_results), ncol = 6)
df[, 1] <- survey_results[, 3]
df[, 2] <- survey_results[, 4]
df[, 3] <- survey_results[, 5]
df[, 4] <- survey_results[, 6]
df[, 5] <- survey_results[, 16]
ind <- which(df[, 5] == "Strongly disagree")
if(length(ind) > 0){df[ind, 6] <- "0"}
ind <- which(df[, 5] == "Disagree")
if(length(ind) > 0){df[ind, 6] <- "1"}
ind <- which(df[, 5] == "Slightly disagree")
if(length(ind) > 0){df[ind, 6] <- "2"}
ind <- which(df[, 5] == "Neutral")
if(length(ind) > 0){df[ind, 6] <- "3"}
ind <- which(df[, 5] == "Slightly agree")
if(length(ind) > 0){df[ind, 6] <- "4"}
ind <- which(df[, 5] == "Agree")
if(length(ind) > 0){df[ind, 6] <- "5"}
ind <- which(df[, 5] == "Strongly agree")
if(length(ind) > 0){df[ind, 6] <- "6"}

colnames(df) <- c("Experience", "Dev", "Environment", "Workload", "Response", "Value")
df <- as.data.frame(df)
df$Experience <- factor(df$Experience, levels = c("1-3 years", "4-6 years", "7-9 years"))
df$Environment <- factor(df$Environment)
df$Workload <- factor(x = df$Workload, levels = c("1-3 hours", "3-5 hours", "5-8 hours"))
df$Response <- factor(x = df$Response, levels = c("Strongly disagree", "Disagree", "Slightly disagree", "Neutral",
                                                  "Slightly agree", "Agree", "Strongly agree"))
df$Value <- as.numeric(df$Value)

# Common plot theme
common_theme <- theme_minimal(base_size = 12) +
  theme(
    axis.title.y = element_blank(),
    axis.title.x = element_blank(),
    plot.title = element_text(face = "bold", hjust = 0.5),
    panel.grid.major.y = element_line(color = "grey80")
  )

# Function to add numeric scale and plot
make_boxplot <- function(data, facet_var = NULL, title = "All") {
  data$Response_numeric <- as.numeric(data$Response) - 1  # convert to 0–6 scale
  
  p <- ggplot(data, aes(x = "", y = Response_numeric)) +
    geom_boxplot(fill = "gold", color = "black", width = 0.3) +
    geom_hline(yintercept = 3, color = "red", linetype = "dashed", size = 1) +
    scale_y_continuous(
      breaks = 0:6,
      labels = levels(df$Response),
      limits = c(0, 6)
    ) +
    labs(title = title) +
    theme_minimal(base_size = 12) +
    theme(
      axis.text.x = element_blank(),
      axis.title.y = element_blank(),
      axis.title.x = element_blank(),
      plot.title = element_text(face = "bold", hjust = 0.5),
      panel.grid.major.y = element_line(color = "grey80")
    )
  
  if (!is.null(facet_var)) {
    p <- p + facet_wrap(facet_var)
  }
  
  return(p)
}

# Create all plots
plot1 <- make_boxplot(df, title = "All")
plot2 <- make_boxplot(df, facet_var = vars(Experience), title = "By Experience")
plot3 <- make_boxplot(df, facet_var = vars(Environment), title = "By Environment")
plot4 <- make_boxplot(df, facet_var = vars(Workload), title = "By Workload")

# Create top title
wrapped_question <- wrap_text(question, words_per_line = 14)
main_title <- textGrob(wrapped_question, gp = gpar(fontsize = 16, fontface = "bold"))

# Combine everything into 2x2 grid
pdf(file = "question_8.pdf", width = 20, height = 14)
grid.arrange(
  main_title,
  arrangeGrob(plot1, plot2, plot3, plot4, ncol = 2),
  heights = unit(c(0.8, 10), "null")
)
dev.off()




#### Q9
question <- gsub(pattern = ".", replacement = " ", x = colnames(survey_results)[19], fixed = TRUE)
question <- "To what extent do you agree with the following statement regarding the use of coding complexity: Complexity in code depends on the habits of a particular developer"

df <- matrix(data = , nrow = nrow(survey_results), ncol = 6)
df[, 1] <- survey_results[, 3]
df[, 2] <- survey_results[, 4]
df[, 3] <- survey_results[, 5]
df[, 4] <- survey_results[, 6]
df[, 5] <- survey_results[, 19]
ind <- which(df[, 5] == "Strongly disagree")
if(length(ind) > 0){df[ind, 6] <- "0"}
ind <- which(df[, 5] == "Disagree")
if(length(ind) > 0){df[ind, 6] <- "1"}
ind <- which(df[, 5] == "Slightly disagree")
if(length(ind) > 0){df[ind, 6] <- "2"}
ind <- which(df[, 5] == "Neutral")
if(length(ind) > 0){df[ind, 6] <- "3"}
ind <- which(df[, 5] == "Slightly agree")
if(length(ind) > 0){df[ind, 6] <- "4"}
ind <- which(df[, 5] == "Agree")
if(length(ind) > 0){df[ind, 6] <- "5"}
ind <- which(df[, 5] == "Strongly agree")
if(length(ind) > 0){df[ind, 6] <- "6"}

colnames(df) <- c("Experience", "Dev", "Environment", "Workload", "Response", "Value")
df <- as.data.frame(df)
df$Experience <- factor(df$Experience, levels = c("1-3 years", "4-6 years", "7-9 years"))
df$Environment <- factor(df$Environment)
df$Workload <- factor(x = df$Workload, levels = c("1-3 hours", "3-5 hours", "5-8 hours"))
df$Response <- factor(x = df$Response, levels = c("Strongly disagree", "Disagree", "Slightly disagree", "Neutral",
                                                  "Slightly agree", "Agree", "Strongly agree"))
df$Value <- as.numeric(df$Value)

# Common plot theme
common_theme <- theme_minimal(base_size = 12) +
  theme(
    axis.title.y = element_blank(),
    axis.title.x = element_blank(),
    plot.title = element_text(face = "bold", hjust = 0.5),
    panel.grid.major.y = element_line(color = "grey80")
  )

# Function to add numeric scale and plot
make_boxplot <- function(data, facet_var = NULL, title = "All") {
  data$Response_numeric <- as.numeric(data$Response) - 1  # convert to 0–6 scale
  
  p <- ggplot(data, aes(x = "", y = Response_numeric)) +
    geom_boxplot(fill = "gold", color = "black", width = 0.3) +
    geom_hline(yintercept = 3, color = "red", linetype = "dashed", size = 1) +
    scale_y_continuous(
      breaks = 0:6,
      labels = levels(df$Response),
      limits = c(0, 6)
    ) +
    labs(title = title) +
    theme_minimal(base_size = 12) +
    theme(
      axis.text.x = element_blank(),
      axis.title.y = element_blank(),
      axis.title.x = element_blank(),
      plot.title = element_text(face = "bold", hjust = 0.5),
      panel.grid.major.y = element_line(color = "grey80")
    )
  
  if (!is.null(facet_var)) {
    p <- p + facet_wrap(facet_var)
  }
  
  return(p)
}

# Create all plots
plot1 <- make_boxplot(df, title = "All")
plot2 <- make_boxplot(df, facet_var = vars(Experience), title = "By Experience")
plot3 <- make_boxplot(df, facet_var = vars(Environment), title = "By Environment")
plot4 <- make_boxplot(df, facet_var = vars(Workload), title = "By Workload")

# Create top title
wrapped_question <- wrap_text(question, words_per_line = 14)
main_title <- textGrob(wrapped_question, gp = gpar(fontsize = 16, fontface = "bold"))

# Combine everything into 2x2 grid
pdf(file = "question_9.pdf", width = 20, height = 14)
grid.arrange(
  main_title,
  arrangeGrob(plot1, plot2, plot3, plot4, ncol = 2),
  heights = unit(c(0.8, 10), "null")
)
dev.off()



#### Q10
question <- gsub(pattern = ".", replacement = " ", x = colnames(survey_results)[20], fixed = TRUE)
question <- "To what extent do you agree with the following statement regarding the use of coding complexity: Complexity in code depends on the requirements and or computational limitations of the specific project"

df <- matrix(data = , nrow = nrow(survey_results), ncol = 6)
df[, 1] <- survey_results[, 3]
df[, 2] <- survey_results[, 4]
df[, 3] <- survey_results[, 5]
df[, 4] <- survey_results[, 6]
df[, 5] <- survey_results[, 20]
ind <- which(df[, 5] == "Strongly disagree")
if(length(ind) > 0){df[ind, 6] <- "0"}
ind <- which(df[, 5] == "Disagree")
if(length(ind) > 0){df[ind, 6] <- "1"}
ind <- which(df[, 5] == "Slightly disagree")
if(length(ind) > 0){df[ind, 6] <- "2"}
ind <- which(df[, 5] == "Neutral")
if(length(ind) > 0){df[ind, 6] <- "3"}
ind <- which(df[, 5] == "Slightly agree")
if(length(ind) > 0){df[ind, 6] <- "4"}
ind <- which(df[, 5] == "Agree")
if(length(ind) > 0){df[ind, 6] <- "5"}
ind <- which(df[, 5] == "Strongly agree")
if(length(ind) > 0){df[ind, 6] <- "6"}

colnames(df) <- c("Experience", "Dev", "Environment", "Workload", "Response", "Value")
df <- as.data.frame(df)
df$Experience <- factor(df$Experience, levels = c("1-3 years", "4-6 years", "7-9 years"))
df$Environment <- factor(df$Environment)
df$Workload <- factor(x = df$Workload, levels = c("1-3 hours", "3-5 hours", "5-8 hours"))
df$Response <- factor(x = df$Response, levels = c("Strongly disagree", "Disagree", "Slightly disagree", "Neutral",
                                                  "Slightly agree", "Agree", "Strongly agree"))
df$Value <- as.numeric(df$Value)

# Common plot theme
common_theme <- theme_minimal(base_size = 12) +
  theme(
    axis.title.y = element_blank(),
    axis.title.x = element_blank(),
    plot.title = element_text(face = "bold", hjust = 0.5),
    panel.grid.major.y = element_line(color = "grey80")
  )

# Function to add numeric scale and plot
make_boxplot <- function(data, facet_var = NULL, title = "All") {
  data$Response_numeric <- as.numeric(data$Response) - 1  # convert to 0–6 scale
  
  p <- ggplot(data, aes(x = "", y = Response_numeric)) +
    geom_boxplot(fill = "gold", color = "black", width = 0.3) +
    geom_hline(yintercept = 3, color = "red", linetype = "dashed", size = 1) +
    scale_y_continuous(
      breaks = 0:6,
      labels = levels(df$Response),
      limits = c(0, 6)
    ) +
    labs(title = title) +
    theme_minimal(base_size = 12) +
    theme(
      axis.text.x = element_blank(),
      axis.title.y = element_blank(),
      axis.title.x = element_blank(),
      plot.title = element_text(face = "bold", hjust = 0.5),
      panel.grid.major.y = element_line(color = "grey80")
    )
  
  if (!is.null(facet_var)) {
    p <- p + facet_wrap(facet_var)
  }
  
  return(p)
}

# Create all plots
plot1 <- make_boxplot(df, title = "All")
plot2 <- make_boxplot(df, facet_var = vars(Experience), title = "By Experience")
plot3 <- make_boxplot(df, facet_var = vars(Environment), title = "By Environment")
plot4 <- make_boxplot(df, facet_var = vars(Workload), title = "By Workload")

# Create top title
wrapped_question <- wrap_text(question, words_per_line = 14)
main_title <- textGrob(wrapped_question, gp = gpar(fontsize = 16, fontface = "bold"))

# Combine everything into 2x2 grid
pdf(file = "question_10.pdf", width = 20, height = 14)
grid.arrange(
  main_title,
  arrangeGrob(plot1, plot2, plot3, plot4, ncol = 2),
  heights = unit(c(0.8, 10), "null")
)
dev.off()




#### Q11
question <- gsub(pattern = ".", replacement = " ", x = colnames(survey_results)[21], fixed = TRUE)
question <- "To what extent do you agree with the following statement regarding the use of coding complexity: In my daily coding activity I personally make decisions regarding code complexity depending on the specific project task"

df <- matrix(data = , nrow = nrow(survey_results), ncol = 6)
df[, 1] <- survey_results[, 3]
df[, 2] <- survey_results[, 4]
df[, 3] <- survey_results[, 5]
df[, 4] <- survey_results[, 6]
df[, 5] <- survey_results[, 21]
ind <- which(df[, 5] == "Strongly disagree")
if(length(ind) > 0){df[ind, 6] <- "0"}
ind <- which(df[, 5] == "Disagree")
if(length(ind) > 0){df[ind, 6] <- "1"}
ind <- which(df[, 5] == "Slightly disagree")
if(length(ind) > 0){df[ind, 6] <- "2"}
ind <- which(df[, 5] == "Neutral")
if(length(ind) > 0){df[ind, 6] <- "3"}
ind <- which(df[, 5] == "Slightly agree")
if(length(ind) > 0){df[ind, 6] <- "4"}
ind <- which(df[, 5] == "Agree")
if(length(ind) > 0){df[ind, 6] <- "5"}
ind <- which(df[, 5] == "Strongly agree")
if(length(ind) > 0){df[ind, 6] <- "6"}

colnames(df) <- c("Experience", "Dev", "Environment", "Workload", "Response", "Value")
df <- as.data.frame(df)
df$Experience <- factor(df$Experience, levels = c("1-3 years", "4-6 years", "7-9 years"))
df$Environment <- factor(df$Environment)
df$Workload <- factor(x = df$Workload, levels = c("1-3 hours", "3-5 hours", "5-8 hours"))
df$Response <- factor(x = df$Response, levels = c("Strongly disagree", "Disagree", "Slightly disagree", "Neutral",
                                                  "Slightly agree", "Agree", "Strongly agree"))
df$Value <- as.numeric(df$Value)

# Common plot theme
common_theme <- theme_minimal(base_size = 12) +
  theme(
    axis.title.y = element_blank(),
    axis.title.x = element_blank(),
    plot.title = element_text(face = "bold", hjust = 0.5),
    panel.grid.major.y = element_line(color = "grey80")
  )

# Function to add numeric scale and plot
make_boxplot <- function(data, facet_var = NULL, title = "All") {
  data$Response_numeric <- as.numeric(data$Response) - 1  # convert to 0–6 scale
  
  p <- ggplot(data, aes(x = "", y = Response_numeric)) +
    geom_boxplot(fill = "gold", color = "black", width = 0.3) +
    geom_hline(yintercept = 3, color = "red", linetype = "dashed", size = 1) +
    scale_y_continuous(
      breaks = 0:6,
      labels = levels(df$Response),
      limits = c(0, 6)
    ) +
    labs(title = title) +
    theme_minimal(base_size = 12) +
    theme(
      axis.text.x = element_blank(),
      axis.title.y = element_blank(),
      axis.title.x = element_blank(),
      plot.title = element_text(face = "bold", hjust = 0.5),
      panel.grid.major.y = element_line(color = "grey80")
    )
  
  if (!is.null(facet_var)) {
    p <- p + facet_wrap(facet_var)
  }
  
  return(p)
}

# Create all plots
plot1 <- make_boxplot(df, title = "All")
plot2 <- make_boxplot(df, facet_var = vars(Experience), title = "By Experience")
plot3 <- make_boxplot(df, facet_var = vars(Environment), title = "By Environment")
plot4 <- make_boxplot(df, facet_var = vars(Workload), title = "By Workload")

# Create top title
wrapped_question <- wrap_text(question, words_per_line = 14)
main_title <- textGrob(wrapped_question, gp = gpar(fontsize = 16, fontface = "bold"))

# Combine everything into 2x2 grid
pdf(file = "question_11.pdf", width = 20, height = 14)
grid.arrange(
  main_title,
  arrangeGrob(plot1, plot2, plot3, plot4, ncol = 2),
  heights = unit(c(0.8, 10), "null")
)
dev.off()




#### Q13
question <- gsub(pattern = ".", replacement = " ", x = colnames(survey_results)[25], fixed = TRUE)
question <- "To what extent do you agree with the following statement regarding the use of coding readability complexity trade off: Choices regarding coding readability complexity trade off depend on the requirements and or computational limitations of the specific project"

df <- matrix(data = , nrow = nrow(survey_results), ncol = 6)
df[, 1] <- survey_results[, 3]
df[, 2] <- survey_results[, 4]
df[, 3] <- survey_results[, 5]
df[, 4] <- survey_results[, 6]
df[, 5] <- survey_results[, 25]
ind <- which(df[, 5] == "Strongly disagree")
if(length(ind) > 0){df[ind, 6] <- "0"}
ind <- which(df[, 5] == "Disagree")
if(length(ind) > 0){df[ind, 6] <- "1"}
ind <- which(df[, 5] == "Slightly disagree")
if(length(ind) > 0){df[ind, 6] <- "2"}
ind <- which(df[, 5] == "Neutral")
if(length(ind) > 0){df[ind, 6] <- "3"}
ind <- which(df[, 5] == "Slightly agree")
if(length(ind) > 0){df[ind, 6] <- "4"}
ind <- which(df[, 5] == "Agree")
if(length(ind) > 0){df[ind, 6] <- "5"}
ind <- which(df[, 5] == "Strongly agree")
if(length(ind) > 0){df[ind, 6] <- "6"}

colnames(df) <- c("Experience", "Dev", "Environment", "Workload", "Response", "Value")
df <- as.data.frame(df)
df$Experience <- factor(df$Experience, levels = c("1-3 years", "4-6 years", "7-9 years"))
df$Environment <- factor(df$Environment)
df$Workload <- factor(x = df$Workload, levels = c("1-3 hours", "3-5 hours", "5-8 hours"))
df$Response <- factor(x = df$Response, levels = c("Strongly disagree", "Disagree", "Slightly disagree", "Neutral",
                                                  "Slightly agree", "Agree", "Strongly agree"))
df$Value <- as.numeric(df$Value)

# Common plot theme
common_theme <- theme_minimal(base_size = 12) +
  theme(
    axis.title.y = element_blank(),
    axis.title.x = element_blank(),
    plot.title = element_text(face = "bold", hjust = 0.5),
    panel.grid.major.y = element_line(color = "grey80")
  )

# Function to add numeric scale and plot
make_boxplot <- function(data, facet_var = NULL, title = "All") {
  data$Response_numeric <- as.numeric(data$Response) - 1  # convert to 0–6 scale
  
  p <- ggplot(data, aes(x = "", y = Response_numeric)) +
    geom_boxplot(fill = "gold", color = "black", width = 0.3) +
    geom_hline(yintercept = 3, color = "red", linetype = "dashed", size = 1) +
    scale_y_continuous(
      breaks = 0:6,
      labels = levels(df$Response),
      limits = c(0, 6)
    ) +
    labs(title = title) +
    theme_minimal(base_size = 12) +
    theme(
      axis.text.x = element_blank(),
      axis.title.y = element_blank(),
      axis.title.x = element_blank(),
      plot.title = element_text(face = "bold", hjust = 0.5),
      panel.grid.major.y = element_line(color = "grey80")
    )
  
  if (!is.null(facet_var)) {
    p <- p + facet_wrap(facet_var)
  }
  
  return(p)
}

# Create all plots
plot1 <- make_boxplot(df, title = "All")
plot2 <- make_boxplot(df, facet_var = vars(Experience), title = "By Experience")
plot3 <- make_boxplot(df, facet_var = vars(Environment), title = "By Environment")
plot4 <- make_boxplot(df, facet_var = vars(Workload), title = "By Workload")

# Create top title
wrapped_question <- wrap_text(question, words_per_line = 14)
main_title <- textGrob(wrapped_question, gp = gpar(fontsize = 16, fontface = "bold"))

# Combine everything into 2x2 grid
pdf(file = "question_13.pdf", width = 20, height = 14)
grid.arrange(
  main_title,
  arrangeGrob(plot1, plot2, plot3, plot4, ncol = 2),
  heights = unit(c(0.8, 10), "null")
)
dev.off()



#### Q14
question <- gsub(pattern = ".", replacement = " ", x = colnames(survey_results)[26], fixed = TRUE)
question <- "To what extent do you agree with the following statement regarding the use of coding readability complexity trade off: In my daily coding activity I personally make decisions regarding readability complexity trade off depending on the specific project task"

df <- matrix(data = , nrow = nrow(survey_results), ncol = 6)
df[, 1] <- survey_results[, 3]
df[, 2] <- survey_results[, 4]
df[, 3] <- survey_results[, 5]
df[, 4] <- survey_results[, 6]
df[, 5] <- survey_results[, 26]
ind <- which(df[, 5] == "Strongly disagree")
if(length(ind) > 0){df[ind, 6] <- "0"}
ind <- which(df[, 5] == "Disagree")
if(length(ind) > 0){df[ind, 6] <- "1"}
ind <- which(df[, 5] == "Slightly disagree")
if(length(ind) > 0){df[ind, 6] <- "2"}
ind <- which(df[, 5] == "Neutral")
if(length(ind) > 0){df[ind, 6] <- "3"}
ind <- which(df[, 5] == "Slightly agree")
if(length(ind) > 0){df[ind, 6] <- "4"}
ind <- which(df[, 5] == "Agree")
if(length(ind) > 0){df[ind, 6] <- "5"}
ind <- which(df[, 5] == "Strongly agree")
if(length(ind) > 0){df[ind, 6] <- "6"}

colnames(df) <- c("Experience", "Dev", "Environment", "Workload", "Response", "Value")
df <- as.data.frame(df)
df$Experience <- factor(df$Experience, levels = c("1-3 years", "4-6 years", "7-9 years"))
df$Environment <- factor(df$Environment)
df$Workload <- factor(x = df$Workload, levels = c("1-3 hours", "3-5 hours", "5-8 hours"))
df$Response <- factor(x = df$Response, levels = c("Strongly disagree", "Disagree", "Slightly disagree", "Neutral",
                                                  "Slightly agree", "Agree", "Strongly agree"))
df$Value <- as.numeric(df$Value)

# Common plot theme
common_theme <- theme_minimal(base_size = 12) +
  theme(
    axis.title.y = element_blank(),
    axis.title.x = element_blank(),
    plot.title = element_text(face = "bold", hjust = 0.5),
    panel.grid.major.y = element_line(color = "grey80")
  )

# Function to add numeric scale and plot
make_boxplot <- function(data, facet_var = NULL, title = "All") {
  data$Response_numeric <- as.numeric(data$Response) - 1  # convert to 0–6 scale
  
  p <- ggplot(data, aes(x = "", y = Response_numeric)) +
    geom_boxplot(fill = "gold", color = "black", width = 0.3) +
    geom_hline(yintercept = 3, color = "red", linetype = "dashed", size = 1) +
    scale_y_continuous(
      breaks = 0:6,
      labels = levels(df$Response),
      limits = c(0, 6)
    ) +
    labs(title = title) +
    theme_minimal(base_size = 12) +
    theme(
      axis.text.x = element_blank(),
      axis.title.y = element_blank(),
      axis.title.x = element_blank(),
      plot.title = element_text(face = "bold", hjust = 0.5),
      panel.grid.major.y = element_line(color = "grey80")
    )
  
  if (!is.null(facet_var)) {
    p <- p + facet_wrap(facet_var)
  }
  
  return(p)
}

# Create all plots
plot1 <- make_boxplot(df, title = "All")
plot2 <- make_boxplot(df, facet_var = vars(Experience), title = "By Experience")
plot3 <- make_boxplot(df, facet_var = vars(Environment), title = "By Environment")
plot4 <- make_boxplot(df, facet_var = vars(Workload), title = "By Workload")

# Create top title
wrapped_question <- wrap_text(question, words_per_line = 14)
main_title <- textGrob(wrapped_question, gp = gpar(fontsize = 16, fontface = "bold"))

# Combine everything into 2x2 grid
pdf(file = "question_14.pdf", width = 20, height = 14)
grid.arrange(
  main_title,
  arrangeGrob(plot1, plot2, plot3, plot4, ncol = 2),
  heights = unit(c(0.8, 10), "null")
)
dev.off()




#### Q15
question <- gsub(pattern = ".", replacement = " ", x = colnames(survey_results)[27], fixed = TRUE)
question <- "To what extent do you agree with the following statement regarding the use of coding readability complexity trade off: Choices regarding coding readability complexity trade off don t depend on the requirements and or computational limitations of the specific project"

df <- matrix(data = , nrow = nrow(survey_results), ncol = 6)
df[, 1] <- survey_results[, 3]
df[, 2] <- survey_results[, 4]
df[, 3] <- survey_results[, 5]
df[, 4] <- survey_results[, 6]
df[, 5] <- survey_results[, 27]
ind <- which(df[, 5] == "Strongly disagree")
if(length(ind) > 0){df[ind, 6] <- "0"}
ind <- which(df[, 5] == "Disagree")
if(length(ind) > 0){df[ind, 6] <- "1"}
ind <- which(df[, 5] == "Slightly disagree")
if(length(ind) > 0){df[ind, 6] <- "2"}
ind <- which(df[, 5] == "Neutral")
if(length(ind) > 0){df[ind, 6] <- "3"}
ind <- which(df[, 5] == "Slightly agree")
if(length(ind) > 0){df[ind, 6] <- "4"}
ind <- which(df[, 5] == "Agree")
if(length(ind) > 0){df[ind, 6] <- "5"}
ind <- which(df[, 5] == "Strongly agree")
if(length(ind) > 0){df[ind, 6] <- "6"}

colnames(df) <- c("Experience", "Dev", "Environment", "Workload", "Response", "Value")
df <- as.data.frame(df)
df$Experience <- factor(df$Experience, levels = c("1-3 years", "4-6 years", "7-9 years"))
df$Environment <- factor(df$Environment)
df$Workload <- factor(x = df$Workload, levels = c("1-3 hours", "3-5 hours", "5-8 hours"))
df$Response <- factor(x = df$Response, levels = c("Strongly disagree", "Disagree", "Slightly disagree", "Neutral",
                                                  "Slightly agree", "Agree", "Strongly agree"))
df$Value <- as.numeric(df$Value)

# Common plot theme
common_theme <- theme_minimal(base_size = 12) +
  theme(
    axis.title.y = element_blank(),
    axis.title.x = element_blank(),
    plot.title = element_text(face = "bold", hjust = 0.5),
    panel.grid.major.y = element_line(color = "grey80")
  )

# Function to add numeric scale and plot
make_boxplot <- function(data, facet_var = NULL, title = "All") {
  data$Response_numeric <- as.numeric(data$Response) - 1  # convert to 0–6 scale
  
  p <- ggplot(data, aes(x = "", y = Response_numeric)) +
    geom_boxplot(fill = "gold", color = "black", width = 0.3) +
    geom_hline(yintercept = 3, color = "red", linetype = "dashed", size = 1) +
    scale_y_continuous(
      breaks = 0:6,
      labels = levels(df$Response),
      limits = c(0, 6)
    ) +
    labs(title = title) +
    theme_minimal(base_size = 12) +
    theme(
      axis.text.x = element_blank(),
      axis.title.y = element_blank(),
      axis.title.x = element_blank(),
      plot.title = element_text(face = "bold", hjust = 0.5),
      panel.grid.major.y = element_line(color = "grey80")
    )
  
  if (!is.null(facet_var)) {
    p <- p + facet_wrap(facet_var)
  }
  
  return(p)
}

# Create all plots
plot1 <- make_boxplot(df, title = "All")
plot2 <- make_boxplot(df, facet_var = vars(Experience), title = "By Experience")
plot3 <- make_boxplot(df, facet_var = vars(Environment), title = "By Environment")
plot4 <- make_boxplot(df, facet_var = vars(Workload), title = "By Workload")

# Create top title
wrapped_question <- wrap_text(question, words_per_line = 14)
main_title <- textGrob(wrapped_question, gp = gpar(fontsize = 16, fontface = "bold"))

# Combine everything into 2x2 grid
pdf(file = "question_15.pdf", width = 20, height = 14)
grid.arrange(
  main_title,
  arrangeGrob(plot1, plot2, plot3, plot4, ncol = 2),
  heights = unit(c(0.8, 10), "null")
)
dev.off()




#### Q16
question <- gsub(pattern = ".", replacement = " ", x = colnames(survey_results)[28], fixed = TRUE)
question <- "To what extent do you agree with the following statement regarding the use of coding readability complexity trade off: Choices regarding coding readability complexity trade off depends on the habits of a particular developer"

df <- matrix(data = , nrow = nrow(survey_results), ncol = 6)
df[, 1] <- survey_results[, 3]
df[, 2] <- survey_results[, 4]
df[, 3] <- survey_results[, 5]
df[, 4] <- survey_results[, 6]
df[, 5] <- survey_results[, 28]
ind <- which(df[, 5] == "Strongly disagree")
if(length(ind) > 0){df[ind, 6] <- "0"}
ind <- which(df[, 5] == "Disagree")
if(length(ind) > 0){df[ind, 6] <- "1"}
ind <- which(df[, 5] == "Slightly disagree")
if(length(ind) > 0){df[ind, 6] <- "2"}
ind <- which(df[, 5] == "Neutral")
if(length(ind) > 0){df[ind, 6] <- "3"}
ind <- which(df[, 5] == "Slightly agree")
if(length(ind) > 0){df[ind, 6] <- "4"}
ind <- which(df[, 5] == "Agree")
if(length(ind) > 0){df[ind, 6] <- "5"}
ind <- which(df[, 5] == "Strongly agree")
if(length(ind) > 0){df[ind, 6] <- "6"}

colnames(df) <- c("Experience", "Dev", "Environment", "Workload", "Response", "Value")
df <- as.data.frame(df)
df$Experience <- factor(df$Experience, levels = c("1-3 years", "4-6 years", "7-9 years"))
df$Environment <- factor(df$Environment)
df$Workload <- factor(x = df$Workload, levels = c("1-3 hours", "3-5 hours", "5-8 hours"))
df$Response <- factor(x = df$Response, levels = c("Strongly disagree", "Disagree", "Slightly disagree", "Neutral",
                                                  "Slightly agree", "Agree", "Strongly agree"))
df$Value <- as.numeric(df$Value)

# Common plot theme
common_theme <- theme_minimal(base_size = 12) +
  theme(
    axis.title.y = element_blank(),
    axis.title.x = element_blank(),
    plot.title = element_text(face = "bold", hjust = 0.5),
    panel.grid.major.y = element_line(color = "grey80")
  )

# Function to add numeric scale and plot
make_boxplot <- function(data, facet_var = NULL, title = "All") {
  data$Response_numeric <- as.numeric(data$Response) - 1  # convert to 0–6 scale
  
  p <- ggplot(data, aes(x = "", y = Response_numeric)) +
    geom_boxplot(fill = "gold", color = "black", width = 0.3) +
    geom_hline(yintercept = 3, color = "red", linetype = "dashed", size = 1) +
    scale_y_continuous(
      breaks = 0:6,
      labels = levels(df$Response),
      limits = c(0, 6)
    ) +
    labs(title = title) +
    theme_minimal(base_size = 12) +
    theme(
      axis.text.x = element_blank(),
      axis.title.y = element_blank(),
      axis.title.x = element_blank(),
      plot.title = element_text(face = "bold", hjust = 0.5),
      panel.grid.major.y = element_line(color = "grey80")
    )
  
  if (!is.null(facet_var)) {
    p <- p + facet_wrap(facet_var)
  }
  
  return(p)
}

# Create all plots
plot1 <- make_boxplot(df, title = "All")
plot2 <- make_boxplot(df, facet_var = vars(Experience), title = "By Experience")
plot3 <- make_boxplot(df, facet_var = vars(Environment), title = "By Environment")
plot4 <- make_boxplot(df, facet_var = vars(Workload), title = "By Workload")

# Create top title
wrapped_question <- wrap_text(question, words_per_line = 14)
main_title <- textGrob(wrapped_question, gp = gpar(fontsize = 16, fontface = "bold"))

# Combine everything into 2x2 grid
pdf(file = "question_16.pdf", width = 20, height = 14)
grid.arrange(
  main_title,
  arrangeGrob(plot1, plot2, plot3, plot4, ncol = 2),
  heights = unit(c(0.8, 10), "null")
)
dev.off()
