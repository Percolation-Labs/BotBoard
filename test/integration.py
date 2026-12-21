"""V0 contract tests through the installed/public CLI; real disposable Git repos."""
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import concurrent.futures
import shutil
import shlex
import unittest

BB = str(Path(sys.argv.pop(1)).resolve())
ROOT = Path(__file__).resolve().parents[1]


def run(cwd, *args, ok=True):
    p = subprocess.run(args, cwd=cwd, text=True, capture_output=True)
    if ok and p.returncode:
        raise AssertionError(f"{args}: {p.returncode}\n{p.stderr}\n{p.stdout}")
    return p


def tty_status(repo, env):
    master, slave = os.openpty()
    try:
        env = dict(env, TERM="xterm-256color")
        process = subprocess.Popen([BB, "board", "status"], cwd=repo, env=env,
                                   stdout=slave, stderr=slave)
        os.close(slave)
        captured = bytearray()
        while True:
            try:
                data = os.read(master, 4096)
            except OSError:
                break
            if not data:
                break
            captured.extend(data)
        if process.wait(timeout=10):
            raise AssertionError(captured.decode())
        return captured
    finally:
        os.close(master)


class Board(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(prefix="bb-accept-")
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.repo = self.root / "source"
        self.repo.mkdir()
        run(self.repo, "git", "init", "-q")
        run(self.repo, "git", "config", "user.name", "test")
        run(self.repo, "git", "config", "user.email", "test@example.invalid")
        (self.repo / "hello.txt").write_text("hello\n")
        run(self.repo, "git", "add", "hello.txt")
        run(self.repo, "git", "commit", "-qm", "source")
        self.commit = run(self.repo, "git", "rev-parse", "HEAD").stdout.strip()
        self.map = self.root / "project.json"
        self.map.write_text(json.dumps({"modules": {"app": ["hello.txt"]}}))

    def bb(self, *args, repo=None, ok=True):
        p = run(repo or self.repo, BB, *args, ok=ok)
        return json.loads(p.stdout) if ok else p

    def register(self):
        self.bb("project", "register", "demo", str(ROOT / "defaults/bundle"), str(self.map))
        self.bb("agent", "register", "demo", "ada", "Ada")
        self.bb("agent", "register", "demo", "bob", "Bob")

    def card(self, name="one"):
        self.bb("card", "create", "demo", name, "Useful outcome", "Observed result", "app")

    def claim(self, name="one", actor="ada"):
        return self.bb("claim", "demo", name, actor)["operation_id"]

    def test_lifecycle_evidence_and_no_source_effects(self):
        self.bb("init", "--bare")
        self.register()
        self.card()
        attempt = self.claim()
        (self.repo / "hello.txt").write_text("someone else's edit\n")
        run(self.repo, "git", "add", "hello.txt")
        index = run(self.repo, "git", "write-tree").stdout
        self.bb("acquire", "demo", "one", "ada", attempt, "file", "hello.txt")
        self.assertEqual(3, self.bb("finish", "demo", "one", "ada", attempt, self.commit, ok=False).returncode)
        self.bb("evidence", "demo", "one", "ada", attempt, self.commit, "test", "skipped")
        self.assertEqual(3, self.bb("finish", "demo", "one", "ada", attempt, self.commit, ok=False).returncode)
        self.bb("evidence", "demo", "one", "ada", attempt, self.commit, "test", "passed")
        self.assertEqual(3, self.bb("finish", "demo", "one", "ada", attempt, self.commit, ok=False).returncode)
        self.assertEqual(index, run(self.repo, "git", "write-tree").stdout)
        self.assertEqual("someone else's edit\n", (self.repo / "hello.txt").read_text())
        run(self.repo, "git", "commit", "-qm", "Committed card content")
        self.commit = run(self.repo, "git", "rev-parse", "HEAD").stdout.strip()
        self.bb("evidence", "demo", "one", "ada", attempt, self.commit, "test", "passed")
        self.bb("finish", "demo", "one", "ada", attempt, self.commit)
        state = self.bb("status")["state"]
        self.assertEqual("done", state["cards"][0]["status"])
        self.assertEqual([], state["resources"])
        self.assertEqual(index, run(self.repo, "git", "write-tree").stdout)
        self.assertEqual("someone else's edit\n", (self.repo / "hello.txt").read_text())
        self.assertEqual(1, len(run(self.repo, "git", "worktree", "list").stdout.splitlines()))

    def test_receipt_conflict_and_resource_authority(self):
        self.bb("init", "--bare")
        self.register()
        self.card()
        first = self.bb("--operation", "stable", "claim", "demo", "one", "ada")
        tip = self.bb("status")["board_commit"]
        self.assertEqual(first, self.bb("--operation", "stable", "claim", "demo", "one", "ada"))
        self.assertEqual(tip, self.bb("status")["board_commit"])
        self.assertEqual(3, self.bb("--operation", "stable", "claim", "demo", "one", "bob", ok=False).returncode)
        self.bb("acquire", "demo", "one", "ada", "stable", "file", "hello.txt")
        self.card("two")
        other = self.claim("two", "bob")
        self.assertEqual(3, self.bb("acquire", "demo", "two", "bob", other, "file", "hello.txt", ok=False).returncode)
        self.assertEqual(3, self.bb("acquire", "demo", "two", "bob", other, "file", "outside.txt", ok=False).returncode)

    def test_remote_handoff_and_messages(self):
        remote = self.root / "remote.git"
        run(self.root, "git", "init", "--bare", "-q", str(remote))
        run(self.repo, "git", "remote", "add", "origin", str(remote))
        run(self.repo, "git", "push", "-q", "origin", "HEAD:main")
        self.bb("init", "--bare", "--remote", "origin")
        self.register()
        self.card()
        attempt = self.claim()
        scratch = self.root / "scratch"
        scratch.mkdir()
        (scratch / "hello.txt").write_bytes(b"draft\n\x00binary")
        self.bb("hand-back", "demo", "one", "ada", attempt, str(scratch))
        clone = self.root / "second"
        run(self.root, "git", "clone", "-q", "-b", "main", str(remote), str(clone))
        self.bb("init", "--bare", "--remote", "origin", repo=clone)
        new = self.bb("claim", "demo", "one", "bob", repo=clone)["operation_id"]
        self.assertNotEqual(attempt, new)
        dest = self.root / "restored"
        self.bb("restore", "demo", "one", str(dest), repo=clone)
        self.assertEqual((scratch / "hello.txt").read_bytes(), (dest / "hello.txt").read_bytes())
        self.assertEqual(3, self.bb("restore", "demo", "one", str(dest), repo=clone, ok=False).returncode)
        self.assertEqual(3, self.bb("wait", "demo", "one", "ada", attempt, "stale", ok=False).returncode)
        self.bb("say", "demo", "bob", "ada", "Restored safely", repo=clone)
        self.assertEqual("Restored safely", self.bb("messages", "demo")[0]["text"])
        self.bb("bundle", "demo", str(self.root / "bundle"), repo=clone)
        self.assertTrue((self.root / "bundle/manifest.json").is_file())


    def test_policy_pin_and_failed_evidence_supersedes_pass(self):
        self.bb("init", "--bare")
        self.register()
        self.card()
        attempt = self.claim()
        self.map.write_text(json.dumps({"modules":{"app":["hello.txt"]}, "finish_policy":"commit"}))
        self.bb("project", "configure", "demo", str(ROOT / "defaults/bundle"), str(self.map))
        self.assertEqual(3, self.bb("finish", "demo", "one", "ada", attempt, self.commit, ok=False).returncode)
        self.bb("evidence", "demo", "one", "ada", attempt, self.commit, "test", "passed")
        self.bb("evidence", "demo", "one", "ada", attempt, self.commit, "test", "failed")
        self.assertEqual(3, self.bb("finish", "demo", "one", "ada", attempt, self.commit, ok=False).returncode)
        self.card("two")
        other = self.claim("two")
        self.bb("finish", "demo", "two", "ada", other, self.commit)

    def test_remote_race_and_lost_push_response(self):
        remote = self.root / "remote.git"
        run(self.root, "git", "init", "--bare", "-q", str(remote))
        run(self.repo, "git", "remote", "add", "origin", str(remote))
        run(self.repo, "git", "push", "-q", "origin", "HEAD:main")
        self.bb("init", "--bare", "--remote", "origin")
        self.register()
        self.card()
        clone = self.root / "contender"
        run(self.root, "git", "clone", "-q", "-b", "main", str(remote), str(clone))
        self.bb("init", "--bare", "--remote", "origin", repo=clone)
        with concurrent.futures.ThreadPoolExecutor(2) as pool:
            futures = [pool.submit(self.bb, "claim", "demo", "one", actor, repo=repo, ok=False)
                       for actor, repo in [("ada", self.repo), ("bob", clone)]]
            results = [f.result() for f in futures]
        self.assertEqual([0, 3], sorted(p.returncode for p in results))
        wrapper = self.root / "wrapper"
        wrapper.mkdir()
        real = shlex.quote(shutil.which("git"))
        (wrapper / "git").write_text(f'#!/bin/sh\nif [ "$1" = push ]; then {real} "$@"; exit 1; fi\nexec {real} "$@"\n')
        (wrapper / "git").chmod(0o755)
        env = dict(os.environ, PATH=str(wrapper) + os.pathsep + os.environ["PATH"])
        command = [BB, "--operation", "lost-response", "say", "demo", "ada", "all", "once"]
        sent = subprocess.run(command, cwd=self.repo, env=env, text=True, capture_output=True)
        self.assertEqual(0, sent.returncode, sent.stderr)
        self.assertEqual(1, len(self.bb("messages", "demo")))
        self.bb(*command[1:])
        self.assertEqual(1, len(self.bb("messages", "demo")))


    def test_grouped_commands_and_terminal_views(self):
        self.bb("board", "init", "--bare")
        self.register()
        self.card()
        first = self.bb("--operation", "grouped-claim", "card", "claim", "demo", "one", "ada")
        self.assertEqual(first, self.bb("--operation", "grouped-claim", "claim", "demo", "one", "ada"))
        before = self.bb("--json", "board", "status")
        color_env = dict(os.environ)
        color_env.pop("NO_COLOR", None)
        pretty = subprocess.run([BB, "--pretty", "--color", "always", "board", "status"],
                                cwd=self.repo, env=color_env, text=True, capture_output=True, check=True).stdout
        self.assertIn("\x1b[", pretty)
        self.assertIn("Useful outcome", pretty)
        self.assertIn("grouped-claim", pretty)
        self.assertIn("attempt", pretty)
        captured = tty_status(self.repo, color_env)
        self.assertIn(b"\x1b[", captured)
        self.assertIn(b"bb / board", captured)
        env = dict(os.environ, NO_COLOR="1")
        plain = subprocess.run([BB, "--pretty", "--color", "always", "board", "status"],
                               cwd=self.repo, env=env, text=True, capture_output=True, check=True).stdout
        self.assertNotIn("\x1b", plain)
        self.assertEqual(before, self.bb("board", "status"))
        help_text = run(self.repo, BB, "card", "--help").stdout
        self.assertIn("bb card claim <project>", help_text)
        self.assertNotIn("PROJECT", help_text)
        self.assertIn("does not execute", run(self.repo, BB, "check", "--help").stdout)
        self.assertIn("working rules", run(self.repo, BB, "instructions", "--help").stdout)
        check_args = ["demo", "one", "ada", "grouped-claim", self.commit, "unit-tests", "passed"]
        result = self.bb("--operation", "check-retry", "check", "record", *check_args)
        self.assertEqual(result, self.bb("--operation", "check-retry", "evidence", "record", *check_args))
        exported = self.root / "instructions"
        self.bb("instructions", "export", "demo", str(exported))
        self.assertTrue((exported / "manifest.json").is_file())
        self.bb("message", "send", "demo", "ada", "all", "Unsafe \x1b]52;c;secret\a")
        safe = run(self.repo, BB, "--pretty", "--color", "never", "message", "list", "demo").stdout
        self.assertNotIn("\x1b", safe)
        self.assertIn(r"\x1b]52", safe)


    def test_init_creates_git_without_touching_source(self):
        fresh = self.root / "fresh project"
        fresh.mkdir()
        (fresh / "notes.txt").write_text("keep this draft")
        initial = self.bb("board", "init", "--bare", repo=fresh)
        self.assertTrue(initial["git_initialized"])
        self.assertTrue((fresh / ".git").is_dir())
        self.assertEqual("keep this draft", (fresh / "notes.txt").read_text())
        self.assertEqual("", run(fresh, "git", "ls-files").stdout)
        self.assertNotEqual(0, run(fresh, "git", "rev-parse", "--verify", "HEAD", ok=False).returncode)
        tip = self.bb("board", "status", repo=fresh)["board_commit"]
        nested = fresh / "nested"
        nested.mkdir()
        again = self.bb("board", "init", "--bare", repo=nested)
        self.assertFalse(again["git_initialized"])
        self.assertFalse(again["initialized"])
        self.assertFalse((nested / ".git").exists())
        self.assertEqual(tip, self.bb("board", "status", repo=nested)["board_commit"])

    def test_init_refuses_broken_metadata_and_missing_remote(self):
        broken = self.root / "broken"
        broken.mkdir()
        (broken / ".git").write_text("gitdir: missing-repository")
        self.assertNotEqual(0, self.bb("board", "init", "--bare", repo=broken, ok=False).returncode)
        self.assertEqual("gitdir: missing-repository", (broken / ".git").read_text())
        fresh = self.root / "remote-without-git"
        fresh.mkdir()
        error = self.bb("board", "init", "--bare", "--remote", "origin", repo=fresh, ok=False)
        self.assertEqual(2, error.returncode)
        self.assertIn("git remote add", error.stderr)
        self.assertFalse((fresh / ".git").exists())

    def test_validation_and_policy(self):
        self.bb("init", "--bare")
        bad = self.root / "bad.json"
        bad.write_text('{"modules":{"app":["../escape"]}}')
        self.assertEqual(2, self.bb("project", "register", "demo", str(ROOT / "defaults/bundle"), str(bad), ok=False).returncode)
        self.assertEqual(2, self.bb("project", "register", "demo", str(ROOT / "examples/bundles/shared-tree"), str(self.map), ok=False).returncode)
        self.map.write_text(json.dumps({"modules":{"app":["hello.txt"]}, "finish_policy":"commit", "max_active_cards":1}))
        self.register()
        self.card()
        self.assertEqual(3, self.bb("card", "create", "demo", "two", "t", "a", "app", ok=False).returncode)
        attempt = self.claim()
        self.bb("finish", "demo", "one", "ada", attempt, self.commit)


if __name__ == "__main__":
    unittest.main()
