## Anna Mokhova

from __future__ import annotations

import argparse
import ast
import copy
import json
import re
import shutil
import subprocess
import sys
import tokenize
from dataclasses import dataclass
from io import StringIO
from pathlib import Path
from os.path import relpath
from typing import Callable, Iterable

import black
import numpy as np
import pandas as pd
from scipy.stats import binomtest
from sklearn.feature_extraction.text import TfidfVectorizer
from sklearn.linear_model import LogisticRegression
from sklearn.metrics import (
    accuracy_score,
    balanced_accuracy_score,
    f1_score,
    matthews_corrcoef,
    roc_auc_score,
)
from sklearn.model_selection import StratifiedGroupKFold, cross_val_predict
from sklearn.pipeline import Pipeline

REQUIRED_COLUMNS = {"pair_id", "original_code", "generated_code"}


class DocstringRemover(ast.NodeTransformer):
    """Remove module, class, function, and async-function docstrings."""

    @staticmethod
    def _strip(body: list[ast.stmt], ensure_nonempty: bool = False) -> list[ast.stmt]:
        new_body = list(body)
        if (
            new_body
            and isinstance(new_body[0], ast.Expr)
            and isinstance(new_body[0].value, ast.Constant)
            and isinstance(new_body[0].value.value, str)
        ):
            new_body = new_body[1:]
        if ensure_nonempty and not new_body:
            return [ast.Pass()]
        return new_body

    def visit_Module(self, node: ast.Module) -> ast.AST:
        self.generic_visit(node)
        node.body = self._strip(node.body)
        return node

    def visit_FunctionDef(self, node: ast.FunctionDef) -> ast.AST:
        self.generic_visit(node)
        node.body = self._strip(node.body, ensure_nonempty=True)
        return node

    def visit_AsyncFunctionDef(self, node: ast.AsyncFunctionDef) -> ast.AST:
        self.generic_visit(node)
        node.body = self._strip(node.body, ensure_nonempty=True)
        return node

    def visit_ClassDef(self, node: ast.ClassDef) -> ast.AST:
        self.generic_visit(node)
        node.body = self._strip(node.body, ensure_nonempty=True)
        return node


class SurfaceNormalizer(ast.NodeTransformer):
    """Normalize names and literals without changing AST structure."""

    def __init__(self) -> None:
        self.names: dict[str, str] = {}
        self.counter = 0

    def mapped(self, value: str) -> str:
        if value not in self.names:
            self.counter += 1
            self.names[value] = f"ID_{self.counter}"
        return self.names[value]

    def visit_Name(self, node: ast.Name) -> ast.AST:
        node.id = self.mapped(node.id)
        return node

    def visit_arg(self, node: ast.arg) -> ast.AST:
        node.arg = self.mapped(node.arg)
        return self.generic_visit(node)

    def visit_FunctionDef(self, node: ast.FunctionDef) -> ast.AST:
        node.name = self.mapped(node.name)
        return self.generic_visit(node)

    def visit_AsyncFunctionDef(self, node: ast.AsyncFunctionDef) -> ast.AST:
        node.name = self.mapped(node.name)
        return self.generic_visit(node)

    def visit_ClassDef(self, node: ast.ClassDef) -> ast.AST:
        node.name = self.mapped(node.name)
        return self.generic_visit(node)

    def visit_Attribute(self, node: ast.Attribute) -> ast.AST:
        self.generic_visit(node)
        node.attr = self.mapped(node.attr)
        return node

    def visit_keyword(self, node: ast.keyword) -> ast.AST:
        self.generic_visit(node)
        if node.arg is not None:
            node.arg = self.mapped(node.arg)
        return node

    def visit_alias(self, node: ast.alias) -> ast.AST:
        node.name = self.mapped(node.name)
        if node.asname is not None:
            node.asname = self.mapped(node.asname)
        return node

    def visit_ImportFrom(self, node: ast.ImportFrom) -> ast.AST:
        if node.module is not None:
            node.module = self.mapped(node.module)
        return self.generic_visit(node)

    def visit_Constant(self, node: ast.Constant) -> ast.AST:
        value = node.value
        if value is None:
            node.value = None
        elif isinstance(value, bool):
            node.value = True
        elif isinstance(value, str):
            node.value = "STR"
        elif isinstance(value, bytes):
            node.value = b"BYTES"
        elif isinstance(value, (int, float, complex)):
            node.value = 0
        return node


def parse_tree(code: str) -> ast.Module:
    return ast.parse(code)


