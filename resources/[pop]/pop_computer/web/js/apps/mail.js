/* POP OS : Mail. Réception / Envoyés, lecture, réponse, nouveau mail avec suggestions d'adresses. */
(function () {
  'use strict';

  let st = null;

  /* ---------- Barre latérale ---------- */

  function folderItem(parent, folder, icon, key) {
    const b = OS.el('button', 'side-item', parent);
    b.type = 'button';
    b.setAttribute('data-folder', folder);
    b.appendChild(OS.svg(icon));
    OS.loc('span', 'side-label', b, key);
    if (folder === 'inbox') OS.el('span', 'side-count', b).dir = 'ltr';
    b.addEventListener('click', () => setFolder(folder));
    return b;
  }

  function updateUnread() {
    if (!st) return;
    const c = st.side.querySelector('.side-count');
    if (c) c.textContent = OS.unread > 0 ? String(OS.unread) : '';
  }

  function setFolder(folder) {
    const s = st;
    s.folder = folder;
    s.side.querySelectorAll('[data-folder]').forEach((b) => b.classList.toggle('is-active', b.getAttribute('data-folder') === folder));
    s.listTitle.setAttribute('data-locale', folder === 'sent' ? 'mail_sent' : 'mail_inbox');
    s.listTitle.textContent = Pop.t(folder === 'sent' ? 'mail_sent' : 'mail_inbox');
    s.items = [];
    s.sel = null;
    if (s.view === 'read') showNone();
    load(false);
  }

  /* ---------- Liste ---------- */

  function load(more) {
    const s = st;
    s.seq += 1;
    const seq = s.seq;
    const data = { folder: s.folder };
    if (more && s.items.length) data.before = s.items[s.items.length - 1].id;
    if (!more) { s.loading = true; renderList(); }
    OS.api('mail:list', data).then((r) => {
      if (st !== s || seq !== s.seq) return;
      s.loading = false;
      if (!r.ok) { OS.fail(r); renderList(); return; }
      const items = OS.list(r.items).filter((m) => m && Number.isInteger(m.id));
      s.items = more ? s.items.concat(items) : items;
      s.more = !!r.more;
      if (r.unread !== undefined) OS.setUnread(r.unread);
      renderList();
    });
  }

  function renderList() {
    const s = st;
    OS.clear(s.list);
    if (!s.items.length) {
      OS.loc('div', 'empty', s.list, s.loading ? 'loading' : 'mail_empty');
      return;
    }
    s.items.forEach((m) => {
      const row = OS.el('div', 'row mail-row' + (m.id === s.sel ? ' is-sel' : '') + (s.folder === 'inbox' && !m.read ? ' is-unread' : ''), s.list);
      row.tabIndex = 0;
      OS.el('span', 'mail-dot', row);
      const main = OS.el('div', 'row-main', row);
      const top = OS.el('div', 'row-head', main);
      const who = s.folder === 'sent' ? String(m.to || '') : String(m.from_label || m.from || '');
      OS.el('div', 'row-title', top, who).dir = 'auto';
      OS.el('span', 'row-date', top, OS.date(m.sent_at));
      OS.el('div', 'row-sub', main, String(m.subject || '') || Pop.t('mail_no_subject')).dir = 'auto';
      row.addEventListener('click', () => open(m));
    });
    if (s.more) {
      const b = OS.button(s.list, { key: 'more', cls: 'list-more', onClick: () => load(true) });
      b.style.width = '100%';
    }
  }

  /* ---------- Lecture ---------- */

  function showNone() {
    const s = st;
    s.view = 'none';
    OS.clear(s.pane);
    const empty = OS.el('div', 'empty', s.pane);
    empty.appendChild(OS.svg('inbox', 'empty-icon'));
  }

  function open(m) {
    const s = st;
    s.sel = m.id;
    s.list.querySelectorAll('.row.is-sel').forEach((r) => r.classList.remove('is-sel'));
    renderList();
    s.view = 'read';
    OS.clear(s.pane);
    OS.loc('div', 'empty', s.pane, 'loading');
    const seq = ++s.readSeq;
    OS.api('mail:get', { id: m.id }).then((r) => {
      if (st !== s || seq !== s.readSeq || s.view !== 'read') return;
      if (!r.ok || !r.mail) { OS.fail(r); showNone(); return; }
      if (r.unread !== undefined) OS.setUnread(r.unread);
      if (!m.read) { m.read = true; renderList(); }
      renderMail(r.mail);
    });
  }

  function metaLine(parent, label, value, ltr) {
    const row = OS.el('div', 'meta-row', parent);
    OS.el('span', 'muted', row, label);
    const v = OS.el('span', 'meta-value', row, value);
    v.dir = ltr ? 'ltr' : 'auto';
  }

  function renderMail(mail) {
    const s = st;
    OS.clear(s.pane);
    const tb = OS.el('div', 'toolbar', s.pane);
    OS.el('div', 'grow', tb);
    OS.button(tb, { key: 'mail_reply', icon: 'reply', onClick: () => reply(mail) });
    OS.button(tb, { key: 'delete', icon: 'trash', cls: 'is-danger', onClick: () => remove(mail) });

    const reader = OS.el('div', 'reader', s.pane);
    OS.el('h2', 'reader-subject', reader, String(mail.subject || '') || Pop.t('mail_no_subject')).dir = 'auto';
    const meta = OS.el('div', 'reader-meta', reader);
    const from = String(mail.from || '');
    const label = mail.from_label ? String(mail.from_label) + ' (' + from + ')' : from;
    const fromRow = OS.el('div', 'meta-row', meta);
    OS.el('span', 'meta-value', fromRow, Pop.t('mail_from', label)).dir = 'auto';
    OS.el('span', 'muted nowrap', fromRow, OS.date(mail.sent_at));
    metaLine(meta, Pop.t('mail_to'), String(mail.to || ''), true);
    OS.el('div', 'reader-body', reader, String(mail.body || '')).dir = 'auto';
  }

  function reply(mail) {
    const prefix = Pop.t('mail_reply_prefix');
    const subj = String(mail.subject || '');
    const subject = subj.indexOf(prefix) === 0 ? subj : prefix + ' ' + subj;
    compose({ to: String(mail.from || ''), subject: OS.cut(subject.trim(), OS.limit('mailSubject', 80)) });
  }

  function remove(mail) {
    const s = st;
    OS.dialog.confirm('mail_delete_confirm', [], s.win).then((ok) => {
      if (!ok || st !== s) return;
      OS.api('mail:delete', { id: mail.id }).then((r) => {
        if (st !== s) return;
        if (!r.ok) { OS.fail(r); return; }
        s.items = s.items.filter((m) => m.id !== mail.id);
        s.sel = null;
        renderList();
        showNone();
      });
    });
  }

  /* ---------- Nouveau mail ---------- */

  function compose(pre) {
    const s = st;
    const p = pre && typeof pre === 'object' ? pre : {};
    s.view = 'compose';
    s.sel = null;
    renderList();
    OS.clear(s.pane);

    const tb = OS.el('div', 'toolbar', s.pane);
    OS.loc('span', 'toolbar-title ellipsis', tb, 'mail_compose');
    OS.el('div', 'grow', tb);
    OS.button(tb, { key: 'cancel', onClick: showNone });
    const send = OS.button(tb, { key: 'mail_send', icon: 'send', cls: 'is-primary' });

    const form = OS.el('div', 'compose', s.pane);
    const rowTo = OS.el('label', 'compose-row', form);
    OS.loc('span', 'muted', rowTo, 'mail_to');
    const toWrap = OS.el('div', 'suggest-wrap', rowTo);
    const to = OS.field(toWrap, { dir: 'ltr', max: 64, cls: 'flat', value: p.to });
    const sugg = OS.el('div', 'suggest', toWrap);

    const rowSubj = OS.el('label', 'compose-row', form);
    OS.loc('span', 'muted', rowSubj, 'mail_subject');
    const subject = OS.field(rowSubj, { max: OS.limit('mailSubject', 80), cls: 'flat', value: p.subject });
    const body = OS.field(form, { tag: 'textarea', max: OS.limit('mailBody', 2000), cls: 'text-area', placeholderKey: 'mail_body' });

    const hideSugg = () => { OS.clear(sugg); sugg.classList.remove('is-open'); };
    const search = OS.debounce(() => {
      const q = to.value.trim().toLowerCase();
      if (q.length < 2 || !st) { hideSugg(); return; }
      OS.api('mail:search', { q: q }).then((r) => {
        if (st !== s || to.value.trim().toLowerCase() !== q) return;
        hideSugg();
        const list = OS.list(r.ok ? r.items : []).filter((a) => typeof a === 'string' && a !== q).slice(0, 8);
        list.forEach((a) => {
          const b = OS.el('button', 'suggest-item', sugg, a);
          b.type = 'button';
          b.dir = 'ltr';
          b.addEventListener('pointerdown', (e) => { e.preventDefault(); to.value = a; hideSugg(); subject.focus(); });
        });
        sugg.classList.toggle('is-open', list.length > 0);
      });
    }, 300);
    to.addEventListener('input', search);
    to.addEventListener('blur', () => setTimeout(hideSugg, 100));

    send.addEventListener('click', () => {
      const addr = to.value.trim().toLowerCase();
      if (!addr) { to.focus(); return; }
      send.disabled = true;
      OS.api('mail:send', { to: addr, subject: subject.value.trim(), body: body.value }).then((r) => {
        if (st !== s) return;
        send.disabled = false;
        if (!r.ok) { OS.fail(r, [OS.limit('mailBody', 2000)]); return; }
        OS.toast('mail_sent_ok', [], 'success');
        showNone();
        if (s.folder === 'sent') load(false);
      });
    });

    if (p.to) (p.subject ? body : subject).focus(); else to.focus();
  }

  OS.apps.register({
    id: 'mail',
    nameKey: 'app_mail',
    icon: 'img/icons/mail.svg',
    width: 980, height: 580, minWidth: 640, minHeight: 360,
    dock: true,

    mount(win, ctx) {
      const root = OS.el('div', 'split app-mail', win.body);
      const side = OS.el('aside', 'sidebar', root);
      OS.button(side, { key: 'mail_compose', icon: 'compose', cls: 'is-primary side-action', onClick: () => compose() });
      folderItem(side, 'inbox', 'inbox', 'mail_inbox');
      folderItem(side, 'sent', 'send', 'mail_sent');
      const foot = OS.el('div', 'side-foot', side, Pop.t('mail_my_address', OS.profile.address));
      foot.dir = 'auto';

      const col = OS.el('div', 'mail-col', root);
      const head = OS.el('div', 'toolbar', col);
      const listTitle = OS.el('span', 'toolbar-title ellipsis', head);
      const list = OS.el('div', 'list', col);
      const pane = OS.el('div', 'pane', root);

      st = { win: win, side: side, listTitle: listTitle, list: list, pane: pane, folder: 'inbox', items: [], sel: null, more: false, seq: 0, readSeq: 0, view: 'none', loading: true };
      OS.on('unread', updateUnread);
      updateUnread();
      showNone();
      setFolder('inbox');
      if (ctx.data && ctx.data.compose) compose(ctx.data.compose);
    },

    reopen(data) { if (st && data && data.compose) compose(data.compose); },

    onMessage(action) {
      if (st && action === 'mail:new' && st.folder === 'inbox') load(false);
    },

    unmount() {
      OS.off('unread', updateUnread);
      st = null;
    }
  });
})();
