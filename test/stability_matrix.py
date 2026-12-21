"""Finite cross-products derived from v0 invariants, using the public executable."""
import itertools
import json
from pathlib import Path
import sys
import unittest
from stability_support import BoardCase

BoardCase.binary = str(Path(sys.argv.pop(1)).resolve())

class Matrix(BoardCase):
    def card_states(self):
        self.card()
        baselines = {"open": (self.tip(), "not-held")}
        attempt = self.claim(operation="original-attempt")
        baselines["doing"] = (self.tip(), attempt)
        self.bb("card", "wait", "demo", "one", "you", attempt, "Blocked")
        baselines["waiting"] = (self.tip(), attempt)
        self.bb("card", "resume", "demo", "one", "you", attempt)
        self.bb("card", "finish", "demo", "one", "you", attempt, self.head)
        baselines["done"] = (self.tip(), attempt)
        return baselines

    def work_request(self, operation, actor, token):
        holder = ["demo", "one", actor, token]
        return {
            "claim": ["claim", "demo", "one", actor],
            "wait": ["wait", *holder, "Blocked"], "resume": ["resume", *holder],
            "acquire": ["acquire", *holder, "file", "source.txt"],
            "evidence": ["evidence", *holder, self.head, "unit", "passed"],
            "finish": ["finish", *holder, self.head],
            "hand-back": ["hand-back", *holder, str(self.scratch)],
        }[operation]

    def test_card_state_authority_operation_product(self):
        baselines = self.card_states()
        transitions = {
            "claim": {"open": "doing", "doing": "doing", "waiting": "waiting"},
            "wait": {"doing": "waiting"},
            "resume": {"waiting": "doing"},
            "acquire": {"doing": "doing", "waiting": "waiting"},
            "evidence": {"doing": "doing", "waiting": "waiting"},
            "finish": {"doing": "done"},
            "hand-back": {"doing": "open", "waiting": "open"},
        }
        for state, authority, operation in itertools.product(
                baselines, ("current", "wrong-actor", "stale-attempt"), transitions):
            if operation == "claim" and authority == "stale-attempt":
                continue  # Claim has no attempt argument: identical to current.
            with self.subTest(state=state, authority=authority, operation=operation):
                tip, attempt = baselines[state]
                self.reset_board(tip)
                actor = "other" if authority == "wrong-actor" else "you"
                token = "stale" if authority == "stale-attempt" else attempt
                args = self.work_request(operation, actor, token)
                allowed = state in transitions[operation] and (
                    (operation == "claim" and state == "open") or authority == "current")
                self.checked(args, 0 if allowed else 3)
                card = self.state()["cards"][0]
                expected = transitions[operation][state] if allowed else state
                self.assertEqual(expected, card["status"])
                self.assertEqual(expected in ("doing", "waiting"), card["holding"] is not None)

    def test_finish_policy_evidence_product(self):
        baseline = self.tip()
        observations = (None, ("unit", "skipped"), ("unit", "failed"),
                        ("unit", "passed"), ("central", "passed"))
        for policy, observation in itertools.product(("commit", "verified", "central"), observations):
            with self.subTest(policy=policy, observation=observation):
                self.reset_board(baseline)
                self.configure(finish_policy=policy)
                self.card()
                attempt = self.claim()
                if observation:
                    self.bb("evidence", "demo", "one", "you", attempt, self.head, *observation)
                passed = observation is not None and observation[1] == "passed"
                allowed = policy == "commit" or (passed and (policy == "verified" or observation[0] == "central"))
                self.checked(["finish", "demo", "one", "you", attempt, self.head], 0 if allowed else 3)

    def test_input_and_read_boundaries(self):
        baseline = self.tip()
        for value in ("", "a", "x" * 64, "x" * 65, "a/b", "a b", "é", "a\nb"):
            with self.subTest(identifier=value):
                self.reset_board(baseline)
                valid = value in ("a", "x" * 64)
                self.checked(["agent", "register", "demo", value, "Name"], 0 if valid else 2)
        for text in ("", " \t\n", "hello", "é", "line\nbreak", "\x1b[31m"):
            with self.subTest(text=text):
                self.reset_board(baseline)
                self.checked(["say", "demo", "you", "all", text], 0 if text.strip() else 2)
        for project, code in (("demo", 0), ("missing", 2)):
            for operation in ("messages", "bundle"):
                with self.subTest(project=project, operation=operation):
                    before = self.tip()
                    args = [operation, project]
                    if operation == "bundle":
                        args.append(str(self.root / (project + "-instructions")))
                    self.bb(*args, code=code)
                    self.assertEqual(before, self.tip())
                    self.preserved()

    def test_capture_request_identity(self):
        self.card()
        attempt = self.claim()
        request = ["hand-back", "demo", "one", "you", attempt, str(self.scratch)]
        self.checked(request, 0, operation="checkpoint")
        (self.scratch / "draft").write_text("changed after acceptance")
        before = self.tip()
        self.bb("--operation", "checkpoint", *request, code=3)
        self.assertEqual(before, self.tip())
        self.assertEqual("changed after acceptance", (self.scratch / "draft").read_text())

    def test_configuration_and_registration_replay(self):
        for operation, args in (
            ("configuration", ["project", "configure"]),
            ("registration", ["project", "register", "second", ".botboard/bundle", ".botboard/project.json"]),
        ):
            self.checked(args, 0, operation=operation)
            settings = json.loads(self.config.read_text())
            settings["max_active_cards"] += 1
            self.config.write_text(json.dumps(settings))
            before = self.tip()
            self.bb("--operation", operation, *args, code=3)
            self.assertEqual(before, self.tip())
            self.preserved()

if __name__ == "__main__":
    unittest.main()
