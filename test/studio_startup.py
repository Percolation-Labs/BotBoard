"""Installed Studio lifecycle: project ownership, custom ports and restarts."""
import json
import os
from pathlib import Path
import socket
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.request
import unittest

BB = Path(sys.argv.pop(1)).resolve()
STUDIO = BB.parent.parent / "share/botboard/studio"


def free_port():
    with socket.socket() as sock:
        sock.bind(("127.0.0.1", 0))
        return sock.getsockname()[1]


class Startup(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory(prefix="bb-studio-startup-")
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        subprocess.run([BB, "init"], cwd=self.root, check=True,
                       stdout=subprocess.DEVNULL)

    def launch(self, port):
        log = open(self.root / f"server-{port}.log", "a")
        self.addCleanup(log.close)
        process = subprocess.Popen(
            [STUDIO / "server/main", "--root", self.root, "--port", str(port),
             "--assets", STUDIO / "dist"], cwd=self.root,
            env={**os.environ, "BB_BIN": str(BB)}, stdout=log, stderr=log)
        self.addCleanup(self.stop, process)
        return process

    def stop(self, process):
        if process.poll() is None:
            process.terminate()
            process.wait(timeout=10)

    def ready(self, port, process):
        for _ in range(100):
            self.assertIsNone(process.poll(), "Studio exited before becoming ready")
            try:
                with urllib.request.urlopen(
                        f"http://127.0.0.1:{port}/v1/views/local", timeout=1) as response:
                    json.load(response)
                return
            except OSError:
                time.sleep(.1)
        self.fail("Studio did not become ready")

    def repeat(self, *args):
        return subprocess.run([BB, "studio", *args, "--no-open"], cwd=self.root,
                              text=True, capture_output=True, timeout=5)

    def test_custom_port_and_duplicate_launch(self):
        port = free_port()
        process = self.launch(port)
        self.ready(port, process)
        token = (self.root / ".studio-token").read_text()
        for args in [(), ("--port", str(port))]:
            result = self.repeat(*args)
            self.assertEqual(0, result.returncode, result.stderr)
            self.assertIn(f":{port}/", result.stdout)
        other = free_port()
        result = self.repeat("--port", str(other))
        self.assertNotEqual(0, result.returncode)
        self.assertIn(f":{port}/", result.stderr)
        duplicate = self.launch(other)
        self.assertNotEqual(0, duplicate.wait(timeout=10))
        self.assertEqual(token, (self.root / ".studio-token").read_text())
        self.ready(port, process)

    def test_restart_rotates_token_and_port(self):
        port = free_port()
        process = self.launch(port)
        self.ready(port, process)
        old = (self.root / ".studio-token").read_text()
        self.stop(process)
        other = free_port()
        restarted = self.launch(other)
        self.ready(other, restarted)
        self.assertNotEqual(old, (self.root / ".studio-token").read_text())
        self.assertIn(f":{other}/", self.repeat().stdout)
        request = urllib.request.Request(f"http://127.0.0.1:{other}/mcp",
                                         headers={"Authorization": f"Bearer {old}"})
        with self.assertRaises(urllib.error.HTTPError) as caught:
            urllib.request.urlopen(request, timeout=5)
        self.assertEqual(403, caught.exception.code)

    def test_lock_symlink_is_not_overwritten(self):
        target = self.root / "keep.txt"
        target.write_text("keep me")
        (self.root / ".studio-log").symlink_to(target)
        process = self.launch(free_port())
        self.assertNotEqual(0, process.wait(timeout=10))
        self.assertEqual("keep me", target.read_text())

    def stop_root_studio(self, root):
        out = subprocess.run(["pgrep", "-f", str(root.resolve())],
                             capture_output=True, text=True).stdout
        for line in out.splitlines():
            if line.strip().isdigit():
                try:
                    os.kill(int(line.strip()), 15)
                except OSError:
                    pass

    def test_bb_studio_detaches_pipes_excludes_runtime_and_preserves_project_id(self):
        """bb studio returns promptly under captured pipes, hides runtime files, and keeps mixed-case IDs."""
        temporary = tempfile.TemporaryDirectory(prefix="bb-studio-My_App_")
        self.addCleanup(temporary.cleanup)
        repo = Path(temporary.name) / "My_App_2026"
        repo.mkdir()
        subprocess.run([BB, "init"], cwd=repo, check=True, stdout=subprocess.DEVNULL)
        port = free_port()
        self.addCleanup(self.stop_root_studio, repo)
        launched = subprocess.run(
            [BB, "studio", "--port", str(port), "--no-open"],
            cwd=repo, text=True, capture_output=True, timeout=5)
        self.assertEqual(0, launched.returncode, launched.stderr)
        self.assertIn(f":{port}/", launched.stdout)
        view = None
        for _ in range(100):
            try:
                with urllib.request.urlopen(
                        f"http://127.0.0.1:{port}/v1/views/local", timeout=1) as response:
                    view = json.load(response)
                break
            except OSError:
                time.sleep(.1)
        self.assertIsNotNone(view, "Studio launched via bb studio did not become ready")
        self.assertEqual("My_App_2026", view["project"])
        status = subprocess.run(
            ["git", "status", "--porcelain"], cwd=repo, text=True, capture_output=True, check=True
        ).stdout
        self.assertNotIn(".studio-log", status)
        self.assertNotIn(".studio-token", status)

    def test_bb_studio_refuses_dangling_lock_symlink_and_unborn_head(self):
        """STUDIO-LOCK-1: bb studio never follows .studio-log symlinks and reports immediate startup crashes."""
        temporary = tempfile.TemporaryDirectory(prefix="bb-studio-symlink-")
        self.addCleanup(temporary.cleanup)
        repo = Path(temporary.name) / "demo"
        repo.mkdir()
        subprocess.run([BB, "init"], cwd=repo, check=True, stdout=subprocess.DEVNULL)
        victim = Path(temporary.name) / "victim.txt"
        (repo / ".studio-log").symlink_to(victim)
        bad = subprocess.run(
            [BB, "studio", "--port", str(free_port()), "--no-open"],
            cwd=repo, text=True, capture_output=True, timeout=10)
        self.assertNotEqual(0, bad.returncode)
        self.assertFalse(victim.exists(), "bb studio followed dangling .studio-log symlink!")

        unborn = Path(temporary.name) / "unborn"
        unborn.mkdir()
        subprocess.run([BB, "init", "--bare"], cwd=unborn, check=True, stdout=subprocess.DEVNULL)
        crashed = subprocess.run(
            [BB, "studio", "--port", str(free_port()), "--no-open"],
            cwd=unborn, text=True, capture_output=True, timeout=10)
        self.assertNotEqual(0, crashed.returncode,
                            f"bb studio silently exited 0 on unborn HEAD! stdout={crashed.stdout!r}")
        self.assertNotIn("Starting BotBoard Studio", crashed.stdout)


if __name__ == "__main__":
    unittest.main()
