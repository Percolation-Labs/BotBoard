"""Synthetic fixture tests for the Surface Engineering Observatory (H1-H9)."""
import json
import os
from pathlib import Path
import socket
import subprocess
import sys
import tempfile
import time
import urllib.request
import unittest

STUDIO_BIN = Path(sys.argv.pop(1)).resolve()
STUDIO_DIST = STUDIO_BIN.parents[3] / "dist"
BB_BIN = STUDIO_BIN.parents[5] / "_build/default/bin/main.exe"


def free_port():
    with socket.socket() as sock:
        sock.bind(("127.0.0.1", 0))
        return sock.getsockname()[1]


def mcp_call(port, token, method, params=None, req_id=1):
    body = json.dumps({"jsonrpc": "2.0", "id": req_id, "method": method, "params": params or {}}).encode()
    req = urllib.request.Request(
        f"http://127.0.0.1:{port}/mcp",
        data=body,
        headers={"Content-Type": "application/json", "Authorization": f"Bearer {token}"},
        method="POST",
    )
    with urllib.request.urlopen(req, timeout=15) as resp:
        return json.loads(resp.read().decode())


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
            self.assertNotIn("recommendations", report)

    def test_mcp_extension_analyze_and_simulate_map(self):
        with tempfile.TemporaryDirectory(prefix="bb-obs-mcp-") as tmp:
            root = Path(tmp)
            git(root, "init")
            t = 0
            write_commit(root, {
                "a/one.py": "def one():\n    return 1\n",
                "b/two.py": "def two():\n    return 2\n",
            }, "init two dirs", t)
            for i in range(2, 6):
                t += 3600
                write_commit(root, {"a/one.py": f"def one():\n    return {i}\n"}, f"edit a {i}", t)
                t += 3600
                write_commit(root, {"b/two.py": f"def two():\n    return {i + 10}\n"}, f"edit b {i}", t)
            subprocess.run([str(BB_BIN), "init", "demo"], cwd=root, check=True, stdout=subprocess.DEVNULL)
            before_map = (root / ".botboard/project.json").read_text()

            port = free_port()
            proc = subprocess.Popen(
                [str(STUDIO_BIN), "--root", str(root), "--port", str(port), "--assets", str(STUDIO_DIST)],
                cwd=root,
                env={**os.environ, "BB_BIN": str(BB_BIN)},
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
            )
            try:
                token_path = root / ".studio-token"
                for _ in range(100):
                    if proc.poll() is not None:
                        self.fail("Studio exited before ready")
                    if token_path.exists():
                        try:
                            urllib.request.urlopen(f"http://127.0.0.1:{port}/v1/views/local", timeout=1).read()
                            break
                        except OSError:
                            pass
                    time.sleep(0.1)
                else:
                    self.fail("Studio did not become ready")
                token = token_path.read_text().strip()

                tools = mcp_call(port, token, "tools/list")["result"]["tools"]
                names = {t["name"] for t in tools}
                self.assertIn("analyze_surfaces", names)
                self.assertIn("simulate_surface_map", names)

                an = mcp_call(port, token, "tools/call", {"name": "analyze_surfaces", "arguments": {}}, req_id=2)
                self.assertFalse(an["result"].get("isError", False), an)
                an_json = json.loads(an["result"]["content"][0]["text"])
                self.assertEqual(an_json["source_files"], 2)
                self.assertNotIn("recommendations", an_json)

                sim = mcp_call(
                    port, token, "tools/call",
                    {
                        "name": "simulate_surface_map",
                        "arguments": {"modules": {"surf-a": ["a/one.py"], "surf-b": ["b/two.py"]}},
                    },
                    req_id=3,
                )
                self.assertFalse(sim["result"].get("isError", False), sim)
                sim_json = json.loads(sim["result"]["content"][0]["text"])
                self.assertIn("Counterfactual", sim_json["boundary_basis"])
                self.assertEqual(sorted(sim_json["packages"]), ["surf-a", "surf-b"])
                self.assertEqual(before_map, (root / ".botboard/project.json").read_text())

                bad = mcp_call(
                    port, token, "tools/call",
                    {"name": "simulate_surface_map", "arguments": {"modules": {"empty": ["no/such.py"]}}},
                    req_id=4,
                )
                self.assertTrue(bad["result"].get("isError", False), bad)

                # OBSERVATORY-REV-1: leading-dash --output=<file> option injection must NEVER overwrite files!
                victim = root / "must_not_be_overwritten.txt"
                victim.write_text("INTACT\n")
                for tool_name, extra in [
                    ("analyze_surfaces", {}),
                    ("simulate_surface_map", {"modules": {"surf-a": ["a/one.py"]}}),
                ]:
                    inj = mcp_call(
                        port, token, "tools/call",
                        {"name": tool_name, "arguments": {**extra, "revision": f"--output={victim}"}},
                        req_id=5,
                    )
                    self.assertTrue(inj["result"].get("isError", False), inj)
                    self.assertEqual("INTACT\n", victim.read_text(),
                                     f"{tool_name} overwrote file via --output option injection!")
            finally:
                if proc.poll() is None:
                    proc.terminate()
                    proc.wait(timeout=10)

    def test_symlink_manifest_ignored_and_deleted_file_hunks_not_misattributed(self):
        with tempfile.TemporaryDirectory(prefix="bb-obs-sec-") as tmp:
            root = Path(tmp)
            git(root, "init")
            t = 0
            write_commit(root, {
                "a/keep.py": "def k():\n    return 1\n",
                "b/delete_me.py": "def d():\n    return 1\n    # line 3\n",
            }, "seed two files", t)
            t += 3600
            (root / "a/keep.py").write_text("def k():\n    return 2\n")
            (root / "b/delete_me.py").unlink()
            git(root, "add", "-A")
            env = {**os.environ, "GIT_AUTHOR_DATE": f"{1_700_000_000 + t} +0000",
                   "GIT_COMMITTER_DATE": f"{1_700_000_000 + t} +0000"}
            subprocess.run(["git", "commit", "-qm", "edit a and delete b"], cwd=root, env=env, check=True)
            t += 3600
            write_commit(root, {"a/keep.py": "def k():\n    return 3\n"}, "edit a again", t)
            # Symlink .botboard/project.json pointing outside repo must be ignored (not followed!)
            secret_map = Path(tmp).parent / f"outside-map-{os.getpid()}.json"
            secret_map.write_text(json.dumps({"modules": {"leaked": ["a/keep.py"]}}))
            try:
                (root / ".botboard").mkdir()
                (root / ".botboard/project.json").symlink_to(secret_map)
                res = subprocess.run([str(STUDIO_BIN), "--analyze", str(root)],
                                     capture_output=True, text=True, check=True)
                report = json.loads(res.stdout)
                self.assertNotIn("leaked", report.get("packages", []))
                # Commit 2 had 1 hunk in a/keep.py (delete_me.py deletion must NOT add a 2nd hunk to a/keep.py!)
                # Total hunks evaluated across commits 1..2 (excluding last commit): commit 1 (2 hunks) + commit 2 (1 hunk) = 3
                self.assertLessEqual(report["hunk_rework"]["hunks_evaluated"], 3)
            finally:
                secret_map.unlink(missing_ok=True)


if __name__ == "__main__":
    unittest.main()