def remove_docstrings(tree: ast.Module) -> ast.Module:
    transformed = DocstringRemover().visit(copy.deepcopy(tree))
    ast.fix_missing_locations(transformed)
    assert isinstance(transformed, ast.Module)
    return transformed


def format_code(code: str) -> str:
    return black.format_str(code, mode=black.Mode()).strip()


def preprocess_raw(code: str) -> str:
    return code.strip()


def preprocess_formatted(code: str) -> str:
    return format_code(code)


def preprocess_no_comments_docstrings(code: str) -> str:
    tree = remove_docstrings(parse_tree(code))
    return format_code(ast.unparse(tree))


def preprocess_surface_normalized_ast(code: str) -> str:
    tree = remove_docstrings(parse_tree(code))
    normalized = SurfaceNormalizer().visit(tree)
    ast.fix_missing_locations(normalized)
    return ast.dump(normalized, annotate_fields=True, include_attributes=False)


def ast_shape(node: ast.AST) -> str:
    """Keep only node types and tree shape."""
    children = " ".join(ast_shape(child) for child in ast.iter_child_nodes(node))
    return f"{type(node).__name__}({children})"


def preprocess_structure_only(code: str) -> str:
    tree = remove_docstrings(parse_tree(code))
    return ast_shape(tree)


PREPROCESSORS: dict[str, Callable[[str], str]] = {
    "raw": preprocess_raw,
    "formatted": preprocess_formatted,
    "no_comments_docstrings": preprocess_no_comments_docstrings,
    "surface_normalized_ast": preprocess_surface_normalized_ast,
    "structure_only": preprocess_structure_only,
}


def prepare_datasets(output_dir: Path) -> dict[str, Path]:
    source = pd.read_csv("src/CodePref.csv", keep_default_na=False, na_values=["", "NA"])
    paths = {}
    for axis in ("commenting", "modularity"):
        pairs = source.loc[source["Preference_type"].eq(axis), ["Code_A", "Code_B"]]
        pairs = pairs.drop_duplicates().reset_index(drop=True)
        pairs.columns = ["original_code", "generated_code"]
        pairs.insert(0, "pair_id", np.arange(1, len(pairs) + 1))
        path = output_dir / f"code_pairs_{axis}.csv"
        pairs.to_csv(path, index=False)
        paths[axis] = path
    return paths


def load_pairs(path: Path, dataset: str) -> pd.DataFrame:
    df = pd.read_csv(path)
    missing = REQUIRED_COLUMNS.difference(df.columns)
    if missing:
        raise ValueError(f"{path} is missing columns: {sorted(missing)}")
    df = df.copy()
    df["dataset"] = dataset
    df["pair_id"] = df["pair_id"].astype(str)
    for col in ("original_code", "generated_code"):
        df[col] = df[col].fillna("").astype(str)
    if df["pair_id"].duplicated().any():
        duplicated = df.loc[df["pair_id"].duplicated(), "pair_id"].head(10).tolist()
        raise ValueError(f"Duplicate pair_id values in {path}: {duplicated}")
    return df


def prepare_mode(pairs: pd.DataFrame, mode: str) -> tuple[pd.DataFrame, pd.DataFrame]:
    processor = PREPROCESSORS[mode]
    examples: list[dict[str, object]] = []
    report: list[dict[str, object]] = []

    for row in pairs.itertuples(index=False):
        outputs: dict[str, str] = {}
        errors: dict[str, str] = {}
        for origin, column in (("original", "original_code"), ("generated", "generated_code")):
            code = getattr(row, column)
            try:
                processed = processor(code)
                if not processed.strip():
                    raise ValueError("preprocessing produced empty text")
                outputs[origin] = processed
                errors[origin] = ""
            except Exception as exc:
                outputs[origin] = ""
                errors[origin] = f"{type(exc).__name__}: {exc}"

        included = not errors["original"] and not errors["generated"]
        report.append(
            {
                "dataset": row.dataset,
                "pair_id": row.pair_id,
                "mode": mode,
                "pair_included": included,
                "original_error": errors["original"],
                "generated_error": errors["generated"],
            }
        )
        if included:
            examples.extend(
                [
                    {
                        "dataset": row.dataset,
                        "pair_id": row.pair_id,
                        "origin": "original",
                        "label": 0,
                        "code": outputs["original"],
                    },
                    {
                        "dataset": row.dataset,
                        "pair_id": row.pair_id,
                        "origin": "generated",
                        "label": 1,
                        "code": outputs["generated"],
                    },
                ]
            )

    return pd.DataFrame(examples), pd.DataFrame(report)


