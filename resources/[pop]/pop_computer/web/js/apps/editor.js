/* POP OS : Éditeur. Un document de Fichiers à la fois, texte brut, Ctrl+S. Pas d'icône au Dock fermé. */
(function () {
  'use strict';

  let st = null;

  function updateCount() {
    st.count.textContent = Pop.t('editor_chars', st.ta.value.length, OS.limit('docBody', 20000));
  }

  function updateTitle() {
    st.win.setTitle(st.title.value.trim() || Pop.t('files_untitled'));
  }

  function setBusy(busy) {
    st.title.disabled = busy;
    st.ta.disabled = busy;
    st.save.disabled = busy;
  }

  function fill(doc) {
    st.id = doc ? doc.id : null;
    st.title.value = doc ? String(doc.title || '') : '';
    st.ta.value = doc ? String(doc.body || '') : '';
    st.dirty = false;
    updateCount();
    updateTitle();
  }

  function load(data) {
    const s = st;
    const id = data && Number.isInteger(data.id) ? data.id : null;
    s.seq += 1;
    const seq = s.seq;
    if (!id) {
      fill(null);
      setBusy(false);
      s.title.focus();
      return;
    }
    setBusy(true);
    OS.api('docs:get', { id: id }).then((r) => {
      if (st !== s || seq !== s.seq) return;
      setBusy(false);
      if (!r.ok || !r.doc) { OS.fail(r); fill(null); return; }
      fill(r.doc);
      s.ta.focus();
    });
  }

  function confirmDiscard() {
    if (!st || !st.dirty) return Promise.resolve(true);
    return OS.dialog.confirm('editor_unsaved', [], st.win);
  }

  function save() {
    const s = st;
    if (!s || s.saving) return;
    const title = s.title.value.trim();
    if (!title) { OS.toast('title_required', [], 'error'); s.title.focus(); return; }
    const body = s.ta.value;
    s.saving = true;
    s.save.disabled = true;
    const payload = { kind: 'doc', title: title, body: body };
    if (s.id) payload.id = s.id;
    OS.api('docs:save', payload).then((r) => {
      if (st !== s) return;
      s.saving = false;
      s.save.disabled = false;
      if (!r.ok) {
        const lim = r.err === 'limit_reached' ? OS.limit('docsMax', 100) : OS.limit('docBody', 20000);
        OS.fail(r, [lim]);
        return;
      }
      if (Number.isInteger(r.id)) s.id = r.id;
      if (s.title.value.trim() === title && s.ta.value === body) s.dirty = false;
      OS.toast('saved', [], 'success');
      OS.emit('docs:changed', { id: s.id });
    });
  }

  function onDeleted(d) {
    if (st && d && d.id === st.id) { st.id = null; st.dirty = true; }
  }

  OS.apps.register({
    id: 'editor',
    nameKey: 'app_editor',
    icon: 'img/icons/editor.svg',
    width: 760, height: 540, minWidth: 420, minHeight: 300,
    dock: false,

    mount(win, ctx) {
      const root = OS.el('div', 'app-editor', win.body);
      const tb = OS.el('div', 'toolbar', root);
      const title = OS.field(tb, { placeholderKey: 'editor_title_placeholder', max: OS.limit('title', 60), cls: 'editor-title' });
      const count = OS.el('span', 'muted sm nowrap', tb);
      count.dir = 'ltr';
      const saveBtn = OS.button(tb, { key: 'save', cls: 'is-primary', onClick: save });
      const ta = OS.field(root, { tag: 'textarea', max: OS.limit('docBody', 20000), cls: 'text-area' });

      st = { win: win, id: null, dirty: false, saving: false, seq: 0, title: title, ta: ta, count: count, save: saveBtn };
      title.addEventListener('input', () => { st.dirty = true; updateTitle(); });
      ta.addEventListener('input', () => { st.dirty = true; updateCount(); });
      OS.on('docs:deleted', onDeleted);
      load(ctx.data);
    },

    reopen(data) {
      if (!st) return;
      const id = data && Number.isInteger(data.id) ? data.id : null;
      if (id && id === st.id) return;
      confirmDiscard().then((ok) => { if (ok && st) load(data); });
    },

    canClose() { return confirmDiscard(); },

    unmount() {
      OS.off('docs:deleted', onDeleted);
      st = null;
    },

    shortcut(key) { if (key === 's') save(); }
  });
})();
