"""Installed clean-install E2E acceptance + cross-surface parity checks.

Exercises the real user entrypoint (`bb init`, `bb studio`, Studio HTTP + MCP,
SHARED-TREE-1, PURGE-1, CI-BREAK-1, mixed-case project IDs, spaces in paths,
BB_BIN card creation with `bb` stripped from PATH, and help/display parity).
"""
import json
import os
from pathlib import Path
import signal
import socket
import subprocess
import sys
import tempfile
import time
import unittest
import urllib.request

BB = Path(sys.argv.pop(1)).resolve()


def free_port():
    with socket.socket() as sock:
        sock.bind(("127.0.0.1", 0))
        return sock.getsockname()[1]


def run(cmd, cwd, expect=0, env=None, timeout=30):
    res = subprocess.run(cmd, cwd=cwd, env=env, text=True, capture_output=True, timeout=timeout)
    if res.returncode != expect:
        raise AssertionError(
            f"Command {cmd} in {cwd} exited {res.returncode} (expected {expect})\n"
            f"STDOUT:\n{res.stdout}\nSTDERR:\n{res.stderr}"
        )
    return res


def git(cwd, *args):
    env = {
        **os.environ,
        "GIT_AUTHOR_NAME": "Test User",
        "GIT_AUTHOR_EMAIL": "test@example.com",
        "GIT_COMMITTER_NAME": "Test User",
        "GIT_COMMITTER_EMAIL": "test@example.com",
    }
    return run(["git", *args], cwd, env=env)


def bb(cwd, *args, json_out=True, expect=0, env=None):
    prefix = [str(BB), "--json"] if json_out else [str(BB), "--pretty", "--color", "never"]
    if args and args[0] == "studio":
        prefix = [str(BB)]
    res = run(prefix + list(args), cwd, expect=expect, env=env)
    return json.loads(res.stdout) if (json_out and expect == 0) else res


def wait_studio(port):
    for _ in range(100):
        try:
            with urllib.request.urlopen(f"http://127.0.0.1:{port}/v1/views/local", timeout=1) as r:
                if r.status == 200:
                    return json.loads(r.read().decode())
        except OSError:
            time.sleep(0.1)
    raise AssertionError(f"Studio on port {port} did not become ready")


def mcp_call(port, token, method, params=None, req_id=1):
    payload = {"jsonrpc": "2.0", "id": req_id, "method": method}
    if params is not None:
        payload["params"] = params
    req = urllib.request.Request(
        f"http://127.0.0.1:{port}/mcp",
        data=json.dumps(payload).encode(),
        headers={"Content-Type": "application/json", "Authorization": f"Bearer {token}"},
        method="POST",
    )
    with urllib.request.urlopen(req, timeout=20) as r:
        return json.loads(r.read().decode())


def stop_studio(root):
    res = subprocess.run(["pgrep", "-f", str(Path(root).resolve())], text=True, capture_output=True)
    for line in res.stdout.splitlines():
        if line.strip().isdigit():
            try:
                os.kill(int(line.strip()), signal.SIGTERM)
            except ProcessLookupError:
                pass
    for _ in range(30):
        chk = subprocess.run(["pgrep", "-f", str(Path(root).resolve())], text=True, capture_output=True)
        if chk.returncode != 0 or not chk.stdout.strip():
            return
        time.sleep(0.1)


