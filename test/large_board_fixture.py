"""Valid large snapshots in disposable Git repos; no thousands of CLI setup mutations."""
import json
from pathlib import Path
import subprocess


def create(root, binary, cards=5000, files=50000, instructions=300, agents=1000, messages=10000):
    binary = Path(binary).resolve()
    root = Path(root)
    root.mkdir(parents=True)

    def git(*args, data=None):
        return subprocess.run(['git', *args], cwd=root, input=data, capture_output=True,
                              check=True).stdout.decode().strip()

    def blob(value):
        data = value if isinstance(value, bytes) else json.dumps(value).encode()
        return git('hash-object', '-w', '--stdin', data=data)

    def tree(entries):
        data = ''.join(f'{mode} {kind} {oid}\t{name}\0' for mode, kind, oid, name in entries)
        return git('mktree', '-z', data=data.encode())

    subprocess.run([str(binary), 'init', 'scale'], cwd=root, capture_output=True, check=True)
    git('config', 'user.name', 'Scale fixture')
    git('config', 'user.email', 'scale@localhost')
    source = git('rev-parse', 'HEAD')
    before = git('rev-parse', 'refs/heads/botboard')
    state = json.loads(git('show', before + ':state.json'))
    project = state['projects'][0]
    original_bundle = project['bundle']
    members = []
    for row in git('ls-tree', original_bundle).splitlines():
        header, name = row.split('\t', 1)
        mode, kind, oid = header.split()
        members.append((mode, kind, oid, name))
    text = blob(b'Registered instruction content.\n')
    members += [('100644', 'blob', text, f'guide-{i:05}.md') for i in range(instructions)]
    members += [('100644', 'blob', blob(('€' * 10000 + 'FULL_FILE_TAIL').encode()), 'large.md'),
                ('100644', 'blob', blob(b''), 'empty.md'),
                ('100644', 'blob', text, 'x&<tag>.md')]
    empty = tree([])
    checkpoint = tree([('040000', 'tree', empty, 'base'), ('040000', 'tree', empty, 'draft')])
    modules = {f'module-{i:04}': [] for i in range(max(1, files // 250))}
    names = list(modules)
    for i in range(files):
        modules[names[i % len(names)]].append(f'src/file-{i:06}.ml')
    declaration = {'format':1,'modules':{name:{'interfaces':paths[:1],
        'uses':names[i+1:i+2], 'summary':'Scale fixture module', 'checks':['contract-tests']}
        for i,(name,paths) in enumerate(modules.items())}}
    members.append(('100644','blob',blob(declaration),'surfaces.json'))
    bundle = tree(members)
    project.update(bundle=bundle, modules=modules, max_active_cards=cards + 1)
    state['agents'] = [{'project':'scale', 'id':f'agent-{i:05}', 'name':f'Worker {i}'} for i in range(agents)]
    state.update(cards=[], resources=[], evidence=[], messages=[], receipts=[])
    live = []
    for i in range(cards):
        name = f'card-{i:06}'
        status = ('doing', 'waiting', 'open', 'open')[i % 20] if i % 20 < 4 else 'done'
        holding = None
        if status in ('doing', 'waiting'):
            holding = {'agent':f'agent-{i % agents:05}', 'attempt':f'claim-{i}',
                       'bundle':bundle, 'policy':'verified'}
        card = dict(project='scale', id=name, title=f'Outcome {i}', acceptance=f'Acceptance {i}',
                    modules=[names[i % len(names)]], status=status, holding=holding,
                    checkpoint=checkpoint if i % 10 == 0 else None, reason='Context ' + str(i))
        state['cards'].append(card)
        if holding:
            operation = holding['attempt']
            state['receipts'].append(dict(id=operation, request=json.dumps({'args':['claim','scale',name,holding['agent']], 'attached':[]}),
                                         result={'operation_id':operation,'result':card}))
            live.append(card)
    for i in range(messages):
        operation = f'message-{i}'
        text = f'Durable message {i} <script>alert("unsafe")</script>'
        message = dict(id=operation,project='scale',actor='agent-00000',target='all',text=text)
        state['messages'].append(message)
        state['receipts'].append(dict(id=operation,request=json.dumps({'args':['say','scale','agent-00000','all',text],'attached':[]}),
                                     result={'operation_id':operation,'result':message}))
        if live:
            c = live[i % len(live)]
            state['evidence'].append(dict(project='scale',card=c['id'],attempt=c['holding']['attempt'],
                                         commit=source,check=f'check-{i:06}',outcome='passed'))
    other = dict(project, id='other', modules={'other':['other.txt']})
    state['projects'].append(other)
    state['cards'].append(dict(project='other',id='other-only',title='Independent project',
                               acceptance='Isolated',modules=['other'],status='open',holding=None,
                               checkpoint=None,reason=''))
    # Exercise held-resource tables without duplicate ownership.
    for c in live[:len(names)]:
        state['resources'].append(dict(project='scale',card=c['id'],attempt=c['holding']['attempt'],
                                      kind='file',name=modules[c['modules'][0]][int(c['id'][5:]) // len(names)]))
    root_tree = tree([('100644','blob',blob(state),'state.json'),
                      ('100644','blob',blob({'format':0}),'event.json'),
                      ('040000','tree',tree([('040000','tree',bundle,bundle)]),'bundles'),
                      ('040000','tree',tree([('040000','tree',checkpoint,checkpoint)]),'checkpoints')])
    tip = git('commit-tree',root_tree,'-p',before,data=b'Large valid test snapshot\n')
    git('update-ref','refs/heads/botboard',tip,before)
    return {'cards':cards,'files':files,'instructions':sum(bool(name) for name in git('ls-tree', '-rz', '--name-only', bundle).split('\0')),'agents':agents,
            'messages':messages,'checks':len(state['evidence']), 'receipts':len(state['receipts']),
            'source':source,'board':tip}

if __name__ == '__main__':
    import sys
    print(json.dumps(create(sys.argv[1], sys.argv[2]), indent=2))
