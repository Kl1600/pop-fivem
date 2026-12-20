/* POP Pause : accueil en tuiles, paramètres, signalement, carte en grand. Textes du serveur en textContent. */
(function () {
  'use strict';
  var $ = function (s) { return document.querySelector(s); };
  var $$ = function (s) { return Array.prototype.slice.call(document.querySelectorAll(s)); };
  var root = $('#pause'), settings = {}, current = 'home';

  function money(n) { return '$ ' + String(Math.floor(Number(n) || 0)).replace(/\B(?=(\d{3})+(?!\d))/g, ' '); }
  function initials(n) { return String(n || '?').split(' ').map(function (p) { return p.charAt(0); }).join('').slice(0, 2).toUpperCase(); }

  function view(name) {
    current = name;
    $$('.view').forEach(function (v) { v.classList.toggle('on', v.id === 'v-' + name); });
    Pop.post('view', { name: name });
    if (name === 'report') $('#rtext').focus();
  }
  function paintSettings() { $$('.opt').forEach(function (o) { o.classList.toggle('on', settings[o.dataset.key] === true); }); }

  Pop.on('open', function (m) {
    var d = m.data || {};
    Pop.locale = d.locale || {};
    document.documentElement.dir = d.rtl ? 'rtl' : 'ltr';
    Pop.translate();
    $('#rtext').placeholder = Pop.t('ui_report_ph');
    var srv = $('#srv'); if (srv) srv.textContent = d.server || '';
    $('#day').textContent = Pop.t('ui_days').split('|')[d.day] || '';
    $('#time').textContent = d.time || '';
    $('#pid').textContent = '(ID: ' + d.id + ')';
    $('#pjob').textContent = [d.job, d.grade].filter(Boolean).join(' · ');
    $('#storeTile').style.display = d.store ? '' : 'none';
    $('#online').textContent = ''; var bo = $('#bonline'); if (bo) bo.textContent = '';
    var help = $('#help'); help.textContent = '';
    (d.help || []).forEach(function (h) {
      var row = document.createElement('div');
      var l = document.createElement('span'); l.textContent = h.label;
      var k = document.createElement('kbd'); k.textContent = h.key;
      row.appendChild(l); row.appendChild(k); help.appendChild(row);
    });
    var photo = $('#photo'); photo.style.backgroundImage = ''; photo.classList.remove('has');
    settings = d.settings || {};
    paintSettings();
    $('#rmsg').textContent = ''; $('#rmsg').className = 'msg';
    current = 'home';
    $$('.view').forEach(function (v) { v.classList.toggle('on', v.id === 'v-home'); });
    root.classList.add('on');
  });
  Pop.on('profile', function (m) {
    var p = m.data || {};
    $('#pname').textContent = p.name || '';
    $('#ini').textContent = initials(p.name);
    if (p.job) $('#pjob').textContent = [p.job, p.grade].filter(Boolean).join(' · ');
    $('#cash').textContent = money(p.cash);
    $('#bank').textContent = money(p.bank);
    $('#session').textContent = Pop.t('ui_minutes', p.session || 0);
    $('#players').textContent = p.players + ' / ' + p.slots;
    $('#online').textContent = Pop.t('ui_online', p.players);
    var bo2 = $('#bonline'); if (bo2) bo2.textContent = Pop.t('ui_online', p.players);
  });
  // Photo du personnage : texture du jeu servie par nui-img.
  Pop.on('photo', function (m) {
    if (typeof m.data !== 'string' || !/^[\w-]+$/.test(m.data)) return;
    var photo = $('#photo');
    photo.style.backgroundImage = 'url("https://nui-img/' + m.data + '/' + m.data + '")';
    photo.classList.add('has');
  });
  Pop.on('close', function () { mapOn = false; $('#mapv').classList.remove('on'); root.classList.remove('on'); $('#quitBox').classList.remove('on'); });
  Pop.on('cinema', function (m) { $('#cine').classList.toggle('on', m.data === true); });

  $$('[data-view]').forEach(function (b) { b.addEventListener('click', function () { view(b.dataset.view); }); });
  function openLink(kind) {
    Pop.post('link', { kind: kind }).then(function (r) { if (r && r.url && window.invokeNative) window.invokeNative('openUrl', r.url); });
  }
  $$('[data-act]').forEach(function (b) {
    b.addEventListener('click', function () {
      var a = b.dataset.act;
      if (a === 'quit') return $('#quitBox').classList.add('on');
      if (a === 'map') return openMap();
      if (a === 'store' || a === 'discord') return openLink(a);
      Pop.post(a);
    });
  });
  $$('.cat').forEach(function (c) {
    c.addEventListener('click', function () {
      $$('.cat').forEach(function (x) { x.classList.toggle('on', x === c); });
      $$('.pane').forEach(function (p) { p.classList.toggle('on', p.dataset.pane === c.dataset.cat); });
    });
  });
  $$('.opt').forEach(function (o) {
    o.addEventListener('click', function () {
      Pop.post('setting', { key: o.dataset.key, value: settings[o.dataset.key] !== true }).then(function (s) { if (s) { settings = s; paintSettings(); } });
    });
  });
  $('#rsend').addEventListener('click', function () {
    var btn = $('#rsend'), msg = $('#rmsg');
    btn.disabled = true;
    Pop.post('report', { text: $('#rtext').value }).then(function (r) {
      btn.disabled = false;
      msg.textContent = (r && r.msg) || '';
      msg.className = 'msg ' + (r && r.ok ? 'ok' : 'bad');
      if (r && r.ok) $('#rtext').value = '';
    });
  });
  $('#qNo').addEventListener('click', function () { $('#quitBox').classList.remove('on'); });
  $('#qYes').addEventListener('click', function () { Pop.post('quit'); });

  // ---- Carte en grand
  var mapOn = false, pend = { dx: 0, dy: 0 }, sendT = 0, drag = null;
  function openMap() {
    Pop.post('mapOpen').then(function (r) {
      if (!r) return;
      var b = r.box || { x: .3, y: .15, w: .4, h: .71 }, f = $('#mframe');
      f.style.left = (b.x * 100) + 'vw'; f.style.top = (b.y * 100) + 'vh';
      f.style.width = (b.w * 100) + 'vw'; f.style.height = (b.h * 100) + 'vh';
      var side = $('#mside');
      side.style.left = 'calc(' + ((b.x + b.w) * 100) + 'vw + 24px)'; side.style.top = (b.y * 100) + 'vh';
      var list = $('#places'); list.textContent = '';
      (r.places || []).forEach(function (p) {
        var n = document.createElement('button'); n.type = 'button'; n.className = 'place'; n.textContent = p.label;
        n.addEventListener('click', function () {
          Pop.post('mapGps', { id: p.id }).then(function () { $$('.place').forEach(function (x) { x.classList.toggle('on', x === n); }); });
        });
        list.appendChild(n);
      });
      mapOn = true;
      root.classList.remove('on');
      $('#mapv').classList.add('on');
    });
  }
  function closeMap() {
    if (!mapOn) return;
    mapOn = false;
    $('#mapv').classList.remove('on');
    root.classList.add('on');
    Pop.post('mapClose');
  }
  function flush() { sendT = 0; if (!pend.dx && !pend.dy) return; Pop.post('mapPan', pend); pend = { dx: 0, dy: 0 }; }
  $('#mdrag').addEventListener('mousedown', function (e) { drag = { x: e.clientX, y: e.clientY }; });
  window.addEventListener('mouseup', function () { drag = null; });
  window.addEventListener('mousemove', function (e) {
    if (!drag || !mapOn) return;
    pend.dx += e.clientX - drag.x; pend.dy += e.clientY - drag.y;
    drag = { x: e.clientX, y: e.clientY };
    if (!sendT) sendT = setTimeout(flush, 50);
  });
  $('#mdrag').addEventListener('wheel', function (e) { Pop.post('mapZoom', { dir: e.deltaY > 0 ? 1 : -1 }); });
  $('#zIn').addEventListener('click', function () { Pop.post('mapZoom', { dir: -1 }); });
  $('#zOut').addEventListener('click', function () { Pop.post('mapZoom', { dir: 1 }); });
  $('#mCenter').addEventListener('click', function () { Pop.post('mapCenter'); });
  $('#mClear').addEventListener('click', function () { Pop.post('mapClearGps'); $$('.place').forEach(function (x) { x.classList.remove('on'); }); });
  $('#mBack').addEventListener('click', closeMap);

  // Échap : carte -> accueil, panneau -> accueil, accueil -> fermer (écouteur en capture, avant celui du kit).
  window.addEventListener('keydown', function (e) {
    if (e.key !== 'Escape' || !root.classList.contains('on') && !mapOn) return;
    if ($('#quitBox').classList.contains('on')) { e.stopImmediatePropagation(); return $('#quitBox').classList.remove('on'); }
    if (mapOn) { e.stopImmediatePropagation(); return closeMap(); }
    if (current !== 'home') { e.stopImmediatePropagation(); return view('home'); }
  }, true);
  // Flèches : passer d'une tuile à l'autre ; Entrée : ouvrir.
  var order = ['.t-map', '.t-set', '.t-comm'], sel = -1, calibOn = false;
  window.addEventListener('keydown', function (e) {
    if (!root.classList.contains('on') || current !== 'home' || calibOn) return;
    var tiles = order.map(function (s) { return $(s); }).filter(function (t) { return t && t.style.display !== 'none'; });
    if (e.key === 'ArrowRight' || e.key === 'ArrowDown') sel = (sel + 1) % tiles.length;
    else if (e.key === 'ArrowLeft' || e.key === 'ArrowUp') sel = (sel + tiles.length - 1) % tiles.length;
    else if (e.key === 'Enter' && tiles[sel]) return tiles[sel].click();
    else return;
    tiles.forEach(function (t, i) { t.classList.toggle('sel', i === sel); });
  });
  // Réglage de la carte (/pop_carte_reglage) : valeurs affichées en bas de l'écran.
  Pop.on('calib', function (m) {
    var el = document.getElementById('calib');
    if (!el) { el = document.createElement('div'); el.id = 'calib'; document.body.appendChild(el); }
    el.textContent = m.data ? m.data + '   ·   Flèches, Page préc./suiv., Origine/Fin, Maj = fin · Entrée = enregistrer · Retour arrière = annuler' : '';
    el.style.display = m.data ? 'block' : 'none';
    calibOn = !!m.data;
  });
})();
