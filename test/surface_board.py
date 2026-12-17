"""Declared boundaries, editable policy and historical card evidence through the public CLI."""
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

BB = str(Path(sys.argv.pop(1)).resolve())


class SurfaceBoard(unittest.TestCase):
    def test_declarations_policy_and_historical_evidence(self):
        with tempfile.TemporaryDirectory(prefix='bb-surfaces-') as directory:
            root = Path(directory)
            def call(*args):
                result = subprocess.run([BB, '--json', *args], cwd=root, capture_output=True, text=True, check=True)
                return json.loads(result.stdout)
            call('init', 'demo')
            bundle = root / '.botboard/bundle'
            self.assertIn('(python-policy.md)', (bundle / 'language-policy.md').read_text())
            policy = bundle / 'python-policy.md'
            self.assertIn('Pydantic', policy.read_text())
            policy.write_text(policy.read_text() + '\nProject override: checker-command-from-policy\n')
            config = root / '.botboard/project.json'
            config.write_text(json.dumps({'modules':{'api':['api.py'],'store':['store.py'],'unmapped':[]},'finish_policy':'verified'}))
            declaration = {'format':1,'modules':{
                'api':{'summary':'Public requests <script>unsafe</script>', 'interfaces':['api.py'],
                       'uses':['store'],'checks':['boundary-check'],'clauses':['Errors leave stored values unchanged.']},
                'store':{'interfaces':['store.py'],'uses':[]}}}
            source = bundle / 'surfaces.json'
            source.write_text(json.dumps(declaration))
            call('project','configure')
            call('card','create','demo','old','Preserve historical context','Acceptance remains visible','api')
            attempt = call('card','claim','demo','old','you')['operation_id']
            commit = subprocess.check_output(['git','rev-parse','HEAD'],cwd=root,text=True).strip()
            subprocess.run(['git','cat-file','-e',commit+'^{commit}'],cwd=root,check=True)
            call('check','record','demo','old','you',attempt,commit,'commit-exists','passed')
            call('card','finish','demo','old','you',attempt,commit)
            before = call('board','status')
            # Local edits are not silently substituted for the selected immutable bundle.
            source.write_text('{broken local edit')
            target = root / 'valid.html'
            call('board','export',str(target))
            html = target.read_text()
            self.assertIn('data-graph>',html)
            self.assertIn('Errors leave stored values unchanged.',html)
            self.assertIn('checker-command-from-policy',html)
            self.assertIn('commit-exists',html)
            self.assertIn('Recorded attempts',html)
            self.assertIn(attempt,html)
            self.assertIn('Inspect work &amp; evidence',html)
            self.assertIn('Historical evidence remains below',html)
            self.assertNotIn('<script>unsafe</script>',html)
            self.assertEqual(before,call('board','status'))
            cases = [
                ({'format':1,'modules':{'api':{'uses':['missing']}}},'Unknown dependency'),
                ({'format':1,'modules':{'api':{'interfaces':['store.py']}}},'Interface is not owned'),
                ({'format':1,'modules':{'api':{'uses':['store']},'store':{'uses':['api']}}},'Dependency cycle'),
                ({'format':1,'modules':{'api':{'uses':'store'}}},'must be a list'),
                ({'format':1,'modules':{'ghost':{}}},'Module is not registered'),
            ]
            for i, (bad, diagnostic) in enumerate(cases):
                source.write_text(json.dumps(bad))
                call('project','configure')
                target = root / f'invalid-{i}.html'
                call('board','export',str(target))
                html = target.read_text()
                self.assertIn(diagnostic,html)
                self.assertNotIn('<script type=application/json data-graph>',html)


if __name__ == '__main__':
    unittest.main()
