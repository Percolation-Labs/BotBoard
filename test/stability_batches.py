"""Concurrent callers and ordered sequences; no atomic batch API is assumed."""
import concurrent.futures
import itertools
import json
from pathlib import Path
import sys
import unittest
from stability_support import BoardCase

BoardCase.binary = str(Path(sys.argv.pop(1)).resolve())

class Batches(BoardCase):
    def parallel(self, commands):
        with concurrent.futures.ThreadPoolExecutor(max_workers=8) as pool:
            return list(pool.map(lambda args: self.call(*args), commands))

    def contended_messages(self, mode):
        # Distinct independent operations may conflict, but every explicit retry must be retained.
        commands = [["--operation", f"{mode}-message-{i}", "say", "demo", "you", "all", str(i)]
                    for i in range(8)]
        results = self.parallel(commands)
        self.assertTrue(all(p.returncode in (0, 3) for p in results), [p.stderr for p in results])
        for command in commands:
            self.bb(*command)
        messages = self.bb("messages", "demo")
        self.assertEqual(8, sum(m["id"].startswith(mode + "-message-") for m in messages))
        duplicate = ["--operation", mode + "-duplicate", "say", "demo", "you", "all", "once"]
        results = self.parallel([duplicate] * 8)
        self.assertTrue(all(p.returncode == 0 for p in results), [p.stderr for p in results])
        self.assertEqual(1, len({p.stdout for p in results}))
        commands = [["--operation", mode + "-collision", "say", "demo", "you", "all", str(i)]
                    for i in range(8)]
        results = self.parallel(commands)
        self.assertEqual(1, sum(p.returncode == 0 for p in results))
        self.assertTrue(all(p.returncode in (0, 3) for p in results), [p.stderr for p in results])

    def contended_resources(self, mode):
        cards = [mode + "-resource-a", mode + "-resource-b"]
        holders = []
        for name in cards:
            self.card(name)
            holders.append(["demo", name, "you", self.claim(name)])
        for kind, name in (("file", "source.txt"), ("contract", "project")):
            commands = [["acquire", *holder, kind, name] for holder in holders]
            results = self.parallel(commands)
            self.assertEqual([0, 3], sorted(p.returncode for p in results))
        for holder in holders:
            self.bb("hand-back", *holder, str(self.scratch))
        self.assertEqual([], self.state()["resources"])

    def test_contention_and_retry_under_both_authorities(self):
        for mode in ("local", "remote"):
            with self.subTest(authority=mode):
                if mode == "remote":
                    self.remote()
                self.card(mode)
                commands = [["--operation", f"{mode}-claim-{i}", "claim", "demo", mode, "you"]
                            for i in range(8)]
                results = self.parallel(commands)
                accepted = [json.loads(p.stdout) for p in results if p.returncode == 0]
                self.assertGreaterEqual(len(accepted), 1)
                self.assertTrue(all(p.returncode in (0, 3) for p in results), [p.stderr for p in results])
                holdings = [receipt["result"]["holding"] for receipt in accepted]
                self.assertTrue(all(holding == holdings[0] for holding in holdings))
                attempt = holdings[0]["attempt"]
                self.contended_messages(mode)
                self.bb("hand-back", "demo", mode, "you", attempt, str(self.scratch))
                fresh = self.claim(mode, "other")
                self.bb("wait", "demo", mode, "you", attempt, "stale", code=3)
                self.bb("finish", "demo", mode, "other", fresh, self.head)
                self.contended_resources(mode)
                self.preserved()
                state = self.bb("status")["state"]
                ids = [r["id"] for r in state["receipts"]]
                self.assertEqual(len(ids), len(set(ids)))

    def reject_active_map_change(self):
        """MAP-ADD-1: existing ownership cannot move during active work."""
        before = self.tip()
        settings = json.loads(self.config.read_text())
        changed = dict(settings, modules=dict(settings["modules"],
                       project=[p for p in settings["modules"]["project"] if p != "source.txt"],
                       moved=["source.txt"]))
        self.config.write_text(json.dumps(changed))
        self.bb("project", "configure", code=3)
        self.assertEqual(before, self.tip())
        self.config.write_text(json.dumps(settings))

    def test_policy_evidence_resource_handoff_sequence(self):
        self.configure(finish_policy="central", max_active_cards=1)
        self.card()
        self.bb("card", "create", "demo", "overflow", "Outcome", "Observed", "project", code=3)
        attempt = self.claim()
        holder = ["demo", "one", "you", attempt]
        self.checked(["acquire", *holder, "file", "source.txt"], 0, "file-claim")
        self.checked(["acquire", *holder, "contract", "project"], 0, "contract-claim")
        self.checked(["acquire", *holder, "file", "outside"], 3)
        self.reject_active_map_change()
        self.configure(finish_policy="commit")
        self.checked(["finish", *holder, self.head], 3)
        self.checked(["evidence", *holder, self.head, "central", "passed"], 0, "pass")
        self.checked(["evidence", *holder, self.head, "central", "failed"], 0, "fail")
        self.checked(["finish", *holder, self.head], 3)
        other = self.git("commit-tree", "HEAD^{tree}", "-p", "HEAD", "-m", "Different exact commit")
        self.checked(["evidence", *holder, other, "central", "passed"], 0, "wrong-commit")
        self.checked(["finish", *holder, self.head], 3)
        self.checked(["evidence", *holder, self.head, "central", "passed"], 0, "pass-again")
        self.checked(["wait", *holder, "Blocked"], 0, "wait")
        self.checked(["finish", *holder, self.head], 3)
        self.assertEqual(2, len(self.state()["resources"]))
        self.checked(["resume", *holder], 0, "resume")
        self.checked(["hand-back", *holder, str(self.scratch)], 0, "handoff")
        self.assertEqual([], self.state()["resources"])
        fresh = self.claim(actor="other")
        self.checked(["acquire", *holder, "file", "source.txt"], 3)
        self.checked(["finish", "demo", "one", "other", fresh, self.head], 0, "finish")
        self.card("capacity-released")
        self.preserved()

    def test_independent_operation_orders(self):
        baseline = self.tip()
        actions = [
            ["agent", "register", "demo", "third", "Third"],
            ["say", "demo", "you", "all", "Independent message"],
            ["card", "create", "demo", "new", "Outcome", "Observed", "project"],
        ]
        expected = None
        for order in itertools.permutations(range(3)):
            with self.subTest(order=order):
                self.reset_board(baseline)
                for i in order:
                    self.checked(actions[i], 0, "independent-" + str(i))
                state = self.state()
                canonical = {key: sorted(value, key=lambda item: json.dumps(item, sort_keys=True))
                             for key, value in state.items() if isinstance(value, list)}
                if expected is None:
                    expected = canonical
                self.assertEqual(expected, canonical)

    def test_distinct_push_destination_cannot_report_read_authority_success(self):
        self.remote()
        wrong = self.root / "other-remote.git"
        self.git("init", "--bare", "-q", str(wrong))
        self.git("remote", "set-url", "--push", "origin", str(wrong))
        before = self.tip()
        self.bb("--operation", "misrouted", "say", "demo", "you", "all", "Must reconcile", code=4)
        self.assertEqual(before, self.tip())
        # Restore the Git configuration and retry exactly once at the intended authority.
        self.git("config", "--unset-all", "remote.origin.pushurl")
        self.bb("--operation", "misrouted", "say", "demo", "you", "all", "Must reconcile")
        self.assertEqual(1, sum(m["id"] == "misrouted" for m in self.bb("messages", "demo")))
        self.preserved()

if __name__ == "__main__":
    unittest.main()
