# CodePref
CodePref dataset for the study of subjective coding preferences. Dataset contains 2436 Python coding snippet pairs for 3 preference types: commenting, complexity, and modularity. 

## Abstract

Preference learning for coding LLMs mainly focuses on objective criteria such as correctness, unit testing, and security. This overlooks the subjective preferences that developers apply in their work. We conduct the first study on this topic, covering three preference axes known in the literature (commenting, modularity, and complexity) and validated with 25 software engineers. We construct a dataset of 2436 code pairs, each with two functionally equivalent snippets differing by axis value (e.g., more vs less commented). We collect subjective preferences for the dataset from 73 software engineers, and use it to evaluate whether LLMs' preferences align with experts. Across 13 models, we find severe inconsistency: models may choose different axis values depending on their presentation (textual description vs actual snippet), and show extreme positional bias. When compared to experts, most LLMs' preferences are polarized and misaligned. GPT-5, the model with the best results, still shows hallucinations and brittle reasoning. We also show a straightforward use case of the dataset for preference learning and expert coder models.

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
* `GPT5_Comments` — rationale textual explanation grounding why the model preferred one option over the other and expressed as an open-ended response in 2-3 sentences.
