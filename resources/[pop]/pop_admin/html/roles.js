/* pop_admin : gestion des rôles. Le serveur décide de tout (niveaux, permissions) ; cette page affiche et envoie. */
(function () {
  'use strict';
  const $ = (s) => document.querySelector(s);
  const post = (n, d) => window.AdminPost(n, d);
  const LOCK = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><rect x="5" y="11" width="14" height="10" rx="2"/><path d="M8 11V7a4 4 0 018 0v4"/></svg>';
  const SEARCH = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round"><circle cx="11" cy="11" r="7"/><path d="m20 20-3.5-3.5"/></svg>';
  let D = null, selId = null, draft = null, view = 'perms', query = '', members = {};

  function el(tag, cls, text) { const n = document.createElement(tag); if (cls) n.className = cls; if (text != null) n.textContent = text; return n; }
  const role = (id) => D && D.roles.find(r => r.id === id);

  function show() { $('#roles').classList.remove('hidden'); post('rolesOpen', { open: true }); render(); }
  function hide() { $('#roles').classList.add('hidden'); draft = null; }
  function close() { hide(); post('rolesOpen', { open: false }); }

  function renderList() {
    const box = $('#r-list'); box.textContent = '';
    D.roles.forEach(r => {
      const b = el('button', 'r-role' + (r.id === selId && !draft?.isNew ? ' on' : ''));
      b.type = 'button';
      if (!r.editable) b.insertAdjacentHTML('beforeend', LOCK);
      b.appendChild(el('span', null, r.label));
      b.appendChild(el('span', 'lv', String(r.level)));
      b.addEventListener('click', () => { selId = r.id; draft = null; view = 'perms'; render(); });
      box.appendChild(b);
    });
    $('#r-new').style.display = D.canManage ? '' : 'none';
  }

  function permsBlock(set, editable) {
    const wrap = el('div', 'r-perms');
    D.permissions.filter(p => !query || p.label.toLowerCase().includes(query) || p.key.includes(query)).forEach(p => {
      const mine = D.mine[p.key] === true;
      const row = el('div', 'r-perm' + (set.has(p.key) ? ' on' : '') + (!editable || !mine ? ' locked' : ''));
      const t = el('span'); t.appendChild(document.createTextNode(p.label)); t.appendChild(el('small', null, p.key));
      row.appendChild(t); row.appendChild(el('i', 'r-sw'));
      if (editable && mine) row.addEventListener('click', () => {
        if (set.has(p.key)) set.delete(p.key); else set.add(p.key);
        row.classList.toggle('on', set.has(p.key));
        $('#r-count').textContent = `(${set.size} / ${D.permissions.length})`;
      });
      wrap.appendChild(row);
    });
    return wrap;
  }

  function renderMain() {
    const main = $('#r-main'); main.textContent = '';
    const r = draft && draft.isNew ? null : role(selId);
    if (!r && !draft) { main.appendChild(el('p', 'r-empty', T('ui_role_pick'))); return; }
    const editable = draft ? true : (r.editable && D.canManage);
    if (!draft) draft = { id: r.id, label: r.label, level: r.level, perms: new Set(r.perms) };

    const top = el('div', 'r-top');
    top.appendChild(el('h2', null, draft.isNew ? T('ui_role_new') : r.label));
    if (!draft.isNew) {
      const mb = el('button', 'r-btn', view === 'members' ? T('ui_view_perms') : T('ui_view_members')); mb.type = 'button';
      mb.addEventListener('click', () => { view = view === 'members' ? 'perms' : 'members'; if (view === 'members') post('rolesMembers', { id: r.id }); render(); });
      top.appendChild(mb);
    }
    main.appendChild(top);

    if (r && !r.editable) {
      const n = el('p', 'r-note');
      // ui_role_locked_note contient %s : remplacé par « au-dessus de votre niveau » en gras.
      const parts = T('ui_role_locked_note').split('%s');
      n.append(parts[0] || ''); n.appendChild(el('b', null, T('ui_role_locked_bold'))); n.append(parts.slice(1).join(''));
      main.appendChild(n);
    }

    if (view === 'members' && r) return renderMembers(main, r);

    if (editable) {
      const f = el('div', 'r-fields');
      const l1 = el('label', null, T('ui_role_name')); const i1 = el('input', 'r-in'); i1.maxLength = 40; i1.value = draft.label;
      i1.addEventListener('input', () => { draft.label = i1.value; }); l1.appendChild(i1);
      const l2 = el('label', null, T('ui_level_lt', D.myLevel)); const i2 = el('input', 'r-in'); i2.type = 'number'; i2.min = 0; i2.max = D.myLevel - 1; i2.value = draft.level;
      i2.addEventListener('input', () => { draft.level = Number(i2.value) || 0; }); l2.appendChild(i2);
      f.appendChild(l1); f.appendChild(l2); main.appendChild(f);
    }

    const pt = el('div', 'r-ptitle');
    const h3 = el('h3', null, `${T('ui_permissions')} `); const cnt = el('span', null, `(${draft.perms.size} / ${D.permissions.length})`); cnt.id = 'r-count'; h3.appendChild(cnt);
    const sw = el('div', 'r-search'); sw.innerHTML = SEARCH; const si = el('input', 'r-in'); si.placeholder = T('ui_find'); si.value = query;
    si.addEventListener('input', () => { query = si.value.trim().toLowerCase(); const old = $('.r-perms'); old.replaceWith(permsBlock(draft.perms, editable)); });
    sw.appendChild(si); pt.appendChild(h3); pt.appendChild(sw); main.appendChild(pt);
    main.appendChild(permsBlock(draft.perms, editable));

    if (editable) {
      const a = el('div', 'r-actions');
      if (!draft.isNew) {
        const del = el('button', 'r-btn danger', T('ui_role_delete')); del.type = 'button';
        let armed = false;
        del.addEventListener('click', () => { if (!armed) { armed = true; del.textContent = T('ui_delete_confirm'); return; } post('rolesDelete', { id: draft.id }); selId = null; draft = null; });
        a.appendChild(del);
      }
      const save = el('button', 'r-btn acc', draft.isNew ? T('ui_role_create_do') : T('ui_save')); save.type = 'button';
      save.addEventListener('click', () => post('rolesSave', { id: draft.isNew ? null : draft.id, label: draft.label, level: draft.level, perms: Array.from(draft.perms) }));
      a.appendChild(save); main.appendChild(a);
    }
  }

  function renderMembers(main, r) {
    const list = members[r.id];
    const box = el('div', 'r-members');
    if (!list) box.appendChild(el('p', 'r-empty', T('ui_loading')));
    else if (!list.length) box.appendChild(el('p', 'r-empty', T('ui_no_member_long')));
    else list.forEach(m => {
      const row = el('div', 'r-member');
      row.appendChild(el('i', 'dot' + (m.online ? ' on' : '')));
      row.appendChild(el('span', null, m.name + (m.online ? `  ·  ID ${m.online}` : '')));
      if (D.canAssign && r.editable) {
        const rm = el('button', 'r-btn danger', T('ui_remove')); rm.type = 'button';
        rm.addEventListener('click', () => { post('rolesAssign', { ident: m.ident, role: 0 }); setTimeout(() => post('rolesMembers', { id: r.id }), 300); });
        row.appendChild(rm);
      }
      box.appendChild(row);
    });
    main.appendChild(box);
    if (D.canAssign && r.editable) {
      const a = el('div', 'r-assign');
      const sel = el('select', 'r-in');
      (window.AdminPlayers() || []).forEach(p => { const o = el('option', null, `[${p.id}] ${p.name}`); o.value = p.id; sel.appendChild(o); });
      const add = el('button', 'r-btn acc', T('ui_role_add')); add.type = 'button';
      add.addEventListener('click', () => { if (!sel.value) return; post('rolesAssign', { target: Number(sel.value), role: r.id }); setTimeout(() => post('rolesMembers', { id: r.id }), 300); });
      a.appendChild(sel); a.appendChild(add); main.appendChild(a);
    }
  }

  function render() { if (!D) return; renderList(); renderMain(); }

  // Langue reçue après coup : la page est refaite si elle est affichée.
  window.addEventListener('pop:i18n', () => { if (window.RolesUI && window.RolesUI.isOpen()) render(); });

  $('#r-close').addEventListener('click', close);
  $('#r-new').addEventListener('click', () => {
    draft = { isNew: true, label: '', level: Math.max(0, Math.min(D.myLevel - 1, 1)), perms: new Set(['menu']) };
    view = 'perms'; render();
  });
  document.addEventListener('keydown', (e) => {
    if (e.key === 'Escape' && !$('#roles').classList.contains('hidden')) { e.preventDefault(); e.stopPropagation(); close(); }
  }, true);

  window.RolesUI = {
    isOpen: () => !$('#roles').classList.contains('hidden'),
    show, hide,
    data: (d) => {
      if (!d) return;
      D = d;
      if (draft && draft.isNew) { draft = null; selId = D.roles.length ? D.roles[D.roles.length - 1].id : null; }
      else draft = null;
      if (!selId || !role(selId)) selId = D.roles.length ? D.roles[0].id : null;
      if (window.RolesUI.isOpen()) render();
    },
    members: (id, list) => { members[id] = list; if (window.RolesUI.isOpen()) render(); },
  };
})();
