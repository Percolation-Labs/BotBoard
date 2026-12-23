#!/usr/bin/env python3
"""Full-matrix mutation-kill subsumption for compiled OCaml and Rust suites (H10).

Separates compiler/typechecker-rejected mutants from test-killed and surviving
mutants, builds the exact test x mutant kill matrix without fail-fast, and
computes 1-cover vs 2-cover held-out cross-validation retention.
"""
import argparse
import json
from pathlib import Path
import re
import subprocess
import sys

# Reuse greedy k-cover and held-out cross-validation from subsumption.py
sys.path.insert(0, str(Path(__file__).resolve().parent))
from subsumption import cross_validate_pruning, greedy_k_cover


def collect_compiled_mutants(source: str, lang: str, max_mutants: int):
    lines = source.splitlines(keepends=True)
    mutants = []
    if lang == "rust":
        rules = [
            ("value_relation", r" >= ", " > ", "flip >= to >"),
            ("value_relation", r" <= ", " < ", "flip <= to <"),
            ("value_relation", r" == ", " != ", "flip == to !="),
            ("value_relation", r" != ", " == ", "flip != to =="),
            ("value_relation", r" && ", " || ", "flip && to ||"),
            ("value_relation", r" \|\| ", " && ", "flip || to &&"),
            ("value_relation", r"\btrue\b", "false", "flip true to false"),
            ("value_relation", r"\bfalse\b", "true", "flip false to true"),
            ("value_relation", r" \+ 1\b", " - 1", "flip +1 to -1"),
            ("value_relation", r" - 1\b", " + 1", "flip -1 to +1"),
            ("type_shape", r"\bSome\(", "Err(", "swap Some( to Err("),
            ("type_shape", r"\bOk\(", "Some(", "swap Ok( to Some("),
            ("type_shape", r"\.to_string\(\)", ".len()", "swap to_string() to len()"),
            ("type_shape", r"\.into\(\)", ".to_string()", "swap into() to to_string()"),
        ]
        skip_re = re.compile(r"^\s*(//|/\*|\*|#|use |mod |pub struct |struct |enum |type |const |static )")
    else:  # ocaml
        rules = [
            ("value_relation", r" >= ", " > ", "flip >= to >"),
            ("value_relation", r" <= ", " < ", "flip <= to <"),
            ("value_relation", r" <> ", " = ", "flip <> to ="),
            ("value_relation", r" && ", " || ", "flip && to ||"),
            ("value_relation", r" \|\| ", " && ", "flip || to &&"),
            ("value_relation", r"\btrue\b", "false", "flip true to false"),
            ("value_relation", r"\bfalse\b", "true", "flip false to true"),
            ("value_relation", r" \+ 1\b", " - 1", "flip +1 to -1"),
            ("value_relation", r" - 1\b", " + 1", "flip -1 to +1"),
            ("value_relation", r"\bif not ", "if ", "drop negation in if"),
            ("type_shape", r"\bSome ", "Error ", "swap Some to Error"),
            ("type_shape", r"String\.length ", "String.trim ", "swap int length to string trim"),
            ("type_shape", r"Option\.value ", "List.length ", "swap Option.value to List.length"),
            ("type_shape", r"Json\.str ", "Json.arr ", "swap Json.str to Json.arr"),
        ]
        skip_re = re.compile(r"^\s*(\(\*|\*|type |open |module |exception |val |external )")

    for idx, line in enumerate(lines):
        if len(mutants) >= max_mutants:
            break
        if skip_re.match(line) or '"' in line:
            continue
        for category, pat, repl, desc in rules:
            if len(mutants) >= max_mutants:
                break
            m = re.search(pat, line)
            if not m:
                continue
            new_line = line[: m.start()] + repl + line[m.end() :]
            if new_line != line:
                code = "".join(lines[:idx] + [new_line] + lines[idx + 1 :])
                mutants.append({
                    "id": f"M{len(mutants)+1:03d}",
                    "line": idx + 1,
                    "category": category,
                    "desc": desc,
                    "code": code,
                })
    return mutants


def run_rust_tests(repo: Path, crate: str | None, timeout: int):
    cmd = ["cargo", "test", "--no-fail-fast"]
    if crate:
        cmd += ["-p", crate]
    cmd += ["--", "--color=never"]
    try:
        res = subprocess.run(cmd, cwd=repo, text=True, capture_output=True, timeout=timeout)
    except subprocess.TimeoutExpired:
        return "timeout", [], {"__TIMEOUT__"}
    out = res.stdout + "\n" + res.stderr
    if res.returncode != 0 and "error[E" in out or "could not compile" in out:
        return "compile_error", [], set()
    passed, failed = set(), set()
    for line in out.splitlines():
        m = re.match(r"^test\s+(\S+)\s+\.\.\.\s+(ok|FAILED)\b", line.strip())
        if m:
            (passed if m.group(2) == "ok" else failed).add(m.group(1))
    return "ok", sorted(passed | failed), failed