def make_classifier(n_samples: int, analyzer: str = "char") -> Pipeline:
    min_df = 2 if n_samples >= 20 else 1
    if analyzer == "char":
        vectorizer = TfidfVectorizer(
            analyzer="char",
            ngram_range=(3, 5),
            min_df=min_df,
            max_features=200_000,
            sublinear_tf=True,
        )
    elif analyzer == "word":
        vectorizer = TfidfVectorizer(
            analyzer="word",
            token_pattern=r"(?u)\b\w+\b|[^\w\s]",
            ngram_range=(1, 3),
            min_df=min_df,
            max_features=100_000,
            sublinear_tf=True,
        )
    else:
        raise ValueError(f"Unknown analyzer: {analyzer}")

    return Pipeline(
        [
            ("tfidf", vectorizer),
            (
                "classifier",
                LogisticRegression(
                    max_iter=3000,
                    class_weight="balanced",
                    solver="liblinear",
                    random_state=42,
                ),
            ),
        ]
    )


def bootstrap_pair_accuracy(
    scores: np.ndarray, iterations: int, seed: int
) -> tuple[float, float]:
    rng = np.random.default_rng(seed)
    estimates = np.empty(iterations, dtype=float)
    n = len(scores)
    for i in range(iterations):
        estimates[i] = rng.choice(scores, size=n, replace=True).mean()
    low, high = np.quantile(estimates, [0.025, 0.975])
    return float(low), float(high)


@dataclass
class ScoreBundle:
    metrics: dict[str, object]
    predictions: pd.DataFrame


def score_predictions(
    examples: pd.DataFrame,
    probabilities: np.ndarray,
    context: dict[str, object],
    bootstrap_iterations: int,
    seed: int,
) -> ScoreBundle:
    y = examples["label"].to_numpy(dtype=int)
    predicted = (probabilities >= 0.5).astype(int)

    output = examples.copy()
    output["p_generated"] = probabilities
    output["predicted_label"] = predicted

    paired = output.pivot(index="pair_id", columns="origin", values="p_generated").dropna()
    ties = paired["generated"].eq(paired["original"]).to_numpy(dtype=bool)
    generated_higher = paired["generated"].gt(paired["original"]).to_numpy(dtype=float)
    pair_scores = np.where(ties, 0.5, generated_higher)
    ci_low, ci_high = bootstrap_pair_accuracy(pair_scores, bootstrap_iterations, seed)

    non_tied = ~ties
    successes = int(generated_higher[non_tied].sum())
    trials = int(non_tied.sum())
    exact_p = (
        float(binomtest(successes, trials, p=0.5, alternative="greater").pvalue)
        if trials > 0
        else np.nan
    )

    metrics: dict[str, object] = {
        **context,
        "n_pairs": int(len(paired)),
        "n_code_samples": int(len(output)),
        "accuracy": float(accuracy_score(y, predicted)),
        "balanced_accuracy": float(balanced_accuracy_score(y, predicted)),
        "f1": float(f1_score(y, predicted)),
        "mcc": float(matthews_corrcoef(y, predicted)),
        "roc_auc": float(roc_auc_score(y, probabilities)),
        "pairwise_accuracy": float(pair_scores.mean()),
        "pairwise_ci_low": ci_low,
        "pairwise_ci_high": ci_high,
        "pairwise_exact_p": exact_p,
        "pairwise_ties": int(ties.sum()),
    }
    return ScoreBundle(metrics=metrics, predictions=output)


def grouped_oof_evaluation(
    examples: pd.DataFrame,
    folds: int,
    repeats: int,
    seed: int,
    jobs: int,
    bootstrap_iterations: int,
    context: dict[str, object],
) -> ScoreBundle:
    n_pairs = examples["pair_id"].nunique()
    if n_pairs < folds:
        raise ValueError(f"Only {n_pairs} pairs are available for {folds} folds")

    y = examples["label"].to_numpy(dtype=int)
    groups = examples["pair_id"].to_numpy()
    runs: list[np.ndarray] = []

    for repeat in range(repeats):
        cv = StratifiedGroupKFold(
            n_splits=folds,
            shuffle=True,
            random_state=seed + repeat,
        )
        probabilities = cross_val_predict(
            make_classifier(len(examples), "char"),
            examples["code"],
            y,
            groups=groups,
            cv=cv,
            method="predict_proba",
            n_jobs=jobs,
        )[:, 1]
        runs.append(probabilities)

    mean_probabilities = np.mean(np.vstack(runs), axis=0)
    return score_predictions(
        examples,
        mean_probabilities,
        context,
        bootstrap_iterations,
        seed,
    )


