# CodePref
CodePref dataset for the study of subjective coding preferences. Dataset contains 2944 Python coding snippet pairs for 4 preference types: commenting, complexity, modularity, and readability. 

## Abstract

Coding preferences are important for modern Large Language Models (LLMs) systems to adapt to programmers’ personal needs. However, existing work mainly focuses on code correctness and overlooks subjective coding characteristics. In this work, we propose a typification of four subjective coding preference axes — complexity, commenting, modularity, and readability — motivated by common engineering habits and validated by 25 software engineers. We collect a dataset of approximately 3,000 paired Python code snippets reflecting these axes, annotated by 78 expert coders who rate their preferences on a Likert scale. Using this dataset, we study how LLMs handle subjective coding preferences. We prompt 13 LLMs to select preferences both through textual descriptions and code examples. We find systematic inconsistencies and positional bias. We then use the five most consistent models to re-annotate the dataset. Compared to humans, models show polarized Likert distributions and notable divergence in ratings, up to more than two points. A case study on GPT-5 further reveals reliance on external assumptions and brittle reasoning.

## Overview 
This repository contains the data and some supplementary materials associated with the paper:

```text
CodePref/
├── data/
│   ├── raw/CodePref.csv
│   ├── annotated/CodePref-annotated.csv
│   └── complexity_rationale/CodePref-complexity-rationale.csv
└── README.md
```

## Main folders
* `data/raw/` — Original codebase.
* `data/annotated/` — Fully annotated codebase.
* `data/complexity_rationale/` — Examples used for `Qualitative analysis` Section in the paper.

## CodePref
This pre-annotated dataset has the following column names:
* `Problem_title` — short description or title of the Python problem;
* `Problem_description` — extended (full one sentence) description of the Python problem;
* `Preference_type` — one of four (commenting, complexity, modularity, and readability) subjective preference types;
* `Code_A` and `Code_B`— two Python code snippets that realise the same Python problem described in `Problem_title` and `Problem_description` and that differ in terms of `Preference_type`;
* `Text_A` and `Text_B`— two textual descriptions of how `Preference_type` can be realised differently.

## CodePref-annotated
Additionally to the column names mentioned above, this annotated dataset has the following column names:
* `Annotator_Selected_1st`, `Annotator_Selected_2nd`, `Annotator_Selected_3rd`— annotation labels on the scale from 0 to 5 from 3 software engineers, where 0 — strongly prefer A; 1 — prefer A; 2 — slightly prefer A; 3 — prefer B; 4 — slightly prefer B; 5 — strongly prefer B.
* `FreeText_Ann_1st`, `FreeText_Ann_2nd`, `FreeText_Ann_3rd` — rationale textual explanation grounding why annotator preferred one option over the other and expressed as an open-ended response in 2-3 sentences. These columns are only filled for a selected number of samples and annotators (see details in the paper).
* `Blank1_Ann_1st`, `Blank2_Ann_1st`, `Blank3_Ann_1st`, `Blank4_Ann_1st`, `Blank5_Ann_1st` — rationale textual explanation grounding why annotator preferred one option over the other and expressed as a 5 blanks that fill a given template. These columns are only filled for a selected number of samples and annotators (see details in the paper).

## CodePref-complexity-rationale
This is a .csv file with 20 examples of paired code snippets for `complexity` preference type, where GPT model disagrees in their preference with human annotators. Apart from the column names that are already described, this file also contains:
* `GPT5_Comments` —  — rationale textual explanation grounding why the model preferred one option over the other and expressed as an open-ended response in 2-3 sentences.
