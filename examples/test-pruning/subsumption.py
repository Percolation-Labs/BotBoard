#!/usr/bin/env python3
"""Full-matrix mutation-kill subsumption analyzer for Python test suites (H10).

Unlike fail-fast mutation runners, runs the complete test suite against each
AST mutant so we can build the exact test x mutant kill matrix, identify
duplicate-kill-only redundant tests, and compute the minimal hitting set.
"""
import argparse
import ast
import copy
import json
from pathlib import Path
import re
import subprocess
import sys
import tempfile

CMP_FLIPS = {
    ast.Eq: ast.NotEq,
    ast.NotEq: ast.Eq,
    ast.Lt: ast.LtE,
    ast.LtE: ast.Lt,
    ast.Gt: ast.GtE,
    ast.GtE: ast.Gt,
    ast.In: ast.NotIn,
    ast.NotIn: ast.In,
    ast.Is: ast.IsNot,
    ast.IsNot: ast.Is,
}
BIN_FLIPS = {ast.Add: ast.Sub, ast.Sub: ast.Add, ast.Mult: ast.FloorDiv}
BOOL_FLIPS = {ast.And: ast.Or, ast.Or: ast.And}


def collect_mutants(source: str, max_mutants: int):
    tree = ast.parse(source)
    mutants = []

    def add(desc, lineno, mutated_tree):
        if len(mutants) >= max_mutants:
            return
        ast.fix_missing_locations(mutated_tree)
        code = ast.unparse(mutated_tree)
        if code != source:
            mutants.append({"id": f"M{len(mutants)+1:03d}", "line": lineno, "desc": desc, "code": code})

    nodes = list(ast.walk(tree))
    for idx, node in enumerate(nodes):
        if len(mutants) >= max_mutants:
            break
        line = getattr(node, "lineno", 0)
        if isinstance(node, ast.Compare) and len(node.ops) == 1 and type(node.ops[0]) in CMP_FLIPS:
            new_op = CMP_FLIPS[type(node.ops[0])]()
            t2 = copy.deepcopy(tree)
            target = list(ast.walk(t2))[idx]
            target.ops = [new_op]
            add(f"flip compare {type(node.ops[0]).__name__}->{type(new_op).__name__}", line, t2)
        elif isinstance(node, ast.BoolOp) and type(node.op) in BOOL_FLIPS:
            new_op = BOOL_FLIPS[type(node.op)]()
            t2 = copy.deepcopy(tree)
            list(ast.walk(t2))[idx].op = new_op
            add(f"flip bool {type(node.op).__name__}->{type(new_op).__name__}", line, t2)
        elif isinstance(node, ast.BinOp) and type(node.op) in BIN_FLIPS:
            new_op = BIN_FLIPS[type(node.op)]()
            t2 = copy.deepcopy(tree)
            list(ast.walk(t2))[idx].op = new_op
            add(f"flip binop {type(node.op).__name__}->{type(new_op).__name__}", line, t2)
        elif isinstance(node, ast.Constant) and isinstance(node.value, bool):
            t2 = copy.deepcopy(tree)
            list(ast.walk(t2))[idx].value = not node.value
            add(f"flip bool const {node.value}->{not node.value}", line, t2)
        elif isinstance(node, ast.Constant) and isinstance(node.value, int) and not isinstance(node.value, bool):
            t2 = copy.deepcopy(tree)
            list(ast.walk(t2))[idx].value = node.value + 1
            add(f"shift int {node.value}->{node.value + 1}", line, t2)
        elif isinstance(node, ast.If):
            t2 = copy.deepcopy(tree)
            t_node = list(ast.walk(t2))[idx]
            t_node.test = ast.UnaryOp(op=ast.Not(), operand=t_node.test)
            add("negate if condition", line, t2)
        elif isinstance(node, ast.Return) and node.value is not None:
            t2 = copy.deepcopy(tree)
            list(ast.walk(t2))[idx].value = ast.Constant(value=None)
            add("return None", line, t2)
    return mutants


