"""Corrupt real Git snapshots and verify fail-closed reads and mutations."""
import copy
import json
import os
from pathlib import Path
import shlex
import shutil
import subprocess
import sys
import tempfile
import unittest

BB = str(Path(sys.argv.pop(1)).resolve())


class Boundary(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(prefix="bb-boundary-")
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.repo = self.root / "repo"
        self.repo.mkdir()
        self.call("init", "demo")
        self.git("config", "user.name", "Boundary Test")
        self.git("config", "user.email", "test@localhost")
        self.call("card", "create", "demo", "one", "Outcome", "Checked", "project")
        self.attempt = self.call("card", "claim", "demo", "one", "you")["operation_id"]
        self.call("resource", "acquire", "demo", "one", "you", self.attempt, "contract", "project")
        self.commit = self.git("rev-parse", "HEAD").strip()
        self.call("check", "record", "demo", "one", "you", self.attempt, self.commit, "unit", "passed")
        self.call("message", "send", "demo", "you", "all", "Ready")
        self.baseline = self.call("board", "status")

    def git(self, *args, data=None):
        result = subprocess.run(["git", *args], cwd=self.repo, input=data,
                                capture_output=True, text=True)
        self.assertEqual(0, result.returncode, result.stderr)
        return result.stdout

    def call(self, *args, code=0, env=None):
        result = subprocess.run([BB, "--json", *args], cwd=self.repo,
                                capture_output=True, text=True, env=env)
        self.assertEqual(code, result.returncode, result.stderr)
        return json.loads(result.stdout) if code == 0 else result

    def corrupt(self, state):
        tip = self.baseline["board_commit"]
        blob = self.git("hash-object", "-w", "--stdin", data=json.dumps(state)).strip()
        listing = self.git("ls-tree", "-z", tip).split("\0")
        entries = [row for row in listing if row and row.split("\t", 1)[1] != "state.json"]
        entries.append("100644 blob " + blob + "\tstate.json")
        tree = self.git("mktree", "-z", data="\0".join(entries) + "\0").strip()
        forged = self.git("commit-tree", tree, "-p", tip, data="Corruption fixture\n").strip()
        self.git("update-ref", "refs/heads/botboard", forged, tip)
        return forged

    def test_inconsistent_snapshots_cannot_be_read_or_mutated(self):
        mutations = {
            "duplicate project": lambda s: s["projects"].append(copy.deepcopy(s["projects"][0])),
            "duplicate agent": lambda s: s["agents"].append(copy.deepcopy(s["agents"][0])),
            "duplicate card": lambda s: s["cards"].append(copy.deepcopy(s["cards"][0])),
            "duplicate resource": lambda s: s["resources"].append(copy.deepcopy(s["resources"][0])),
            "duplicate evidence": lambda s: s["evidence"].append(copy.deepcopy(s["evidence"][0])),
            "duplicate message": lambda s: s["messages"].append(copy.deepcopy(s["messages"][0])),
            "duplicate receipt": lambda s: s["receipts"].append(copy.deepcopy(s["receipts"][0])),
            "unknown project": lambda s: s["agents"][0].update(project="missing"),
            "invalid card ID": lambda s: s["cards"][0].update(id="bad/id"),
            "unknown scope": lambda s: s["cards"][0].update(modules=["missing"]),
            "missing holding": lambda s: s["cards"][0].update(holding=None),
            "open card with holder": lambda s: s["cards"][0].update(status="open"),
            "unknown holder": lambda s: s["cards"][0]["holding"].update(agent="missing"),
            "missing claim receipt": lambda s: s.update(receipts=[r for r in s["receipts"] if r["id"] != self.attempt]),
            "changed pinned model": lambda s: s["cards"][0]["holding"].update(model="invented"),
            "changed pinned policy": lambda s: s["cards"][0]["holding"].update(policy="commit"),
            "missing evidence attempt": lambda s: s["evidence"][0].update(attempt="missing"),
            "invalid attempt": lambda s: s["cards"][0]["holding"].update(attempt="bad/id"),
            "invalid bundle": lambda s: s["cards"][0]["holding"].update(bundle="HEAD"),
            "stale resource": lambda s: s["resources"][0].update(attempt="old"),
            "resource outside scope": lambda s: s["resources"][0].update(name="missing"),
            "unknown resource kind": lambda s: s["resources"][0].update(kind="directory"),
            "orphan evidence": lambda s: s["evidence"][0].update(card="missing"),
            "invalid evidence OID": lambda s: s["evidence"][0].update(commit="HEAD"),
            "unknown outcome": lambda s: s["evidence"][0].update(outcome="maybe"),
            "unknown recipient": lambda s: s["messages"][0].update(target="missing"),
            "receipt mismatch": lambda s: s["receipts"][0]["result"].update(operation_id="different"),
            "malformed request": lambda s: s["receipts"][0].update(request='{"args":[],"attached":[]}'),
        }
        source = self.git("rev-parse", "HEAD")
        for name, mutate in mutations.items():
            with self.subTest(name=name):
                state = copy.deepcopy(self.baseline["state"])
                mutate(state)
                forged = self.corrupt(state)
                self.call("board", "status", code=2)
                self.call("agent", "register", "demo", "other", "Other", code=2)
                self.assertEqual(forged, self.git("rev-parse", "refs/heads/botboard").strip())
                self.assertEqual(source, self.git("rev-parse", "HEAD"))
                self.git("update-ref", "refs/heads/botboard", self.baseline["board_commit"], forged)

    def test_historical_evidence_survives_handoff_and_new_policy(self):
        scratch = self.root / "scratch"
        scratch.mkdir()
        (scratch / "draft.txt").write_text("unique draft")
        self.call("card", "release", "demo", "one", "you", self.attempt, str(scratch))
        config = self.repo / ".botboard/project.json"
        settings = json.loads(config.read_text())
        settings["finish_policy"] = "commit"
        config.write_text(json.dumps(settings))
        self.call("project", "configure")
        current = self.call("card", "claim", "demo", "one", "you")["operation_id"]
        state = self.call("board", "status")["state"]
        self.assertNotEqual(current, self.attempt)
        self.assertEqual(self.attempt, state["evidence"][0]["attempt"])
        self.assertEqual("commit", state["cards"][0]["holding"]["policy"])

    def test_failed_push_retains_diagnostic_and_can_be_retried(self):
        remote = self.root / "remote.git"
        self.git("init", "--bare", "-q", str(remote))
        self.git("remote", "add", "origin", str(remote))
        self.git("push", "-q", "origin", "refs/heads/botboard")
        self.call("board", "init", "--bare", "--remote", "origin")
        wrappers = self.root / "wrappers"
        wrappers.mkdir()
        real_git = shlex.quote(shutil.which("git"))
        script = wrappers / "git"
        script.write_text('#!/bin/sh\nif [ "$1" = push ]; then echo "permission denied by test remote" >&2; exit 128; fi\nexec ' + real_git + ' "$@"\n')
        script.chmod(0o755)
        env = dict(os.environ, PATH=str(wrappers) + os.pathsep + os.environ["PATH"])
        args = ("--operation", "retry-denied", "message", "send", "demo", "you", "all", "once")
        failure = self.call(*args, code=4, env=env)
        self.assertIn("permission denied by test remote", failure.stderr)
        self.assertIn("--operation retry-denied", failure.stderr)
        self.assertEqual(self.baseline["state"], self.call("board", "status")["state"])
        self.call(*args)
        self.call(*args)
        self.assertEqual(1, sum(m["text"] == "once" for m in self.call("message", "list", "demo")))

if __name__ == "__main__":
    unittest.main()