def exclude_exact_overlap_pairs(
    train: pd.DataFrame, test: pd.DataFrame
) -> tuple[pd.DataFrame, int]:
    train_text = set(train["code"].astype(str))
    overlapping = set(test.loc[test["code"].isin(train_text), "pair_id"].astype(str))
    return test.loc[~test["pair_id"].isin(overlapping)].copy(), len(overlapping)


def cross_condition_evaluation(
    train: pd.DataFrame,
    test: pd.DataFrame,
    context: dict[str, object],
    bootstrap_iterations: int,
    seed: int,
) -> ScoreBundle:
    filtered, excluded = exclude_exact_overlap_pairs(train, test)
    if filtered.empty:
        raise ValueError("All cross-condition test pairs exactly overlap training text")

    classifier = make_classifier(len(train), "char")
    classifier.fit(train["code"], train["label"])
    probabilities = classifier.predict_proba(filtered["code"])[:, 1]
    return score_predictions(
        filtered,
        probabilities,
        {**context, "excluded_exact_overlap_pairs": excluded},
        bootstrap_iterations,
        seed,
    )


def extract_top_features(
    examples: pd.DataFrame, dataset: str, mode: str, top_n: int
) -> pd.DataFrame:
    model = make_classifier(len(examples), "word")
    model.fit(examples["code"], examples["label"])
    vectorizer: TfidfVectorizer = model.named_steps["tfidf"]
    classifier: LogisticRegression = model.named_steps["classifier"]
    names = vectorizer.get_feature_names_out()
    coefficients = classifier.coef_[0]

    positive = np.argsort(coefficients)[-top_n:][::-1]
    negative = np.argsort(coefficients)[:top_n]
    rows: list[dict[str, object]] = []
    for direction, indices in (("generated", positive), ("original", negative)):
        for idx in indices:
            rows.append(
                {
                    "dataset": dataset,
                    "mode": mode,
                    "direction": direction,
                    "feature": names[idx],
                    "coefficient": float(coefficients[idx]),
                }
            )
    return pd.DataFrame(rows)


def count_comments(code: str) -> int:
    try:
        return sum(
            token.type == tokenize.COMMENT
            for token in tokenize.generate_tokens(StringIO(code).readline)
        )
    except (tokenize.TokenError, IndentationError):
        return -1


def count_docstrings(tree: ast.Module) -> int:
    count = int(ast.get_docstring(tree, clean=False) is not None)
    for node in ast.walk(tree):
        if isinstance(node, (ast.FunctionDef, ast.AsyncFunctionDef, ast.ClassDef)):
            count += int(ast.get_docstring(node, clean=False) is not None)
    return count


def imports_from_tree(tree: ast.Module) -> set[str]:
    imports: set[str] = set()
    for node in ast.walk(tree):
        if isinstance(node, ast.Import):
            imports.update(alias.name for alias in node.names)
        elif isinstance(node, ast.ImportFrom):
            module = node.module or ""
            imports.add(module)
    return {item for item in imports if item}


def call_name(call: ast.Call) -> str:
    if isinstance(call.func, ast.Name):
        return call.func.id
    if isinstance(call.func, ast.Attribute):
        return call.func.attr
    return "<complex_call>"


def calls_from_tree(tree: ast.Module) -> set[str]:
    return {call_name(node) for node in ast.walk(tree) if isinstance(node, ast.Call)}


def top_level_calls(tree: ast.Module) -> set[str]:
    """Calls reachable from module-level statements, excluding function/class bodies."""
    names: set[str] = set()
    for statement in tree.body:
        if isinstance(statement, (ast.FunctionDef, ast.AsyncFunctionDef, ast.ClassDef)):
            continue
        for node in ast.walk(statement):
            if isinstance(node, ast.Call):
                names.add(call_name(node))
    return names


def non_docstring_strings(tree: ast.Module) -> set[str]:
    stripped = remove_docstrings(tree)
    return {
        node.value
        for node in ast.walk(stripped)
        if isinstance(node, ast.Constant) and isinstance(node.value, str)
    }


