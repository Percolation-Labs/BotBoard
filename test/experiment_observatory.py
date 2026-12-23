"""Synthetic fixture tests for the Surface Engineering Observatory (H1-H9)."""
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

STUDIO_BIN = Path(sys.argv.pop(1)).resolve()


def git(cwd, *args, timestamp=None):
    env = {
        **os.environ,
        "GIT_AUTHOR_NAME": "Test",
        "GIT_AUTHOR_EMAIL": "test@example.com",
        "GIT_COMMITTER_NAME": "Test",
        "GIT_COMMITTER_EMAIL": "test@example.com",
    }
    if timestamp is not None:
        iso = f"2026-01-{1 + (timestamp // 86400):02d}T{(timestamp % 86400) // 3600:02d}:00:00Z"
        env["GIT_AUTHOR_DATE"] = iso
        env["GIT_COMMITTER_DATE"] = iso
    subprocess.run(["git", *args], cwd=cwd, env=env, check=True,
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def write_commit(root, files, message, timestamp):
    for rel, content in files.items():
        path = root / rel
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(content)
    git(root, "add", ".")
    git(root, "commit", "-m", message, timestamp=timestamp)


def analyze(root):
    res = subprocess.run([str(STUDIO_BIN), "--analyze", str(root)],
                         check=True, text=True, capture_output=True)
    return json.loads(res.stdout)


class ObservatoryTest(unittest.TestCase):
    def test_clean_disjoint_surfaces(self):
        with tempfile.TemporaryDirectory(prefix="bb-obs-clean-") as tmp:
            root = Path(tmp)
            git(root, "init")
            t = 0
            write_commit(root, {
                ".botboard/project.json": json.dumps({
                    "modules": {
                        "alpha": ["alpha/a1.py", "alpha/a2.py"],
                        "beta": ["beta/b1.py", "beta/b2.py"],
                        "gamma": ["gamma/c1.py", "gamma/c2.py"],
                    }
                }),
                "alpha/a1.py": "def f1():\n    return 1\n",
                "alpha/a2.py": "from alpha.a1 import f1\ndef f2():\n    return f1()\n",
                "beta/b1.py": "def g1():\n    return 2\n",
                "beta/b2.py": "from beta.b1 import g1\ndef g2():\n    return g1()\n",
                "gamma/c1.py": "def h1():\n    return 3\n",
                "gamma/c2.py": "from gamma.c1 import h1\ndef h2():\n    return h1()\n",
            }, "init clean surfaces", t)
            for i in range(1, 13):
                t += 3600
                mod = ["alpha", "beta", "gamma"][i % 3]
                f = f"{mod}/{mod[0]}1.py"
                write_commit(root, {f: f"def v{i}():\n    return {i}\n"}, f"update {mod} {i}", t)
            report = analyze(root)
            self.assertEqual(report["boundary_basis"], "BotBoard declared module map")
            self.assertEqual(report["structure"]["cap_300_compliance_fraction"], 1.0)
            self.assertEqual(report["promise_seams"]["unimported_candidate_seams"], 0)
            w2 = next(r for r in report["concurrency"]["widths"] if r["width"] == 2)
            self.assertGreaterEqual(w2["optimistic_edge_safe_fraction"], 0.7)

    def test_hidden_promise_seam_bottleneck_and_oversized_rework(self):
        with tempfile.TemporaryDirectory(prefix="bb-obs-seam-") as tmp:
            root = Path(tmp)
            git(root, "init")
            t = 0
            big_lines = [f"x_{k} = {k}" for k in range(340)]
            write_commit(root, {
                ".botboard/project.json": json.dumps({
                    "modules": {
                        "wire": ["wire/encode.py", "wire/schema.ts"],
                        "store": ["store/decode.py", "store/big.py"],
                    }
                }),
                "wire/encode.py": "FMT = 'v1'\n",
                "wire/schema.ts": "export type Frame = { v: number }\n",
                "store/decode.py": "EXPECT = 'v1'\n",
                "store/big.py": "\n".join(big_lines) + "\n",
            }, "init leaking repo", t)
            for i in range(2, 8):
                t += 3600
                write_commit(root, {
                    "wire/encode.py": f"FMT = 'v{i}'\n",
                    "store/decode.py": f"EXPECT = 'v{i}'\n",
                }, f"bump wire format v{i}", t)
            t += 3600
            write_commit(root, {
                "wire/schema.ts": "export type Frame = { v: number; tag: string }\n",
                "wire/encode.py": "FMT = 'v7'\n",
                "store/decode.py": "EXPECT = 'v7'\n",
                "store/big.py": "\n".join(["x_0 = 999"] + big_lines[1:]) + "\n",
            }, "change schema interface", t)
            t += 3600
            write_commit(root, {
                "store/big.py": "\n".join(["x_0 = 1000"] + big_lines[1:]) + "\n",
            }, "fix oversized big file", t)
            report = analyze(root)
            self.assertEqual(report["structure"]["oversized_file_count"], 1)
            self.assertLess(report["structure"]["cap_300_compliance_fraction"], 1.0)
            self.assertGreaterEqual(report["promise_seams"]["unimported_candidate_seams"], 1)
            seams = {(s["left"], s["right"]) for s in report["promise_seams"]["top_seams"]}
            self.assertTrue(
                ("store/decode.py", "wire/encode.py") in seams
                or ("wire/encode.py", "store/decode.py") in seams,
                f"Expected hidden seam not found in {seams}",
            )
            self.assertGreater(report["interfaces"]["interface_fanout_multiplier"], 1.0)
            self.assertGreater(report["hunk_rework"]["oversized_file_rework_rate"], 0.0)
            self.assertGreaterEqual(report["antifragility"]["repair_commits_observed"], 1)


if __name__ == "__main__":
    unittest.main()
