"""Tests for Phase 2 Test Taxonomy (experiment_tests.ml) and Mutation Subsumption."""
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

STUDIO_BIN = Path(sys.argv.pop(1)).resolve()
SUBSUMPTION = Path(__file__).resolve().parent.parent / "examples/test-pruning/subsumption.py"


def git(cwd, *args):
    env = {
        **os.environ,
        "GIT_AUTHOR_NAME": "Test",
        "GIT_AUTHOR_EMAIL": "test@example.com",
        "GIT_COMMITTER_NAME": "Test",
        "GIT_COMMITTER_EMAIL": "test@example.com",
    }
    subprocess.run(["git", *args], cwd=cwd, env=env, check=True,
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


class PruningWorkbenchTest(unittest.TestCase):
    def test_static_taxonomy_detects_redundant_and_high_value_classes(self):
        with tempfile.TemporaryDirectory(prefix="bb-test-tax-") as tmp:
            root = Path(tmp)
            git(root, "init")
            (root / "app.py").write_text("def parse(x):\n    if x < 0:\n        raise ValueError('neg')\n    return x * 2\n")
            (root / "test_app.py").write_text(
                "import unittest\nfrom unittest.mock import MagicMock\nfrom app import parse\n\n"
                "def test_wiring_mock():\n    m = MagicMock()\n    m.call()\n    m.call.assert_called_once()\n\n"
                "def test_shape_only():\n    assert isinstance(parse(1), int)\n\n"
                "def test_echo_trivial():\n    assert parse(1) == 2\n\n"
                "def test_assertionless():\n    parse(2)\n\n"
                "def test_error_path():\n    try:\n        parse(-1)\n    except ValueError:\n        assert True\n\n"
                "def test_roundtrip_property():\n    # invariant check\n    for v in range(5):\n        assert parse(v) // 2 == v\n"
            )
            git(root, "add", ".")
            git(root, "commit", "-m", "initial")
            res = subprocess.run([str(STUDIO_BIN), "--analyze", str(root)],
                                 check=True, text=True, capture_output=True)
            tax = json.loads(res.stdout)["test_taxonomy"]
            self.assertEqual(tax["test_files_scanned"], 1)
            self.assertEqual(tax["test_cases_scanned"], 6)
            self.assertEqual(tax["classes"]["wiring_mock"], 1)
            self.assertEqual(tax["classes"]["shape_only"], 1)
            self.assertEqual(tax["classes"]["echo_trivial"], 1)
            self.assertEqual(tax["classes"]["assertionless"], 1)
            self.assertGreaterEqual(tax["missing_guard_coverage"]["error_path_cases"], 1)
            self.assertGreaterEqual(tax["missing_guard_coverage"]["relation_property_cases"], 1)

    def test_mutation_subsumption_finds_minimal_hitting_set(self):
        with tempfile.TemporaryDirectory(prefix="bb-subsumption-") as tmp:
            root = Path(tmp)
            (root / "calc.py").write_text(
                "def clamp(x, lo, hi):\n"
                "    if x < lo:\n"
                "        return lo\n"
                "    if x > hi:\n"
                "        return hi\n"
                "    return x\n"
            )
            (root / "test_calc.py").write_text(
                "import unittest\nfrom calc import clamp\n\n"
                "class CalcTest(unittest.TestCase):\n"
                "    def test_all_bounds(self):\n"
                "        self.assertEqual(clamp(-1, 0, 10), 0)\n"
                "        self.assertEqual(clamp(0, 0, 10), 0)\n"
                "        self.assertEqual(clamp(5, 0, 10), 5)\n"
                "        self.assertEqual(clamp(10, 0, 10), 10)\n"
                "        self.assertEqual(clamp(15, 0, 10), 10)\n"
                "    def test_duplicate_low(self):\n"
                "        self.assertEqual(clamp(-5, 0, 10), 0)\n"
                "    def test_duplicate_high(self):\n"
                "        self.assertEqual(clamp(99, 0, 10), 10)\n"
                "    def test_zero_kill_shape(self):\n"
                "        self.assertTrue(callable(clamp))\n"
            )
            res = subprocess.run(
                [sys.executable, str(SUBSUMPTION), "--repo", str(root),
                 "--target", "calc.py", "--tests", "test_calc.py", "--runner", "unittest",
                 "--max-mutants", "20"],
                check=True, text=True, capture_output=True,
            )
            data = json.loads(res.stdout)
            self.assertEqual(data["tests_observed"], 4)
            self.assertGreater(data["mutants_killed"], 0)
            self.assertEqual(data["minimal_hitting_set_size"], 1)
            self.assertEqual(data["zero_kill_tests"], 1)
            self.assertEqual(data["duplicate_kill_only_tests"], 2)
            self.assertAlmostEqual(data["prunable_without_kill_loss_fraction"], 0.75)


if __name__ == "__main__":
    unittest.main()