def is_main_guard(node: ast.AST) -> bool:
    if not isinstance(node, ast.If):
        return False
    test = node.test
    return (
        isinstance(test, ast.Compare)
        and isinstance(test.left, ast.Name)
        and test.left.id == "__name__"
        and len(test.ops) == 1
        and isinstance(test.ops[0], ast.Eq)
        and len(test.comparators) == 1
        and isinstance(test.comparators[0], ast.Constant)
        and test.comparators[0].value == "__main__"
    )


def node_counts(tree: ast.Module) -> dict[str, float | int | bool]:
    nodes = list(ast.walk(tree))
    functions = [n for n in nodes if isinstance(n, (ast.FunctionDef, ast.AsyncFunctionDef))]
    function_lengths = [
        max(1, int(getattr(fn, "end_lineno", fn.lineno)) - int(fn.lineno) + 1)
        for fn in functions
    ]
    return {
        "functions": len(functions),
        "classes": sum(isinstance(n, ast.ClassDef) for n in nodes),
        "imports": sum(isinstance(n, (ast.Import, ast.ImportFrom)) for n in nodes),
        "calls": sum(isinstance(n, ast.Call) for n in nodes),
        "returns": sum(isinstance(n, ast.Return) for n in nodes),
        "raises": sum(isinstance(n, ast.Raise) for n in nodes),
        "try_blocks": sum(isinstance(n, ast.Try) for n in nodes),
        "top_level_statements": len(tree.body),
        "has_main_guard": any(is_main_guard(n) for n in tree.body),
        "mean_function_lines": float(np.mean(function_lengths)) if function_lengths else 0.0,
        "max_function_lines": max(function_lengths, default=0),
    }


def ast_fingerprint(tree: ast.Module) -> str:
    return ast.dump(
        remove_docstrings(tree), annotate_fields=True, include_attributes=False
    )


def cell(values: Iterable[str]) -> str:
    return " | ".join(sorted(set(values)))


def audit_pairs(all_pairs: pd.DataFrame) -> pd.DataFrame:
    rows: list[dict[str, object]] = []
    for row in all_pairs.itertuples(index=False):
        parsed: dict[str, ast.Module | None] = {}
        errors: dict[str, str] = {}
        for origin, code in (("original", row.original_code), ("generated", row.generated_code)):
            try:
                parsed[origin] = parse_tree(code)
                errors[origin] = ""
            except Exception as exc:
                parsed[origin] = None
                errors[origin] = f"{type(exc).__name__}: {exc}"

        result: dict[str, object] = {
            "dataset": row.dataset,
            "pair_id": row.pair_id,
            "original_syntax_valid": parsed["original"] is not None,
            "generated_syntax_valid": parsed["generated"] is not None,
            "original_syntax_error": errors["original"],
            "generated_syntax_error": errors["generated"],
            "original_lines": len(row.original_code.splitlines()),
            "generated_lines": len(row.generated_code.splitlines()),
            "original_characters": len(row.original_code),
            "generated_characters": len(row.generated_code),
            "original_comments": count_comments(row.original_code),
            "generated_comments": count_comments(row.generated_code),
        }

        if parsed["original"] is None or parsed["generated"] is None:
            result.update(
                {
                    "ast_identical_after_removing_docstrings": False,
                    "missing_imports_in_generated": "",
                    "added_imports_in_generated": "",
                    "removed_calls_in_generated": "",
                    "added_calls_in_generated": "",
                    "removed_non_docstring_strings": "",
                    "added_non_docstring_strings": "",
                    "manual_review_recommended": True,
                }
            )
            rows.append(result)
            continue

        original = parsed["original"]
        generated = parsed["generated"]
        assert original is not None and generated is not None

        original_imports = imports_from_tree(original)
        generated_imports = imports_from_tree(generated)
        original_calls = calls_from_tree(original)
        generated_calls = calls_from_tree(generated)
        original_strings = non_docstring_strings(original)
        generated_strings = non_docstring_strings(generated)
        original_counts = node_counts(original)
        generated_counts = node_counts(generated)

        missing_imports = original_imports - generated_imports
        added_imports = generated_imports - original_imports
        removed_calls = original_calls - generated_calls
        added_calls = generated_calls - original_calls
        removed_strings = original_strings - generated_strings
        added_strings = generated_strings - original_strings
        ast_equal = ast_fingerprint(original) == ast_fingerprint(generated)

        result.update(
            {
                "original_docstrings": count_docstrings(original),
                "generated_docstrings": count_docstrings(generated),
                "ast_identical_after_removing_docstrings": ast_equal,
                "missing_imports_in_generated": cell(missing_imports),
                "added_imports_in_generated": cell(added_imports),
                "removed_calls_in_generated": cell(removed_calls),
                "added_calls_in_generated": cell(added_calls),
                "removed_non_docstring_strings": cell(removed_strings),
                "added_non_docstring_strings": cell(added_strings),
                "original_top_level_calls": cell(top_level_calls(original)),
                "generated_top_level_calls": cell(top_level_calls(generated)),
            }
        )
        for key, value in original_counts.items():
            result[f"original_{key}"] = value
        for key, value in generated_counts.items():
            result[f"generated_{key}"] = value

        if row.dataset == "commenting":
            review = (not ast_equal) or bool(missing_imports) or bool(removed_calls)
        else:
            review = (
                bool(missing_imports)
                or bool(removed_calls)
                or bool(added_strings)
                or bool(removed_strings)
            )
        result["manual_review_recommended"] = bool(review)
        rows.append(result)

    return pd.DataFrame(rows)


