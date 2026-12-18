"""Local wake-ups are advisory. Only Git grants an attempt."""
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time
import unittest

BB = str(Path(sys.argv.pop(1)).resolve())


class Coordination(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.repo = self.root / "source"
        self.repo.mkdir()
        self.call("init", "demo")
        self.call("agent", "register", "demo", "alice", "Alice")

    def call(self, *args, code=0, **kw):
        p = subprocess.run([BB, "--json", *args], cwd=self.repo, capture_output=True,
                           text=True, timeout=20, **kw)
        self.assertEqual(code, p.returncode, p.stderr)
        if not code:
            return json.loads(p.stdout)

    def start(self, *args):
        p = subprocess.Popen([BB, *args], cwd=self.repo, stdout=subprocess.PIPE, text=True)
        self.addCleanup(p.communicate, timeout=5)
        self.addCleanup(p.kill)
        return p

    def create(self, name, **kw):
        return self.call("card", "create", "demo", name, "Title", "Checks", "project", **kw)

    def test_claim(self):
        self.call("agent", "next", "demo", "alice", "unknown", code=2)
        self.call("agent", "next", "demo", "missing", "project", code=2)
        self.call("agent", "register", "demo", "bob", "Bob")
        workers = [self.start("agent", "next", "demo", name, "project")
                   for name in ("alice", "bob")]
        time.sleep(.5)
        self.create("first")
        for _ in range(200):
            if any(worker.poll() is not None for worker in workers):
                break
            time.sleep(.05)
        self.assertEqual(sum(p.poll() is not None for p in workers), 1)
        self.create("second")
        receipts = [json.loads(p.communicate(timeout=20)[0]) for p in workers]
        self.assertEqual({r["card"] for r in receipts}, {"first", "second"})
        for r, name in zip(receipts, ("alice", "bob")):
            self.assertEqual(r["claim"]["result"]["holding"]["agent"], name)
            self.assertTrue(r["guide"])
        self.create("third")
        result = self.call("agent", "next", "demo", "alice", "project")
        self.assertEqual(result["card"], "third")

    def test_failed_handler(self):
        self.call("coordinator", "enable", "demo", sys.executable, "-c", "import sys; sys.exit(23)")
        self.create("still-accepted")
        for _ in range(30):
            status = self.call("coordinator", "status", "demo")
            if status["handler"]["last_exit"] == 23:
                break
            time.sleep(.05)
        self.assertEqual(status["handler"]["last_exit"], 23)
        self.assertEqual(status["inbox"]["open"][0]["card"], "still-accepted")
        self.call("coordinator", "disable", "demo")

    def test_watch(self):
        import select
        watcher = self.start("coordinator", "watch", "demo")

        def event():
            self.assertTrue(select.select([watcher.stdout], [], [], 10)[0])
            return json.loads(watcher.stdout.readline())

        self.assertEqual(event()["open"], [])
        self.create("work")
        self.assertEqual(event()["open"][0]["card"], "work")
        self.call("message", "send", "demo", "alice", "all", "hello")
        self.assertTrue(event()["message"])

    def make_handler(self):
        log = self.root / "events"
        handler = self.root / "handler.py"
        handler.write_text("""
import json, os, sys, time
from pathlib import Path
print('ignore handler output')
assert os.environ['BB_PROJECT'] == 'demo'
assert os.getcwd() == sys.argv[2]
assert sys.argv[3] == '$HOME'
with open(sys.argv[1], 'a') as f:
    print(Path(os.environ['BB_WAKE_FILE']).read_text(), file=f)
time.sleep(.4)
""")
        return log, handler

    def test_local_handler(self):
        log, handler = self.make_handler()

        def events(n):
            for _ in range(200):
                rows = log.read_text().splitlines() if log.exists() else []
                if len(rows) >= n:
                    self.assertEqual(len(rows), n)
                    return json.loads(rows[-1])
                time.sleep(.05)
            self.fail("missing coordinator notification")

        self.call("coordinator", "enable", "demo", "./handler", code=2)
        self.call("coordinator", "enable", "demo", sys.executable, str(handler),
                  str(log), str(self.repo.resolve()), "$HOME")
        self.assertEqual(events(1)["open"], [])
        self.create("one", env=dict(os.environ, BB_COORDINATOR_CHILD="1"))
        subprocess.run([BB], cwd=self.repo, check=True, capture_output=True)
        self.assertEqual(events(2)["open"][0]["card"], "one")
        for _ in range(3):
            self.call("board", "status")
        time.sleep(.5)
        events(2)
        self.call("message", "send", "demo", "alice", "all", "coordinator")
        self.assertTrue(events(3)["message"])
        self.call("coordinator", "wake", "demo")
        events(4)
        self.call("coordinator", "disable", "demo")
        self.create("two")
        time.sleep(.6)
        events(4)
        self.assertFalse(self.call("coordinator", "status", "demo")["handler"]["enabled"])


if __name__ == "__main__":
    unittest.main()
