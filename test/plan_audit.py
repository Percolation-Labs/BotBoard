"""PLAN-1 replay against real v0 histories, including claims lost during review."""
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

BB = str(Path(sys.argv.pop(1)).resolve())


class Audit(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.path = Path(tmp.name)
        self.bb("init", "demo")
        self.assertFalse((self.path / ".botboard/audit.py").exists())
        self.git("add", ".")
        self.git("-c", "user.name=Test", "-c", "user.email=test@localhost", "commit", "-qm", "Scaffold")
        self.rev = self.git("rev-parse", "HEAD")
        self.bb("agent", "register", "demo", "dev", "Dev")
        for agent in ["you", "dev"]:
            self.bb("card", "create", "demo", agent, "Plan", "Agree", "project")
            self.bb("--operation", agent, "card", "claim", "demo", agent, agent)
        self.send("schematic")
        self.send("design", detail="dev")

    def git(self, *args):
        return subprocess.check_output(["git", *args], cwd=self.path, text=True).strip()

    def bb(self, *args):
        subprocess.check_output([BB, *args], cwd=self.path)

    def send(self, phase, agent="you", detail="reviewed", legacy=False):
        if legacy:
            return self.legacy_message(agent, f"plan.v1 {phase} {agent} {agent} {self.rev} {detail}")
        self.bb("message", "send", "demo", agent, "all",
                f"plan.v1 {phase} {agent} {agent} {self.rev} {detail}")

    def legacy_message(self, agent, text, operation="legacy"):
        # Explicit pre-preflight history fixture, never a runtime validation bypass.
        marker = "legacy fixture placeholder"
        self.bb("--operation", operation, "message", "send", "demo", agent, "all", marker)
        tip = self.git("rev-parse", "botboard")
        tree = []
        for entry in self.git("ls-tree", tip).splitlines():
            metadata, name = entry.split("\t")
            if name in ("state.json", "event.json"):
                data = self.git("show", f"{tip}:{name}").replace(marker, text)
                blob = subprocess.check_output(["git", "hash-object", "-w", "--stdin"],
                                               input=data, cwd=self.path, text=True).strip()
                metadata = "100644 blob " + blob
            tree.append(metadata + "\t" + name)
        tree_id = subprocess.check_output(["git", "mktree"], input="\n".join(tree) + "\n",
                                          cwd=self.path, text=True).strip()
        commit = self.git("-c", "user.name=Test", "-c", "user.email=test@localhost",
                          "commit-tree", tree_id, "-p", tip + "^", "-m", "Legacy planning fixture")
        self.git("update-ref", "refs/heads/botboard", commit, tip)

    def audit(self, error=None, command=("board", "audit")):
        before = self.git("show-ref")
        result = subprocess.run([BB, "--json", *command, "demo", "dev"], cwd=self.path,
                                capture_output=True, text=True)
        self.assertEqual(before, self.git("show-ref"))
        if error is not None:
            self.assertEqual(3, result.returncode, result.stderr)
            self.assertIn(error, result.stderr)
            return
        self.assertEqual(0, result.returncode, result.stderr)
        payload = json.loads(result.stdout)
        rows = payload["events"]
        self.assertEqual(["project", "register", "demo"], rows[0]["args"][:3])
        self.assertTrue(any(row.get("args", [])[:2] == ["card", "create"] for row in rows))
        self.assertEqual(self.rev, payload["open_design"])
        self.assertEqual(["dev"], payload["reviewers"])

    def test_revised_design_requires_fresh_agreement(self):
        self.send("agree", "dev")
        self.send("design", detail="dev")
        self.send("open", legacy=True)
        self.audit("missing agreement")

    def test_waiting_reviewer(self):
        self.send("agree", "dev")
        self.bb("card", "wait", "demo", "dev", "dev", "dev", "pending")
        self.send("open", legacy=True)
        self.audit("stale reviewer")

    def test_early_check(self):
        self.bb("check", "record", "demo", "dev", "dev", "dev", self.rev, "unit", "passed")
        self.audit("work before agreement")

    def test_object_blocks_open(self):
        self.send("agree", "dev")
        self.send("object", "dev")
        self.send("open", legacy=True)
        self.audit("publish revised design after objection")

    def test_agreed(self):
        self.send("agree", "dev")
        self.send("open")
        self.send("iteration", "dev")
        self.bb("check", "record", "demo", "dev", "dev", "dev", "HEAD", "unit", "passed")
        self.bb("card", "finish", "demo", "dev", "dev", "dev", "HEAD")
        self.audit()
        self.audit(command=("audit",))

    def test_retract_mistake_then_review(self):
        self.legacy_message("dev", f"plan.v1 agree you you {self.rev} borrowed attempt", "mistake")
        self.audit("inactive attempt")
        self.bb("message", "send", "demo", "dev", "all", "plan.v1 retract mistake wrong attempt")
        self.send("agree", "dev")
        self.send("open")
        self.audit()

    def test_retract_wrong_sender_and_repair(self):
        self.legacy_message("dev", f"plan.v1 agree you you {self.rev} borrowed attempt", "mistake")
        self.legacy_message("you", "plan.v1 retract mistake wrong sender", "bad-correction")
        self.audit("only the original sender can retract a planning message")
        self.bb("message", "send", "demo", "you", "all", "plan.v1 retract bad-correction correction")
        self.bb("message", "send", "demo", "dev", "all", "plan.v1 retract mistake wrong attempt")
        self.send("agree", "dev")
        self.send("open")
        self.audit()

    def test_audit_reports_ci_breaks(self):
        self.send("agree", "dev")
        self.send("open")
        self.bb("ci", "break", "demo", "post_rebase_fail", "dev", "dev", "HEAD",
                "unit suite broke after rebase onto main")
        breaks = json.loads(subprocess.check_output(
            [BB, "--json", "ci", "breaks", "demo"], cwd=self.path, text=True))
        self.assertEqual(1, breaks["count"])
        self.assertEqual("post_rebase_fail", breaks["breaks"][0]["kind"])
        self.assertEqual(self.rev, breaks["breaks"][0]["commit"])
        audit = json.loads(subprocess.check_output(
            [BB, "--json", "board", "audit", "demo", "dev"], cwd=self.path, text=True))
        self.assertEqual(1, len(audit["ci_breaks"]))
        self.assertEqual("post_rebase_fail", audit["ci_breaks"][0]["kind"])
        self.assertEqual("dev", audit["ci_breaks"][0]["card"])


if __name__ == "__main__":
    unittest.main()
