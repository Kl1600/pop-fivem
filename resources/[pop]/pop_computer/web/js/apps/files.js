/* POP OS : Fichiers. Documents texte du personnage (docs:list kind = 'doc'). */
(function () {
  'use strict';

  let st = null;

  function sideItem(parent, icon, key, active) {
    const b = OS.el('button', 'side-item' + (active ? ' is-active' : ''), parent);
    b.type = 'button';
    b.appendChild(OS.svg(icon));
    OS.loc('span', 'side-label', b, key);
    return b;
  }

  function selected() {
    if (!st || st.sel === null) return null;
    return st.items.find((i) => i.id === st.sel) || null;
  }

  function updateButtons() {
    const has = !!selected();
    st.bRename.disabled = !has;
    st.bDelete.disabled = !has;
  }

  function render() {
    const s = st;
    OS.clear(s.list);
    if (!s.items.length) {
      OS.loc('div', 'empty', s.list, s.loading ? 'loading' : 'files_empty');
      updateButtons();
      return;
    }
    s.items.forEach((item) => {
      const row = OS.el('div', 'row' + (item.id === s.sel ? ' is-sel' : ''), s.list);
      row.tabIndex = 0;
      row.appendChild(OS.svg('doc', 'row-icon'));
      const main = OS.el('div', 'row-main', row);
      OS.el('div', 'row-title', main, item.title || Pop.t('files_untitled')).dir = 'auto';
      OS.el('div', 'row-sub', main, Pop.t('files_updated', OS.date(item.updated_at)));
      row.addEventListener('click', () => {
        s.sel = item.id;
        s.list.querySelectorAll('.row.is-sel').forEach((r) => r.classList.remove('is-sel'));
        row.classList.add('is-sel');
        updateButtons();
      });
      row.addEventListener('dblclick', () => WM.open('editor', { id: item.id }));
      row.addEventListener('keydown', (e) => { if (e.key === 'Enter') WM.open('editor', { id: item.id }); });
    });
    updateButtons();
  }

  function load() {
    const s = st;
    if (!s) return;
    s.seq += 1;
    const seq = s.seq;
    const q = s.search.value.trim();
    OS.api('docs:list', q ? { kind: 'doc', q: q } : { kind: 'doc' }).then((r) => {
      if (st !== s || seq !== s.seq) return;
      s.loading = false;
      if (!r.ok) { OS.fail(r); s.items = []; render(); return; }
      s.items = OS.list(r.items).filter((i) => i && Number.isInteger(i.id));
      if (!s.items.some((i) => i.id === s.sel)) s.sel = null;
      render();
    });
  }

  function newDoc() { WM.open('editor', { id: null, fresh: true }); }

  function rename() {
    const s = st;
    const item = selected();
    if (!item) return;
    OS.dialog.prompt('files_rename_prompt', item.title, OS.limit('title', 60), s.win).then((v) => {
      if (v === null || st !== s) return;
      const title = v.trim();
      if (!title) { OS.toast('title_required', [], 'error'); return; }
      if (title === item.title) return;
      OS.api('docs:get', { id: item.id }).then((r) => {
        if (!r.ok || !r.doc) { OS.fail(r); return; }
        const d = r.doc;
        OS.api('docs:save', { id: item.id, kind: 'doc', title: title, body: String(d.body || ''), pinned: !!d.pinned }).then((r2) => {
          if (!r2.ok) { OS.fail(r2, [OS.limit('title', 60)]); return; }
          OS.toast('saved', [], 'success');
          OS.emit('docs:changed', { id: item.id, title: title });
        });
      });
    });
  }

  function remove() {
    const s = st;
    const item = selected();
    if (!item) return;
    OS.dialog.confirm('files_delete_confirm', [item.title || Pop.t('files_untitled')], s.win).then((ok) => {
      if (!ok || st !== s) return;
      OS.api('docs:delete', { id: item.id }).then((r) => {
        if (!r.ok) { OS.fail(r); return; }
        OS.emit('docs:deleted', { id: item.id });
        OS.emit('docs:changed', { id: item.id });
      });
    });
  }

  function onChanged() { load(); }

  OS.apps.register({
    id: 'files',
    nameKey: 'app_files',
    icon: 'img/icons/files.svg',
    width: 760, height: 480, minWidth: 480, minHeight: 300,
    dock: true,

    mount(win) {
      const root = OS.el('div', 'split app-files', win.body);
      const side = OS.el('aside', 'sidebar', root);
      sideItem(side, 'doc', 'files_documents', true);
      sideItem(side, 'note', 'app_notes', false).addEventListener('click', () => WM.open('notes'));

      const pane = OS.el('div', 'pane', root);
      const tb = OS.el('div', 'toolbar', pane);
      const search = OS.searchField(tb);
      OS.el('div', 'grow', tb);
      OS.button(tb, { key: 'new', icon: 'plus', onClick: newDoc });
      const bRename = OS.button(tb, { key: 'rename', onClick: rename });
      const bDelete = OS.button(tb, { key: 'delete', cls: 'is-danger', onClick: remove });
      const list = OS.el('div', 'list', pane);

      st = { win: win, list: list, search: search, bRename: bRename, bDelete: bDelete, items: [], sel: null, seq: 0, loading: true };
      st.debounced = OS.debounce(load, 300);
      search.addEventListener('input', st.debounced);
      OS.on('docs:changed', onChanged);
      render();
      load();
    },

    unmount() {
      if (st) st.debounced.cancel();
      OS.off('docs:changed', onChanged);
      st = null;
    },

    shortcut(key) { if (key === 'n') newDoc(); }
  });
})();
