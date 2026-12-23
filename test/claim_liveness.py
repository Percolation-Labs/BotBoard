"""Claim liveness (C3): lease, renew, claiming expired work, exact expiry boundary and format-0 compatibility.

Time is controlled through the client's test seam BOTBOARD_TEST_NOW (Unix seconds).
"""
import copy
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

BB = str(Path(sys.argv.pop(1)).resolve())
T0 = 1_000_000
LEASE = 900


class Liveness(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(prefix="bb-liveness-")
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.repo = self.root / "repo"
        self.repo.mkdir()
        self.call("init", "demo")
        self.git("config", "user.name", "Liveness Test")
        self.git("config", "user.email", "test@localhost")
        self.git("add", ".")
        self.git("commit", "-qm", "Scaffold")
        self.call("agent", "register", "demo", "bob", "Bob")
        self.call("card", "create", "demo", "one", "Outcome", "Checked", "project")
        self.commit = self.git("rev-parse", "HEAD").strip()
        self.attempt = self.call("card", "claim", "demo", "one", "you")["operation_id"]

    def git(self, *args, data=None):
        result = subprocess.run(["git", *args], cwd=self.repo, input=data,
                                capture_output=True, text=True)
        self.assertEqual(0, result.returncode, result.stderr)
        return result.stdout

    def call(self, *args, code=0, now=T0):
        env = dict(os.environ, BOTBOARD_TEST_NOW=str(now))
        result = subprocess.run([BB, "--json", *args], cwd=self.repo,
                                capture_output=True, text=True, env=env)
        self.assertEqual(code, result.returncode, (args, result.stderr))
        return json.loads(result.stdout) if code == 0 else result

    def tip(self):
        return self.git("rev-parse", "refs/heads/botboard").strip()

    def card(self, now=T0):
        return self.call("board", "status", now=now)["state"]["cards"][0]

    def refused(self, *args, now, code=3):
        """A refused mutation leaves the accepted board tip unchanged (invariant 1)."""
        before = self.tip()
        self.call(*args, code=code, now=now)
        self.assertEqual(before, self.tip())

    def held(self, attempt, agent="you"):
        return ("demo", "one", agent, attempt)

    def test_claim_pins_lease_and_renew_extends_it(self):
        holding = self.card()["holding"]
        self.assertEqual((LEASE, T0 + LEASE), (holding["lease_seconds"], holding["expires_at"]))
        renewed = self.call("card", "renew", *self.held(self.attempt), now=T0 + LEASE // 2)
        self.assertEqual(T0 + LEASE // 2 + LEASE, renewed["result"]["holding"]["expires_at"])
        self.refused("card", "claim", "demo", "one", "bob", now=T0 + LEASE)
        self.refused("card", "renew", "demo", "one", "bob", self.attempt, now=T0 + LEASE // 2 + 1)
        event = json.loads(self.git("show", "refs/heads/botboard:event.json"))
        self.assertEqual(T0 + LEASE // 2, event["observed_at"])

    def test_file_contention_names_holder_and_suggests_decomposition(self):
        """CONFLICT-1: diagnostic guidance does not weaken atomic ownership."""
        self.call("resource", "acquire", *self.held(self.attempt), "file", "AGENTS.md")
        self.call("resource", "acquire", *self.held(self.attempt), "contract", "project")
        self.call("card", "create", "demo", "two", "Independent work", "Checked", "project")
        other = self.call("card", "claim", "demo", "two", "bob")["operation_id"]
        before = self.tip()
        refused = self.call("resource", "acquire", "demo", "two", "bob", other,
                            "file", ".botboard/README.md", "AGENTS.md", code=3)
        for text in ["AGENTS.md", "agent you", "card one", "Shared-file contention", "small interfaces"]:
            self.assertIn(text, refused.stderr)
        self.assertEqual(before, self.tip())
        refused = self.call("resource", "acquire", "demo", "two", "bob", other,
                            "contract", "project", code=3)
        self.assertNotIn("Shared-file contention", refused.stderr)
        self.assertEqual(before, self.tip())

    def test_takeover_pins_successor_model(self):
        self.assertNotIn("model", self.card()["holding"])
        self.call("agent", "register", "demo", "bob", "Bob", "--model", "neon")
        taken = self.call("card", "claim", "demo", "one", "bob", now=T0 + LEASE)
        self.assertEqual("neon", taken["result"]["holding"]["model"])
        state = self.call("board", "status", now=T0 + LEASE)["state"]
        prior = next(r for r in state["receipts"] if r["id"] == self.attempt)
        self.assertNotIn("model", prior["result"]["result"]["holding"])

    def test_exact_boundary_and_wait_does_not_freeze_expiry(self):
        self.call("card", "wait", *self.held(self.attempt), "Blocked", now=T0 + 10)
        self.refused("card", "claim", "demo", "one", "bob", now=T0 + LEASE - 1)
        taken = self.call("card", "claim", "demo", "one", "bob", now=T0 + LEASE)
        holding = taken["result"]["holding"]
        self.assertEqual(("bob", taken["operation_id"]), (holding["agent"], holding["attempt"]))
        self.assertEqual("doing", taken["result"]["status"])
        self.assertEqual(T0 + 2 * LEASE, holding["expires_at"])

    def test_unchallenged_expired_holder_keeps_authority(self):
        late = T0 + 4 * LEASE
        self.call("card", "wait", *self.held(self.attempt), "Stuck", now=late)
        self.call("card", "resume", *self.held(self.attempt), now=late)
        self.call("resource", "acquire", *self.held(self.attempt), "contract", "project", now=late)
        renewed = self.call("card", "renew", *self.held(self.attempt), now=late + 1)
        self.assertEqual(late + 1 + LEASE, renewed["result"]["holding"]["expires_at"])
        self.call("check", "record", *self.held(self.attempt), self.commit, "unit", "passed", now=late)
        self.call("card", "finish", *self.held(self.attempt), self.commit, now=late + 2 * LEASE)
        self.assertEqual("done", self.card()["status"])

    def test_take_over_fences_old_attempt_and_keeps_checkpoint(self):
        scratch = self.root / "scratch"
        scratch.mkdir()
        (scratch / "draft.txt").write_text("unique draft")
        self.call("card", "release", *self.held(self.attempt), str(scratch))
        checkpoint = self.card()["checkpoint"]
        old = self.call("card", "claim", "demo", "one", "you", now=T0 + 5)["operation_id"]
        self.call("resource", "acquire", *self.held(old), "contract", "project", now=T0 + 6)
        late = T0 + 5 + LEASE
        new = self.call("card", "claim", "demo", "one", "bob", now=late)["operation_id"]
        state = self.call("board", "status", now=late)["state"]
        self.assertEqual([], state["resources"])
        self.assertEqual(checkpoint, state["cards"][0]["checkpoint"])
        self.assertEqual("took over " + old, state["cards"][0]["reason"])
        stale = [("card", "renew"), ("card", "resume"), ("card", "finish", self.commit),
                 ("resource", "acquire", "contract", "project"),
                 ("check", "record", self.commit, "unit", "passed"),
                 ("card", "wait", "Blocked"), ("card", "release", str(scratch))]
        for case in stale:
            with self.subTest(case=case):
                self.refused(*case[:2], *self.held(old), *case[2:], now=late + 1)
        self.call("resource", "acquire", *self.held(new, "bob"), "contract", "project", now=late + 1)
        restored = self.root / "restored"
        self.call("card", "restore", "demo", "one", str(restored), now=late + 1)
        self.assertEqual("unique draft", (restored / "draft.txt").read_text())

    def test_release_and_legacy_hand_back_share_one_request(self):
        scratch = self.root / "spelling"
        scratch.mkdir()
        args = ("card", "release", *self.held(self.attempt), str(scratch))
        first = self.call("--operation", "back-1", *args)
        legacy = ("card", "hand-back", *self.held(self.attempt), str(scratch))
        self.assertEqual(first, self.call("--operation", "back-1", *legacy))

    def test_retry_returns_stored_receipt_whatever_the_later_clock(self):
        late = T0 + LEASE
        args = ("--operation", "take-1", "card", "claim", "demo", "one", "bob")
        first = self.call(*args, now=late)
        tip = self.tip()
        self.assertEqual(first, self.call(*args, now=late + 999))
        self.assertEqual(tip, self.tip())
        self.refused("--operation", "take-1", "card", "claim", "demo", "one", "you", now=late)
        renew = ("--operation", "renew-1", "card", "renew", *self.held("take-1", "bob"))
        renewed = self.call(*renew, now=late + 10)
        self.assertEqual(renewed, self.call(*renew, now=late + 10 * LEASE))

    def test_invalid_lease_policy_and_clock_fail_closed(self):
        config = self.repo / ".botboard/project.json"
        settings = json.loads(config.read_text())
        self.assertEqual(LEASE, settings["claim_lease_seconds"])
        for bad in (59, 2_592_001, "3600", None):
            with self.subTest(lease=bad):
                config.write_text(json.dumps(dict(settings, claim_lease_seconds=bad)))
                self.refused("project", "configure", now=T0, code=2)
        config.write_text(json.dumps(dict(settings, claim_lease_seconds=60)))
        self.call("project", "configure")
        self.call("card", "release", *self.held(self.attempt), str(self.empty_scratch()))
        claim = self.call("card", "claim", "demo", "one", "you", now=T0 + 7)
        self.assertEqual(60, claim["result"]["holding"]["lease_seconds"])
        self.assertEqual(T0 + 67, claim["result"]["holding"]["expires_at"])
        env = dict(os.environ, BOTBOARD_TEST_NOW="soon")
        result = subprocess.run([BB, "--json", "card", "claim", "demo", "one", "bob"],
                                cwd=self.repo, capture_output=True, text=True, env=env)
        self.assertEqual(2, result.returncode, result.stderr)

    def empty_scratch(self):
        scratch = self.root / "empty"
        scratch.mkdir()
        return scratch

    def forge(self, mutate):
        status = self.call("board", "status")
        state = copy.deepcopy(status["state"])
        mutate(state)
        tip = status["board_commit"]
        blob = self.git("hash-object", "-w", "--stdin", data=json.dumps(state)).strip()
        listing = self.git("ls-tree", "-z", tip).split("\0")
        entries = [row for row in listing if row and row.split("\t", 1)[1] != "state.json"]
        entries.append("100644 blob " + blob + "\tstate.json")
        tree = self.git("mktree", "-z", data="\0".join(entries) + "\0").strip()
        forged = self.git("commit-tree", tree, "-p", tip, data="Format-0 fixture\n").strip()
        self.git("update-ref", "refs/heads/botboard", forged, tip)

    def test_format0_board_without_leases_still_loads_and_never_expires(self):
        def legacy(state):
            state["projects"][0].pop("claim_lease_seconds")
            holdings = [state["cards"][0]["holding"]]
            holdings += [r["result"]["result"]["holding"] for r in state["receipts"]
                         if r["id"] == self.attempt]
            for holding in holdings:
                holding.pop("lease_seconds")
                holding.pop("expires_at")
        self.forge(legacy)
        far = T0 + 100 * LEASE
        self.assertNotIn("expires_at", self.card(now=far)["holding"])
        reclaimed = self.call("card", "claim", "demo", "one", "you", now=far)
        self.assertEqual(self.attempt, reclaimed["result"]["holding"]["attempt"])
        self.refused("card", "claim", "demo", "one", "bob", now=far)
        self.refused("card", "renew", *self.held(self.attempt), now=far)
        self.call("resource", "acquire", *self.held(self.attempt), "contract", "project", now=far)
        self.call("card", "finish", *self.held(self.attempt), self.commit, code=3, now=far)
        self.call("check", "record", *self.held(self.attempt), self.commit, "unit", "passed", now=far)
        self.call("card", "finish", *self.held(self.attempt), self.commit, now=far)
        self.call("card", "create", "demo", "two", "Next", "Checked", "project", now=far)
        claim = self.call("card", "claim", "demo", "two", "you", now=far)
        self.assertEqual(far + LEASE, claim["result"]["holding"]["expires_at"])
        self.assertNotIn("claim_lease_seconds",
                         self.call("board", "status")["state"]["projects"][0])

    def test_half_lease_or_mismatched_pin_is_an_invalid_board(self):
        cases = {
            "missing expiry": lambda s: s["cards"][0]["holding"].pop("expires_at"),
            "changed lease": lambda s: s["cards"][0]["holding"].update(lease_seconds=60),
            "lease too short": lambda s: s["projects"][0].update(claim_lease_seconds=1),
        }
        baseline = self.tip()
        for name, mutate in cases.items():
            with self.subTest(name=name):
                self.forge(mutate)
                self.call("board", "status", code=2)
                self.git("update-ref", "refs/heads/botboard", baseline)

    def test_guide_reports_expiry_idle_time_and_suggests_renew(self):
        work = self.call("agent", "guide", "demo", "you", now=T0 + 1)["work"][0]
        self.assertEqual(False, work["lease"]["expired"])
        self.assertEqual(["bb", "card", "renew", "demo", "one", "you", self.attempt],
                         work["lease"]["renew_command"])
        work = self.call("agent", "guide", "demo", "you", now=T0 + LEASE)["work"][0]
        self.assertEqual((True, LEASE), (work["lease"]["expired"], work["lease"]["idle_seconds"]))
        self.assertEqual(["bb", "card", "renew", "demo", "one", "you", self.attempt],
                         work["next_command"])


if __name__ == "__main__":
    unittest.main()
