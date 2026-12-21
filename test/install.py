"""Installer failure boundaries; accepts an actual locally built binary archive."""
import hashlib
import http.client
import io
import json
import os
from pathlib import Path
import shutil
import socket
import subprocess
import sys
import tarfile
import tempfile
import time
import urllib.request
import unittest

ARCHIVE = Path(sys.argv.pop(1)).resolve()
INSTALL = Path(__file__).resolve().parents[1] / "ci/install.sh"


class Install(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(prefix="bb-install-test-")
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.prefix = self.root / "prefix with spaces"

    def install(self, archive=ARCHIVE):
        return subprocess.run(["sh", str(INSTALL), "--archive", str(archive), "--prefix", str(self.prefix)],
                              text=True, capture_output=True)

    def test_install_upgrade_and_failed_upgrade(self):
        first = self.install()
        self.assertEqual(0, first.returncode, first.stderr)
        old = (self.prefix / "bin/bb").resolve()
        second = self.install()
        self.assertEqual(0, second.returncode, second.stderr)
        current = (self.prefix / "bin/bb").resolve()
        self.assertNotEqual(old, current)
        self.assertTrue(old.exists())
        bad = self.root / "bad.tar.gz"
        shutil.copyfile(ARCHIVE, bad)
        Path(str(bad) + ".sha256").write_text("0" * 64 + "  bad.tar.gz\n")
        self.assertNotEqual(0, self.install(bad).returncode)
        self.assertEqual(current, (self.prefix / "bin/bb").resolve())
        result = subprocess.run([str(current), "--version"], capture_output=True, text=True)
        self.assertEqual(0, result.returncode)
        version = (INSTALL.parent.parent / "VERSION").read_text().strip()
        import hashlib
        digest = hashlib.md5(current.read_bytes()).hexdigest()[:12]
        self.assertEqual(f"bb {version} (build {digest})", result.stdout.strip())

    def test_unrelated_binary_is_preserved(self):
        (self.prefix / "bin").mkdir(parents=True)
        (self.prefix / "bin/bb").write_text("not ours")
        self.assertNotEqual(0, self.install().returncode)
        self.assertEqual("not ours", (self.prefix / "bin/bb").read_text())

    def test_unrelated_symlink_is_preserved(self):
        (self.prefix / "bin").mkdir(parents=True)
        target = self.prefix / "libexec/botboard/custom/bin/bb"
        target.parent.mkdir(parents=True)
        target.write_text("not installer-owned")
        link = self.prefix / "bin/bb"
        link.symlink_to("../libexec/botboard/custom/bin/bb")
        result = self.install()
        self.assertNotEqual(0, result.returncode)
        self.assertEqual("../libexec/botboard/custom/bin/bb", str(link.readlink()))
        self.assertEqual("not installer-owned", target.read_text())

    def test_bundled_studio_uses_fresh_project_map(self):
        result = self.install()
        self.assertEqual(0, result.returncode, result.stderr)
        binary = (self.prefix / "bin/bb").resolve()
        slot = binary.parent.parent
        self.assertIn("MIT License", (slot / "share/botboard/license").read_text())
        studio = slot / "share/botboard/studio"
        self.assertTrue((studio / "server/main").is_file())
        self.assertTrue((studio / "dist/index.html").is_file())
        self.assertTrue(list((studio / "lib").iterdir()))
        self.assertFalse((slot / "share/botboard/bin/studio/node_modules").exists())
        tools = subprocess.run([str(studio / "server/main"), "--check"], cwd=studio,
                               capture_output=True, text=True)
        self.assertEqual(0, tools.returncode, tools.stderr)
        self.assertRegex(tools.stdout, r"\d+ MCP tools")
        if sys.platform == "darwin":
            linked = subprocess.run(["otool", "-L", str(studio / "server/main")],
                                    capture_output=True, text=True, check=True).stdout
            self.assertNotIn("/opt/homebrew", linked)
        elif sys.platform.startswith("linux"):
            rpath = subprocess.run(["patchelf", "--print-rpath", str(studio / "server/main")],
                                   capture_output=True, text=True, check=True).stdout.strip()
            self.assertEqual("$ORIGIN/../lib", rpath)
        help_result = subprocess.run([str(binary), "studio", "--help"], capture_output=True, text=True)
        self.assertEqual(0, help_result.returncode, help_result.stderr)
        self.assertIn("bb studio", help_result.stdout)
        self.assert_dynamic_project_graph(binary, studio)

    def test_studio_refuses_an_occupied_port(self):
        """Do not announce or open another project's listener as this Studio."""
        self.assertEqual(0, self.install().returncode)
        binary = self.prefix / "bin/bb"
        root = self.root / "fresh-project"
        root.mkdir()
        run([str(binary), "init"], root)
        with socket.socket() as listener:
            listener.bind(("127.0.0.1", 0))
            listener.listen()
            result = subprocess.run(
                [str(binary), "studio", "--port", str(listener.getsockname()[1]), "--no-open"],
                cwd=root, capture_output=True, text=True, timeout=5)
        self.assertNotEqual(0, result.returncode)
        self.assertIn("is in use", result.stderr)
        self.assertNotIn("Starting BotBoard Studio", result.stdout)

    def test_studio_before_first_map_commit(self):
        """STUDIO-START-1: a fresh bb init opens its board before committing the map."""
        self.assertEqual(0, self.install().returncode)
        binary = (self.prefix / "bin/bb").resolve()
        studio = binary.parent.parent / "share/botboard/studio"
        root = self.root / "fresh-project"
        root.mkdir()
        run([str(binary), "init"], root)
        run([str(binary), "card", "create", "fresh-project", "hello",
             "Hello", "The first card is visible", "project"], root)
        port = available_port()
        server = subprocess.Popen(
            [str(studio / "server/main"), "--root", str(root), "--port", str(port),
             "--assets", str(studio / "dist")], cwd=root,
            env={**os.environ, "BB_BIN": str(binary)},
            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        try:
            view = read_view(port, server)
            self.assertEqual("fresh-project", view["project"])
            self.assertIn("Commit .botboard/project.json", view["mapWarning"])
            self.assertIn("card/hello", {item["id"] for item in view["items"]})
        finally:
            stop_server(server)

    def assert_dynamic_project_graph(self, binary, studio):
        for fixture in ARCHITECTURES:
            with tempfile.TemporaryDirectory(prefix="bb-studio-project-") as folder:
                root = Path(folder)
                make_project(root, binary, fixture)
                port = available_port()
                server = subprocess.Popen(
                    [str(studio / "server/main"), "--root", str(root), "--port", str(port),
                     "--assets", str(studio / "dist")], cwd=root,
                    env={**os.environ, "BB_BIN": str(binary)},
                    stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                try:
                    view = read_view(port, server)
                    self.assert_body_limits(port, (root / ".studio-token").read_text())
                    ids = {item["id"] for item in view["items"]}
                    self.assertTrue(fixture["expected"] <= ids, (fixture["name"], ids))
                    with urllib.request.urlopen(f"http://127.0.0.1:{port}/") as response:
                        self.assertIn(b'<div id="root">', response.read())
                finally:
                    stop_server(server)

    def assert_body_limits(self, port: int, token: str) -> None:
        """STUDIO-HTTP-1: reject an oversized chunk before the body finishes."""
        for path, size in [("/v1/views/local/context", 16385), ("/mcp", 1_048_577)]:
            conn = http.client.HTTPConnection("127.0.0.1", port, timeout=5)
            try:
                conn.putrequest("POST", path)
                conn.putheader("Authorization", "Bearer " + token)
                conn.putheader("Content-Type", "application/json")
                conn.putheader("Transfer-Encoding", "chunked")
                conn.endheaders()
                conn.send(f"{size:x}\r\n".encode() + b" " * size + b"\r\n")
                # Deliberately withhold the terminating chunk.
                self.assertEqual(413, conn.getresponse().status)
            finally:
                conn.close()

    def test_traversal_and_symlink_archives_refused(self):
        for kind in ["traversal", "symlink"]:
            archive = self.root / (kind + ".tar.gz")
            with tarfile.open(archive, "w:gz") as tar:
                item = tarfile.TarInfo("../escape" if kind == "traversal" else "pkg/link")
                if kind == "symlink":
                    item.type = tarfile.SYMTYPE
                    item.linkname = "/tmp/escape"
                    tar.addfile(item)
                else:
                    item.size = 1
                    tar.addfile(item, io.BytesIO(b"x"))
            digest = hashlib.sha256(archive.read_bytes()).hexdigest()
            Path(str(archive) + ".sha256").write_text(digest + "  " + archive.name + "\n")
            self.assertNotEqual(0, self.install(archive).returncode)
            self.assertFalse(self.prefix.exists())


def available_port():
    with socket.socket() as sock:
        sock.bind(("127.0.0.1", 0))
        return sock.getsockname()[1]


ARCHITECTURES = [
        {"name": "single-file-uf", "modules": {"contracts": ["functions.ml"], "web": ["app.ts"]},
         "nodes": [
             {"id": "contracts/planning", "parent": "contracts", "files": ["functions.ml"]},
             {"id": "contracts/telemetry", "parent": "contracts", "files": ["functions.ml"]}],
         "edges": [{"id": "web-contracts", "from": "web", "to": "contracts"},
                   {"id": "observes", "from": "contracts/planning", "to": "contracts/telemetry"}],
         "expected": {"contracts/planning", "contracts/telemetry", "web-contracts", "observes"}},
        {"name": "event-commerce", "modules": {
            "checkout": ["src/api.ts", "src/cart/model.ts", "src/payments/authorize.ts", "src/payments/risk/evaluate.ts"],
            "catalog": ["services/catalog/query.ts"]},
         "nodes": [
             {"id": "checkout/cart", "parent": "checkout", "name": "Cart", "files": ["src/cart/model.ts"]},
             {"id": "checkout/payments", "parent": "checkout", "name": "Payments", "files": ["src/payments/authorize.ts"]},
             {"id": "checkout/payments/risk", "parent": "checkout/payments", "name": "Risk", "files": ["src/payments/risk/evaluate.ts"]}],
         "edges": [{"id": "checkout-catalog", "from": "checkout", "to": "catalog", "name": "Prices from"}],
         "expected": {"checkout", "checkout/cart", "checkout/payments", "checkout/payments/risk", "catalog", "checkout-catalog"}},
        {"name": "kubernetes-control-plane", "modules": {
            "api": ["api/server.go"], "scheduler": ["scheduler/queue/assign.go", "scheduler/placement/filter.go"],
            "storage": ["storage/raft/log.go"]},
         "nodes": [
             {"id": "scheduler/queue", "parent": "scheduler", "name": "Work Queue", "files": ["scheduler/queue/assign.go"]},
             {"id": "scheduler/placement", "parent": "scheduler", "name": "Placement", "files": ["scheduler/placement/filter.go"]},
             {"id": "storage/raft", "parent": "storage", "name": "Raft", "files": ["storage/raft/log.go"]}],
         "edges": [{"id": "scheduler-raft", "from": "scheduler/queue", "to": "storage/raft", "name": "Persists assignments"}],
         "expected": {"api", "scheduler", "scheduler/queue", "scheduler/placement", "storage", "storage/raft", "scheduler-raft"}},
        {"name": "compiler-pipeline", "modules": {
            "frontend": ["parser/grammar.ml"], "ir": ["ir/model.ml", "ir/optimizer/inline.ml"],
            "backend": ["backend/x86/emitter.ml"]},
         "nodes": [
             {"id": "frontend/parser", "parent": "frontend", "name": "Parser", "files": ["parser/grammar.ml"]},
             {"id": "ir/optimizer", "parent": "ir", "name": "Optimizer", "files": []},
             {"id": "ir/optimizer/inline", "parent": "ir/optimizer", "name": "Inlining", "files": ["ir/optimizer/inline.ml"]},
             {"id": "backend/x86", "parent": "backend", "name": "x86 Emitter", "files": ["backend/x86/emitter.ml"]}],
         "edges": [{"id": "frontend-ir", "from": "frontend/parser", "to": "ir", "name": "Builds IR"}],
         "expected": {"frontend", "frontend/parser", "ir", "ir/optimizer", "ir/optimizer/inline", "backend", "backend/x86", "frontend-ir"}},
]


def make_project(root, binary, fixture):
    run(["git", "init", "-q"], root)
    run(["git", "config", "user.name", "Studio Test"], root)
    run(["git", "config", "user.email", "studio@example.invalid"], root)
    run([str(binary), "board", "init"], root)
    files = {".botboard/project.json": json.dumps({"modules": fixture["modules"]}),
             ".botboard/studio.json": json.dumps({"format": 1, "nodes": fixture["nodes"], "edges": fixture["edges"]})}
    files.update({name: "fixture source\n" for paths in fixture["modules"].values() for name in paths})
    for name, content in files.items():
        path = root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(content)
    run(["git", "add", "."], root)
    run(["git", "commit", "-qm", "Fixture project architecture"], root)


def run(command, cwd):
    result = subprocess.run(command, cwd=cwd, capture_output=True, text=True)
    if result.returncode:
        raise AssertionError(result.stderr or result.stdout)


def read_view(port, server):
    deadline = time.monotonic() + 8
    while time.monotonic() < deadline and server.poll() is None:
        try:
            with urllib.request.urlopen(f"http://127.0.0.1:{port}/v1/views/local/") as response:
                return json.load(response)
        except OSError:
            time.sleep(0.1)
    raise AssertionError("Bundled Studio did not serve the project view")


def stop_server(server):
    server.terminate()
    try:
        server.wait(timeout=3)
    except subprocess.TimeoutExpired:
        server.kill()
        server.wait(timeout=3)


if __name__ == "__main__":
    unittest.main()
