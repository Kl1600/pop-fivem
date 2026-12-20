/* POP OS : Notes. Deux colonnes, enregistrement automatique (1,5 s après la frappe, 1 requête / 2 s au plus). */
(function () {
  'use strict';

  const IDLE_MS = 1500;
  const MIN_GAP_MS = 2000;
  let st = null;

  // Titre = première ligne non vide, 80 caractères au plus (le serveur coupe à 60).
  function noteTitle(body) {
    const line = String(body || '').split('\n').map((l) => l.trim()).find((l) => l.length > 0) || '';
    return line ? OS.cut(line, 80) : Pop.t('files_untitled');
  }

  function sortItems() {
    st.items.sort((a, b) => {
      if (!!a.pinned !== !!b.pinned) return a.pinned ? -1 : 1;
      return (Number(b.updated_at) || 0) - (Number(a.updated_at) || 0);
    });
  }

  function renderList() {
    const s = st;
    OS.clear(s.list);
    if (!s.items.length) {
      OS.loc('div', 'empty', s.list, s.loading ? 'loading' : 'notes_empty');
      return;
    }
    s.items.forEach((item) => {
      const row = OS.el('div', 'row row-note' + (s.cur && s.cur.item === item ? ' is-sel' : ''), s.list);
      row.tabIndex = 0;
      const main = OS.el('div', 'row-main', row);
      const head = OS.el('div', 'row-head', main);
      if (item.pinned) head.appendChild(OS.svg('pin', 'row-pin'));
      OS.el('div', 'row-title', head, item.title || Pop.t('files_untitled')).dir = 'auto';
      const sub = OS.el('div', 'row-sub', main);
      OS.el('span', 'nowrap', sub, OS.date(item.updated_at));
      const prev = String(item.preview || '').split('\n').slice(1).join(' ').trim();
      if (prev) OS.el('span', 'row-preview', sub, prev).dir = 'auto';
      row.addEventListener('click', () => select(item));
    });
  }

  function renderEditor() {
    const s = st;
    const has = !!s.cur;
    s.editor.classList.toggle('is-empty', !has);
    s.ta.disabled = !has || s.loadingNote;
    s.bPin.disabled = !has;
    s.bDelete.disabled = !has;
    if (!has) { s.ta.value = ''; s.date.textContent = ''; }
    else s.date.textContent = OS.date(s.cur.item.updated_at);
    const pinned = has && !!s.cur.pinned;
    const label = s.bPin.querySelector('.btn-label');
    label.setAttribute('data-locale', pinned ? 'notes_unpin' : 'notes_pin');
    label.textContent = Pop.t(pinned ? 'notes_unpin' : 'notes_pin');
    s.bPin.classList.toggle('is-on', pinned);
  }

  function load() {
    const s = st;
    OS.api('docs:list', { kind: 'note' }).then((r) => {
      if (st !== s) return;
      s.loading = false;
      if (!r.ok) { OS.fail(r); renderList(); return; }
      const fresh = s.items.filter((i) => !i.id);
      s.items = fresh.concat(OS.list(r.items).filter((i) => i && Number.isInteger(i.id)));
      sortItems();
      renderList();
      if (!s.cur && s.items.length) select(s.items[0]);
    });
  }

  /* ---------- Enregistrement ---------- */

  function schedule() {
    clearTimeout(st.timer);
    st.timer = setTimeout(() => save(false), IDLE_MS);
  }

  // force = true : fermeture, changement de note ou épingle (sans attendre l'intervalle de 2 s).
  function save(force) {
    const s = st;
    if (!s || !s.cur || !s.dirty) return;
    clearTimeout(s.timer);
    s.timer = null;
    // Une requête est en cours : la note sera renvoyée à la réponse (jamais deux créations en parallèle).
    if (s.saving) { s.pending = s.cur; s.dirty = false; return; }
    const wait = MIN_GAP_MS - (Date.now() - s.last);
    if (!force && wait > 0) { s.timer = setTimeout(() => save(false), wait); return; }
    s.dirty = false;
    send(s, s.cur);
  }

  function send(s, cur) {
    if (!cur.id && !cur.body.trim()) return;
    const title = noteTitle(cur.body);
    const payload = { kind: 'note', title: title, body: cur.body, pinned: !!cur.pinned };
    if (cur.id) payload.id = cur.id;
    s.saving = true;
    s.last = Date.now();

    OS.api('docs:save', payload).then((r) => {
      s.saving = false;
      if (r.ok) {
        if (Number.isInteger(r.id)) { cur.id = r.id; cur.item.id = r.id; }
        cur.item.title = title;
        cur.item.preview = OS.cut(payload.body, 80);
        cur.item.pinned = payload.pinned;
        if (r.updated_at) cur.item.updated_at = r.updated_at;
        if (st === s) { sortItems(); renderList(); renderEditor(); }
      } else {
        if (st === s && s.cur === cur) s.dirty = true;
        const lim = r.err === 'limit_reached' ? OS.limit('notesMax', 100) : OS.limit('noteBody', 5000);
        OS.fail(r, [lim]);
      }
      const next = s.pending;
      s.pending = null;
      if (next && r.ok) send(s, next);
    });
  }

  /* ---------- Actions ---------- */

  // Retire les nouvelles notes restées vides (jamais envoyées au serveur).
  function dropEmptyFresh(keep) {
    st.items = st.items.filter((i) => i.id || i.hasBody || i === keep);
  }

  function select(item) {
    const s = st;
    if (s.cur && s.cur.item === item) return;
    save(true);
    dropEmptyFresh(item);
    s.cur = { id: item.id || null, body: '', pinned: !!item.pinned, item: item };
    s.ta.value = '';
    renderList();
    if (!item.id) {
      s.loadingNote = false;
      renderEditor();
      s.ta.focus();
      return;
    }
    s.loadingNote = true;
    renderEditor();
    const cur = s.cur;
    OS.api('docs:get', { id: item.id }).then((r) => {
      if (st !== s || s.cur !== cur) return;
      s.loadingNote = false;
      if (!r.ok || !r.doc) { OS.fail(r); s.cur = null; renderEditor(); return; }
      cur.body = String(r.doc.body || '');
      cur.pinned = !!r.doc.pinned;
      s.ta.value = cur.body;
      renderEditor();
    });
  }

  function newNote() {
    const s = st;
    if (!s) return;
    if (s.cur && !s.cur.id && !s.cur.body.trim()) { s.ta.focus(); return; }
    const item = { id: null, title: Pop.t('files_untitled'), pinned: false, updated_at: Math.floor(Date.now() / 1000), preview: '' };
    s.items.unshift(item);
    select(item);
  }

  function togglePin() {
    const s = st;
    if (!s.cur) return;
    s.cur.pinned = !s.cur.pinned;
    s.cur.item.pinned = s.cur.pinned;
    renderEditor();
    if (s.cur.id || s.cur.body.trim()) { s.dirty = true; save(true); }
    sortItems();
    renderList();
  }

  function remove() {
    const s = st;
    const cur = s.cur;
    if (!cur) return;
    OS.dialog.confirm('notes_delete_confirm', [], s.win).then((ok) => {
      if (!ok || st !== s || s.cur !== cur) return;
      const drop = () => {
        clearTimeout(s.timer);
        s.dirty = false;
        s.items = s.items.filter((i) => i !== cur.item);
        s.cur = null;
        renderList();
        renderEditor();
        if (s.items.length) select(s.items[0]);
      };
      if (!cur.id) { drop(); return; }
      OS.api('docs:delete', { id: cur.id }).then((r) => {
        if (st !== s) return;
        if (!r.ok) { OS.fail(r); return; }
        drop();
      });
    });
  }

  OS.apps.register({
    id: 'notes',
    nameKey: 'app_notes',
    icon: 'img/icons/notes.svg',
    width: 720, height: 460, minWidth: 420, minHeight: 300,
    dock: true,

    mount(win) {
      const root = OS.el('div', 'split app-notes', win.body);
      const col = OS.el('aside', 'sidebar notes-col', root);
      const tb = OS.el('div', 'side-tools', col);
      OS.button(tb, { key: 'new', icon: 'plus', onClick: () => newNote() });
      const list = OS.el('div', 'list', col);

      const editor = OS.el('div', 'pane notes-editor', root);
      const etb = OS.el('div', 'toolbar', editor);
      const date = OS.el('span', 'muted sm ellipsis', etb);
      OS.el('div', 'grow', etb);
      const bPin = OS.button(etb, { key: 'notes_pin', icon: 'pin', onClick: () => togglePin() });
      const bDelete = OS.button(etb, { key: 'delete', cls: 'is-danger', icon: 'trash', onClick: () => remove() });
      const ta = OS.field(editor, { tag: 'textarea', max: OS.limit('noteBody', 5000), cls: 'text-area' });

      st = {
        win: win, list: list, editor: editor, date: date, bPin: bPin, bDelete: bDelete, ta: ta,
        items: [], cur: null, dirty: false, saving: false, pending: false, last: 0, timer: null,
        loading: true, loadingNote: false
      };
      ta.addEventListener('input', () => {
        if (!st.cur) return;
        st.cur.body = ta.value;
        st.cur.item.hasBody = ta.value.trim().length > 0;
        st.cur.item.title = noteTitle(ta.value);
        const t = st.list.querySelector('.row.is-sel .row-title');
        if (t) t.textContent = st.cur.item.title;
        st.dirty = true;
        schedule();
      });
      renderList();
      renderEditor();
      load();
    },

    flush() { save(true); },

    canClose() { save(true); return Promise.resolve(true); },

    unmount() {
      if (!st) return;
      save(true);
      clearTimeout(st.timer);
      st = null;
    },

    shortcut(key) { if (key === 'n') newNote(); }
  });
})();