def safe_filename(value: str) -> str:
    cleaned = re.sub(r"[^A-Za-z0-9_.-]+", "_", value)
    return cleaned[:120] or "unknown"


def export_snippets(all_pairs: pd.DataFrame, root: Path) -> None:
    for row in all_pairs.itertuples(index=False):
        for origin, code in (("original", row.original_code), ("generated", row.generated_code)):
            directory = root / row.dataset / origin
            directory.mkdir(parents=True, exist_ok=True)
            (directory / f"pair_{safe_filename(row.pair_id)}.py").write_text(
                code, encoding="utf-8"
            )


def run_ruff(snippet_root: Path) -> pd.DataFrame:
    executable = shutil.which("ruff")
    if executable is None:
        return pd.DataFrame(
            [{"status": "Ruff not found; install with: python -m pip install ruff"}]
        )

    command = [
        executable,
        "check",
        "--no-cache",
        "--select",
        "F821",
        "--output-format",
        "json",
        str(snippet_root),
    ]
    result = subprocess.run(command, capture_output=True, text=True, check=False)
    if result.returncode not in (0, 1):
        return pd.DataFrame(
            [
                {
                    "status": "Ruff failed",
                    "returncode": result.returncode,
                    "stderr": result.stderr.strip(),
                }
            ]
        )

    try:
        messages = json.loads(result.stdout or "[]")
    except json.JSONDecodeError:
        return pd.DataFrame(
            [
                {
                    "status": "Could not parse Ruff JSON",
                    "stdout": result.stdout[:1000],
                    "stderr": result.stderr[:1000],
                }
            ]
        )

    rows: list[dict[str, object]] = []
    for item in messages:
        filename = Path(item.get("filename", ""))
        try:
            relative = Path(relpath(filename, snippet_root))
            dataset, origin, file_part = relative.parts[-3:]
        except Exception:
            dataset, origin, file_part = "", "", filename.name
        location = item.get("location", {})
        rows.append(
            {
                "dataset": dataset,
                "origin": origin,
                "pair_id_sanitized": file_part.removeprefix("pair_").removesuffix(".py"),
                "code": item.get("code", ""),
                "message": item.get("message", ""),
                "line": location.get("row", ""),
                "column": location.get("column", ""),
                "filename": relpath(filename),
            }
        )
    return pd.DataFrame(rows)


def pct(value: object) -> str:
    try:
        return f"{100 * float(value):.1f}%"
    except Exception:
        return "NA"


