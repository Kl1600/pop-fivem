/* pop_admin : page Grand « teleports ». Enregistrement et recherche à gauche, positions en cartes à droite.
   Aucune coordonnée n'est envoyée par la NUI (sauf l'import unique des anciennes positions locales, contrôlé par le serveur). */
(function () {
  'use strict';
  let label = '', query = '';

  const round = (n) => Math.round(Number(n) || 0);

  function renderSide(c) {
    const side = c.$('#p-side'), S = c.S;
    const box = c.el('div', 'p-side-top');
    if (S.tpCanManage) {
      const name = c.el('input', 'r-in');
      name.placeholder = 'Nom de la position'; name.maxLength = 40; name.value = label; name.dataset.keep = 'tp_label';
      const save = () => {
        const v = name.value.trim();
        if (!v) return;
        c.post('tpSave', { label: v });
        label = ''; name.value = '';
      };
      name.addEventListener('input', () => { label = name.value; });
      name.addEventListener('keydown', (e) => { if (e.key === 'Enter') { e.preventDefault(); save(); } });
      box.appendChild(name);
      box.appendChild(c.button('Enregistrer ma position', 'acc', save));
      const old = window.AdminPersonas ? window.AdminPersonas.count() : 0;
      if (old) box.appendChild(c.button(`Importer mes positions locales (${old})`, null, () => { window.AdminPersonas.importAll(); c.rerender(); }));
    }
    const search = c.el('input', 'r-in');
    search.placeholder = 'Rechercher'; search.value = query; search.dataset.keep = 'tp_q';
    search.addEventListener('input', () => { query = search.value; c.rerender(); });
    box.appendChild(search);
    side.appendChild(box);
  }

  function renderMain(c) {
    const main = c.$('#p-main'), S = c.S, f = c.fmt;
    const q = query.trim().toLowerCase();
    const all = S.teleports || [];
    const l = q ? all.filter(t => String(t.label).toLowerCase().includes(q) || String(t.by || '').toLowerCase().includes(q)) : all;

    main.appendChild(c.el('h3', 'p-h3', `${all.length} position(s)`));
    if (!l.length) { if (q) main.appendChild(c.el('p', 'r-empty', 'Aucun résultat')); return; }
    const grid = c.el('div', 'p-tps');
    l.forEach(t => {
      const card = c.el('div', 'p-tp');
      card.appendChild(c.el('b', null, t.label));
      card.appendChild(c.el('small', null, `Par ${t.by || '?'} · ${f.date(t.at)}`));
      card.appendChild(c.el('small', 'p-mono', `${round(t.x)}, ${round(t.y)}, ${round(t.z)}`));
      const acts = c.el('div', 'p-acts');
      acts.appendChild(c.button('Se téléporter', 'acc', () => { c.post('tpGo', { id: t.id }).then(() => c.post('close')); }));
      if (S.tpCanManage) acts.appendChild(c.twoClick('Supprimer', 'danger', () => c.post('tpDelete', { id: t.id })));
      card.appendChild(acts);
      grid.appendChild(card);
    });
    main.appendChild(grid);
  }

  window.PanelUI.register('teleports', {
    title: 'Téléportations',
    sub: 'Positions partagées par le staff.',
    side: true,

    onOpen(c) { label = ''; query = ''; c.post('tpRequest'); },

    render(c) { renderSide(c); renderMain(c); },

    onData(action, m, c) {
      if (action === 'teleports') c.rerender();
    },
  });
})();
