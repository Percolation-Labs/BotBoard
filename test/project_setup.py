"""Default setup preserves source, protects existing records and applies explicit configuration."""
import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

BB = str(Path(sys.argv.pop(1)).resolve())

class Setup(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(prefix="bb-setup-")
        self.addCleanup(self.tmp.cleanup)
        self.repo = Path(self.tmp.name)

    def call(self, *args, code=0):
        p = subprocess.run([BB, "--json", *args], cwd=self.repo, capture_output=True, text=True)
        self.assertEqual(code, p.returncode, p.stderr)
        return json.loads(p.stdout) if code == 0 else p

    def git(self, *args):
        return subprocess.check_output(["git", *args], cwd=self.repo, text=True).strip()

    def test_plan_first_only_on_new_scaffold(self):
        result = self.call("init", "demo")
        self.assertIn("Start with a schematic", result["next"])
        bundle = self.repo / ".botboard/bundle"
        first = json.loads((bundle / "manifest.json").read_text())["entrypoints"][0]
        skill = (bundle / first).read_text()
        self.assertTrue(skill.startswith("# Start with a schematic"))
        self.assertIn("plan.v1", skill)
        (bundle / first).write_text("Custom policy")
        self.call("project", "configure")
        self.assertNotIn("Start with a schematic", self.call("init")["next"])

    def test_delegation_and_audit_ship_with_all_init_forms(self):
        for command in (["init"], ["board", "init"], ["project", "init"]):
            with self.subTest(command=command), tempfile.TemporaryDirectory() as directory:
                self.repo = Path(directory)
                result = self.call(*command, "team")
                self.assertIn("bb agent guide team you", result["next"])
                local = self.repo / ".botboard"
                guide = (self.repo / "AGENTS.md").read_text()
                self.assertEqual(guide, (local / "README.md").read_text())
                for item in ("schematic", "interface-workflow.md", "helpers", "bb board audit"):
                    self.assertIn(item, guide)
                briefing = self.call("agent", "guide", "team", "you")
                bundle = briefing["project_instructions"]["bundle"]
                workflow = self.git("show", bundle + ":interface-workflow.md")
                for kind in ("delegate", "accept", "result", "confirm"):
                    self.assertIn("surface." + kind, workflow)
                project = self.call("board", "status")["state"]["projects"][0]
                self.assertNotIn(".botboard/audit.py", project["modules"]["project"])
                self.assertFalse((local / "audit.py").exists())
                readme = local / "README.md"
                readme.write_text("# Local customization")
                self.call(*command, "team")
                self.assertEqual("# Local customization", readme.read_text())

    def test_defaults_repeat_configure_and_claim(self):
        (self.repo / "notes.txt").write_text("unique draft")
        result = self.call("init", "demo")
        self.assertTrue(result["source_initialized"])
        defaults = Path(__file__).resolve().parents[1] / "defaults/bundle"
        for source in defaults.rglob("*"):
            if source.is_file():
                copied = self.repo / ".botboard/bundle" / source.relative_to(defaults)
                self.assertEqual(source.read_bytes(), copied.read_bytes())
        self.assertEqual("", self.git("ls-files"))
        self.assertEqual("", self.git("ls-tree", "-r", "--name-only", "HEAD"))
        self.assertEqual("unique draft", (self.repo / "notes.txt").read_text())
        state = self.call("board", "status")
        project = state["state"]["projects"][0]
        self.assertEqual("verified", project["finish_policy"])
        self.assertEqual(20, project["max_active_cards"])
        self.assertIn(".botboard/project.json", project["modules"]["project"])
        self.assertFalse(self.call("board", "init")["project_created"])
        self.assertEqual(state, self.call("board", "status"))
        self.call("card", "create", "demo", "first", "First change", "Check passes", "project")
        attempt = self.call("card", "claim", "demo", "first", "you")["operation_id"]
        path = self.repo / ".botboard/project.json"
        settings = json.loads(path.read_text())
        settings["finish_policy"] = "commit"
        path.write_text(json.dumps(settings))
        before = self.call("board", "status")
        self.call("init")
        self.assertEqual(settings, json.loads(path.read_text()))
        self.assertEqual(before, self.call("board", "status"))
        self.call("project", "register", "demo", ".botboard/bundle", str(path), code=3)
        self.assertEqual(before, self.call("board", "status"))
        self.call("project", "configure")
        after = self.call("board", "status")["state"]
        self.assertEqual("commit", after["projects"][0]["finish_policy"])
        self.assertEqual("verified", after["cards"][0]["holding"]["policy"])
        self.assertEqual(attempt, after["cards"][0]["holding"]["attempt"])
        self.call("project", "configure", "unknown", ".botboard/bundle", str(path), code=2)

    def test_active_map_is_additive_and_rejections_preserve_board(self):
        """MAP-ADD-1: add/reorder safely; reject removal/move, held or unheld."""
        self.call("init", "demo")
        self.call("card", "create", "demo", "work", "Work", "Checked", "project")
        attempt = self.call("card", "claim", "demo", "work", "you")["operation_id"]
        self.call("resource", "acquire", "demo", "work", "you", attempt, "file", "AGENTS.md")
        self.call("card", "wait", "demo", "work", "you", attempt, "Dependency")
        cards = self.call("board", "status")["state"]["cards"]
        path = self.repo / ".botboard/project.json"
        settings = json.loads(path.read_text())
        settings["modules"]["project"].append("new.ml")
        settings["modules"]["worker"] = ["worker.ml"]
        path.write_text(json.dumps(settings))
        self.call("project", "configure")
        settings["modules"]["project"].reverse()
        path.write_text(json.dumps(settings))
        self.call("project", "configure")
        before = self.call("board", "status")
        self.assertEqual(cards, before["state"]["cards"])
        for target in ["AGENTS.md", "new.ml"]:
            for move in [False, True]:
                changed = json.loads(json.dumps(settings))
                changed["modules"]["project"].remove(target)
                if move:
                    changed["modules"]["worker"].append(target)
                path.write_text(json.dumps(changed))
                self.call("project", "configure", code=3)
                self.assertEqual(before, self.call("board", "status"))
        del settings["modules"]["worker"]
        path.write_text(json.dumps(settings))
        self.call("project", "configure", code=3)
        self.assertEqual(before, self.call("board", "status"))

    def test_active_map_purge_allows_deleted_unheld_files_only(self):
        """PURGE-1: --purge prunes deleted unheld files during active work; blocks live/held/moves."""
        self.git("init", "-q")
        self.git("config", "user.name", "Test")
        self.git("config", "user.email", "test@localhost")
        for name in ("keep.ml", "obsolete.ml", "held.ml"):
            (self.repo / name).write_text("content\n")
        self.git("add", "keep.ml", "obsolete.ml", "held.ml")
        self.git("commit", "-qm", "Initial files")
        self.call("init", "demo")
        self.call("card", "create", "demo", "work", "Work", "Checked", "project")
        attempt = self.call("card", "claim", "demo", "work", "you")["operation_id"]
        self.call("resource", "acquire", "demo", "work", "you", attempt, "file", "held.ml")
        path = self.repo / ".botboard/project.json"
        settings = json.loads(path.read_text())
        settings["modules"]["project"].append("draft.ml")
        settings["modules"]["worker"] = ["worker.ml"]
        path.write_text(json.dumps(settings))
        self.call("project", "configure")
        # Delete obsolete.ml in Git and remove it from the map.
        self.git("rm", "-q", "obsolete.ml")
        self.git("commit", "-qm", "Purge obsolete.ml")
        pruned = json.loads(json.dumps(settings))
        pruned["modules"]["project"].remove("obsolete.ml")
        path.write_text(json.dumps(pruned))
        # Plain configure still refuses removal during active work (MAP-ADD-1).
        before = self.call("board", "status")
        self.call("project", "configure", code=3)
        self.assertEqual(before, self.call("board", "status"))
        # Explicit --purge succeeds and preserves active holding.
        self.call("project", "configure", "--purge")
        after = self.call("board", "status")
        self.assertNotIn("obsolete.ml", after["state"]["projects"][0]["modules"]["project"])
        self.assertEqual(attempt, after["state"]["cards"][0]["holding"]["attempt"])
        # Existing untracked file cannot be purged.
        (self.repo / "draft.ml").write_text("still here\n")
        drop_draft = json.loads(json.dumps(pruned))
        drop_draft["modules"]["project"].remove("draft.ml")
        path.write_text(json.dumps(drop_draft))
        self.call("project", "configure", "--purge", code=3)
        self.assertEqual(after, self.call("board", "status"))
        # Held file resource cannot be purged even if deleted from source.
        self.git("rm", "-q", "held.ml")
        self.git("commit", "-qm", "Delete held file")
        drop_held = json.loads(json.dumps(pruned))
        drop_held["modules"]["project"].remove("held.ml")
        path.write_text(json.dumps(drop_held))
        self.call("project", "configure", "--purge", code=3)
        self.assertEqual(after, self.call("board", "status"))
        # Module moves and module deletion still fail under --purge.
        moved = json.loads(json.dumps(pruned))
        moved["modules"]["project"].remove("keep.ml")
        moved["modules"]["worker"].append("keep.ml")
        path.write_text(json.dumps(moved))
        self.call("project", "configure", "--purge", code=3)
        self.assertEqual(after, self.call("board", "status"))
        drop_mod = json.loads(json.dumps(pruned))
        del drop_mod["modules"]["worker"]
        path.write_text(json.dumps(drop_mod))
        self.call("project", "configure", "--purge", code=3)
        self.assertEqual(after, self.call("board", "status"))

    def test_existing_index_and_source_are_unchanged(self):
        self.git("init", "-q")
        self.git("config", "user.name", "Test")
        self.git("config", "user.email", "test@localhost")
        (self.repo / "existing.txt").write_text("committed")
        self.git("add", "existing.txt")
        self.git("commit", "-qm", "Existing source")
        head = self.git("rev-parse", "HEAD")
        (self.repo / "existing.txt").write_text("staged work")
        self.git("add", "existing.txt")
        (self.repo / "AGENTS.md").write_text("existing agent rules")
        index = (self.repo / ".git/index").read_bytes()
        self.call("project", "init", "existing")
        self.assertEqual("existing agent rules", (self.repo / "AGENTS.md").read_text())
        self.assertEqual(head, self.git("rev-parse", "HEAD"))
        self.assertEqual(index, (self.repo / ".git/index").read_bytes())
        self.assertEqual("staged work", (self.repo / "existing.txt").read_text())
        self.assertIn("existing.txt", self.call("board", "status")["state"]["projects"][0]["modules"]["project"])

    def test_git_filenames_are_preserved_exactly(self):
        self.git("init", "-q")
        self.git("config", "user.name", "Test")
        self.git("config", "user.email", "test@localhost")
        names = [" leading.txt", "café.txt", 'quote"file.txt']
        for name in names:
            (self.repo / name).write_text("preserve these bytes")
        self.git("add", "--", *names)
        self.git("commit", "-qm", "Unusual but valid paths")
        self.call("init", "paths")
        project = self.call("board", "status")["state"]["projects"][0]
        for name in names:
            self.assertIn(name, project["modules"]["project"])
        self.call("project", "configure")
        self.call("card", "create", "paths", "files", "Exact paths", "Names preserved", "project")
        attempt = self.call("card", "claim", "paths", "files", "you")["operation_id"]
        for name in names:
            self.call("resource", "acquire", "paths", "files", "you", attempt, "file", name)

    def test_existing_scaffold_is_preserved(self):
        directory = self.repo / ".botboard"
        directory.mkdir()
        (directory / "project.json").write_text("existing user config")
        self.call("init", code=3)
        self.assertEqual("existing user config", (directory / "project.json").read_text())
        self.assertEqual([], self.call("board", "status")["state"]["projects"])

    def test_schematic_shared_files_and_contextual_rejections(self):
        """STUDIO-MAP-1: logical views share files; invalid maps fail before publication."""
        self.call("init", "demo")
        path = self.repo / ".botboard/project.json"
        settings = json.loads(path.read_text())
        settings["modules"]["contracts"] = ["functions.ml"]
        path.write_text(json.dumps(settings))
        nodes = [{"id": "contracts/" + name, "parent": "contracts", "files": ["functions.ml"]}
                 for name in ["planning", "telemetry"]]
        edge = {"id": "observes", "from": "contracts/planning", "to": "contracts/telemetry", "kind": "async", "checks": ["boundary"], "risks": ["Duplicate telemetry event on retry"]}
        checks = {
            "boundary": ["python3", "-c", "print('ok')"],
            "strict": {
                "argv": ["python3", "-c", "print('ok')"],
                "cwd": ".",
                "timeout_seconds": 60,
                "mode": "archive",
                "clock": "push",
                "auto": True,
                "kind": "contract",
                "summary": "Fast boundary check",
            },
            "ui-slow": {
                "argv": ["python3", "-c", "print('ui')"],
                "clock": "full",
                "kind": "ui",
                "summary": "Slow browser test",
            },
        }
        schematic = self.repo / ".botboard/studio.json"
        schematic.write_text(json.dumps(dict(format=1, nodes=nodes, edges=[edge], checks=checks)))
        self.call("project", "configure")
        self.git("add", ".")
        before = self.git("rev-parse", "botboard")
        index = (self.repo / ".git/index").read_bytes()
        cases = [
            ([{**nodes[0], "files": ["missing.ml"]}], [], {}, ["contracts/planning", "missing.ml"]),
            (nodes, [{**edge, "to": "contracts/missing"}], {}, ["Edge observes", "contracts/missing"]),
            (nodes, [{**edge, "kind": "graphql"}], {}, ["Edge observes", "kind must be"]),
            ([nodes[0], nodes[0]], [], {}, ["Duplicate node ID contracts/planning"]),
            ([{**nodes[0], "parent": 17}], [], {}, ["Node contracts/planning", "Invalid parent"]),
            (nodes, [edge], {"boundary": []}, ["Check boundary", "argv must not be empty"]),
            (nodes, [edge], {"boundary": {"argv": ["echo"], "cwd": "../escape"}}, ["Check boundary", "Invalid cwd"]),
            (nodes, [edge], {"boundary": {"argv": ["echo"], "timeout_seconds": 999}}, ["Check boundary", "timeout_seconds"]),
            (nodes, [edge], {"boundary": {"argv": ["echo"], "mode": "shell"}}, ["Check boundary", "mode must be archive or worktree"]),
            (nodes, [edge], {"boundary": {"argv": ["echo"], "clock": "hourly"}}, ["Check boundary", "clock must be push, trunk or full"]),
            (nodes, [edge], {"boundary": {"argv": ["echo"], "auto": "yes"}}, ["Check boundary", "auto must be a boolean"]),
            (nodes, [edge], {"boundary": {"argv": ["echo"], "kind": "smoke"}}, ["Check boundary", "kind must be"]),
            (nodes, [edge], {"BadName": ["echo"]}, ["Check BadName", "Invalid check name"]),
        ]
        for declared, edges, check_defs, errors in cases:
            with self.subTest(errors=errors):
                doc = dict(format=1, nodes=declared, edges=edges)
                if check_defs:
                    doc["checks"] = check_defs
                schematic.write_text(json.dumps(doc))
                result = self.call("project", "configure", code=2)
                for error in errors:
                    self.assertIn(error, result.stderr)
                self.assertEqual(before, self.git("rev-parse", "botboard"))
                self.assertEqual(index, (self.repo / ".git/index").read_bytes())

if __name__ == "__main__":
    unittest.main()