def write_summary(
    output_dir: Path,
    ablations: pd.DataFrame,
    cross_results: pd.DataFrame | None,
    audit: pd.DataFrame,
) -> None:
    lines = [
        "# Generation-artifact analysis summary",
        "",
        "## Within-dataset distinguishability",
        "",
        "| Dataset | Representation | Code accuracy | Pairwise accuracy | 95% pairwise CI |",
        "|---|---|---:|---:|---:|",
    ]
    for row in ablations.itertuples(index=False):
        lines.append(
            f"| {row.dataset} | {row.mode} | {pct(row.accuracy)} | "
            f"{pct(row.pairwise_accuracy)} | {pct(row.pairwise_ci_low)}–{pct(row.pairwise_ci_high)} |"
        )

    lines.extend(
        [
            "",
            "## How to interpret the key comparisons",
            "",
            "- **Commenting:** compare `raw` with `no_comments_docstrings` and `structure_only`. "
            "A fall toward 50% after removal means comments/docstrings explain most of the separation. "
            "Persistently high separation means executable or other structural differences remain.",
            "- **Modularity:** compare `raw` with `formatted`, `surface_normalized_ast`, and `structure_only`. "
            "High `structure_only` separation is compatible with the intended modularity manipulation, because function decomposition is structural. "
            "A large raw-only advantage points to additional lexical/formatting cues.",
            "- **Cross-condition transfer:** strong transfer from commenting to modularity, or vice versa, suggests a shared CodeGemma signature that is not unique to one manipulation.",
            "",
            "## Static audit",
            "",
        ]
    )
    for dataset in ("commenting", "modularity"):
        subset = audit[audit["dataset"] == dataset]
        if subset.empty:
            continue
        flagged = int(subset["manual_review_recommended"].fillna(False).sum())
        invalid_generated = int((~subset["generated_syntax_valid"].fillna(False)).sum())
        lines.append(
            f"- **{dataset}:** {flagged}/{len(subset)} pairs flagged for manual review; "
            f"{invalid_generated} generated snippets failed Python parsing."
        )

    if cross_results is not None and not cross_results.empty:
        lines.extend(
            [
                "",
                "## Cross-condition distinguishability",
                "",
                "| Train | Test | Representation | Code accuracy | Pairwise accuracy |",
                "|---|---|---|---:|---:|",
            ]
        )
        for row in cross_results.itertuples(index=False):
            lines.append(
                f"| {row.train_dataset} | {row.test_dataset} | {row.mode} | "
                f"{pct(getattr(row, 'accuracy', np.nan))} | "
                f"{pct(getattr(row, 'pairwise_accuracy', np.nan))} |"
            )

    lines.extend(
        [
            "",
            "## Important limitation",
            "",
            "An origin classifier measures separability; it does not by itself prove which cue caused the separation. "
            "Use the ablations and pair audit together, and inspect flagged pairs before making a causal claim.",
            "",
        ]
    )
    (output_dir / "RESULTS_SUMMARY.md").write_text("\n".join(lines), encoding="utf-8")


