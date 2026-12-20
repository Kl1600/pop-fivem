/* pop_admin : page Grand « reports ». Liste à gauche (Ouverts / Historique), conversation et actions à droite. */
(function () {
  'use strict';
  let tab = 'open', selId = null;
  const drafts = {};   // réponse en cours de saisie, par report

  function list(S) {
    const l = tab === 'history' ? S.reportsHistory : [...S.reports].sort((a, b) => a.id - b.id);
    return l || [];
  }

  function select(c, id) {
    selId = id;
    if (!c.S.report || c.S.report.id !== id) c.S.report = null;
    if (id != null) c.post('reportGet', { id });
    c.rerender();
  }

  function renderSide(c) {
    const side = c.$('#p-side'), S = c.S, f = c.fmt;
    const tabs = c.el('div', 'p-tabs');
    [['open', T('ui_reports_tab_open', S.reports.length)], ['history', T('ui_reports_history')]].forEach(([k, label]) => {
      const b = c.el('button', 'p-tab' + (tab === k ? ' on' : ''), label); b.type = 'button';
      b.addEventListener('click', () => {
        if (tab === k) return;
        tab = k; selId = null;
        c.post('reportsRequest', { scope: k });
        c.rerender();
      });
      tabs.appendChild(b);
    });
    side.appendChild(tabs);

    const box = c.el('div', 'r-list');
    const l = list(S);
    if (!l.length) box.appendChild(c.el('p', 'r-empty p-pad', tab === 'history' ? T('ui_no_result') : T('ui_reports_none')));
    l.forEach(r => {
      const b = c.el('button', 'r-role p-two' + (r.id === selId ? ' on' : '')); b.type = 'button';
      const t = c.el('div', 'p-lines');
      t.appendChild(c.el('span', null, `#${r.id} ${r.name}`));
      t.appendChild(c.el('small', null, r.preview || ''));
      b.appendChild(t);
      if (tab === 'history') b.appendChild(c.el('span', 'p-badge', f.date(r.closedAt)));
      else if (r.status === 'claimed') b.appendChild(c.el('span', 'p-badge', r.claimedBy || '?'));
      else b.appendChild(c.el('span', 'p-badge acc', T('ui_report_free')));
      b.addEventListener('click', () => select(c, r.id));
      box.appendChild(b);
    });
    side.appendChild(box);
  }

  function renderMain(c) {
    const main = c.$('#p-main'), S = c.S, f = c.fmt;
    if (selId == null) { main.appendChild(c.el('p', 'r-empty', list(S).length ? T('ui_loading') : (tab === 'history' ? T('ui_no_result') : T('ui_reports_none')))); return; }
    const r = S.report && S.report.id === selId ? S.report : null;
    if (!r) { main.appendChild(c.el('p', 'r-empty', T('ui_loading'))); return; }
    main.classList.add('p-fill');

    const top = c.el('div', 'r-top');
    top.appendChild(c.el('h2', null, T('ui_report_title', r.id)));
    if (r.status === 'closed') top.appendChild(c.el('span', 'p-badge', f.date(r.closedAt)));
    else if (r.status === 'claimed') top.appendChild(c.el('span', 'p-badge', T('ui_report_taken', r.claimedBy || '?')));
    else top.appendChild(c.el('span', 'p-badge acc', T('ui_report_free')));
    main.appendChild(top);

    const meta = [r.name];
    if (r.char) meta.push(r.char);
    meta.push(r.src ? `ID ${r.src}` : T('ui_offline'));
    meta.push(f.date(r.createdAt));
    main.appendChild(c.el('p', 'p-muted', meta.join(' · ')));

    const open = r.status !== 'closed';
    const manage = open && c.can('reports.manage');
    if (manage) {
      const acts = c.el('div', 'p-acts');
      if (r.status === 'claimed' && !r.claimedByMe) acts.appendChild(c.twoClick(T('ui_report_takeover'), null, () => c.post('reportClaim', { id: r.id })));
      else if (r.status !== 'claimed') acts.appendChild(c.button(T('ui_report_claim'), 'acc', () => c.post('reportClaim', { id: r.id })));
      if (r.src && c.can('players.teleport')) {
        acts.appendChild(c.button(T('ui_report_goto'), null, () => c.post('playerAction', { action: 'goto', target: r.src })));
        acts.appendChild(c.button(T('ui_report_bring'), null, () => c.post('playerAction', { action: 'bring', target: r.src })));
      }
      const close = c.twoClick(T('ui_report_close'), 'danger', () => c.post('reportClose', { id: r.id }));
      close.classList.add('p-end');
      acts.appendChild(close);
      main.appendChild(acts);
    }

    const msgs = c.el('div', 'p-msgs');
    (r.messages || []).forEach(m => {
      const b = c.el('div', 'p-msg' + (m.from === 'staff' ? ' me' : ''));
      b.appendChild(c.el('small', null, `${m.name} · ${f.date(m.at)}`));
      b.appendChild(c.el('p', null, m.text));
      msgs.appendChild(b);
    });
    main.appendChild(msgs);

    if (!open) {
      main.appendChild(c.el('p', 'r-note', T('ui_report_closed_by', r.closedBy || '?', f.date(r.closedAt))));
    } else if (manage) {
      const zone = c.el('div', 'p-reply');
      const ta = c.el('textarea', 'r-in');
      ta.maxLength = Number(S.cfg.reportMaxLength) || 250;
      ta.placeholder = T('ui_report_reply');
      ta.dataset.keep = 'reply';
      ta.value = drafts[r.id] || '';
      const send = () => {
        const text = ta.value.replace(/\s+/g, ' ').trim();
        if (!text) return;
        c.post('reportReply', { id: r.id, text });
        drafts[r.id] = ''; ta.value = '';
      };
      ta.addEventListener('input', () => { drafts[r.id] = ta.value; });
      ta.addEventListener('keydown', (e) => { if (e.key === 'Enter' && !e.shiftKey) { e.preventDefault(); send(); } });
      zone.appendChild(ta);
      zone.appendChild(c.button(T('ui_report_send'), 'acc', send));
      main.appendChild(zone);
    }
    msgs.scrollTop = msgs.scrollHeight;
  }

  window.PanelUI.register('reports', {
    get title() { return T('ui_reports'); },
    get sub() { return T('ui_reports_desc'); },
    side: true,

    onOpen(c) {
      tab = 'open'; selId = null;
      if (c.args && c.args.id != null) { selId = Number(c.args.id); c.post('reportGet', { id: selId }); }
      c.post('reportsRequest', { scope: 'open' });
    },

    render(c) { renderSide(c); renderMain(c); },

    onData(action, m, c) {
      if (action === 'reports') {
        if ((m.scope === 'history') !== (tab === 'history')) return;
        const l = list(c.S);
        if (selId == null && l.length) { select(c, l[0].id); return; }
        c.rerender();
      } else if (action === 'report') {
        c.rerender();
      } else if (action === 'reportUpdate') {
        if (m.data && m.data.id === selId) c.post('reportGet', { id: selId });
        if (tab === 'open' && selId == null && c.S.reports.length) { select(c, c.S.reports[0].id); return; }
        c.rerender();
      }
    },
  });
})();
