"""GUIDE-1: briefings preserve pins, filter context and never mutate state."""
import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

BB = str(Path(sys.argv.pop(1)).resolve())


class Guide(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(prefix="bb-guide-")
        self.addCleanup(self.tmp.cleanup)
        self.repo = Path(self.tmp.name)
        self.call("init", "demo")
        self.git("add", ".")
        self.git("-c", "user.name=Test", "-c", "user.email=test@localhost", "commit", "-qm", "Scaffold")
        self.call("agent", "register", "demo", "other", "Other")

    def call(self, *args, code=0):
        result = subprocess.run([BB, "--json", *args], cwd=self.repo,
                                capture_output=True, text=True)
        self.assertEqual(code, result.returncode, result.stderr)
        return json.loads(result.stdout) if code == 0 else result

    def git(self, *args):
        return subprocess.check_output(["git", *args], cwd=self.repo)

    def claim(self):
        self.call("card", "create", "demo", "work", "Small change", "Useful behavior", "project")
        return self.call("card", "claim", "demo", "work", "you")["operation_id"]

    def guide(self):
        return self.call("agent", "guide", "demo", "you")

    def test_read_only_and_unknown_identity(self):
        before = self.call("board", "status")
        refs = self.git("show-ref")
        (self.repo / "draft.txt").write_text("preserve me")
        self.git("add", "draft.txt")
        index = (self.repo / ".git/index").read_bytes()
        self.assertEqual([], self.guide()["work"])
        self.call("agent", "guide", "absent", "you", code=2)
        self.call("agent", "guide", "demo", "absent", code=2)
        self.assertEqual(before, self.call("board", "status"))
        self.assertEqual(refs, self.git("show-ref"))
        self.assertEqual(index, (self.repo / ".git/index").read_bytes())
        self.assertEqual("preserve me", (self.repo / "draft.txt").read_text())

    def test_policy_pins_scope_and_lifecycle(self):
        attempt = self.claim()
        self.call("resource", "acquire", "demo", "work", "you", attempt, "contract", "project")
        original = self.guide()["work"][0]["instructions"]["bundle"]
        policy = self.repo / ".botboard/bundle/skills/work.md"
        policy.write_text("Custom project guidance\n")
        self.call("project", "configure")
        result = self.guide()
        work = result["work"][0]
        self.assertEqual(original, work["instructions"]["bundle"])
        self.assertNotEqual(original, result["project_instructions"]["bundle"])
        self.assertIn(".botboard/project.json", work["permitted_files"])
        self.assertEqual(attempt, result["resources"][0]["attempt"])
        manifest = subprocess.check_output(work["instructions"]["read_manifest"], cwd=self.repo)
        self.assertIn("entrypoints", json.loads(manifest))
        self.call("card", "wait", "demo", "work", "you", attempt, "Needs review")
        self.assertEqual(["bb", "card", "resume", "demo", "work", "you", attempt],
                         self.guide()["work"][0]["next_command"])
        self.call("card", "resume", "demo", "work", "you", attempt)
        self.git("add", ".botboard/bundle/skills/work.md")
        self.git("-c", "user.name=Test", "-c", "user.email=test@localhost", "commit", "-qm", "Policy")
        commit = self.git("rev-parse", "HEAD").decode().strip()
        self.call("check", "record", "demo", "work", "you", attempt, commit, "unit", "passed")
        self.assertEqual(commit, self.guide()["evidence"][0]["commit"])
        self.call("card", "finish", "demo", "work", "you", attempt, commit)
        self.assertEqual([], self.guide()["work"])
        self.assertEqual([], self.guide()["resources"])

    def test_model_declaration_pins_history(self):
        guide = self.guide()
        self.assertIsNone(guide["model"])
        self.assertIn("Declare your model", guide["model_notice"])
        self.assertEqual(["--model", "<model/version>"], guide["model_command"][-2:])
        self.call("agent", "register", "demo", "you", "Worker", "--model", "opus <test>")
        attempt = self.claim()
        self.call("agent", "register", "demo", "you", "Worker", "--model", "neon")
        self.call("agent", "register", "demo", "you", "Renamed")
        self.assertEqual("neon", self.guide()["model"])
        renewed = self.call("card", "renew", "demo", "work", "you", attempt)
        self.assertEqual("opus <test>", renewed["result"]["holding"]["model"])
        commit = self.git("rev-parse", "HEAD").decode().strip()
        self.call("check", "record", "demo", "work", "you", attempt, commit, "unit", "passed")
        self.call("card", "finish", "demo", "work", "you", attempt, commit)
        state = self.call("board", "status")["state"]
        receipt = next(r for r in state["receipts"] if r["id"] == attempt)
        self.assertEqual("opus <test>", receipt["result"]["result"]["holding"]["model"])
        self.assertEqual(attempt, state["evidence"][0]["attempt"])
        target = self.repo / "board.html"
        self.call("board", "export", str(target))
        self.assertIn("opus &lt;test&gt;", target.read_text())
        self.assertIn("neon", target.read_text())
        self.call("card", "create", "demo", "next", "Next task", "Reviewed", "project")
        claimed = self.call("card", "claim", "demo", "next", "you")
        self.assertEqual("neon", claimed["result"]["holding"]["model"])

    def test_invalid_model_does_not_mutate(self):
        before = self.call("board", "status")
        for model in ["", "  ", "x" * 129, "opus\nother", "opus\x1b[31m"]:
            with self.subTest(model=model):
                result = self.call("agent", "register", "demo", "you", "Worker",
                                   "--model", model, code=2)
                self.assertIn("Model must be", result.stderr)
                self.assertEqual(before, self.call("board", "status"))

    def test_message_window_and_terminal_controls(self):
        self.call("agent", "register", "demo", "third", "Third")
        self.call("message", "send", "demo", "other", "third", "unrelated")
        for i in range(22):
            self.call("message", "send", "demo", "other", "you", f"request {i}")
        self.call("message", "send", "demo", "you", "other", "response\x1b[31m")
        result = self.guide()
        self.assertEqual(23, result["message_count"])
        self.assertEqual(20, len(result["messages"]))
        self.assertEqual("request 3", result["messages"][0]["text"])
        self.assertEqual("response\x1b[31m", result["messages"][-1]["text"])
        pretty = subprocess.check_output([BB, "--pretty", "--color", "never",
                                          "agent", "guide", "demo", "you"], cwd=self.repo)
        self.assertNotIn(b"\x1b", pretty)
        self.assertIn(b"20 of 23", pretty)
        self.assertIn(result["messages"][-1]["id"].encode(), pretty)

    def test_active_peers_and_recent_ci_breaks(self):
        self.call("card", "create", "demo", "peer-work", "Peer work", "Done", "project")
        peer_attempt = self.call("card", "claim", "demo", "peer-work", "other")["operation_id"]
        self.call("resource", "acquire", "demo", "peer-work", "other", peer_attempt, "file", "AGENTS.md")
        head = self.git("rev-parse", "HEAD").decode().strip()
        self.call("ci", "break", "demo", "promise_breach", "peer-work", "other", head,
                  "burst window refill exceeded capacity")
        guide = self.guide()
        self.assertEqual(1, len(guide["active_peers"]))
        peer = guide["active_peers"][0]
        self.assertEqual("other", peer["agent"])
        self.assertEqual("peer-work", peer["card"])
        self.assertEqual(head, peer["base_commit"])
        self.assertEqual(["AGENTS.md"], peer["files"])
        self.assertEqual(1, len(guide["recent_ci_breaks"]))
        brk = guide["recent_ci_breaks"][0]
        self.assertEqual("promise_breach", brk["kind"])
        self.assertEqual("peer-work", brk["card"])
        self.assertEqual(head, brk["commit"])
        pretty = subprocess.check_output(
            [BB, "--pretty", "--color", "never", "agent", "guide", "demo", "you"],
            cwd=self.repo, text=True)
        self.assertIn("Active peers", pretty)
        self.assertIn("@other", pretty)
        self.assertIn("AGENTS.md", pretty)
        self.assertIn("Recent CI breaks", pretty)
        self.assertIn("promise_breach", pretty)


if __name__ == "__main__":
    unittest.main()