def write_table_1(output_dir: Path, ablations: pd.DataFrame,
                  cross_results: pd.DataFrame | None) -> None:
    representations = {
        "raw": "Raw code",
        "no_comments_docstrings": "No comments/docstrings",
        "surface_normalized_ast": "Surface-normalized AST",
        "structure_only": "AST structure",
    }
    within = ablations[ablations["mode"].isin(representations)].pivot(
        index="mode", columns="dataset", values="balanced_accuracy"
    )
    within = within.reindex(list(representations))
    rows = [
        {"analysis": "Within-axis", "representation": label,
         "commenting_accuracy": within.loc[mode, "commenting"],
         "modularity_accuracy": within.loc[mode, "modularity"],
         "transfer_accuracy": np.nan}
        for mode, label in representations.items()
    ]
    if cross_results is not None:
        for train, test in (("commenting", "modularity"), ("modularity", "commenting")):
            result = cross_results[
                (cross_results["mode"] == "raw")
                & (cross_results["train_dataset"] == train)
                & (cross_results["test_dataset"] == test)
            ]
            score = result["balanced_accuracy"].iloc[0] if "balanced_accuracy" in result and len(result) else np.nan
            rows.append({"analysis": f"{train} -> {test}", "representation": "Raw code",
                         "commenting_accuracy": np.nan, "modularity_accuracy": np.nan,
                         "transfer_accuracy": score})
    pd.DataFrame(rows).to_csv(output_dir / "TABLE_1.csv", index=False)


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Run automatic origin-distinguishability ablations and static audits."
    )
    parser.add_argument("--output", type=Path, default=Path("output"))
    parser.add_argument("--folds", type=int, default=5)
    parser.add_argument("--repeats", type=int, default=3)
    parser.add_argument("--seed", type=int, default=42)
    parser.add_argument("--jobs", type=int, default=1)
    parser.add_argument("--bootstrap-iterations", type=int, default=5000)
    parser.add_argument("--top-features", type=int, default=40)
    parser.add_argument("--skip-cross", action="store_true")
    parser.add_argument("--skip-ruff", action="store_true")
    args = parser.parse_args()

    args.output.mkdir(parents=True, exist_ok=True)
    predictions_dir = args.output / "predictions"
    predictions_dir.mkdir(exist_ok=True)

    pair_paths = prepare_datasets(args.output)
    datasets = {axis: load_pairs(path, axis) for axis, path in pair_paths.items()}
    all_pairs = pd.concat(datasets.values(), ignore_index=True)

    prepared: dict[tuple[str, str], pd.DataFrame] = {}
    preprocessing_reports: list[pd.DataFrame] = []
    ablation_rows: list[dict[str, object]] = []
    feature_tables: list[pd.DataFrame] = []

    for dataset_name, pair_df in datasets.items():
        print(f"Processing {dataset_name}...")
        for mode in PREPROCESSORS:
            print(f"  - {mode}")
            examples, report = prepare_mode(pair_df, mode)
            if examples.empty:
                raise ValueError(f"No valid pairs remain for {dataset_name}/{mode}")
            prepared[(dataset_name, mode)] = examples
            preprocessing_reports.append(report)

            evaluation = grouped_oof_evaluation(
                examples=examples,
                folds=args.folds,
                repeats=args.repeats,
                seed=args.seed,
                jobs=args.jobs,
                bootstrap_iterations=args.bootstrap_iterations,
                context={
                    "dataset": dataset_name,
                    "mode": mode,
                    "evaluation": "grouped_out_of_fold",
                    "folds": args.folds,
                    "repeats": args.repeats,
                },
            )
            ablation_rows.append(evaluation.metrics)
            evaluation.predictions.to_csv(
                predictions_dir / f"{dataset_name}__{mode}__oof.csv", index=False
            )

            if mode in {"raw", "no_comments_docstrings"}:
                feature_tables.append(
                    extract_top_features(
                        examples,
                        dataset=dataset_name,
                        mode=mode,
                        top_n=args.top_features,
                    )
                )

    preprocessing = pd.concat(preprocessing_reports, ignore_index=True)
    ablations = pd.DataFrame(ablation_rows)
    preprocessing.to_csv(args.output / "preprocessing_report.csv", index=False)
    ablations.to_csv(args.output / "ablation_results.csv", index=False)
    if feature_tables:
        pd.concat(feature_tables, ignore_index=True).to_csv(
            args.output / "top_features.csv", index=False
        )

    cross_df: pd.DataFrame | None = None
    if not args.skip_cross:
        print("Running cross-condition tests...")
        cross_rows: list[dict[str, object]] = []
        for mode in PREPROCESSORS:
            for train_name, test_name in (
                ("commenting", "modularity"),
                ("modularity", "commenting"),
            ):
                try:
                    evaluation = cross_condition_evaluation(
                        train=prepared[(train_name, mode)],
                        test=prepared[(test_name, mode)],
                        context={
                            "mode": mode,
                            "evaluation": "cross_condition",
                            "train_dataset": train_name,
                            "test_dataset": test_name,
                        },
                        bootstrap_iterations=args.bootstrap_iterations,
                        seed=args.seed,
                    )
                    cross_rows.append(evaluation.metrics)
                    evaluation.predictions.to_csv(
                        predictions_dir
                        / f"train_{train_name}__test_{test_name}__{mode}.csv",
                        index=False,
                    )
                except ValueError as exc:
                    cross_rows.append(
                        {
                            "mode": mode,
                            "evaluation": "cross_condition",
                            "train_dataset": train_name,
                            "test_dataset": test_name,
                            "error": str(exc),
                        }
                    )
        cross_df = pd.DataFrame(cross_rows)
        cross_df.to_csv(args.output / "cross_condition_results.csv", index=False)

    write_table_1(args.output, ablations, cross_df)

    print("Running static pair audit...")
    audit = audit_pairs(all_pairs)
    audit.to_csv(args.output / "pair_audit.csv", index=False)

    snippet_root = args.output / "snippets"
    export_snippets(all_pairs, snippet_root)
    if not args.skip_ruff:
        run_ruff(snippet_root).to_csv(args.output / "ruff_undefined_names.csv", index=False)

    write_summary(args.output, ablations, cross_df, audit)

    print(f"\nResults written to: {args.output}")
    print("Open RESULTS_SUMMARY.md first, then inspect:")
    print("  - ablation_results.csv")
    print("  - pair_audit.csv")
    print("  - cross_condition_results.csv (unless skipped)")
    print("  - top_features.csv")
    print("  - ruff_undefined_names.csv (unless skipped)")


if __name__ == "__main__":
    try:
        main()
    except Exception as exc:
        print(f"Error: {type(exc).__name__}: {exc}", file=sys.stderr)
        sys.exit(1)
