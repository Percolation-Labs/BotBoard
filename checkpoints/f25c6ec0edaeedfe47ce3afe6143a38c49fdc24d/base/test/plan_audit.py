"""PLAN-1 replay against real v0 histories, including claims lost during review."""
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

BB, AUDIT = [str(Path(sys.argv.pop(1)).resolve()) for _ in range(2)]


class Audit(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.path = Path(tmp.name)
        self.bb("init", "demo")
        self.assertEqual(Path(AUDIT).read_bytes(), (self.path / ".botboard/audit.py").read_bytes())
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

    def send(self, phase, agent="you", detail="reviewed"):
        self.bb("message", "send", "demo", agent, "all",
                f"plan.v1 {phase} {agent} {agent} {self.rev} {detail}")

    def audit(self, error=None):
        before = self.git("show-ref")
        result = subprocess.run([sys.executable, ".botboard/audit.py", "demo", "dev"], cwd=self.path,
                                capture_output=True, text=True)
        self.assertEqual(before, self.git("show-ref"))
        self.assertEqual(int(error is not None), result.returncode, result.stderr)
        rows = [json.loads(line) for line in result.stdout.splitlines()]
        self.assertEqual(["project", "register", "demo"], rows[0]["args"][:3])
        self.assertTrue(any(row.get("args", [])[:2] == ["card", "create"] for row in rows[:-1]))
        last = rows[-1]
        self.assertEqual(error, last.get("error"))
        if not error:
            self.assertEqual(self.rev, last["open_design"])

    def test_revised_design_requires_fresh_agreement(self):
        self.send("agree", "dev")
        self.send("design", detail="dev")
        self.send("open")
        self.audit("missing agreement")

    def test_waiting_reviewer(self):
        self.send("agree", "dev")
        self.bb("card", "wait", "demo", "dev", "dev", "dev", "pending")
        self.send("open")
        self.audit("stale reviewer")

    def test_early_check(self):
        self.bb("check", "record", "demo", "dev", "dev", "dev", self.rev, "unit", "passed")
        self.audit("work before agreement")

    def test_object_blocks_open(self):
        self.send("agree", "dev")
        self.send("object", "dev")
        self.send("open")
        self.audit("publish revised design after objection")

    def test_agreed(self):
        self.send("agree", "dev")
        self.send("open")
        self.send("iteration", "dev")
        self.audit()

    def test_retract_mistake_then_review(self):
        self.bb("--operation", "mistake", "message", "send", "demo", "dev", "all",
                f"plan.v1 agree you you {self.rev} borrowed attempt")
        self.audit("inactive attempt")
        self.bb("message", "send", "demo", "dev", "all", "plan.v1 retract mistake wrong attempt")
        self.send("agree", "dev")
        self.send("open")
        self.audit()

    def test_retract_wrong_sender_and_repair(self):
        self.bb("--operation", "mistake", "message", "send", "demo", "dev", "all",
                f"plan.v1 agree you you {self.rev} borrowed attempt")
        self.bb("--operation", "bad-correction", "message", "send", "demo", "you", "all",
                "plan.v1 retract mistake wrong sender")
        self.audit("only the original sender can retract a planning message")
        self.bb("message", "send", "demo", "you", "all", "plan.v1 retract bad-correction correction")
        self.bb("message", "send", "demo", "dev", "all", "plan.v1 retract mistake wrong attempt")
        self.send("agree", "dev")
        self.send("open")
        self.audit()


if __name__ == "__main__":
    unittest.main()