class CleanInstallE2E(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(prefix="bb-clean-e2e-")
        self.addCleanup(self.tmp.cleanup)
        self.work = Path(self.tmp.name)

    def test_fresh_project_full_lifecycle_and_parity(self):
        root = self.work / "fresh-proj"
        root.mkdir()
        self.addCleanup(stop_studio, root)

        init_res = bb(root, "init")
        self.assertEqual("fresh-proj", init_res["project"])
        self.assertIn("SHARED-TREE-1", (root / ".botboard/bundle/agreement.md").read_text())

        # Cross-surface CLI help parity
        ci_help = bb(root, "ci", "--help", json_out=False).stdout
        for kind in (
            "rebase_conflict", "post_rebase_fail", "main_broken",
            "flaky_check", "purge_blocked", "boundary_escape", "promise_breach",
        ):
            self.assertIn(kind, ci_help)
        guard_help = bb(root, "guard", "--help", json_out=False).stdout
        self.assertIn("SHARED-TREE-1", guard_help)
        self.assertNotIn("your active attempt", guard_help)

        # Launch Studio before first map commit under captured pipes
        port = free_port()
        launched = bb(root, "studio", "--port", str(port), "--no-open", json_out=False)
        self.assertIn(f":{port}/", launched.stdout)
        wait_studio(port)
        token = (root / ".studio-token").read_text().strip()
        tools = mcp_call(port, token, "tools/list")["result"]["tools"]
        names = {t["name"] for t in tools}
        self.assertIn("analyze_surfaces", names)
        self.assertIn("simulate_surface_map", names)
        stop_studio(root)

        # Runtime files must remain git-ignored after init + studio
        status = git(root, "status", "--porcelain").stdout
        self.assertNotIn(".studio-log", status)
        self.assertNotIn(".studio-token", status)

        # Commit scaffold, map two surfaces, run PLAN-1 + SHARED-TREE-1 + check run + CI break + purge
        git(root, "add", ".")
        git(root, "commit", "-m", "init scaffold")
        bb(root, "agent", "register", "fresh-proj", "alice", "Alice", "--model", "opus")
        bb(root, "agent", "register", "fresh-proj", "bob", "Bob", "--model", "sonnet")

        (root / "core").mkdir()
        (root / "api").mkdir()
        (root / "core/math.py").write_text("def add(a, b):\n    return a + b\n")
        (root / "api/handler.py").write_text("from core.math import add\ndef h(x):\n    return add(x, 1)\n")
        (root / "obsolete.txt").write_text("bye\n")
        git(root, "add", ".")
        git(root, "commit", "-m", "seed code")

        cfg = json.loads((root / ".botboard/project.json").read_text())
        cfg["modules"]["core"] = ["core/math.py"]
        cfg["modules"]["api"] = ["api/handler.py"]
        cfg["modules"]["project"].append("obsolete.txt")
        (root / ".botboard/project.json").write_text(json.dumps(cfg, indent=2) + "\n")
        git(root, "add", ".botboard/project.json")
        git(root, "commit", "-m", "map surfaces")
        bb(root, "project", "configure")

        head = git(root, "rev-parse", "HEAD").stdout.strip()
        bb(root, "card", "create", "fresh-proj", "c-core", "Edit core", "Works", "core")
        bb(root, "card", "create", "fresh-proj", "c-api", "Edit api", "Works", "api")
        a_core = bb(root, "card", "claim", "fresh-proj", "c-core", "alice")["operation_id"]
        b_api = bb(root, "card", "claim", "fresh-proj", "c-api", "bob")["operation_id"]
        bb(root, "resource", "acquire", "fresh-proj", "c-core", "alice", a_core, "file", "core/math.py")
        bb(root, "resource", "acquire", "fresh-proj", "c-api", "bob", b_api, "file", "api/handler.py")

        # Pretty guide shows active peers; pretty guard shows collective holders
        pretty_guide = bb(root, "agent", "guide", "fresh-proj", "alice", json_out=False).stdout
        self.assertIn("Active peers", pretty_guide)
        self.assertIn("@bob", pretty_guide)
        self.assertIn("api/handler.py", pretty_guide)

        (root / "core/math.py").write_text("def add(a, b):\n    return a + b + 0\n")
        (root / "api/handler.py").write_text("from core.math import add\ndef h(x):\n    return add(x, 2)\n")
        git(root, "add", "core/math.py", "api/handler.py")
        pretty_guard = bb(root / "core", "guard", "fresh-proj", "alice", json_out=False).stdout
        self.assertIn("core/math.py", pretty_guard)
        self.assertIn("@alice", pretty_guard)
        self.assertIn("api/handler.py", pretty_guard)
        self.assertIn("@bob", pretty_guard)

        git(root, "commit", "-m", "collective commit")
        commit_sha = git(root, "rev-parse", "HEAD").stdout.strip()
        chk = bb(root, "check", "run", "fresh-proj", "c-core", "alice", a_core, "unit",
                 "--", sys.executable, "-B", "-c", "import core.math; assert core.math.add(1, 2) == 3")
        self.assertEqual("passed", chk["result"]["outcome"])
        bb(root, "card", "finish", "fresh-proj", "c-core", "alice", a_core, commit_sha)

        bb(root, "ci", "break", "fresh-proj", "promise_breach", "c-core", "alice", commit_sha, "edge gap")
        pretty_guide2 = bb(root, "agent", "guide", "fresh-proj", "alice", json_out=False).stdout
        self.assertIn("Recent CI breaks", pretty_guide2)
        self.assertIn("promise_breach", pretty_guide2)

        git(root, "rm", "obsolete.txt")
        git(root, "commit", "-m", "remove obsolete")
        cfg = json.loads((root / ".botboard/project.json").read_text())
        cfg["modules"]["project"].remove("obsolete.txt")
        (root / ".botboard/project.json").write_text(json.dumps(cfg, indent=2) + "\n")
        bb(root, "project", "configure", "--purge")

    def test_mixed_case_repo_with_spaces_and_bb_not_on_path(self):
        root = self.work / "My_App 2026"
        root.mkdir()
        self.addCleanup(stop_studio, root)
        git(root, "init")
        (root / "billing").mkdir()
        (root / "auth").mkdir()
        for i in range(1, 5):
            (root / "billing/inv.py").write_text(f"V = {i}\n")
            (root / "auth/tok.py").write_text(f"V = {i}\n")
            git(root, "add", ".")
            git(root, "commit", "-m", f"v{i}")

        init_res = bb(root, "init")
        self.assertEqual("My_App-2026", init_res["project"])
        git(root, "add", ".")
        git(root, "commit", "-m", "commit scaffold")

        # Strip BB's directory from PATH to prove Studio honors BB_BIN for card creation!
        stripped_path = os.pathsep.join(
            p for p in os.environ.get("PATH", "").split(os.pathsep)
            if p and Path(p).resolve() != BB.parent
        )
        env = {**os.environ, "PATH": stripped_path}

        port = free_port()
        bb(root, "studio", "--port", str(port), "--no-open", json_out=False, env=env)
        view = wait_studio(port)
        self.assertEqual("My_App-2026", view["project"])
        token = (root / ".studio-token").read_text().strip()

        # Create a card through Studio HTTP when `bb` is NOT on PATH!
        create_req = urllib.request.Request(
            f"http://127.0.0.1:{port}/v1/views/local/create_card",
            data=json.dumps({
                "revision": view["revision"],
                "requestId": "req-bb-bin-1",
                "card": {
                    "id": "card-one",
                    "title": "Created via Studio without PATH bb",
                    "acceptance": "Appears on board",
                    "modules": ["project"],
                },
            }).encode(),
            headers={
                "Content-Type": "application/json",
                "Authorization": f"Bearer {token}",
            },
            method="POST",
        )
        with urllib.request.urlopen(create_req, timeout=15) as r:
            self.assertEqual(200, r.status)
        cards = bb(root, "card", "list", "My_App-2026")["cards"]
        self.assertTrue(any(c["card"]["id"] == "card-one" for c in cards))

        # MCP Observatory simulation works on repo with spaces
        sim = mcp_call(
            port, token, "tools/call",
            {
                "name": "simulate_surface_map",
                "arguments": {
                    "modules": {"billing": ["billing/inv.py"], "auth": ["auth/tok.py"]},
                },
            },
            req_id=2,
        )
        self.assertFalse(sim["result"].get("isError", False), sim)

    def test_studio_edge_checks_execute_and_report_pass_and_fail(self):
        """STUDIO-EDGE-CHECK-1: Studio runs declared edge checks against committed source."""
        root = self.work / "edge-checks"
        root.mkdir()
        self.addCleanup(stop_studio, root)

        bb(root, "init")
        (root / "core").mkdir()
        (root / "api").mkdir()
        (root / "core/math.py").write_text("def add(a, b):\n    return a + b\n")
        (root / "api/handler.py").write_text("from core.math import add\ndef handle(x):\n    return add(x, 1)\n")

        cfg = json.loads((root / ".botboard/project.json").read_text())
        cfg["modules"]["core"] = ["core/math.py"]
        cfg["modules"]["api"] = ["api/handler.py"]
        cfg["modules"]["project"].append(".botboard/studio.json")
        (root / ".botboard/project.json").write_text(json.dumps(cfg, indent=2) + "\n")

        studio_map = {
            "format": 1,
            "checks": {
                "api-core-ok": {
                    "argv": [
                        sys.executable, "-B", "-c",
                        "from api.handler import handle; assert handle(2) == 3; print('edge-pass-sentinel')",
                    ],
                    "clock": "push",
                    "kind": "contract",
                    "summary": "Fast API -> Core contract check",
                },
                "api-ui-slow": {
                    "argv": [
                        sys.executable, "-B", "-c",
                        "print('edge-ui-slow-sentinel')",
                    ],
                    "clock": "full",
                    "auto": False,
                    "kind": "ui",
                    "summary": "Slower UI surface flow",
                },
                "api-core-fail": {
                    "argv": [
                        sys.executable, "-B", "-c",
                        "import sys; sys.stderr.write('edge-fail-sentinel\\n'); sys.exit(3)",
                    ],
                    "clock": "full",
                    "auto": False,
                    "kind": "integration",
                },
            },
            "nodes": [
                {"id": "api", "name": "API", "summary": "HTTP boundary"},
                {"id": "core", "name": "Core", "summary": "Domain math"},
            ],
            "edges": [
                {
                    "id": "api-uses-core",
                    "from": "api",
                    "to": "core",
                    "name": "API -> Core",
                    "summary": "Verified boundary call",
                    "kind": "sync",
                    "checks": ["api-core-ok", "api-ui-slow"],
                },
                {
                    "id": "api-broken-edge",
                    "from": "api",
                    "to": "core",
                    "name": "Broken edge",
                    "summary": "Expected failure",
                    "kind": "async",
                    "checks": ["api-core-fail"],
                },
            ],
        }
        (root / ".botboard/studio.json").write_text(json.dumps(studio_map, indent=2) + "\n")
        bb(root, "project", "configure")
        git(root, "add", ".")
        git(root, "commit", "-m", "map with edge checks")

        # Dirty the worktree after commit to confirm archive isolation
        (root / "core/math.py").write_text("def add(a, b):\n    return 999\n")

        port = free_port()
        bb(root, "studio", "--port", str(port), "--no-open", json_out=False)
        wait_studio(port)
        token = (root / ".studio-token").read_text().strip()

        def post_view(action, payload):
            req = urllib.request.Request(
                f"http://127.0.0.1:{port}/v1/views/local/{action}",
                data=json.dumps(payload).encode(),
                headers={
                    "Content-Type": "application/json",
                    "Authorization": f"Bearer {token}",
                },
                method="POST",
            )
            with urllib.request.urlopen(req, timeout=15) as r:
                self.assertEqual(200, r.status)
                return json.loads(r.read().decode())

        def run_selection(target_id, req_id, query="", wait_check=None):
            cur = wait_studio(port)
            shown = post_view("show", {
                "revision": cur["revision"],
                "requestId": f"{req_id}-show",
                "target": target_id,
                "query": "",
            })
            post_view("run_here", {
                "revision": shown["revision"],
                "requestId": req_id,
                "target": target_id,
                "query": query,
            })
            for _ in range(100):
                snap = wait_studio(port)
                checks = {c["name"]: c for c in snap.get("checks", [])}
                if wait_check:
                    if checks[wait_check]["status"] not in ("unknown", "running"):
                        return snap, checks
                else:
                    item = next(i for i in snap["items"] if i["id"] == target_id)
                    if item["status"] not in ("unknown", "running"):
                        return snap, checks
                time.sleep(0.1)
            self.fail(f"Check run on {target_id} ({query!r}) did not finish")

        # 1. Default run_here on a layered edge runs ONLY the automatic push layer
        snap1, checks1 = run_selection("api-uses-core", "edge-auto-1", query="", wait_check="api-core-ok")
        edge1 = next(i for i in snap1["items"] if i["id"] == "api-uses-core")
        self.assertEqual("passed", edge1["status"], edge1)
        self.assertEqual("sync", edge1.get("edgeKind"), edge1)
        self.assertEqual("passed", checks1["api-core-ok"]["status"])
        self.assertIsInstance(checks1["api-core-ok"].get("durationMs"), int)
        self.assertGreaterEqual(checks1["api-core-ok"]["durationMs"], 0)
        self.assertEqual("push", checks1["api-core-ok"]["clock"])
        self.assertTrue(checks1["api-core-ok"]["auto"])
        self.assertEqual("contract", checks1["api-core-ok"]["kind"])
        self.assertIn("edge-pass-sentinel", checks1["api-core-ok"]["detail"])
        # Slow manual UI check must NOT have run automatically
        self.assertEqual("unknown", checks1["api-ui-slow"]["status"])
        self.assertEqual("full", checks1["api-ui-slow"]["clock"])
        self.assertFalse(checks1["api-ui-slow"]["auto"])
        self.assertEqual("ui", checks1["api-ui-slow"]["kind"])

        # 2. Explicit run of the slower manual UI check succeeds on demand
        snap2, checks2 = run_selection("api-uses-core", "edge-ui-1", query="api-ui-slow", wait_check="api-ui-slow")
        self.assertEqual("passed", checks2["api-ui-slow"]["status"])
        self.assertIn("edge-ui-slow-sentinel", checks2["api-ui-slow"]["detail"])

        # 3. Exercising node boundaries runs only auto checks across incident edges
        snap3, checks3 = run_selection("api", "node-boundaries-1", query="boundaries", wait_check="api-core-ok")
        self.assertEqual("passed", checks3["api-core-ok"]["status"])
        self.assertEqual("unknown", checks3["api-core-fail"]["status"])

        # 4. Manual-only failing edge still runs on demand and reports stderr + edgeKind
        snap4, checks4 = run_selection("api-broken-edge", "edge-fail-1", query="", wait_check="api-core-fail")
        failed_edge = next(i for i in snap4["items"] if i["id"] == "api-broken-edge")
        self.assertEqual("failed", failed_edge["status"], failed_edge)
        self.assertEqual("async", failed_edge.get("edgeKind"), failed_edge)
        self.assertIn("edge-fail-sentinel", checks4["api-core-fail"]["detail"])

        # 5. Flow arrangement & deeper conversational drafting via MCP
        arr = mcp_call(port, token, "tools/call", {
            "name": "arrange",
            "arguments": {"revision": wait_studio(port)["revision"], "target": "flow"},
        }, req_id=9)
        self.assertFalse(arr["result"].get("isError", False), arr)
        self.assertEqual("flow", wait_studio(port)["arrangement"])

        dn = mcp_call(port, token, "tools/call", {
            "name": "draft_node",
            "arguments": {"revision": wait_studio(port)["revision"], "target": "reconciler", "query": "Async reconciler"},
        }, req_id=10)
        self.assertFalse(dn["result"].get("isError", False), dn)
        dn_nested = mcp_call(port, token, "tools/call", {
            "name": "draft_node",
            "arguments": {"revision": wait_studio(port)["revision"], "target": "reconciler/worker", "query": "Nested worker"},
        }, req_id=101)
        self.assertFalse(dn_nested["result"].get("isError", False), dn_nested)
        nested = next(i for i in wait_studio(port)["items"] if i["id"] == "draft/reconciler/worker")
        self.assertEqual("draft/reconciler", nested["parent"])

        de = mcp_call(port, token, "tools/call", {
            "name": "draft_edge",
            "arguments": {"revision": wait_studio(port)["revision"], "target": "draft/reconciler/worker", "query": "core::async"},
        }, req_id=102)
        self.assertFalse(de["result"].get("isError", False), de)
        draft_edge = next(i for i in wait_studio(port)["items"] if i["id"] == "draft/draft/reconciler/worker:core")
        self.assertEqual("async", draft_edge.get("edgeKind"), draft_edge)

        dc = mcp_call(port, token, "tools/call", {
            "name": "draft_check",
            "arguments": {
                "revision": wait_studio(port)["revision"],
                "target": draft_edge["id"],
                "query": "outbox-contract",
            },
        }, req_id=103)
        self.assertFalse(dc["result"].get("isError", False), dc)
        draft_edge = next(i for i in wait_studio(port)["items"] if i["id"] == draft_edge["id"])
        self.assertIn("outbox-contract", draft_edge.get("checks", []))
        self.assertIn("Planned checks", draft_edge["detail"])

        show_rec = mcp_call(port, token, "tools/call", {
            "name": "show",
            "arguments": {"revision": wait_studio(port)["revision"], "target": "draft/reconciler"},
        }, req_id=104)
        self.assertFalse(show_rec["result"].get("isError", False), show_rec)
        dr = mcp_call(port, token, "tools/call", {
            "name": "draft_risk",
            "arguments": {
                "revision": wait_studio(port)["revision"],
                "target": "draft/reconciler",
                "query": "Duplicate reconciliation under clock skew",
            },
        }, req_id=11)
        self.assertFalse(dr["result"].get("isError", False), dr)
        draft_node = next(i for i in wait_studio(port)["items"] if i["id"] == "draft/reconciler")
        self.assertIn("Duplicate reconciliation under clock skew", draft_node.get("risks", []))
        self.assertIn("Perceived risks", draft_node["detail"])

        # 6. Per-commit local check cache persists across Studio restart & stays git-excluded
        self.assertTrue((root / ".studio-cache.json").exists())
        self.assertIn("/.studio-cache.json", (root / ".git/info/exclude").read_text())
        stop_studio(root)
        port = free_port()
        bb(root, "studio", "--port", str(port), "--no-open", json_out=False)
        restarted = wait_studio(port)
        token = (root / ".studio-token").read_text().strip()
        restarted_checks = {c["name"]: c for c in restarted.get("checks", [])}
        self.assertEqual("passed", restarted_checks["api-core-ok"]["status"])
        self.assertIsInstance(restarted_checks["api-core-ok"].get("durationMs"), int)

        # 7. enable_recording sets up studio/exercise so checks record durable board evidence
        rec = mcp_call(port, token, "tools/call", {
            "name": "enable_recording",
            "arguments": {"revision": restarted["revision"]},
        }, req_id=12)
        self.assertFalse(rec["result"].get("isError", False), rec)
        snap_rec, checks_rec = run_selection("api-uses-core", "edge-recorded-1", query="api-core-ok", wait_check="api-core-ok")
        self.assertEqual("passed", checks_rec["api-core-ok"]["status"])
        self.assertIn("recorded", checks_rec["api-core-ok"]["detail"])
        self.assertNotIn("not recorded", checks_rec["api-core-ok"]["detail"])
        board_evidence = bb(root, "board", "status")["state"]["evidence"]
        self.assertTrue(any(e.get("check") == "api-core-ok" and e.get("outcome") == "passed" for e in board_evidence), board_evidence)


if __name__ == "__main__":
    unittest.main()