def run_suite(cwd: Path, runner: str, test_target: str, timeout: int):
    if runner == "pytest":
        cmd = [sys.executable, "-m", "pytest", "-v", "--tb=no", "--no-header", "-o", "addopts=", test_target]
    else:
        cmd = [sys.executable, "-m", "unittest", "-v", test_target]
    try:
        res = subprocess.run(cmd, cwd=cwd, text=True, capture_output=True, timeout=timeout)
    except subprocess.TimeoutExpired:
        return [], {"__TIMEOUT__"}, True
    out = res.stdout + "\n" + res.stderr
    passed, failed = set(), set()
    if runner == "pytest":
        for line in out.splitlines():
            m = re.match(r"^(\S+::\S+)\s+(PASSED|FAILED|ERROR)\b", line.strip())
            if m:
                (passed if m.group(2) == "PASSED" else failed).add(m.group(1))
    else:
        for line in out.splitlines():
            m = re.match(r"^(\S+\s+\([^)]+\))\s+\.\.\.\s+(ok|FAIL|ERROR)", line.strip())
            if m:
                (passed if m.group(2) == "ok" else failed).add(m.group(1))
    return sorted(passed | failed), failed, False


def greedy_hitting_set(test_to_mutants: dict):
    uncovered = set().union(*test_to_mutants.values()) if test_to_mutants else set()
    chosen = []
    while uncovered:
        best_test = max(
            test_to_mutants.keys(),
            key=lambda t: (len(test_to_mutants[t] & uncovered), t),
        )
        gain = test_to_mutants[best_test] & uncovered
        if not gain:
            break
        chosen.append({"test": best_test, "new_kills": len(gain), "total_kills": len(test_to_mutants[best_test])})
        uncovered -= gain
    return chosen


def analyze(repo: Path, target_rel: str, test_target: str, runner: str, max_mutants: int, timeout: int):
    target_path = repo / target_rel
    original = target_path.read_text()
    all_tests, base_fail, base_to = run_suite(repo, runner, test_target, timeout)
    if base_fail or base_to:
        raise RuntimeError(f"Baseline suite failed before mutation: {sorted(base_fail)}")
    if not all_tests:
        raise RuntimeError(f"No tests discovered for {test_target} with runner={runner}")
    mutants = collect_mutants(original, max_mutants)
    test_kills = {t: set() for t in all_tests}
    mutant_killers = {}
    surviving = []
    try:
        for mut in mutants:
            target_path.write_text(mut["code"])
            _, failed, timed_out = run_suite(repo, runner, test_target, timeout)
            if timed_out:
                mutant_killers[mut["id"]] = ["__TIMEOUT__"]
            elif failed:
                mutant_killers[mut["id"]] = sorted(failed)
                for t in failed:
                    test_kills.setdefault(t, set()).add(mut["id"])
            else:
                surviving.append({"id": mut["id"], "line": mut["line"], "desc": mut["desc"]})
    finally:
        target_path.write_text(original)
    killed_count = len(mutants) - len(surviving)
    unique_tests, dup_only_tests, zero_kill_tests = [], [], []
    for t in sorted(test_kills):
        kills = test_kills[t]
        if not kills:
            zero_kill_tests.append(t)
        elif any(len(mutant_killers.get(mid, [])) == 1 for mid in kills):
            unique_tests.append(t)
        else:
            dup_only_tests.append(t)
    hitting = greedy_hitting_set(test_kills)
    total_t = max(1, len(test_kills))
    return {
        "target_file": target_rel,
        "test_target": test_target,
        "runner": runner,
        "tests_observed": len(test_kills),
        "mutants_generated": len(mutants),
        "mutants_killed": killed_count,
        "mutation_score": killed_count / max(1, len(mutants)),
        "surviving_mutants": surviving,
        "unique_kill_tests": len(unique_tests),
        "duplicate_kill_only_tests": len(dup_only_tests),
        "zero_kill_tests": len(zero_kill_tests),
        "minimal_hitting_set_size": len(hitting),
        "prunable_without_kill_loss_fraction": (len(test_kills) - len(hitting)) / total_t,
        "minimal_hitting_set": hitting,
        "duplicate_kill_only_list": dup_only_tests[:30],
        "zero_kill_list": zero_kill_tests[:30],
    }


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--repo", required=True)
    p.add_argument("--target", required=True)
    p.add_argument("--tests", required=True)
    p.add_argument("--runner", choices=["unittest", "pytest"], default="unittest")
    p.add_argument("--max-mutants", type=int, default=40)
    p.add_argument("--timeout", type=int, default=20)
    args = p.parse_args()
    report = analyze(Path(args.repo).resolve(), args.target, args.tests, args.runner, args.max_mutants, args.timeout)
    print(json.dumps(report, indent=2))


if __name__ == "__main__":
    main()
