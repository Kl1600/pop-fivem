/* pop_admin : page Grand « sanctions ». Recherche et liste à gauche, fiche du joueur à droite. */
(function () {
  'use strict';
  let query = '', selTarget = null, form = null, reason = '', durIdx = 0;

  function matches(h, target) {
    if (!h || target == null) return false;
    return typeof target === 'number' ? h.online === target : h.license === target;
  }

  function select(c, target) {
    selTarget = target; form = null; reason = '';
    c.post('sanctionsPlayer', { target });
    c.rerender();
  }

  function renderSide(c) {
    const side = c.$('#p-side'), S = c.S, f = c.fmt;
    const head = c.el('div', 'p-side-top');
    const inp = c.el('input', 'r-in');
    inp.placeholder = T('ui_search_hint'); inp.maxLength = 32; inp.value = query; inp.dataset.keep = 'sc_q';
    inp.addEventListener('input', () => { query = inp.value; });
    inp.addEventListener('keydown', (e) => { if (e.key === 'Enter') { e.preventDefault(); c.post('sanctionsSearch', { query: inp.value.trim() }); } });
    head.appendChild(inp);
    const l = S.sanctionsFound || [];
    head.appendChild(c.el('b', 'p-label', S.sanctionsQuery ? T('ui_results_for', S.sanctionsQuery) : T('ui_sanctioned_players', l.length)));
    side.appendChild(head);

    const box = c.el('div', 'r-list');
    if (!l.length) box.appendChild(c.el('p', 'r-empty p-pad', T('ui_no_result')));
    l.forEach(p => {
      const on = selTarget === p.license || (S.sanctionsHist && matches(S.sanctionsHist, selTarget) && S.sanctionsHist.license === p.license);
      const b = c.el('button', 'r-role p-two' + (on ? ' on' : '')); b.type = 'button';
      b.appendChild(c.el('i', 'p-dot' + (p.banned ? ' ban' : '')));
      const t = c.el('div', 'p-lines');
      t.appendChild(c.el('span', null, p.char ? `${p.name} · ${p.char}` : p.name));
      t.appendChild(c.el('small', null, f.counts(p)));
      b.appendChild(t);
      b.addEventListener('click', () => select(c, p.license));
      box.appendChild(b);
    });
    side.appendChild(box);
  }

  function actionForm(c, h) {
    const box = c.el('div', 'p-form');
    const inp = c.el('input', 'r-in');
    inp.placeholder = T('ui_reason'); inp.maxLength = 120; inp.value = reason; inp.dataset.keep = 'sc_reason';
    inp.addEventListener('input', () => { reason = inp.value; });
    box.appendChild(inp);
    let sel = null;
    if (form === 'ban') {
      sel = c.el('select', 'r-in');
      (window.AdminDurations() || []).forEach((d, i) => { const o = c.el('option', null, d[0]); o.value = String(i); sel.appendChild(o); });
      sel.value = String(durIdx);
      sel.addEventListener('change', () => { durIdx = Number(sel.value) || 0; });
      box.appendChild(sel);
    }
    const labels = { warn: T('ui_warn_send'), kick: T('ui_kick_confirm'), ban: T('ui_ban_confirm') };
    const go = c.twoClick(labels[form], form === 'warn' ? 'acc' : 'danger', () => {
      const data = { action: form, target: h.online, reason: reason.trim() };
      if (form === 'ban') { const d = (window.AdminDurations() || [])[durIdx]; data.minutes = d ? d[1] : 0; }
      c.post('playerAction', data);
      const lic = h.license;
      form = null; reason = '';
      setTimeout(() => { if (selTarget != null) { selTarget = lic; c.post('sanctionsPlayer', { target: lic }); } }, 700);
      c.rerender();
    });
    box.appendChild(go);
    return box;
  }

  function renderMain(c) {
    const main = c.$('#p-main'), S = c.S, f = c.fmt;
    const h = S.sanctionsHist;
    if (selTarget == null) { main.appendChild(c.el('p', 'r-empty', (S.sanctionsFound || []).length ? T('ui_loading') : T('ui_no_result'))); return; }
    if (!matches(h, selTarget)) { main.appendChild(c.el('p', 'r-empty', T('ui_loading'))); return; }

    const top = c.el('div', 'r-top');
    top.appendChild(c.el('h2', null, h.name || '?'));
    if (h.online) top.appendChild(c.el('span', 'p-badge ok', `ID ${h.online}`));
    main.appendChild(top);

    const sub = c.el('div', 'p-meta');
    if (h.char) sub.appendChild(c.el('span', 'p-muted', h.char));
    const lic = c.el('button', 'p-copy', h.license); lic.type = 'button';
    lic.addEventListener('click', () => { if (window.AdminCopy) window.AdminCopy(h.license); lic.classList.add('done'); });
    sub.appendChild(lic);
    main.appendChild(sub);

    const k = h.counts || {};
    const cards = c.el('div', 'p-cards small');
    ['warn', 'kick', 'ban'].map(key => [key, f.typeLabel[key]]).forEach(([key, label]) => {
      const n = c.el('div', 'p-card');
      n.appendChild(c.el('b', null, String(k[key] || 0)));
      n.appendChild(c.el('span', null, label));
      cards.appendChild(n);
    });
    main.appendChild(cards);

    const list = h.list || [];
    const acts = c.el('div', 'p-acts');
    if (h.banned && c.can('sanctions.unban')) {
      const active = list.find(s => s.id === h.banned);
      const b = c.twoClick(T('ui_unban'), 'danger', () => c.post('sanctionUnban', { id: h.banned }));
      if (active && active.canUnban === false) b.disabled = true;
      acts.appendChild(b);
    }
    if (h.online) {
      const mk = (key, label, perm) => {
        if (!c.can(perm)) return;
        const b = c.button(label, form === key ? 'on' : null, () => { form = form === key ? null : key; c.rerender(); });
        acts.appendChild(b);
      };
      mk('warn', T('ui_warn'), 'players.warn');
      mk('kick', T('ui_kick'), 'players.kick');
      mk('ban', T('ui_ban'), 'players.ban');
    }
    if (acts.childNodes.length) main.appendChild(acts);
    if (form && h.online) main.appendChild(actionForm(c, h));

    const title = c.el('h3', 'p-h3', T('ui_history_n', list.length));
    main.appendChild(title);
    if (!list.length) { main.appendChild(c.el('p', 'r-empty', T('ui_no_result'))); return; }
    const table = c.el('table', 'p-table');
    const thead = c.el('thead'), hr = c.el('tr');
    ['ui_type', 'ui_reason', 'ui_duration', 'ui_author', 'ui_date', 'ui_status'].map(k => T(k)).forEach(t => hr.appendChild(c.el('th', null, t)));
    thead.appendChild(hr); table.appendChild(thead);
    const tb = c.el('tbody');
    list.forEach(s => {
      const tr = c.el('tr', s.active ? 'active' : (s.revoked ? 'revoked' : ''));
      tr.appendChild(c.el('td', null, f.typeLabel[s.type] || s.type));
      tr.appendChild(c.el('td', null, s.reason));
      tr.appendChild(c.el('td', null, s.type === 'ban' ? f.dur(s.minutes) : ''));
      tr.appendChild(c.el('td', null, s.author));
      tr.appendChild(c.el('td', null, f.date(s.createdAt)));
      tr.appendChild(c.el('td', null, f.status(s)));
      tb.appendChild(tr);
    });
    table.appendChild(tb);
    main.appendChild(table);
  }

  window.PanelUI.register('sanctions', {
    get title() { return T('ui_sanctions'); },
    get sub() { return T('ui_sanctions_desc'); },
    side: true,

    onOpen(c) {
      query = ''; form = null; reason = ''; durIdx = 0; selTarget = null;
      c.S.sanctionsHist = null;
      if (c.args && c.args.target != null) select(c, c.args.target);
      c.post('sanctionsSearch', { query: '' });
    },

    render(c) { renderSide(c); renderMain(c); },

    onData(action, m, c) {
      if (action === 'sanctionsFound') {
        const l = c.S.sanctionsFound || [];
        if (selTarget == null && l.length) { select(c, l[0].license); return; }
        c.rerender();
      } else if (action === 'sanctionsHistory' || action === 'perms') {
        c.rerender();
      }
    },
  });
})();
