const BoardPages = (() => {
  const saved = new Map();
  const completed = new Set();
  let current = null;

  function key(pager) {
    return pager.closest('[role=tabpanel]').id + '\0' + pager.dataset.label;
  }

  function draw(view) {
    const {state, matched, controls, target, empty, records, pager} = view;
    const pages = Math.max(1, Math.ceil(matched.length / state.size));
    state.page = Math.max(0, Math.min(state.page, pages - 1));
    const start = state.page * state.size;
    target.innerHTML = matched.slice(start, start + state.size).map(row => row[1]).join('');
    empty.hidden = matched.length !== 0;
    controls.querySelector('.page-range').textContent =
      `${matched.length ? start + 1 : 0}–${Math.min(start + state.size, matched.length)} of ${matched.length}` +
      (state.query ? ` matches (${records.length} total)` : '') + ` · Page ${state.page + 1} of ${pages}`;
    controls.querySelectorAll('[data-go]').forEach(button => {
      const first = ['first', 'previous'].includes(button.dataset.go);
      button.disabled = first ? state.page === 0 : state.page === pages - 1;
      button.setAttribute('aria-label', `${button.textContent} page of ${pager.dataset.label}`);
    });
    activate(target);
  }

  function filter(view) {
    if (!view.pager.isConnected) return;
    const query = view.state.query.toLocaleLowerCase();
    view.matched = query ? view.records.filter(row => row[0].toLocaleLowerCase().includes(query)) : view.records;
    draw(view);
  }

  function bind(view) {
    const {controls, state} = view;
    const search = controls.querySelector('input');
    const size = controls.querySelector('select');
    search.value = state.query; size.value = String(state.size);
    let timer;
    search.addEventListener('input', () => {
      clearTimeout(timer); state.query = search.value; state.page = 0;
      timer = setTimeout(() => filter(view), 120);
    });
    size.addEventListener('change', () => { state.size = Number(size.value); state.page = 0; draw(view); });
    controls.querySelectorAll('[data-go]').forEach(button => button.addEventListener('click', () => {
      const direction = button.dataset.go;
      state.page = direction === 'first' ? 0 : direction === 'last' ? Math.ceil(view.matched.length / state.size) - 1 :
        state.page + (direction === 'next' ? 1 : -1);
      draw(view);
    }));
  }

  function initialize(pager) {
    if (!pager.isConnected || pager.dataset.ready || pager.closest('details:not([open])')) return;
    pager.dataset.ready = 'true';
    const source = pager.querySelector(':scope > script[data-records]');
    const records = JSON.parse(source.textContent);
    source.remove();
    const state = saved.get(key(pager)) || { page: 0, size: Number(pager.dataset.size), query: '' };
    saved.set(key(pager), state);
    const view = {pager, records, state, matched: records,
      controls: pager.querySelector(':scope > .paging-controls'),
      target: pager.querySelector(':scope > .page-content [data-items]'),
      empty: pager.querySelector(':scope > .page-empty')};
    view.controls.hidden = false;
    pager.querySelector(':scope > .page-fallback').hidden = true;
    bind(view); filter(view);
  }

  function activate(root) {
    const opened = [...root.querySelectorAll('details[open]')];
    if (root.matches('details[open]')) opened.unshift(root);
    opened.forEach(detail => {
      const template = detail.querySelector(':scope > template[data-detail]');
      const content = detail.querySelector(':scope > [data-detail-content]');
      if (template && !content.childNodes.length) content.append(template.content.cloneNode(true));
    });
    root.querySelectorAll('.paged').forEach(initialize);
    BoardGraph.mount(root);
  }

  function mount(panel) {
    const content = panel.querySelector(':scope > .panel-content');
    if (content.childNodes.length) return;
    content.append(panel.querySelector(':scope > template[data-panel]').content.cloneNode(true));
    const closed = content.querySelector('details.completed');
    if (closed) {
      closed.open = completed.has(panel.id);
      closed.addEventListener('toggle', () => {
        if (closed.open) completed.add(panel.id); else completed.delete(panel.id);
      });
    }
    if (!content.dataset.bound) {
      content.dataset.bound = 'true';
      content.addEventListener('toggle', event => {
        if (event.target.open) activate(event.target);
      }, true);
    }
    activate(content);
  }

  function clear(panel) {
    panel.querySelector(':scope > .panel-content').replaceChildren();
  }

  function show(panel) {
    if (current && current !== panel) clear(current);
    current = panel;
    mount(panel);
  }

  window.addEventListener('beforeprint', () => {
    if (current) current.closest('.project').querySelectorAll('[role=tabpanel]').forEach(mount);
  });
  window.addEventListener('afterprint', () => {
    document.querySelectorAll('[role=tabpanel]').forEach(panel => { if (panel !== current) clear(panel); });
  });
  return { show };
})();
