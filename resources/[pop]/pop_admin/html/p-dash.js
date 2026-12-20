/* pop_admin : page Grand « dash » (tableau de bord). Actualisation automatique seulement tant que la page est ouverte. */
(function () {
  'use strict';
  let timer = null;

  function stop() { if (timer) { clearInterval(timer); timer = null; } }

  function card(c, value, label, note, onClick) {
    const n = c.el(onClick ? 'button' : 'div', 'p-card' + (onClick ? ' link' : ''));
    if (onClick) { n.type = 'button'; n.addEventListener('click', onClick); }
    n.appendChild(c.el('b', null, value));
    n.appendChild(c.el('span', null, label));
    if (note) n.appendChild(c.el('small', null, note));
    return n;
  }

  window.PanelUI.register('dash', {
    title: 'Tableau de bord',
    sub: 'Joueurs, staff, reports et état du serveur.',
    side: false,

    onOpen(c) {
      stop();
      c.post('dashRequest');
      const s = Math.max(2, Number(c.S.cfg.dashRefresh) || 10);
      timer = setInterval(() => c.post('dashRequest'), s * 1000);
    },
    onClose: stop,

    render(c) {
      const main = c.$('#p-main');
      const S = c.S, d = S.dash, f = c.fmt;

      const bar = c.el('div', 'p-bar');
      bar.appendChild(c.el('span', 'p-muted', d ? `Heure serveur ${d.serverTime || ''}` : ''));
      const sw = c.el('button', 'p-switch' + (S.duty ? ' on' : ''));
      sw.type = 'button'; sw.title = 'En service, tu reçois les alertes de reports.';
      sw.appendChild(c.el('span', null, 'En service'));
      sw.appendChild(c.el('i', 'r-sw'));
      sw.addEventListener('click', () => c.post('dutySet', { state: !S.duty }));
      bar.appendChild(sw);
      bar.appendChild(c.button('Actualiser', null, () => c.post('dashRequest')));
      main.appendChild(bar);

      if (!d) { main.appendChild(c.el('p', 'r-empty', 'Chargement…')); return; }
      const t = d.time || {}, res = d.resources || {};
      const grid = c.el('div', 'p-cards');
      grid.appendChild(card(c, `${d.players} / ${d.maxPlayers}`, 'Joueurs en ligne'));
      grid.appendChild(card(c, `${d.staffOnDuty} / ${d.staffOnline}`, 'Staff en service'));
      grid.appendChild(card(c, String(d.reportsOpen), 'Reports ouverts', `${d.reportsClaimed} pris en charge`,
        c.can('reports.view') ? () => c.open('reports') : null));
      grid.appendChild(card(c, String(d.sanctionsToday), 'Sanctions du jour', null,
        c.can('sanctions.view') ? () => c.open('sanctions') : null));
      grid.appendChild(card(c, `${res.started} / ${res.total}`, 'Ressources', `${res.started} démarrées sur ${res.total}`));
      grid.appendChild(card(c, `${f.pad(t.hour || 0)}:${f.pad(t.minute || 0)}`, 'Heure du jeu', t.weather || ''));
      main.appendChild(grid);
    },

    onData(action, m, c) {
      if (action === 'dash' || action === 'duty' || action === 'perms') c.rerender();
    },
  });
})();
