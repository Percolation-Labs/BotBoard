"""ROLE-1 and SESSION-1. Real Git, deterministic provider CLIs, no paid accounts."""
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time
import unittest

BB = str(Path(sys.argv.pop(1)).resolve())
PROGRAM = r'''
import json, pathlib, sys, time
base = pathlib.Path(__file__).parent
prompt = sys.stdin.read()
with (base / 'log').open('a') as log:
    print(json.dumps([sys.argv, prompt]), file=log)
for _ in range(400):
    if not (base / 'hold').exists():
        break
    time.sleep(.05)
if (base / 'fail').exists():
    sys.exit(23)
if pathlib.Path(sys.argv[0]).name == 'claude':
    print(json.dumps(dict(session_id='76543210-1234-4321-8123-0123456789ab', result='Review from Claude')))
else:
    print(json.dumps(dict(type='thread.started', thread_id='76543210-1234-4321-8123-0123456789ab')))
    item = dict(type='agent_message', text='Review from Codex')
    print(json.dumps(dict(type='item.completed', item=item)))
'''


class Role(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.repo = self.root / "repo"
        self.repo.mkdir()
        for name in ["claude", "codex"]:
            file = self.root / name
            file.write_text("#!" + sys.executable + "\n" + PROGRAM)
            file.chmod(0o700)
        self.env = dict(os.environ, BOTBOARD_TEST_NOW='1000',
                        PATH=str(self.root) + os.pathsep + os.environ['PATH'])
        self.bb("init", "demo")

    def bb(self, *args, code=0):
        result = subprocess.run([BB, '--json', *args], capture_output=True, text=True,
                                env=self.env, cwd=self.repo, timeout=25)
        self.assertEqual(result.returncode, code, result.stderr)
        if code == 0:
            return json.loads(result.stdout)

    def role(self, action, *args, code=0):
        return self.bb("coordinator", action, "demo", *args, code=code)

    def settle(self, code=0):
        for _ in range(70):
            status = self.role("status")
            handler = status['handler']
            if not handler['running'] and handler['last_exit'] == code:
                if code or not status["pending"]:
                    return status
            time.sleep(.1)
        self.fail(status)

    def create(self):
        self.bb("card", "create", "demo", "feature", "Display greeting", "Visible", "project")

    def calls(self):
        file = self.root / "log"
        if not file.exists():
            return []
        return [json.loads(row) for row in file.read_text().splitlines()]

    def test_handoff(self):
        sid = '76543210-1234-4321-8123-0123456789ab'
        self.env.update(CLAUDE_CODE_SESSION_ID="invalid", CODEX_THREAD_ID=sid)
        self.role("register", "claude", "--current", code=2)
        self.assertEqual(self.role("join", "you")["join"], "vacant")
        self.bb("message", "send", "demo", "you", "all", "old-private-data")
        self.create()
        for name in ["claude", "codex"]:
            start = len(self.calls())
            args = ["--session", sid] if name == "claude" else ["--current"]
            self.role("register", name, *args)
            self.assertTrue(self.settle()["role"]["session_saved"])
            self.assertEqual(self.role("join", "you")["join"], "introduced")
            self.settle()
            self.assertEqual(self.role("join", "you")["join"], "already_joined")
            self.role("wake")
            self.settle()
            calls = self.calls()[start:]
            self.assertEqual(len(calls), 2)
            self.assertIn("Display greeting", calls[0][1])
            self.assertNotIn("old-private-data", calls[0][1])
            self.assertNotIn("Display greeting", calls[1][1])
            self.assertIn("available for work", calls[1][1])
            self.assertTrue(all(sid in argv for argv, _ in calls))
            self.assertNotIn(sid, json.dumps(self.bb("board", "status")))
            messages = self.bb("message", "list", "demo")
            self.assertEqual(messages[-1]["actor"], "coordinator")
            self.assertIn(name, messages[-1]["text"])
            self.assertIsNone(self.role("release")["role"])

    def test_claim_during_review(self):
        hold = self.root / 'hold'
        hold.touch()
        self.role("register", "codex")
        self.create()
        for _ in range(100):
            if self.calls():
                break
            time.sleep(.1)
        self.assertTrue(self.calls())
        self.role('reset', code=3)
        self.bb("card", "claim", "demo", "feature", "you")
        hold.unlink()
        self.settle()
        self.assertEqual(self.bb("message", "list", "demo"), [])
        self.role("release")

    def test_remote_owner(self):
        # A second machine sees the lease, but never inherits a provider binding.
        owner = self.repo
        other = self.root / "other"
        subprocess.run(["git", "clone", "-q", str(owner), str(other)], check=True)
        subprocess.run(["git", "config", "botboard.remote", "origin"], cwd=other, check=True)
        self.role("register", "claude")
        self.role("disable", code=3)
        self.env["BOTBOARD_TEST_NOW"] = "2000"
        self.assertEqual(self.role("renew")["role"]["expires_at"], 88400)
        self.settle()
        self.remote_request(owner, other)
        self.env["BOTBOARD_TEST_NOW"] = '88400'
        self.repo = owner
        self.role("renew", code=3)
        self.repo = other
        self.assertFalse(self.role("status")["role"]["active"])
        self.role("register", "codex")
        self.settle()
        self.repo = owner
        self.role("renew", code=3)
        current = self.role("release")["role"]
        self.assertEqual(current["provider"], "codex")
        self.assertFalse(current["local"])
        self.repo = other
        self.role("release")

    def remote_request(self, owner, other):
        watcher = subprocess.Popen([BB, "coordinator", "watch", "demo"], cwd=owner,
                                   env=self.env, stdout=subprocess.PIPE, text=True)
        try:
            self.assertEqual(json.loads(watcher.stdout.readline())["open"], [])
            self.repo = other
            self.assertFalse(self.role("status")["role"]["local"])
            self.role("register", "codex", code=3)
            self.role("release", code=3)
            self.create()
            for _ in range(50):
                if self.bb("message", "list", "demo"):
                    break
                time.sleep(.2)
            self.assertEqual(len(self.calls()), 1)
            self.assertEqual(len(self.bb("message", "list", "demo")), 1)
        finally:
            watcher.terminate()
            watcher.communicate(timeout=10)

    def test_failed_resume(self):
        self.role("register", "claude")
        self.role("register", "codex", code=3)
        self.create()
        self.settle()
        fail = self.root / "fail"
        fail.touch()
        self.bb("message", "send", "demo", "you", "all", "more")
        self.assertTrue(self.settle(4)["pending"])
        fail.unlink()
        self.role("reset")
        self.settle()
        self.assertNotIn("--resume", self.calls()[-1][0])
        self.assertEqual(len(self.bb("message", "list", "demo")), 3)
        self.role("release")


if __name__ == "__main__":
    unittest.main()
