"""Failure-stage product for local and remote publication, with real Git underneath."""
import os
from pathlib import Path
import shlex
import shutil
import subprocess
import sys
import unittest
from stability_support import BoardCase

BoardCase.binary = str(Path(sys.argv.pop(1)).resolve())

class FaultStages(BoardCase):
    def injected_environment(self, mode, stage):
        real = shlex.quote(shutil.which("git"))
        wrappers = self.root / "wrapper"
        wrappers.mkdir(exist_ok=True)
        marker = self.root / "published"
        marker.unlink(missing_ok=True)
        publication = "update-ref" if mode == "local" else "push"
        script = ["#!/bin/sh"]
        if stage in ("hash-object", "commit-tree"):
            script.append(f'if [ "$1" = {stage} ]; then echo "injected {stage}" >&2; exit 1; fi')
        elif stage == "before-publish":
            script.append(f'if [ "$1" = {publication} ]; then echo "injected refusal" >&2; exit 1; fi')
        else:
            script.append(f'if [ "$1" = {publication} ]; then {real} "$@" || exit $?; '
                          f'touch {shlex.quote(str(marker))}; exit 1; fi')
            failure = 'echo "unreadable acknowledgement" >&2; exit 1'
            if stage == "invalid-reconciliation":
                failure = 'printf "{}"; exit 0'
            if stage in ("lost-reconciliation", "invalid-reconciliation"):
                script.append(f'if [ -e {shlex.quote(str(marker))} ] && [ "$1" = show ]; '
                              f'then {failure}; fi')
        script.append(f'exec {real} "$@"')
        wrapper = wrappers / "git"
        wrapper.write_text("\n".join(script) + "\n")
        wrapper.chmod(0o755)
        return dict(os.environ, PATH=str(wrappers) + os.pathsep + os.environ["PATH"])

    def test_connection_is_pinned_through_preparation(self):
        self.card()
        attempt = self.claim()
        local_tip = self.tip()
        self.remote()
        remote = self.authority
        self.git("config", "--unset-all", "botboard.remote")
        self.authority = self.repo
        real = shlex.quote(shutil.which("git"))
        wrapper = self.root / "switch"
        wrapper.mkdir()
        script = wrapper / "git"
        script.write_text(f'#!/bin/sh\nif [ "$1" = hash-object ]; then '
                          f'{real} config botboard.remote origin; fi\nexec {real} "$@"\n')
        script.chmod(0o755)
        env = dict(os.environ, PATH=str(wrapper) + os.pathsep + os.environ["PATH"])
        result = subprocess.run([self.binary, "hand-back", "demo", "one", "you", attempt,
                                 str(self.scratch)], cwd=self.repo, env=env,
                                capture_output=True, text=True)
        self.assertEqual(0, result.returncode, result.stderr)
        self.assertNotEqual(local_tip, self.tip())
        self.assertEqual("open", self.state()["cards"][0]["status"])
        self.assertEqual(local_tip, self.git("rev-parse", "refs/heads/botboard", cwd=remote))
        self.preserved()

    def test_publication_stage_product(self):
        for mode in ("local", "remote"):
            if mode == "remote":
                self.remote()
            stages = ("hash-object", "commit-tree", "before-publish", "lost-response",
                      "lost-reconciliation", "invalid-reconciliation")
            for stage in stages:
                with self.subTest(authority=mode, stage=stage):
                    env = self.injected_environment(mode, stage)
                    operation = mode + "-" + stage
                    command = ["--operation", operation, "say", "demo", "you", "all", operation]
                    before = self.tip()
                    result = subprocess.run([self.binary, "--json", *command], cwd=self.repo,
                                            env=env, capture_output=True, text=True)
                    expected = 0 if stage == "lost-response" else 4
                    self.assertEqual(expected, result.returncode, result.stderr)
                    accepted = stage in ("lost-response", "lost-reconciliation", "invalid-reconciliation")
                    self.assertEqual(accepted, self.tip() != before)
                    if stage in ("lost-reconciliation", "invalid-reconciliation"):
                        self.assertIn("unknown", result.stderr.lower())
                        self.assertIn(operation, result.stderr)
                    accepted_tip = self.tip()
                    self.bb(*command)
                    if accepted:
                        self.assertEqual(accepted_tip, self.tip())
                    self.assertEqual(1, sum(m["id"] == operation for m in self.bb("messages", "demo")))
                    self.preserved()

if __name__ == "__main__":
    unittest.main()
