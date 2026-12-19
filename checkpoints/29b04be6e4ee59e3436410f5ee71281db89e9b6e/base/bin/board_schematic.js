const BoardGraph = (() => {
  const NS = 'http://www.w3.org/2000/svg';
  const selected = new Map();
  function element(tag, attrs = {}, text = '') {
    const node = document.createElementNS(NS, tag);
    Object.entries(attrs).forEach(([key, value]) => node.setAttribute(key, value));
    node.textContent = text;
    return node;
  }
  function related(nodes, id) {
    const own = nodes.find(n => n.id === id);
    return new Set([id, ...(own?.uses || []), ...nodes.filter(n => (n.uses || []).includes(id)).map(n => n.id)]);
  }
  function positions(nodes) {
    const rank = new Map(nodes.map(n => [n.id, 0]));
    // The declaration has already been validated as a DAG. Bound work to the displayed slice.
    for (let pass = 0; pass < nodes.length; pass++) {
      let changed = false;
      nodes.forEach(n => (n.uses || []).filter(id => rank.has(id)).forEach(id => {
        if (rank.get(id) <= rank.get(n.id)) { rank.set(id, rank.get(n.id) + 1); changed = true; }
      }));
      if (!changed) break;
    }
    const counts = new Map(), at = new Map();
    nodes.forEach(n => {
      const r = rank.get(n.id), row = counts.get(r) || 0;
      counts.set(r, row + 1); at.set(n.id, {x:24 + r * 235, y:32 + row * 100});
    });
    return {at, width:Math.max(740, ...[...at.values()].map(p => p.x + 215)),
      height:Math.max(300, ...[...at.values()].map(p => p.y + 94))};
  }
  function inspect(host, nodes, node, choose) {
    const panel = host.querySelector('.graph-inspector'); panel.replaceChildren();
    const add = (tag, text, cls) => {
      const el = document.createElement(tag); el.textContent = text;
      if (cls) el.className = cls; panel.append(el); return el;
    };
    add('span', node.declared ? 'Declared boundary' : 'Boundary not declared', 'eyebrow');
    add('h4', node.id); add('p', node.summary || 'No responsibility statement supplied.');
    const relations = [['Uses', node.uses || []], ['Used by', nodes.filter(n => (n.uses || []).includes(node.id)).map(n => n.id)]];
    relations.forEach(([title, ids]) => {
      add('h5', title);
      if (!ids.length) add('p', 'None declared');
      ids.forEach(id => { const button = add('button', id, 'relation'); button.type = 'button'; button.onclick = () => choose(id); });
    });
    [['Public interfaces', node.interfaces], ['Contract clauses', node.clauses], ['Check obligations', node.checks]].forEach(([title, lines]) => {
      add('h5', title); (lines?.length ? lines : ['Not declared']).forEach(line => add('p', line));
    });
    add('p', `${node.cards} cards · ${node.active} active. Dependencies do not grant write authority.`, 'muted');
  }
  function draw(host, nodes, focus, choose) {
    const neighborhood = focus ? related(nodes, focus) : null;
    const candidates = neighborhood ? nodes.filter(n => neighborhood.has(n.id)) : nodes;
    // Keep focus visible even when a very highly connected module exceeds the display cap.
    candidates.sort((a,b) => a.id === focus ? -1 : b.id === focus ? 1 : a.id.localeCompare(b.id));
    const visible = candidates.slice(0, 40), {at,width,height} = positions(visible);
    host.querySelector('[data-graph-count]').textContent = `${visible.length} of ${nodes.length} modules · ${candidates.length > 40 ? 'view capped at 40; focus another module to explore' : focus ? 'one-hop neighborhood' : 'overview'}`;
    const svg = element('svg', {viewBox:`0 0 ${width} ${height}`, width, height, role:'group', 'aria-label':'Declared module dependency DAG'});
    const arrowId = host.closest('[role=tabpanel]').id + '-arrow';
    const defs = element('defs'), marker = element('marker', {id:arrowId, viewBox:'0 0 10 10', refX:9, refY:5, markerWidth:6, markerHeight:6, orient:'auto-start-reverse'});
    marker.append(element('path', {d:'M 0 0 L 10 5 L 0 10 z', fill:'currentColor'})); defs.append(marker); svg.append(defs);
    visible.forEach(n => (n.uses || []).filter(id => at.has(id)).forEach(id => {
      const a = at.get(n.id), b = at.get(id), x = a.x + 190, y = a.y + 33;
      const edge = element('path', {d:`M${x},${y} C${x+24},${y} ${b.x-24},${b.y+33} ${b.x},${b.y+33}`, class:'dag-edge', 'marker-end':`url(#${arrowId})`});
      edge.append(element('title', {}, `${n.id} uses ${id}`)); svg.append(edge);
    }));
    visible.forEach(n => {
      const {x,y} = at.get(n.id), group = element('g', {class:'dag-node' + (n.id === focus ? ' selected' : ''), role:'button', tabindex:0, 'aria-label':`Inspect ${n.id}`, transform:`translate(${x},${y})`});
      group.append(element('rect', {width:190,height:66,rx:10}), element('title',{},n.id),
        element('text',{x:14,y:26,class:'dag-title'},n.id.length > 24 ? n.id.slice(0,22)+'…' : n.id),
        element('text',{x:14,y:47,class:'dag-caption'},`${n.active} active · ${n.cards} cards${n.declared ? '' : ' · undeclared'}`));
      group.onclick = () => choose(n.id);
      group.onkeydown = e => { if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); choose(n.id); } };
      svg.append(group);
    });
    host.querySelector('.graph-canvas').replaceChildren(svg);
  }
  function mount(root) {
    root.querySelectorAll('.schematic').forEach(host => {
      if (host.dataset.ready) return; host.dataset.ready = 'true';
      const source = host.querySelector('script[data-graph]');
      const nodes = JSON.parse(source.textContent); source.remove();
      const select = host.querySelector('[data-graph-focus]'), key = host.closest('[role=tabpanel]').id;
      nodes.forEach(n => { const option = document.createElement('option'); option.value = n.id; option.textContent = n.id; select.append(option); });
      const choose = id => {
        selected.set(key,id); select.value = id; draw(host,nodes,id,choose);
        const node = nodes.find(n => n.id === id);
        if (node) inspect(host,nodes,node,choose);
        else { host.querySelector('.graph-inspector').textContent = 'Select a module to inspect its interfaces, consumers and check obligations.'; }
      };
      select.onchange = () => choose(select.value); choose(selected.get(key) || '');
    });
  }
  return {mount};
})();
