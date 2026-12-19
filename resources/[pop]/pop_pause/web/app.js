/* POP Pause : vues Accueil, Paramètres, Signalement. Tout texte du serveur passe par textContent. */
(function () {
  'use strict';
  var $ = function (s) { return document.querySelector(s); };
  var $$ = function (s) { return Array.prototype.slice.call(document.querySelectorAll(s)); };
  var root = $('#pause'), settings = {}, days = [];

  function money(n) { return '$ ' + String(Math.floor(Number(n) || 0)).replace(/\B(?=(\d{3})+(?!\d))/g, ' '); }
  function initials(n) { return String(n || '?').split(' ').map(function (p) { return p.charAt(0); }).join('').slice(0, 2).toUpperCase(); }

  function view(name) {
    $$('.view').forEach(function (v) { v.classList.toggle('on', v.id === 'v-' + name); });
    $$('.tab[data-view]').forEach(function (t) { t.classList.toggle('on', t.dataset.view === name); });
    $('#title').textContent = Pop.t(name === 'home' ? 'ui_menu' : name === 'settings' ? 'ui_settings' : 'ui_report');
    if (name === 'report') $('#rtext').focus();
  }
  function paintSettings() {
    $$('.opt').forEach(function (o) { o.classList.toggle('on', settings[o.dataset.key] === true); });
  }
  function setRec(on) {
    $('#rec').classList.toggle('on', !!on);
    $('[data-clip="start"]').disabled = !!on;
    $('[data-clip="save"]').disabled = !on;
    $('[data-clip="cancel"]').disabled = !on;
  }

  Pop.on('open', function (m) {
    var d = m.data || {};
    Pop.locale = d.locale || {};
    document.documentElement.dir = d.rtl ? 'rtl' : 'ltr';
    Pop.translate();
    $('#rtext').placeholder = Pop.t('ui_report_ph');
    days = Pop.t('ui_days').split('|');
    $('#srv').textContent = d.server || '';
    $('#day').textContent = days[d.day] || '';
    $('#time').textContent = d.time || '';
    $('#pid').textContent = 'ID ' + d.id;
    $('#pjob').textContent = [d.job, d.grade].filter(Boolean).join(' · ');
    $('#storeCard').style.display = d.store ? '' : 'none';
    settings = d.settings || {};
    paintSettings(); setRec(d.recording);
    $('#rmsg').textContent = ''; $('#rmsg').className = 'msg';
    view('home');
    root.classList.add('on');
  });
  Pop.on('profile', function (m) {
    var p = m.data || {};
    $('#pname').textContent = p.name || '';
    $('#av').textContent = initials(p.name);
    if (p.job) $('#pjob').textContent = [p.job, p.grade].filter(Boolean).join(' · ');
    $('#cash').textContent = money(p.cash);
    $('#bank').textContent = money(p.bank);
    $('#session').textContent = Pop.t('ui_minutes', p.session || 0);
    $('#players').textContent = p.players + ' / ' + p.slots;
  });
  Pop.on('close', function () { root.classList.remove('on'); $('#quitBox').classList.remove('on'); });
  Pop.on('cinema', function (m) { $('#cine').classList.toggle('on', m.data === true); });

  $$('[data-view]').forEach(function (b) { b.addEventListener('click', function () { view(b.dataset.view); }); });
  $$('[data-act]').forEach(function (b) {
    b.addEventListener('click', function () {
      var a = b.dataset.act;
      if (a === 'quit') return $('#quitBox').classList.add('on');
      if (a === 'store') {
        return Pop.post('link', { kind: 'store' }).then(function (r) { if (r && r.url && window.invokeNative) window.invokeNative('openUrl', r.url); });
      }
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
  $$('[data-clip]').forEach(function (b) {
    b.addEventListener('click', function () { Pop.post('clip', { action: b.dataset.clip }).then(function (r) { if (r) setRec(r.recording); }); });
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
  // Tab : passe d'un onglet à l'autre (Accueil, Paramètres, Signaler).
  document.addEventListener('keydown', function (e) {
    if (e.key !== 'Tab' || !root.classList.contains('on') || document.activeElement === $('#rtext')) return;
    e.preventDefault();
    var order = ['home', 'settings', 'report'];
    var cur = order.findIndex(function (n) { return $('#v-' + n).classList.contains('on'); });
    view(order[(cur + (e.shiftKey ? order.length - 1 : 1)) % order.length]);
  });
})();
