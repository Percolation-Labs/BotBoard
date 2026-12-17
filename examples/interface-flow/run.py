"""Scripted three-agent protocol example; standard library, bb and ordinary Git only."""
from __future__ import annotations
from typing import cast
from concurrent.futures import ThreadPoolExecutor
import json
from pathlib import Path
import subprocess
import sys
import tempfile


def record(value: object) -> dict[str, object]:
    if not isinstance(value, dict) or not all(isinstance(key, str) for key in value):
        raise TypeError("Expected a JSON object with text keys")
    return cast(dict[str, object], value)


def rows(value: object) -> list[dict[str, object]]:
    if not isinstance(value, list):
        raise TypeError("Expected a JSON array")
    return [record(item) for item in value]


def text(value: object) -> str:
    if not isinstance(value, str):
        raise TypeError("Expected text")
    return value


class Flow:
    def __init__(self, root: Path, binary: str) -> None:
        self.root = root
        self.binary = str(Path(binary).resolve())
        self.root.mkdir(parents=True)
        self.trace: list[dict[str, object]] = []

    def bb(self, *args: object, code: int = 0) -> object:
        result = subprocess.run([self.binary, '--json', *map(str, args)], cwd=self.root,
                                capture_output=True, text=True)
        assert result.returncode == code, (args, result.stderr)
        value: object = json.loads(result.stdout) if code == 0 else result
        return value

    def git(self, *args: str) -> str:
        return subprocess.check_output(['git', *args], cwd=self.root, text=True).strip()

    def snapshot(self) -> dict[str, object]:
        return record(record(self.bb('board', 'status'))['state'])

    def card(self, name: str, actor: str, module: str) -> str:
        self.bb('card', 'create', 'flow', name, name, 'Reviewed and reconciled with published contract', module)
        return text(record(self.bb('card', 'claim', 'flow', name, actor))['operation_id'])

    def checkpoint(self, name: str, actor: str, payload: dict[str, object]) -> str:
        attempt = self.card(name, actor, 'utility')
        scratch = self.root / '.git' / 'flow-scratch' / name
        scratch.mkdir(parents=True)
        (scratch / 'interface.json').write_text(json.dumps(payload, sort_keys=True) + '\n')
        self.bb('card', 'hand-back', 'flow', name, actor, attempt, scratch)
        row = next(c for c in rows(self.snapshot()['cards']) if c['id'] == name)
        return text(row['checkpoint'])

    def send(self, operation: str, actor: str, target: str, envelope: dict[str, object]) -> object:
        return self.bb('--operation', operation, 'message', 'send', 'flow', actor, target,
                       json.dumps(envelope, sort_keys=True))

    def setup(self) -> None:
        self.bb('init', 'flow')
        self.git('config', 'user.name', 'Interface flow example')
        self.git('config', 'user.email', 'flow@localhost')
        self.base: dict[str, object] = {'operations': {'normalize': {'input': 'text', 'output': 'text'}}}
        (self.root / 'interface.json').write_text(json.dumps(self.base, sort_keys=True) + '\n')
        self.git('add', 'interface.json')
        self.git('commit', '-qm', 'Record initial public contract')
        self.base_commit = self.git('rev-parse', 'HEAD')
        self.base_blob = self.git('rev-parse', 'HEAD:interface.json')
        config = self.root / '.botboard/project.json'
        config.write_text(json.dumps({'modules': {'utility': ['interface.json', 'required.json'],
                                                  'consumer-a': [], 'consumer-b': []},
                                     'finish_policy': 'verified'}))
        self.bb('project', 'configure')
        for actor in ('holder', 'alice', 'bob'):
            self.bb('agent', 'register', 'flow', actor, actor)
        self.holder = self.card('provider', 'holder', 'utility')
        self.bb('resource', 'acquire', 'flow', 'provider', 'holder', self.holder, 'contract', 'utility')
        self.bb('resource', 'acquire', 'flow', 'provider', 'holder', self.holder, 'file', 'interface.json')
        self.consumers = {actor: self.card('consumer-' + actor, actor, module)
                          for actor, module in [('alice', 'consumer-a'), ('bob', 'consumer-b')]}

    def request(self, actor: str, operation: str) -> dict[str, object]:
        proposal: dict[str, object] = {'operations': {**record(self.base['operations']), operation: {'input': 'items', 'output': 'items'}}}
        card = 'request-' + actor
        checkpoint = self.checkpoint(card, actor, proposal)
        return {'format': 1, 'kind': 'surface.request', 'surface': 'utility', 'request': card,
                'requester_card': 'consumer-' + actor, 'proposal_card': card, 'checkpoint': checkpoint,
                'base_commit': self.base_commit, 'base_interfaces': {'interface.json': self.base_blob},
                'requires': [operation]}

    def concurrent_send(self, actor: str, request: dict[str, object]) -> None:
        operation = 'send-' + actor
        args = ['--operation', operation, 'message', 'send', 'flow', actor, 'holder', json.dumps(request, sort_keys=True)]
        result = subprocess.run([self.binary, '--json', *args], cwd=self.root, capture_output=True, text=True)
        assert result.returncode in (0, 3), result.stderr
        if result.returncode == 3:
            # Revalidate this independent message after a CAS conflict; changed authority is not ignored.
            state = self.snapshot()
            assert any(r['kind'] == 'contract' and r['attempt'] == self.holder for r in rows(state['resources']))
            self.bb(*args)
        self.trace.append({'request': request['request'], 'first_send_exit': result.returncode})

    def negotiate(self) -> dict[str, object]:
        requests = [self.request('alice', 'paginate'), self.request('bob', 'stable_sort')]
        with ThreadPoolExecutor(max_workers=2) as pool:
            list(pool.map(lambda pair: self.concurrent_send(*pair), zip(('alice', 'bob'), requests)))
        messages = rows(self.bb('message', 'list', 'flow'))
        assert len([m for m in messages if m['id'] in ('send-alice', 'send-bob')]) == 2
        # A request card is permission to discuss this surface, not permission to seize its contract.
        attempt = text(record(self.bb('card', 'claim', 'flow', 'request-alice', 'alice'))['operation_id'])
        self.bb('resource', 'acquire', 'flow', 'request-alice', 'alice', attempt, 'contract', 'utility', code=3)
        self.proposal_attempt = attempt
        combined: dict[str, object] = {'operations': {**record(self.base['operations']),
                                   'paginate': {'input': 'items', 'output': 'items'},
                                   'stable_sort': {'input': 'items', 'output': 'items'}}}
        checkpoint = self.checkpoint('projection-r1', 'holder', combined)
        assert any(r['kind'] == 'contract' and r['attempt'] == self.holder for r in rows(self.snapshot()['resources']))
        decision: dict[str, object] = {'format': 1, 'kind': 'surface.review', 'surface': 'utility', 'decision': 'accept',
                    'requests': [r['request'] for r in requests], 'holder_card': 'provider',
                    'holder_attempt': self.holder, 'projection_card': 'projection-r1',
                    'projection_checkpoint': checkpoint, 'base_interfaces': {'interface.json': self.base_blob},
                    'supersedes': None, 'reason': 'Independent additions; preserve normalize.'}
        self.send('review-r1', 'holder', 'all', decision)
        self.projection = checkpoint
        return combined

    def adopt(self, actor: str, expected: dict[str, object]) -> None:
        destination = self.root / '.git' / 'flow-scratch' / ('adopt-' + actor)
        self.bb('card', 'restore', 'flow', 'projection-r1', destination)
        row = next(c for c in rows(self.snapshot()['cards']) if c['id'] == 'projection-r1')
        assert row['checkpoint'] == self.projection
        expected_bytes = subprocess.check_output(['git', 'show', self.projection + ':draft/interface.json'], cwd=self.root)
        assert (destination / 'interface.json').read_bytes() == expected_bytes
        assert json.loads((destination / 'interface.json').read_text()) == expected
        self.send('adopt-' + actor, actor, 'holder',
                  {'format': 1, 'kind': 'surface.adopt', 'surface': 'utility',
                   'consumer_card': 'consumer-' + actor, 'projection_checkpoint': self.projection})
        assert self.git('rev-parse', 'HEAD:interface.json') == self.base_blob

    def finish(self, card: str, actor: str, attempt: str, commit: str, check: str) -> None:
        self.bb('check', 'record', 'flow', card, actor, attempt, commit, check, 'passed')
        self.bb('card', 'finish', 'flow', card, actor, attempt, commit)

    def read_assignment(self, operation: str, target: str) -> dict[str, object]:
        state = self.snapshot()
        message = next(m for m in rows(state['messages']) if m['id'] == operation)
        assert message['target'] == target and message['actor'] == 'holder'
        task = record(json.loads(text(message['text'])))
        assert task['projection_checkpoint'] == self.projection
        assert any(r['kind'] == 'contract' and r['name'] == task['surface']
                   and r['attempt'] == task['holder_attempt'] and r['card'] == task['holder_card']
                   for r in rows(state['resources']))
        return task

    def delegate(self) -> None:
        """DELEGATE-1: Alice supplies a compatibility fixture without taking the contract."""
        self.bb('card', 'create', 'flow', 'fixture', 'Compatibility fixture',
                'All three operations present in published source', 'utility')
        pin = {'format': 1, 'surface': 'utility', 'projection_checkpoint': self.projection,
               'holder_card': 'provider', 'holder_attempt': self.holder, 'helper_card': 'fixture'}
        self.send('assign', 'holder', 'alice', {**pin, 'kind': 'surface.delegate',
                  'files': ['required.json'], 'reply_to': 'review-r1',
                  'acceptance': 'List all agreed operations for publication checks'})
        task = self.read_assignment('assign', 'alice')
        assert task['files'] == ['required.json'] and task['helper_card'] == 'fixture'
        claim = record(self.bb('card', 'claim', 'flow', 'fixture', 'alice'))
        self.helper = text(claim['operation_id'])
        args = ('resource', 'acquire', 'flow', 'fixture', 'alice', self.helper)
        self.bb(*args, 'file', 'required.json')
        self.bb(*args, 'file', 'interface.json', code=3)
        self.bb(*args, 'contract', 'utility', code=3)
        self.assignment = {**pin, 'helper_attempt': self.helper}
        self.send('accepted', 'alice', 'holder', {**self.assignment, 'kind': 'surface.accept',
                  'reply_to': 'assign'})
        draft = self.root / '.git/flow-scratch/adopt-alice/interface.json'
        names = sorted(record(record(json.loads(draft.read_text()))['operations']))
        assert names == ['normalize', 'paginate', 'stable_sort']
        (self.root / 'required.json').write_text(json.dumps(names) + '\n')
        self.git('add', 'required.json')
        self.git('commit', '-qm', 'Clause: DELEGATE-1 Preserve projected operation names')
        commit = self.git('rev-parse', 'HEAD')
        assert json.loads(self.git('show', commit + ':required.json')) == names
        self.bb('check', 'record', 'flow', 'fixture', 'alice', self.helper, commit,
                'fixture-contents', 'passed')
        self.send('result', 'alice', 'holder', {**self.assignment, 'kind': 'surface.result',
                  'reply_to': 'accepted', 'source_commit': commit, 'checks': {'fixture-contents': 'passed'},
                  'risk': 'Names only. Integrated compatibility pending.'})

    def review_fixture(self, commit: str) -> None:
        state = self.snapshot()
        message = next(m for m in rows(state['messages']) if m['id'] == 'result')
        assert message['actor'] == 'alice' and message['target'] == 'holder'
        result = record(json.loads(text(message['text'])))
        assert all(result[k] == v for k, v in self.assignment.items())
        source = text(result['source_commit'])
        assert any(e['commit'] == source and e['attempt'] == self.helper
                   and e['check'] == 'fixture-contents' and e['outcome'] == 'passed'
                   for e in rows(state['evidence']))
        fixture = self.git('show', commit + ':required.json')
        assert fixture == self.git('show', source + ':required.json')
        actual = record(json.loads(self.git('show', commit + ':interface.json')))
        assert json.loads(fixture) == sorted(record(actual['operations']))
        self.bb('check', 'record', 'flow', 'provider', 'holder', self.holder, commit,
                'integrated-fixture', 'passed')
        self.send('review-result', 'holder', 'alice', {**self.assignment,
                  'kind': 'surface.review', 'decision': 'accept', 'reply_to': 'result',
                  'source_commit': commit, 'checks': ['integrated-fixture']})
        self.finish('fixture', 'alice', self.helper, commit, 'required-names-present')

    def publish(self, combined: dict[str, object]) -> str:
        assert self.git('rev-parse', 'HEAD:interface.json') == self.base_blob
        assert any(r['kind'] == 'contract' and r['attempt'] == self.holder for r in rows(self.snapshot()['resources']))
        (self.root / 'interface.json').write_text(json.dumps(combined, sort_keys=True) + '\n')
        self.git('add', 'interface.json')
        self.git('commit', '-qm', 'Publish reviewed combined interface')
        commit = self.git('rev-parse', 'HEAD')
        actual = record(json.loads(self.git('show', commit + ':interface.json')))
        assert self.git('rev-parse', commit + ':interface.json') == self.git('rev-parse', self.projection + ':draft/interface.json')
        assert actual == combined
        self.review_fixture(commit)
        self.send('publish-r1', 'holder', 'all', {'format': 1, 'kind': 'surface.publish',
                  'surface': 'utility', 'holder_attempt': self.holder,
                  'projection_checkpoint': self.projection, 'source_commit': commit})
        for actor, operation in [('alice', 'paginate'), ('bob', 'stable_sort')]:
            assert operation in record(actual['operations']) and record(actual['operations'])['normalize'] == record(self.base['operations'])['normalize']
            self.send('confirm-' + actor, actor, 'holder', {'format': 1, 'kind': 'surface.confirm',
                      'surface': 'utility', 'consumer_card': 'consumer-' + actor,
                      'projection_checkpoint': self.projection, 'source_commit': commit,
                      'reply_to': 'publish-r1', 'verified_operation': operation})
            self.finish('consumer-' + actor, actor, self.consumers[actor], commit, 'published-contract-acceptance')
        self.finish('provider', 'holder', self.holder, commit, 'published-contract-equals-projection')
        for card, actor in [('request-alice', 'alice'), ('request-bob', 'bob'), ('projection-r1', 'holder')]:
            attempt = self.proposal_attempt if card == 'request-alice' else text(record(self.bb('card', 'claim', 'flow', card, actor))['operation_id'])
            assert set(('paginate', 'stable_sort')).issubset(record(actual['operations']))
            self.finish(card, actor, attempt, commit, 'decision-reconciled-with-source')
        return commit

    def run(self) -> dict[str, object]:
        self.setup()
        combined = self.negotiate()
        for actor in ('alice', 'bob'):
            self.adopt(actor, combined)
        self.delegate()
        commit = self.publish(combined)
        state = self.snapshot()
        assert len(rows(state['cards'])) == 7 and all(c['status'] == 'done' for c in rows(state['cards']))
        assert not state['resources']
        assert len(self.git('worktree', 'list', '--porcelain').split('worktree ')) == 2
        self.bb('board', 'export', self.root / 'board.html')
        return {'source_commit': commit, 'projection_checkpoint': self.projection,
                'cards_done': 7, 'held_resources': 0, 'messages': len(rows(state['messages'])),
                'concurrent_requests': self.trace,
                'scope': 'Scripted actors and JSON interface bytes; no consumer/provider language compatibility or runtime implementation claimed.'}


def main() -> None:
    binary = sys.argv[1]
    if len(sys.argv) == 3:
        root = Path(sys.argv[2]).resolve()
        result = Flow(root, binary).run()
        (root / 'report.json').write_text(json.dumps(result, indent=2) + '\n')
        print(json.dumps(result, indent=2))
    else:
        with tempfile.TemporaryDirectory(prefix='bb-interface-flow-') as directory:
            print(json.dumps(Flow(Path(directory) / 'project', binary).run(), indent=2))


if __name__ == '__main__':
    main()
