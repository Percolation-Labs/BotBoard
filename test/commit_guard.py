"""C2 commit guard (SHARED-TREE-1): staged paths must be held by any live attempt; failures never look like success."""
import json
import os
import shlex
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

BB = str(Path(sys.argv.pop(1)).resolve())


class CommitGuard(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(prefix="bb-guard-")
        self.addCleanup(self.tmp.cleanup)
        self.repo = Path(self.tmp.name)
        self.git("init", "-q")
        self.git("config", "user.email", "guard@example.invalid")
        self.git("config", "user.name", "Guard")
        for name in ("a.txt", "b.txt"):
            (self.repo / name).write_text(name + "\n")
        self.git("add", "a.txt", "b.txt")
        self.git("commit", "-qm", "source")
        self.call("init", "demo")
        self.call("agent", "register", "demo", "other", "Other")
        self.mine = self.claim("mine", "you")

    def call(self, *args, code=0, now=None):
        env = None if now is None else dict(os.environ, BOTBOARD_TEST_NOW=str(now))
        result = subprocess.run([BB, "--json", *args], cwd=self.repo,
                                capture_output=True, text=True, env=env)
        self.assertEqual(code, result.returncode, result.stderr)
        return json.loads(result.stdout) if code == 0 else result

    def git(self, *args, check=True):
        return subprocess.run(["git", *args], cwd=self.repo, check=check,
                              capture_output=True, text=True)

    def claim(self, card, agent):
        self.call("card", "create", "demo", card, card, "Change files", "project")
        return self.call("card", "claim", "demo", card, agent)["operation_id"]

    def test_readable_and_quiet_refusals(self):
        """GUARD-OUTPUT-1: human refusals have separate paths; quiet preserves status."""
        self.stage("a.txt")
        self.stage("b.txt")
        plain = subprocess.run([BB, "guard", "demo", "you"], cwd=self.repo,
                               capture_output=True, text=True)
        self.assertEqual(3, plain.returncode)
        self.assertIn("\nbb: b.txt", plain.stderr)
        self.assertIn("module project", plain.stderr)
        encoded = self.call("guard", "demo", "you", code=3)
        self.assertNotIn("\nbb: b.txt", encoded.stderr)
        for expected in [3, 0]:
            result = subprocess.run([BB, "guard", "demo", "you", "--quiet"],
                                    cwd=self.repo, capture_output=True, text=True)
            self.assertEqual(expected, result.returncode)
            self.assertEqual(("", ""), (result.stdout, result.stderr))
            if expected == 3:
                self.hold("a.txt")
                self.hold("b.txt")

    def hold(self, path, card="mine", agent="you", attempt=None):
        self.call("resource", "acquire", "demo", card, agent, attempt or self.mine, "file", path)

    def stage(self, name, text="changed\n"):
        (self.repo / name).write_text(text)
        self.git("add", name)

    def refused(self, *fragments, agent="you"):
        before = self.git("rev-parse", "refs/heads/botboard").stdout
        index = (self.repo / ".git/index").read_bytes()
        result = self.call("guard", "demo", agent, code=3)
        for fragment in fragments:
            self.assertIn(fragment, result.stderr)
        self.assertEqual(before, self.git("rev-parse", "refs/heads/botboard").stdout)
        self.assertEqual(index, (self.repo / ".git/index").read_bytes())
        return result.stderr

    def test_held_file_passes_and_empty_index_passes(self):
        self.assertEqual([], self.call("guard", "demo", "you")["checked"])
        self.hold("a.txt")
        self.stage("a.txt")
        result = self.call("guard", "demo", "you")
        self.assertEqual([{"path": "a.txt", "status": "M", "module": "project",
                           "card": "mine", "attempt": self.mine, "holder": "you"}], result["checked"])
        self.assertIn("--no-verify", result["notice"])

    def test_expired_lease_holds_until_another_claim_is_accepted(self):
        self.hold("a.txt")
        self.stage("a.txt")
        state = self.call("board", "status")["state"]
        expires = next(c for c in state["cards"] if c["id"] == "mine")["holding"]["expires_at"]
        self.assertEqual("a.txt", self.call("guard", "demo", "you", now=expires + 1)["checked"][0]["path"])
        self.call("card", "claim", "demo", "mine", "other", now=expires)
        result = self.call("guard", "demo", "you", code=3, now=expires + 1)
        self.assertIn("a.txt (M): module project, not held by any live attempt", result.stderr)

    def test_unheld_refused_and_collective_live_holder_passes(self):
        """SHARED-TREE-1: unheld paths are refused; another live agent's staged file is committable."""
        self.stage("b.txt")
        self.refused("b.txt (M): module project, not held by any live attempt", "bb resource acquire")
        theirs = self.claim("theirs", "other")
        self.hold("b.txt", "theirs", "other", theirs)
        collective = self.call("guard", "demo", "you")["checked"]
        self.assertEqual([{"path": "b.txt", "status": "M", "module": "project",
                           "card": "theirs", "attempt": theirs, "holder": "other"}], collective)
        self.hold("a.txt")
        self.stage("a.txt")
        mixed = self.call("guard", "demo", "you")["checked"]
        self.assertEqual({"you", "other"}, {row["holder"] for row in mixed})
        self.assertEqual("b.txt", self.call("guard", "demo", "other")["checked"][1]["path"])
        pretty = subprocess.run([BB, "--pretty", "--color", "never", "guard", "demo", "you"],
                                cwd=self.repo, capture_output=True, text=True, check=True).stdout
        self.assertIn("a.txt", pretty)
        self.assertIn("@you", pretty)
        self.assertIn("b.txt", pretty)
        self.assertIn("@other", pretty)

    def test_unmapped_new_file_is_refused(self):
        self.hold("a.txt")
        self.stage("a.txt")
        self.stage("new.txt")
        self.refused("1 staged path", "new.txt (A): not in any module of demo",
                     "bb project configure")

    def test_deletion_and_both_rename_paths_are_refused(self):
        self.git("rm", "-q", "b.txt")
        self.refused("b.txt (D): module project, not held by any live attempt")
        self.git("reset", "-q")
        self.git("checkout", "--", "b.txt")
        self.git("mv", "b.txt", "moved.txt")
        self.refused("2 staged path", "b.txt (R): module project, not held by any live attempt",
                     "moved.txt (R): not in any module")
        self.hold("b.txt")
        self.assertNotIn("b.txt (R)", self.refused("moved.txt (R)"))

    def test_identity_and_unreadable_board_fail_closed(self):
        self.call("guard", "demo", code=2)
        self.call("guard", "absent", "you", code=2)
        self.call("guard", "demo", "absent", code=2)
        self.git("config", "botboard.agent", "you")
        self.assertEqual("you", self.call("guard", "demo")["agent"])
        tree = self.git("hash-object", "-t", "tree", "-w", "/dev/null").stdout.strip()
        commit = self.git("commit-tree", "-m", "board without state", tree)
        self.git("update-ref", "refs/heads/botboard", commit.stdout.strip())
        result = self.call("guard", "demo", "you", code=4)
        self.assertEqual("", result.stdout)

    def test_hook_refuses_and_allows_a_real_commit(self):
        self.git("config", "botboard.agent", "you")
        self.git("config", "core.hooksPath", ".githooks")
        (self.repo / ".githooks").mkdir()
        content = "#!/bin/sh\\nexec " + shlex.quote(BB) + " guard demo\\n"
        install = ('hook="$(git rev-parse --git-path hooks)/pre-commit"; [ -e "$hook" ] || '
                   '{ printf \'' + content + '\' > "$hook" && chmod +x "$hook"; }')
        subprocess.run(["sh", "-c", install], cwd=self.repo, check=True)
        self.assertTrue(os.access(self.repo / ".githooks/pre-commit", os.X_OK))
        head = self.git("rev-parse", "HEAD").stdout
        self.stage("a.txt")
        denied = self.git("commit", "-qm", "unheld", check=False)
        self.assertNotEqual(0, denied.returncode)
        self.assertIn("a.txt (M)", denied.stderr)
        self.assertEqual(head, self.git("rev-parse", "HEAD").stdout)
        self.hold("a.txt")
        self.git("commit", "-qm", "held")
        self.assertNotEqual(head, self.git("rev-parse", "HEAD").stdout)

    def bulk(self, *selection, operation="bulk", code=0):
        return self.call("--operation", operation, "resource", "acquire", "demo", "mine",
                         "you", self.mine, *selection, code=code)

    def test_bulk_one_commit_and_retry(self):
        """C2-BULK-1: a duplicate-free set has one receipt and one publication."""
        before = self.git("rev-parse", "botboard").stdout.strip()
        source = self.git("rev-parse", "HEAD").stdout
        index = (self.repo / ".git/index").read_bytes()
        result = self.bulk("file", "b.txt", "a.txt", "a.txt")
        self.assertEqual(["a.txt", "b.txt"], result["result"]["resources"])
        self.assertEqual("1", self.git("rev-list", "--count", before + "..botboard").stdout.strip())
        accepted = self.git("rev-parse", "botboard").stdout
        self.assertEqual(result, self.bulk("file", "b.txt", "a.txt", "a.txt"))
        self.assertEqual(accepted, self.git("rev-parse", "botboard").stdout)
        self.assertEqual(source, self.git("rev-parse", "HEAD").stdout)
        self.assertEqual(index, (self.repo / ".git/index").read_bytes())

    def test_bulk_conflicts_are_atomic_and_named(self):
        """C2-BULK-1: scope and ownership failures cannot publish a valid prefix."""
        theirs = self.claim("theirs", "other")
        self.hold("b.txt", "theirs", "other", theirs)
        before = self.git("rev-parse", "botboard").stdout
        index = (self.repo / ".git/index").read_bytes()
        failure = self.bulk("file", "a.txt", "b.txt", "unmapped.txt", code=3)
        self.assertIn("b.txt: Resource held by another attempt", failure.stderr)
        self.assertIn("unmapped.txt: Resource outside permitted surface", failure.stderr)
        self.assertEqual(before, self.git("rev-parse", "botboard").stdout)
        self.assertEqual(index, (self.repo / ".git/index").read_bytes())
        resources = self.call("board", "status")["state"]["resources"]
        self.assertEqual(["b.txt"], [r["name"] for r in resources])

    def test_bulk_staged_selection_and_changed_retry(self):
        """C2-BULK-1: selectors bind the observed paths, never the live index."""
        before = self.git("rev-parse", "botboard").stdout
        self.bulk("--staged", code=2)
        self.assertEqual(before, self.git("rev-parse", "botboard").stdout)
        self.stage("a.txt")
        first = self.bulk("--staged")
        self.assertEqual(["a.txt"], first["result"]["resources"])
        self.assertEqual(first, self.bulk("--staged"))
        self.stage("b.txt")
        before = self.git("rev-parse", "botboard").stdout
        self.assertIn("Operation ID already used", self.bulk("--staged", code=3).stderr)
        self.assertEqual(before, self.git("rev-parse", "botboard").stdout)
        result = self.bulk("--staged", operation="more")
        self.assertEqual(["a.txt", "b.txt"], result["result"]["resources"])
        self.assertEqual(2, len(self.call("guard", "demo", "you")["checked"]))

    def test_bulk_staged_rename_and_module(self):
        """C2-BULK-1: reuse guard rename paths and the registered module inventory."""
        self.git("rm", "b.txt")
        self.git("commit", "-qm", "Remove rename destination")
        self.git("mv", "a.txt", "b.txt")
        self.assertTrue(self.git("diff", "--cached", "--name-status").stdout.startswith("R"))
        result = self.bulk("--staged")
        self.assertEqual(["a.txt", "b.txt"], result["result"]["resources"])
        self.call("guard", "demo", "you")
        result = self.bulk("--module", "project", operation="module")
        project = self.call("board", "status")["state"]["projects"][0]
        self.assertEqual(sorted(project["modules"]["project"]), result["result"]["resources"])

    def test_bulk_rejects_stale_attempt(self):
        """C2-BULK-1: the bulk path grants no authority to a superseded holder."""
        card = next(c for c in self.call("board", "status")["state"]["cards"] if c["id"] == "mine")
        self.call("card", "claim", "demo", "mine", "other", now=card["holding"]["expires_at"])
        before = self.git("rev-parse", "botboard").stdout
        self.assertIn("Current holder", self.bulk("file", "a.txt", "b.txt", code=3).stderr)
        self.assertEqual(before, self.git("rev-parse", "botboard").stdout)

    def test_guard_validates_indexed_schematic_not_worktree(self):
        """STUDIO-MAP-1: an unstaged repair cannot conceal a rejected staged schematic."""
        (self.repo / "scratch").mkdir()
        self.call("card", "release", "demo", "mine", "you", self.mine, "scratch")
        config = self.repo / ".botboard/project.json"
        settings = json.loads(config.read_text())
        settings["modules"]["project"].append(".botboard/studio.json")
        config.write_text(json.dumps(settings))
        self.call("project", "configure")
        self.mine = self.call("card", "claim", "demo", "mine", "you")["operation_id"]
        self.bulk("--module", "project")
        path = self.repo / ".botboard/studio.json"
        valid = dict(format=1, nodes=[dict(id="project/logical", parent="project", files=["a.txt"])])
        invalid = dict(format=1, nodes=[dict(id="project/logical", parent="project", files=["missing.txt"])])
        path.write_text(json.dumps(invalid))
        self.git("add", ".botboard", "AGENTS.md")
        path.write_text(json.dumps(valid))
        before = self.git("rev-parse", "botboard").stdout
        index = (self.repo / ".git/index").read_bytes()
        result = self.call("guard", "demo", "you", code=2)
        self.assertIn("Node project/logical", result.stderr)
        self.assertIn("missing.txt", result.stderr)
        self.assertEqual(before, self.git("rev-parse", "botboard").stdout)
        self.assertEqual(index, (self.repo / ".git/index").read_bytes())
        self.git("add", ".botboard/studio.json")
        path.write_text(json.dumps(invalid))
        self.call("guard", "demo", "you")


if __name__ == "__main__":
    unittest.main()
