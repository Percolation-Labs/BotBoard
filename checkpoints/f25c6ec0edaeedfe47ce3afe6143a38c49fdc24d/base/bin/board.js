(() => {
  const projects = [...document.querySelectorAll('.project')];
  const picker = document.getElementById('project-picker');

  function tabs(project) {
    return [...project.querySelectorAll('[role="tab"]')];
  }

  function activate(tab, focus = false) {
    tabs(tab.closest('.project')).forEach(item => {
      const selected = item === tab;
      item.setAttribute('aria-selected', String(selected));
      item.tabIndex = selected ? 0 : -1;
      document.getElementById(item.getAttribute('aria-controls')).hidden = !selected;
    });
    BoardPages.show(document.getElementById(tab.getAttribute('aria-controls')));
    if (focus) tab.focus();
  }

  function show(project) {
    projects.forEach(item => { item.hidden = item !== project; });
    if (picker) picker.value = project.id;
  }

  function remember(tab) {
    history.replaceState(null, '', '#' + tab.id);
  }

  function fromHash() {
    const tab = projects.flatMap(tabs).find(item => '#' + item.id === location.hash);
    if (!tab) return false;
    show(tab.closest('.project'));
    activate(tab);
    return true;
  }

  function bindKeyboard(tab, index, items) {
    tab.addEventListener('keydown', event => {
      let next;
      if (event.key === 'ArrowRight') next = (index + 1) % items.length;
      else if (event.key === 'ArrowLeft') next = (index + items.length - 1) % items.length;
      else if (event.key === 'Home') next = 0;
      else if (event.key === 'End') next = items.length - 1;
      else return;
      event.preventDefault();
      activate(items[next], true);
      remember(items[next]);
    });
  }

  projects.forEach(project => {
    const items = tabs(project);
    items.forEach((tab, index) => {
      tab.addEventListener('click', () => {
        activate(tab);
        remember(tab);
      });
      bindKeyboard(tab, index, items);
    });
    items.forEach((item, index) => {
      item.setAttribute('aria-selected', String(index === 0));
      item.tabIndex = index === 0 ? 0 : -1;
      document.getElementById(item.getAttribute('aria-controls')).hidden = index !== 0;
    });
  });

  if (projects.length && !fromHash()) { show(projects[0]); activate(tabs(projects[0])[0]); }
  if (picker) {
    picker.parentElement.hidden = false;
    picker.addEventListener('change', () => {
      const current = projects.find(project => !project.hidden);
      const view = current.querySelector('[aria-selected="true"]').dataset.view;
      const next = projects.find(project => project.id === picker.value);
      show(next);
      const tab = tabs(next).find(item => item.dataset.view === view) || tabs(next)[0];
      activate(tab);
      remember(tab);
    });
  }
  window.addEventListener('hashchange', fromHash);
})();