def run_ocaml_tests(repo: Path, build_cmd: list, test_cmds: list, timeout: int):
    try:
        b = subprocess.run(build_cmd, cwd=repo, text=True, capture_output=True, timeout=timeout)
    except subprocess.TimeoutExpired:
        return "timeout", [], {"__TIMEOUT__"}
    if b.returncode != 0:
        return "compile_error", [], set()
    passed, failed = set(), set()
    for label, cmd in test_cmds:
        try:
            r = subprocess.run(cmd, cwd=repo, shell=True, text=True, capture_output=True, timeout=timeout)
            (passed if r.returncode == 0 else failed).add(label)
        except subprocess.TimeoutExpired:
            failed.add(label)
    return "ok", sorted(passed | failed), failed


def analyze_compiled(repo: Path, target_rel: str, lang: str, max_mutants: int, timeout: int,
                     crate: str | None = None, build_cmd: str = "", test_specs: list | None = None):
    target = repo / target_rel
    original = target.read_text()
    parsed_tests = [tuple(s.split("=", 1)) for s in (test_specs or [])]
    b_cmd = build_cmd.split() if build_cmd else ["opam", "exec", "--", "dune", "build"]

    def run_once():
        if lang == "rust":
            return run_rust_tests(repo, crate, timeout)
        return run_ocaml_tests(repo, b_cmd, parsed_tests, timeout)

    status, all_tests, base_fail = run_once()
    if status != "ok" or base_fail or not all_tests:
        raise RuntimeError(f"Baseline {lang} suite failed: status={status} tests={len(all_tests)} fail={sorted(base_fail)}")

    mutants = collect_compiled_mutants(original, lang, max_mutants)
    test_kills = {t: set() for t in all_tests}
    mutant_killers, surviving, compiler_rejected = {}, [], []
    try:
        for mut in mutants:
            target.write_text(mut["code"])
            st, _, failed = run_once()
            if st == "compile_error":
                compiler_rejected.append({"id": mut["id"], "line": mut["line"], "category": mut["category"], "desc": mut["desc"]})
            elif st == "timeout":
                mutant_killers[mut["id"]] = ["__TIMEOUT__"]
            elif failed:
                mutant_killers[mut["id"]] = sorted(failed)
                for t in failed:
                    test_kills.setdefault(t, set()).add(mut["id"])
            else:
                surviving.append({"id": mut["id"], "line": mut["line"], "category": mut["category"], "desc": mut["desc"]})
    finally:
        target.write_text(original)
        if lang == "ocaml":
            subprocess.run(b_cmd, cwd=repo, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

    compilable = len(mutants) - len(compiler_rejected)
    killed_ids = sorted(m for m, ks in mutant_killers.items() if ks and ks != ["__TIMEOUT__"])
    killed_n = compilable - len(surviving)
    unique_t, dup_t, zero_t = [], [], []
    for t in sorted(test_kills):
        ks = test_kills[t]
        if not ks:
            zero_t.append(t)
        elif any(len(mutant_killers.get(mid, [])) == 1 for mid in ks):
            unique_t.append(t)
        else:
            dup_t.append(t)
    hitting = greedy_k_cover(test_kills, set(killed_ids), k=1)
    cv = cross_validate_pruning(test_kills, killed_ids)
    total_t = max(1, len(test_kills))
    ts_all = [m for m in mutants if m["category"] == "type_shape"]
    vr_all = [m for m in mutants if m["category"] == "value_relation"]
    ts_comp = sum(1 for m in compiler_rejected if m["category"] == "type_shape")
    vr_comp = sum(1 for m in compiler_rejected if m["category"] == "value_relation")
    return {
        "language": lang,
        "target_file": target_rel,
        "tests_observed": len(test_kills),
        "mutants_generated": len(mutants),
        "compiler_rejected": len(compiler_rejected),
        "compilable_mutants": compilable,
        "mutants_killed": killed_n,
        "mutation_score_compilable": killed_n / max(1, compilable),
        "guard_ladder": {
            "type_shape_total": len(ts_all),
            "type_shape_caught_by_compiler": ts_comp,
            "value_relation_total": len(vr_all),
            "value_relation_caught_by_compiler": vr_comp,
        },
        "surviving_mutants": surviving,
        "unique_kill_tests": len(unique_t),
        "duplicate_kill_only_tests": len(dup_t),
        "zero_kill_tests": len(zero_t),
        "minimal_hitting_set_size": len(hitting),
        "prunable_without_kill_loss_fraction": (len(test_kills) - len(hitting)) / total_t,
        "cross_validation": cv,
        "minimal_hitting_set": hitting,
    }


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--repo", required=True)
    p.add_argument("--target", required=True)
    p.add_argument("--lang", choices=["ocaml", "rust"], required=True)
    p.add_argument("--crate", default=None)
    p.add_argument("--build-cmd", default="")
    p.add_argument("--test", action="append", default=[], help="OCaml test spec: label=shell_cmd")
    p.add_argument("--max-mutants", type=int, default=30)
    p.add_argument("--timeout", type=int, default=60)
    args = p.parse_args()
    report = analyze_compiled(Path(args.repo).resolve(), args.target, args.lang, args.max_mutants,
                              args.timeout, args.crate, args.build_cmd, args.test)
    print(json.dumps(report, indent=2))


if __name__ == "__main__":
    main()
