"""HTML presentation through the CLI; no real browser or network required."""
import base64
import hashlib
import re
import json
import os
from pathlib import Path
import shlex
import stat
import subprocess
import sys
import tempfile
import unittest
from html.parser import HTMLParser

BB = str(Path(sys.argv.pop(1)).resolve())
ROOT = Path(__file__).resolve().parents[1]


class HtmlBoard(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(prefix="bb-html-")
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.repo = self.root / "project"
        self.repo.mkdir()
        self.call("board", "init", "--bare")

    def call(self, *args, env=None, code=0):
        result = subprocess.run([BB, "--json", *args], cwd=self.repo, env=env,
                                capture_output=True, text=True)
        self.assertEqual(code, result.returncode, result.stderr)
        return json.loads(result.stdout) if code == 0 else result

    def test_export_escapes_data_and_preserves_board_and_existing_file(self):
        for args in [["config", "user.name", "Test"], ["config", "user.email", "test@localhost"],
                     ["commit", "--allow-empty", "-qm", "source"]]:
            subprocess.run(["git", *args], cwd=self.repo, check=True, capture_output=True)
        config = self.root / "map.json"
        config.write_text('{"modules":{"app":[]}}')
        self.call("project", "register", "demo", str(ROOT / "examples/v0/bundle"), str(config))
        self.call("agent", "register", "demo", "ada", "Ada")
        payload = '<script>alert("unsafe")</script><img src=x onerror=alert(1)>'
        self.call("message", "send", "demo", "ada", "all", payload)
        self.call("card", "create", "demo", "surface-card", "Map the surface", "Visible claims", "app")
        attempt = self.call("card", "claim", "demo", "surface-card", "ada")["operation_id"]
        self.call("resource", "acquire", "demo", "surface-card", "ada", attempt, "contract", "app")
        before = self.call("board", "status")
        target = self.root / "board with spaces.html"
        result = self.call("board", "export", str(target))
        self.assertFalse(result["opened"])
        html = target.read_text()
        self.assertIn("&lt;script&gt;", html)
        self.assertNotIn(payload, html)
        script = re.search(r"<script>(.*?)</script>", html, re.S).group(1)
        digest = base64.b64encode(hashlib.sha256(script.encode()).digest()).decode()
        self.assertIn("sha256-" + digest, html)
        self.assertEqual(1, html.count("<script>"))
        self.assertEqual(7, html.count("role=tab "))
        self.assertIn("Surface", html)
        self.assertIn("Held resources · 1", html)
        self.assertIn(attempt, html)
        self.assertIn("Pinned policy", html)
        self.assertIn("No worktree or server is required", html)
        self.assertIn("manifest.json", html)
        self.assertIn("Accepted operations", html)
        self.assertIn("ada acquired contract app · surface-card", html)
        self.assertIn("Created card surface-card · Map the surface", html)
        self.assertIn(before["state"]["receipts"][0]["id"], html)
        self.assertNotIn("<img", html)
        self.assertIn(before["board_commit"], html)
        self.assertIn("Read-only snapshot", html)
        HTMLParser().feed(html)
        self.assertEqual(0o600, stat.S_IMODE(target.stat().st_mode))
        self.call("board", "export", str(target), code=3)
        self.assertEqual(html, target.read_text())
        self.assertEqual(before, self.call("board", "status"))

    def test_open_uses_managed_cache_and_reports_browser_failure(self):
        wrapper = self.root / "wrapper"
        wrapper.mkdir()
        marker = self.root / "opened-path"
        for opener in ["open", "xdg-open"]:
            script = wrapper / opener
            script.write_text("#!/bin/sh\nprintf '%s' \"$1\" > " + shlex.quote(str(marker)) + "\necho launcher-output\n")
            script.chmod(0o755)
        env = dict(os.environ, PATH=str(wrapper) + os.pathsep + os.environ["PATH"])
        before = self.call("board", "status")
        result = self.call("board", "open", env=env)
        self.assertTrue(result["opened"])
        path = Path(result["html"])
        self.assertEqual(path, Path(marker.read_text()))
        self.assertEqual((self.repo / ".git").resolve(), path.parent.resolve())
        self.assertIn("No projects yet", path.read_text())
        self.assertEqual(0o600, stat.S_IMODE(path.stat().st_mode))
        self.assertEqual(result["html"], self.call("board", "open", env=env)["html"])
        for opener in ["open", "xdg-open"]:
            (wrapper / opener).write_text("#!/bin/sh\nexit 9\n")
        failure = self.call("board", "open", env=env, code=4)
        self.assertIn(str(path), failure.stderr)
        self.assertTrue(path.is_file())
        self.assertEqual(before, self.call("board", "status"))


if __name__ == "__main__":
    unittest.main()
