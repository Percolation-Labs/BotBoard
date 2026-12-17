"""Scale export and complete-file invariants using the installed CLI and real Git."""
import base64
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import unittest
from large_board_fixture import create

BB = str(Path(sys.argv.pop(1)).resolve())

class LargeBoard(unittest.TestCase):
    def test_export_keeps_complete_records_and_complete_instruction_export(self):
        with tempfile.TemporaryDirectory(prefix='bb-large-') as directory:
            root = Path(directory) / 'project'
            expected = create(root, BB, cards=120, files=1250, instructions=60, agents=60, messages=130)
            target = root / 'board.html'
            trace = Path(directory) / 'git-trace.log'
            subprocess.run([BB,'board','export',str(target)],cwd=root,check=True,capture_output=True,
                           env={**os.environ, 'GIT_TRACE': str(trace)})
            commands = trace.read_text()
            self.assertEqual(1, commands.count('git cat-file --batch\n'))
            self.assertEqual(1, commands.count('git ls-tree --full-tree -rz '))
            html = target.read_text()
            self.assertIn('file-001249.ml',html)
            self.assertIn('guide-00059.md',html)
            self.assertNotIn('FULL_FILE_TAIL',html)
            self.assertNotIn('\ufffd',html)
            self.assertIn('Preview limited to 16 KiB',html)
            self.assertIn('<details class=completed>',html)
            self.assertNotIn('<details class=completed open',html)
            self.assertEqual(14,html.count('<template data-panel>'))
            for data in re.findall(r'<script type=application/json data-records>(.*?)</script>',html,re.S):
                records = json.loads(data)
                self.assertTrue(all(len(row)==2 for row in records))
                self.assertNotIn('<script>',data)
            script = re.search(r'<script>(.*?)</script>',html,re.S).group(1)
            digest = base64.b64encode(hashlib.sha256(script.encode()).digest()).decode()
            self.assertIn('sha256-'+digest,html)
            for ref, oid in (('HEAD',expected['source']),('refs/heads/botboard',expected['board'])):
                actual = subprocess.check_output(['git','rev-parse',ref],cwd=root,text=True).strip()
                self.assertEqual(oid,actual)
            # Viewer previews must not truncate the actual export contract.
            destination = Path(directory)/'instructions'
            subprocess.run([BB,'instructions','export','scale',str(destination)],cwd=root,
                           check=True,capture_output=True)
            self.assertTrue((destination/'large.md').read_text().endswith('FULL_FILE_TAIL'))
            self.assertEqual('',(destination/'empty.md').read_text())
            self.assertTrue((destination/'x&<tag>.md').is_file())

if __name__ == '__main__':
    unittest.main()
