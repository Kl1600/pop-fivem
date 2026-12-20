/* Application Police de POP Tab. Tout texte venu du serveur passe par textContent.
   Les appels passent par la tablette (pop-app:call) ; le serveur revérifie métier, service et droits.
   Aucun texte en dur : tout vient de l'action i18n (clés mdt_*). */
(function () {
  'use strict';
  var APP = 'pop_police_mdt', seq = 0, pending = {}, penal = null, tab = 'home', gen = 0, viewKey = '';
  var T = {}, ME = {}, LANG = 'en', RTL = false, booted = false, sheets = [], unitsBox = null, pushTimer = null;
  var MAX_DATA = 4096; // limite POP de data par appel (octets)
  var view = document.getElementById('view');
  var root = document.documentElement;

  // ---------------------------------------------------------------- transport
  function call(action, data) {
    return new Promise(function (resolve) {
      var id = ++seq;
      pending[id] = resolve;
      window.parent.postMessage({ type: 'pop-app:call', appId: APP, action: action, data: data || {}, id: id }, '*');
      setTimeout(function () { if (pending[id]) { delete pending[id]; resolve({ err: 'serveur' }); } }, 8000);
    });
  }
  window.addEventListener('message', function (e) {
    if (e.source !== window.parent) return;
    var m = e.data || {};
    if (m.type === 'pop-app:init') { theme(m); boot(m); }
    else if (m.type === 'pop-app:result' && pending[m.id]) {
      var r = pending[m.id]; delete pending[m.id];
      r(m.ok === false ? { err: (m.data && m.data.err) || m.err || 'serveur' } : (m.data || {}));
    } else if (m.type === 'pop-app:event') onEvent(m.name, m.data || {});
  });

  // ---------------------------------------------------------------- textes
  function t(key) {
    var s = T[key];
    if (typeof s !== 'string') return key;
    var args = arguments, i = 1;
    return s.replace(/%[sd]/g, function () { var v = args[i++]; return v === undefined || v === null ? '' : String(v); });
  }
  function has(key) { return typeof T[key] === 'string'; }
  function errText(code) { return has('mdt_err_' + code) ? T['mdt_err_' + code] : t('mdt_err_serveur'); }
  function val(v) { return v === undefined || v === null || v === '' ? t('mdt_none') : String(v); }
  function applyI18n(scope) {
    (scope || document).querySelectorAll('[data-i18n]').forEach(function (n) { n.textContent = t(n.getAttribute('data-i18n')); });
    (scope || document).querySelectorAll('[data-i18n-ph]').forEach(function (n) { n.setAttribute('placeholder', t(n.getAttribute('data-i18n-ph'))); });
    (scope || document).querySelectorAll('[data-i18n-aria]').forEach(function (n) { n.setAttribute('aria-label', t(n.getAttribute('data-i18n-aria'))); });
  }
  function setDir(rtl) { RTL = !!rtl; root.dir = RTL ? 'rtl' : 'ltr'; root.lang = LANG; }
  function loadTexts(part) {
    return call('i18n', { lang: LANG, part: part }).then(function (r) {
      if (r.err) return;
      var tx = r.texts || {};
      Object.keys(tx).forEach(function (k) { if (typeof tx[k] === 'string') T[k] = tx[k]; });
      if (r.rtl !== undefined) setDir(r.rtl);
      if (r.parts && part < r.parts && part < 10) return loadTexts(part + 1);
    });
  }

  // ---------------------------------------------------------------- démarrage
  function theme(m) {
    root.classList.toggle('dark', !!m.dark);
    if (typeof m.accent === 'string' && /^#[0-9a-fA-F]{3,8}$/.test(m.accent)) root.style.setProperty('--acc', m.accent);
  }
  function boot(m) {
    if (booted) return;
    booted = true;
    var data = m.data || {};
    if (typeof m.locale === 'string' && /^[a-z]{2}([-_][A-Za-z]{2})?$/.test(m.locale)) LANG = m.locale.slice(0, 2);
    setDir(!!m.rtl);
    loadTexts(1).then(function () {
      applyI18n();
      return loadMe();
    }).then(function () {
      root.classList.add('ready');
      setTab(TABS[data.open] ? data.open : 'home');
    });
  }
  // Secours : sans pop-app:init (page ouverte hors tablette), on démarre quand même en anglais.
  setTimeout(function () { if (!booted) boot({}); }, 3000);

  // ---------------------------------------------------------------- outils DOM
  // Petit constructeur d'éléments (aucun innerHTML avec des données). false / null = attribut absent.
  function el(tag, attrs, kids) {
    var n = document.createElement(tag);
    Object.keys(attrs || {}).forEach(function (k) {
      var v = attrs[k];
      if (v === false || v === null || v === undefined) return;
      if (k === 'text') n.textContent = v;
      else if (k === 'on') Object.keys(v).forEach(function (ev) { n.addEventListener(ev, v[ev]); });
      else n.setAttribute(k, v);
    });
    (kids || []).forEach(function (c) { if (c) n.appendChild(typeof c === 'string' ? document.createTextNode(c) : c); });
    return n;
  }
  function svgIcon(paths) {
    var NS = 'http://www.w3.org/2000/svg', s = document.createElementNS(NS, 'svg');
    s.setAttribute('viewBox', '0 0 24 24'); s.setAttribute('aria-hidden', 'true');
    paths.forEach(function (d) { var p = document.createElementNS(NS, 'path'); p.setAttribute('d', d); s.appendChild(p); });
    return s;
  }
  var EV_ICONS = {
    photo: ['M3 7h4l2-3h6l2 3h4v13H3z', 'M12 17a4 4 0 1 0 0-8 4 4 0 0 0 0 8z'],
    object: ['M3 8l9-5 9 5v8l-9 5-9-5z', 'M3 8l9 5 9-5M12 13v8'],
    document: ['M6 3h9l4 4v14H6z', 'M14 3v5h5M9 12h7M9 16h7'],
    other: ['M12 21a9 9 0 1 0 0-18 9 9 0 0 0 0 18z', 'M12 8v5M12 16v.5'],
  };
  function clear() { while (view.firstChild) view.removeChild(view.firstChild); }
  function fresh() { gen++; unitsBox = null; var g = gen; return function () { return g === gen; }; }
  function loading() {
    var k = fresh(); clear();
    var p = el('p', { class: 'empty', text: t('mdt_loading') });
    view.appendChild(p);
    setTimeout(function () { if (k() && p.isConnected) p.textContent = t('mdt_slow'); }, 3000);
    return k;
  }
  var tt;
  function toast(s) { var n = document.getElementById('toast'); n.textContent = s; n.classList.add('on'); clearTimeout(tt); tt = setTimeout(function () { n.classList.remove('on'); }, 2200); }
  function money(n) { return String(n).replace(/\B(?=(\d{3})+(?!\d))/g, ' ') + ' $'; }
  function initials(name) { return (name || '?').replace(/^#\S+\s*/, '').split(' ').map(function (p) { return p.charAt(0); }).join('').slice(0, 2).toUpperCase(); }
  function num(prefix, id) { return prefix + '-' + String(Number(id) || 0).padStart(5, '0'); }
  function arrow() { return RTL ? '› ' : '‹ '; }
  function backBtn(label, fn) { return el('button', { class: 'back', type: 'button', text: arrow() + label, on: { click: fn } }); }
  function row(main, sub, right, onClick, lead) {
    return el('div', { class: 'row' + (onClick ? ' click' : ''), on: onClick ? { click: onClick } : {} }, [
      lead || null, el('div', { class: 'main' }, [el('b', { text: main }), sub ? el('small', { text: sub }) : null]), right || null]);
  }
  function list(items, empty) {
    var l = el('div', { class: 'list' });
    if (!items.length) l.appendChild(el('div', { class: 'empty', text: empty }));
    items.forEach(function (i) { l.appendChild(i); });
    return l;
  }
  function kv(rows) {
    return el('div', { class: 'kv' }, rows.filter(Boolean).map(function (r) {
      var v = r[1];
      return el('div', {}, [el('small', { text: r[0] }), v && typeof v === 'object' ? el('b', {}, [v]) : el('b', { text: val(v) })]);
    }));
  }
  function pill(text, cls) { return el('span', { class: 'pill' + (cls ? ' ' + cls : ''), text: text }); }
  function seg(options, value, onChange, cls) {
    var w = el('div', { class: 'seg' + (cls ? ' ' + cls : ''), role: 'tablist' });
    options.forEach(function (o) {
      var b = el('button', { type: 'button', role: 'tab', class: o.v === value ? 'on' : false, text: o.label });
      b.addEventListener('click', function () {
        w.querySelectorAll('button').forEach(function (x) { x.classList.remove('on'); });
        b.classList.add('on'); onChange(o.v);
      });
      w.appendChild(b);
    });
    return w;
  }
  function field(label, input) { return el('label', {}, [el('span', { text: label }), input]); }
  function fmtDT(s) {
    var m = /^(\d{4})-(\d{2})-(\d{2})[T ](\d{2}):(\d{2})/.exec(s || '');
    return m ? m[3] + '/' + m[2] + '/' + m[1] + ' ' + m[4] + ':' + m[5] : (s || '');
  }
  function nowLocal() {
    var d = new Date(), p = function (n) { return String(n).padStart(2, '0'); };
    return d.getFullYear() + '-' + p(d.getMonth() + 1) + '-' + p(d.getDate()) + 'T' + p(d.getHours()) + ':' + p(d.getMinutes());
  }
  function ago(s) {
    s = Number(s) || 0;
    if (s < 60) return t('mdt_ago_now');
    if (s < 3600) return t('mdt_ago_min', Math.floor(s / 60));
    return t('mdt_ago_h', Math.floor(s / 3600));
  }
  function dist(m) { m = Number(m); return m < 1000 ? t('mdt_dist_m', Math.round(m)) : t('mdt_dist_km', (m / 1000).toFixed(1)); }
  function bytes(o) { try { return new TextEncoder().encode(JSON.stringify(o)).length; } catch (e) { return 0; } }

  // Erreur de chargement : hors service = carte de prise de service ; sinon message + Réessayer.
  function fail(code, retry) {
    clear();
    if (code === 'hors_service') { ME.onDuty = false; renderHeader(); return dutyCard(); }
    view.appendChild(el('div', { class: 'dutycard' }, [el('p', { text: errText(code) }),
      retry ? el('button', { class: 'btn ghost', type: 'button', text: t('mdt_retry'), on: { click: retry } }) : null]));
  }

  // Liste paginée (bouton « Afficher plus »).
  function pager(action, params, mapRow, emptyText, k) {
    var box = el('div'), lst = el('div', { class: 'list' }), page = 0;
    var more = el('button', { class: 'btn ghost more', type: 'button', text: t('mdt_more') });
    lst.appendChild(el('p', { class: 'empty', text: t('mdt_loading') }));
    box.appendChild(lst);
    function load() {
      page++; more.disabled = true;
      var p = {}; Object.keys(params).forEach(function (x) { if (params[x] !== undefined && params[x] !== '') p[x] = params[x]; });
      p.page = page;
      call(action, p).then(function (d) {
        if (k && !k()) return;
        more.disabled = false;
        if (d.err) {
          if (page === 1) { if (d.err === 'hors_service') return fail(d.err); lst.textContent = ''; lst.appendChild(el('p', { class: 'empty', text: errText(d.err) })); }
          else toast(errText(d.err));
          page--; return;
        }
        if (page === 1) lst.textContent = '';
        (d.list || []).forEach(function (x) { lst.appendChild(mapRow(x)); });
        if (page === 1 && !(d.list || []).length) lst.appendChild(el('p', { class: 'empty', text: emptyText }));
        if (d.more) { if (!more.isConnected) box.appendChild(more); } else if (more.isConnected) box.removeChild(more);
      });
    }
    more.addEventListener('click', load);
    load();
    return box;
  }

  // ---------------------------------------------------------------- feuilles modales
  function sheet(title, kids, cls) {
    var box = el('div', { class: 'sheet', role: 'dialog', 'aria-modal': 'true', 'aria-label': title }, [title ? el('h2', { text: title }) : null].concat(kids));
    var veil = el('div', { class: 'veil' + (cls ? ' ' + cls : '') }, [box]);
    var s = { close: close };
    veil.addEventListener('mousedown', function (e) { if (e.target === veil) close(); });
    document.body.appendChild(veil);
    requestAnimationFrame(function () { veil.classList.add('on'); });
    sheets.push(s);
    setTimeout(function () { var f = box.querySelector('input, textarea, select'); if (f) f.focus(); }, 30);
    function close() {
      var i = sheets.indexOf(s);
      if (i < 0) return;
      sheets.splice(i, 1);
      veil.classList.remove('on');
      setTimeout(function () { if (veil.parentNode) veil.parentNode.removeChild(veil); }, 150);
    }
    return s;
  }
  function closeSheets() { sheets.slice().forEach(function (s) { s.close(); }); }
  function acts(okLabel, onOk, danger, getSheet) {
    var ok = el('button', { class: 'btn' + (danger ? ' danger' : ''), type: 'button', text: okLabel });
    ok.addEventListener('click', function () { onOk(ok); });
    return el('div', { class: 'acts' }, [
      el('button', { class: 'btn ghost', type: 'button', text: t('mdt_cancel'), on: { click: function () { getSheet().close(); } } }),
      okLabel ? ok : null]);
  }
  function lightbox(url) {
    var img = el('img', { alt: '', referrerpolicy: 'no-referrer' });
    img.src = url;
    var veil = el('div', { class: 'veil lb' }, [img]);
    var s = { close: function () { var i = sheets.indexOf(s); if (i >= 0) sheets.splice(i, 1); veil.classList.remove('on'); setTimeout(function () { if (veil.parentNode) veil.parentNode.removeChild(veil); }, 150); } };
    veil.addEventListener('click', s.close);
    document.body.appendChild(veil);
    requestAnimationFrame(function () { veil.classList.add('on'); });
    sheets.push(s);
  }
  document.addEventListener('keydown', function (e) {
    if (e.key === 'Escape' && sheets.length) { e.preventDefault(); e.stopPropagation(); sheets[sheets.length - 1].close(); }
  });
  // Motif obligatoire (3 à 200 car.) : restitution, destruction, archivage.
  function reasonSheet(title, okLabel, send) {
    var input = el('input', { type: 'text', maxlength: '200', placeholder: t('mdt_status_reason_ph'), 'aria-label': t('mdt_status_reason_ph') });
    var s = sheet(title, [input, acts(okLabel, function (btn) {
      var r = input.value.trim();
      if (r.length < 3) return toast(errText('champ_requis'));
      btn.disabled = true;
      send(r).then(function (ok) { btn.disabled = false; if (ok) s.close(); });
    }, true, function () { return s; })]);
  }

  // Sélecteur : agent, citoyen, preuve, rapport, agent en service.
  var PICK = {
    agent: { action: 'agentSearch', q: true, label: function (x) { return (x.matricule ? '#' + x.matricule + ' ' : '') + x.name; }, sub: function (x) { return x.grade; } },
    citizen: { action: 'citizenPick', q: true, label: function (x) { return x.name; }, sub: function (x) { return x.dob ? t('mdt_cit_born', x.dob) : ''; } },
    evidence: { action: 'evidence', q: false, label: function (x) { return num('P', x.id) + ' · ' + x.title; }, sub: function (x) { return t('mdt_ev_type_' + x.type); } },
    report: { action: 'reports', q: false, extra: { filter: 'all' }, label: function (x) { return num('R', x.id) + ' · ' + x.title; }, sub: function (x) { return t('mdt_rtype_' + x.type); } },
    unit: { action: 'units', none: true, label: function (x) { return (x.matricule ? '#' + x.matricule + ' ' : '') + x.name; }, sub: function (x) { return x.callsign || x.grade; } },
  };
  function pick(kind, title, onPick) {
    var P = PICK[kind], timer, s;
    var input = el('input', { type: 'text', maxlength: '40', placeholder: t('mdt_pick_search_ph'), 'aria-label': t('mdt_pick_search_ph') });
    var res = el('div', { class: 'list pick' });
    function fill(items, msg) {
      res.textContent = '';
      if (!items.length) res.appendChild(el('p', { class: 'empty', text: msg || t('mdt_pick_empty') }));
      items.forEach(function (x) { res.appendChild(row(P.label(x), P.sub(x) || '', null, function () { s.close(); onPick(x, P.label(x)); })); });
    }
    function run() {
      var q = input.value.trim();
      if (P.q && q.length < 2) return fill([], t('mdt_cit_short'));
      var d = {};
      Object.keys(P.extra || {}).forEach(function (x) { d[x] = P.extra[x]; });
      if (!P.none) { if (q.length >= 2) d.q = q; if (!P.q) d.page = 1; }
      call(P.action, d).then(function (r) { if (r.err) return fill([], errText(r.err)); fill(r.list || []); });
    }
    input.addEventListener('input', function () { clearTimeout(timer); timer = setTimeout(run, 350); });
    input.addEventListener('keydown', function (e) { if (e.key === 'Enter') { clearTimeout(timer); run(); } });
    s = sheet(title, [P.none ? null : input, res, acts(null, null, false, function () { return s; })]);
    if (P.q) fill([], t('mdt_cit_short')); else { res.appendChild(el('p', { class: 'empty', text: t('mdt_loading') })); run(); }
  }

  // ---------------------------------------------------------------- en-tête, service, statut
  function loadMe() {
    return call('me').then(function (d) { if (!d.err) ME = d; renderHeader(); });
  }
  function statusLabel(code) {
    var s = (ME.statusList || []).filter(function (x) { return x.code === code; })[0];
    return s ? t(s.key) : '';
  }
  function setCount(n) {
    var c = document.getElementById('navcount');
    n = Number(n) || 0;
    c.hidden = n <= 0;
    c.textContent = n > 99 ? '99+' : String(n);
  }
  function renderHeader() {
    var rights = ME.rights || {};
    document.getElementById('dept').textContent = ME.dept || t('mdt_app_name');
    document.getElementById('me').textContent = ME.name || t('mdt_agent');
    document.getElementById('grade').textContent = ME.grade || '';
    document.getElementById('av').textContent = initials(ME.name || t('mdt_agent'));
    var cs = document.getElementById('cs'), csText = ME.callsign || (ME.matricule ? '#' + ME.matricule : '');
    cs.textContent = csText; cs.hidden = !csText;
    document.getElementById('navCameras').hidden = !rights.cameras;
    document.getElementById('dutyOff').hidden = !ME.onDuty;
    setCount(ME.newCalls);
    var box = document.getElementById('duty');
    box.textContent = '';
    if (!ME.name) return;
    if (!ME.onDuty) { box.appendChild(el('button', { class: 'btn sm', type: 'button', text: t('mdt_duty_on_btn'), on: { click: dutyOn } })); return; }
    var w = el('div', { class: 'seg status', role: 'radiogroup' });
    (ME.statusList || []).forEach(function (s) {
      var b = el('button', { type: 'button', role: 'radio', 'aria-checked': String(ME.status === s.code), class: ME.status === s.code ? 'on' : false, title: t(s.key) },
        [el('b', { text: s.code }), el('small', { text: t(s.key) })]);
      b.addEventListener('click', function () {
        if (ME.status === s.code) return;
        w.querySelectorAll('button').forEach(function (x) { x.disabled = true; });
        call('statusSet', { code: s.code }).then(function (r) {
          if (r.err) { toast(errText(r.err)); if (r.err === 'hors_service') ME.onDuty = false; }
          else ME.status = r.status || s.code;
          renderHeader();
        });
      });
      w.appendChild(b);
    });
    box.appendChild(w);
  }
  function dutyOn() {
    call('dutySet', { on: true }).then(function (r) {
      if (r.err) return toast(errText(r.err));
      toast(t('mdt_duty_started'));
      loadMe().then(function () { setTab(tab); });
    });
  }
  function dutyCard() {
    fresh(); clear(); viewKey = 'duty';
    view.appendChild(el('div', { class: 'dutycard' }, [el('p', { text: t('mdt_duty_off_title') }),
      el('button', { class: 'btn', type: 'button', text: t('mdt_duty_on_btn'), on: { click: dutyOn } })]));
  }
  function gate(fn) { return function () { if (!ME.onDuty) return dutyCard(); fn(); }; }

  var menu = document.getElementById('menu'), whoBtn = document.getElementById('whoBtn');
  function menuOpen(on) { menu.hidden = !on; whoBtn.setAttribute('aria-expanded', String(on)); }
  whoBtn.addEventListener('click', function (e) { e.stopPropagation(); if (ME.onDuty) menuOpen(menu.hidden); });
  document.addEventListener('click', function (e) { if (!menu.hidden && !menu.contains(e.target)) menuOpen(false); });
  document.getElementById('dutyOff').addEventListener('click', function () {
    menuOpen(false);
    var s = sheet(t('mdt_duty_off_btn'), [acts(t('mdt_duty_off_btn'), function (btn) {
      btn.disabled = true;
      call('dutySet', { on: false }).then(function (r) {
        btn.disabled = false;
        if (r.err) return toast(errText(r.err));
        s.close(); toast(t('mdt_duty_ended'));
        loadMe().then(function () { setTab(tab); });
      });
    }, true, function () { return s; })]);
  });

  // ---------------------------------------------------------------- push
  function onEvent(name, data) {
    if (!booted) return;
    if (name === 'calls') {
      if (typeof data.newCalls === 'number') { ME.newCalls = data.newCalls; setCount(data.newCalls); }
      if (viewKey === 'dispatch:open' || viewKey === 'home') {
        clearTimeout(pushTimer);
        pushTimer = setTimeout(function () {
          if (viewKey === 'home') home(); else if (viewKey === 'dispatch:open') dispatch('open');
        }, 500);
      }
    } else if (name === 'units') {
      if (viewKey === 'dispatch:open' && unitsBox) fillUnits(unitsBox, null);
      else if (viewKey === 'units') unitsView();
    } else if (name === 'duty') {
      var before = !!ME.onDuty;
      loadMe().then(function () { if (before !== !!ME.onDuty && viewKey !== 'editor') setTab(tab); });
    }
  }

  // ---------------------------------------------------------------- Accueil
  function col(title, action, kids) {
    return el('div', { class: 'col' }, [el('div', { class: 'ch' }, [el('span', { text: title }), action || null])].concat(kids));
  }
  function unitLine(u) {
    var code = u.status || '';
    return el('div', { class: 'unit', title: u.grade || false }, [
      el('span', { class: 'cs', text: u.callsign || (u.matricule ? '#' + u.matricule : '·') }),
      el('span', { class: 'n', text: u.name || '' }),
      code ? el('span', { class: 'pill', text: code, title: statusLabel(code) }) : null,
    ]);
  }
  function home() {
    var k = loading(); viewKey = 'home';
    call('home').then(function (d) {
      if (!k()) return;
      if (d.err) return fail(d.err, home);
      clear();
      if (typeof d.newCalls === 'number') { ME.newCalls = d.newCalls; setCount(d.newCalls); }
      var tiles = [
        el('div', { class: 'tile' }, [el('b', { text: String(d.onDuty !== undefined ? d.onDuty : (d.agents || 0)) }), el('span', { text: t('mdt_tile_agents') })]),
        el('div', { class: 'tile click', on: { click: function () { setTab('dispatch'); } } }, [el('b', { text: String(d.newCalls || 0) }), el('span', { text: t('mdt_tile_calls') })]),
        el('div', { class: 'tile' }, [el('b', { text: String(d.warrants || 0) }), el('span', { text: t('mdt_tile_warrants') })]),
        el('div', { class: 'tile' }, [el('b', { text: String(d.unpaid || 0) }), el('span', { text: t('mdt_tile_unpaid') })]),
        el('div', { class: 'tile' }, [el('b', { text: String(d.jailed || 0) }), el('span', { text: t('mdt_tile_jailed') })]),
      ];
      view.appendChild(el('div', { class: 'tiles five' }, tiles));
      var recent = (d.recent || []).map(function (r) {
        return row(r.name, (r.offenses || []).join(', ') + ' · ' + r.date, r.sentence ? pill(t('mdt_rec_min', r.sentence), 'bad') : null, function () { citizen(r.ref); });
      });
      if (!recent.length) recent = [el('p', { class: 'empty', text: t('mdt_home_recent_empty') })];

      // Annonces : formulaire replié sous le bouton « Nouvelle ».
      var form = el('div', { class: 'compose', style: 'display:none' });
      var ti = el('input', { type: 'text', placeholder: t('mdt_bulletin_title_ph'), maxlength: '80', 'aria-label': t('mdt_bulletin_title_ph') });
      var bo = el('input', { type: 'text', placeholder: t('mdt_bulletin_body_ph'), maxlength: '600', 'aria-label': t('mdt_bulletin_body_ph') });
      var send = el('button', { class: 'btn', type: 'button', text: t('mdt_bulletin_publish') });
      send.addEventListener('click', function () {
        if (!ti.value.trim()) { toast(t('mdt_bulletin_need_title')); return; }
        send.disabled = true;
        call('postBulletin', { title: ti.value, body: bo.value }).then(function (r) {
          send.disabled = false;
          if (r.err) return toast(errText(r.err));
          toast(t('mdt_bulletin_posted')); home();
        });
      });
      form.appendChild(ti); form.appendChild(bo); form.appendChild(send);
      var posts = (d.bulletin || []).map(function (b) {
        var del = b.mine ? el('button', { class: 'del', type: 'button', text: t('mdt_bulletin_remove'), on: { click: function () {
          call('deleteBulletin', { id: b.id }).then(function (r) { if (r.err) return toast(errText(r.err)); home(); });
        } } }) : null;
        var n = row(b.title, (b.body ? b.body + ' · ' : '') + b.date + ' · ' + (b.author || ''), del);
        n.classList.add('post');
        return n;
      });
      if (!posts.length) posts = [el('p', { class: 'empty', text: t('mdt_bulletin_empty') })];
      var add = el('button', { class: 'btn', type: 'button', text: '+ ' + t('mdt_bulletin_new'), on: { click: function () { form.style.display = form.style.display === 'none' ? 'flex' : 'none'; ti.focus(); } } });

      var us = (d.units || []).map(unitLine);
      if (!us.length) us = [el('p', { class: 'empty', text: t('mdt_units_empty') })];

      view.appendChild(el('div', { class: 'cols' }, [
        col(t('mdt_home_recent'), null, recent),
        col(t('mdt_bulletin'), add, [form].concat(posts)),
        col(t('mdt_tile_agents'), null, us),
      ]));
    });
  }

  function unitsView() {
    var k = loading(); viewKey = 'units';
    call('home').then(function (d) {
      if (!k()) return;
      if (d.err) return fail(d.err, unitsView);
      clear();
      view.appendChild(el('h2', { text: t('mdt_units_title') }));
      view.appendChild(list((d.units || []).map(function (u) {
        var cs = u.callsign || (u.matricule ? '#' + u.matricule : '');
        return row(u.name, [u.grade, statusLabel(u.status)].filter(Boolean).join(' · '), cs ? el('span', { class: 'cs', text: cs }) : null);
      }), t('mdt_units_empty')));
    });
  }

  // ---------------------------------------------------------------- Dispatch
  function callTitle(c) { return c.titleKey && has(c.titleKey) ? t(c.titleKey) : (c.title || t('mdt_none')); }
  function levelPill(lv) { lv = [1, 2, 3].indexOf(Number(lv)) >= 0 ? Number(lv) : 2; return pill(t('mdt_level_' + lv), 'lv' + lv); }
  function callStatusPill(st) { return pill(t('mdt_callstatus_' + st), st === 'new' ? 'new' : st === 'taken' ? 'ok' : ''); }
  function callRow(c) {
    var sub = [c.street || t('mdt_street_unknown')];
    if (c.dist !== undefined && c.dist !== null) sub.push(dist(c.dist));
    if (c.age !== undefined && c.age !== null) sub.push(ago(c.age));
    if (c.takers && c.takers.length) sub.push(c.takers.join(', '));
    var right = el('span', { class: 'rt' }, [
      c.hits > 1 ? el('span', { class: 'hits', text: '×' + c.hits, title: t('mdt_hits', c.hits) }) : null,
      callStatusPill(c.status)]);
    var n = row(num('A', c.id) + ' · ' + (c.code ? c.code + ' ' : '') + callTitle(c), sub.join(' · '), right, function () { callDetail(c.id); }, levelPill(c.level));
    n.classList.add('strong');
    return n;
  }
  function histRow(c) {
    var sub = [c.street || t('mdt_street_unknown')];
    if (c.closedReason) sub.push(t('mdt_reason_' + c.closedReason));
    if (c.closedAt) sub.push(c.closedAt);
    if (c.closedBy) sub.push(c.closedBy);
    return row(num('A', c.id) + ' · ' + callTitle(c), sub.join(' · '), callStatusPill('closed'), function () { callDetail(c.id); });
  }
  function fillUnits(box, k) {
    call('units').then(function (d) {
      if (k && !k()) return;
      if (!box.isConnected) return;
      box.textContent = '';
      if (d.err) return box.appendChild(el('p', { class: 'empty', text: errText(d.err) }));
      var l = (d.list || []).map(unitLine);
      if (!l.length) box.appendChild(el('p', { class: 'empty', text: t('mdt_units_empty') }));
      l.forEach(function (x) { box.appendChild(x); });
    });
  }
  function dispatch(mode) {
    mode = mode === 'history' ? 'history' : 'open';
    var k = fresh(); clear(); viewKey = 'dispatch:' + mode;
    view.appendChild(el('h2', { text: t('mdt_nav_dispatch') }));
    view.appendChild(el('div', { class: 'center' }, [seg([{ v: 'open', label: t('mdt_dispatch_open') }, { v: 'history', label: t('mdt_dispatch_history') }], mode, dispatch)]));
    if (mode === 'history') return dispatchHistory(k);
    var left = el('div'), box = el('div');
    left.appendChild(el('div', { class: 'toolbar' }, [el('span', { class: 'grow' }),
      el('button', { class: 'btn', type: 'button', text: '+ ' + t('mdt_create_title'), on: { click: createCall } })]));
    left.appendChild(pager('calls', { tab: 'open' }, callRow, t('mdt_dispatch_empty'), k));
    box.appendChild(el('p', { class: 'empty', text: t('mdt_loading') }));
    unitsBox = box;
    view.appendChild(el('div', { class: 'dgrid' }, [left, col(t('mdt_units_title'), null, [box])]));
    fillUnits(box, k);
  }
  function dispatchHistory(k) {
    var input = el('input', { type: 'text', maxlength: '40', placeholder: t('mdt_dispatch_search_ph'), 'aria-label': t('mdt_dispatch_search_ph') });
    var res = el('div');
    function go() {
      var q = input.value.trim();
      if (q && q.length < 2) return toast(t('mdt_cit_short'));
      res.textContent = '';
      res.appendChild(pager('calls', { tab: 'history', q: q }, histRow, t('mdt_dispatch_history_empty'), k));
    }
    input.addEventListener('keydown', function (e) { if (e.key === 'Enter') go(); });
    view.appendChild(el('div', { class: 'search' }, [input, el('button', { class: 'btn', type: 'button', text: t('mdt_cit_search'), on: { click: go } })]));
    view.appendChild(res);
    go();
  }
  function callDetail(id) {
    var k = loading(); viewKey = 'dispatch:detail';
    call('callGet', { id: id }).then(function (d) {
      if (!k()) return;
      if (d.err) return fail(d.err, function () { callDetail(id); });
      var c = d.call || {}, closed = c.status === 'closed', n = num('A', c.id);
      clear();
      view.appendChild(backBtn(t('mdt_nav_dispatch'), function () { dispatch(closed ? 'history' : 'open'); }));
      view.appendChild(el('div', { class: 'head' }, [
        el('span', { class: 'num', text: n }),
        el('h2', { text: callTitle(c) }),
        el('div', { class: 'pills' }, [levelPill(c.level), callStatusPill(c.status), c.hits > 1 ? pill(t('mdt_hits', c.hits)) : null]),
      ]));
      var caller = null;
      if (c.caller) {
        caller = c.caller.ref
          ? el('span', {}, [document.createTextNode(c.caller.name + ' · '), el('button', { class: 'link', type: 'button', text: t('mdt_call_open_file'), on: { click: function () { citizen(c.caller.ref); } } })])
          : c.caller.name;
      }
      view.appendChild(el('div', { class: 'sp' }));
      view.appendChild(kv([
        [t('mdt_call_code'), c.code],
        [t('mdt_call_level'), t('mdt_level_' + (c.level || 2))],
        [t('mdt_call_source'), c.source ? t('mdt_src_' + c.source) : ''],
        [t('mdt_call_street'), c.street || t('mdt_street_unknown')],
        c.dist !== undefined && c.dist !== null ? [t('mdt_call_dist'), dist(c.dist)] : null,
        [t('mdt_call_takers'), c.takers && c.takers.length ? c.takers.join(', ') : t('mdt_call_nobody')],
        caller ? [t('mdt_call_caller'), caller] : null,
        closed && c.closedReason ? [t('mdt_close_reason'), t('mdt_reason_' + c.closedReason)] : null,
        closed && (c.closedBy || c.closedAt) ? [t('mdt_callstatus_closed'), [c.closedBy, c.closedAt].filter(Boolean).join(' · ')] : null,
      ]));
      if (c.description) {
        view.appendChild(el('h3', { text: t('mdt_call_description') }));
        view.appendChild(el('p', { class: 'textcard', text: c.description }));
      }
      var a = el('div', { class: 'actions' });
      function act(action, okKey) {
        return function (e) {
          var b = e.currentTarget; b.disabled = true;
          call(action, { id: c.id }).then(function (r) {
            b.disabled = false;
            if (r.err) return toast(errText(r.err));
            if (okKey) toast(t(okKey, n));
            if (action !== 'callGps') { loadMe(); callDetail(c.id); }
          });
        };
      }
      if (!closed) {
        a.appendChild(c.mine
          ? el('button', { class: 'btn ghost', type: 'button', text: t('mdt_call_leave'), on: { click: act('callLeave', 'mdt_call_left') } })
          : el('button', { class: 'btn', type: 'button', text: t('mdt_call_take'), on: { click: act('callTake', 'mdt_call_taken') } }));
        a.appendChild(el('button', { class: 'btn ghost', type: 'button', text: t('mdt_call_gps'), on: { click: act('callGps', 'mdt_gps_set') } }));
        a.appendChild(el('button', { class: 'btn danger', type: 'button', text: t('mdt_call_close'), disabled: !c.canClose, on: { click: function () { closeCall(c); } } }));
      } else if (c.reportId) {
        a.appendChild(el('button', { class: 'btn ghost', type: 'button', text: num('R', c.reportId), on: { click: function () { reportView(c.reportId); } } }));
      } else {
        a.appendChild(el('button', { class: 'btn', type: 'button', text: t('mdt_call_report'), on: { click: function () {
          reportEdit({ title: callTitle(c).slice(0, 80), place: (c.street || '').slice(0, 100), callId: c.id, type: 'incident' });
        } } }));
      }
      view.appendChild(a);
    });
  }
  function closeCall(c) {
    var reason = 'handled', n = num('A', c.id), s;
    var note = el('input', { type: 'text', maxlength: '300', placeholder: t('mdt_close_note_ph'), 'aria-label': t('mdt_close_note_ph') });
    s = sheet(t('mdt_close_title', n), [
      el('h3', { text: t('mdt_close_reason') }),
      seg(['handled', 'false_alarm', 'no_follow', 'transferred'].map(function (v) { return { v: v, label: t('mdt_reason_' + v) }; }), reason, function (v) { reason = v; }),
      el('h3', { text: t('mdt_close_note_ph') }), note,
      acts(t('mdt_close_confirm'), function (btn) {
        btn.disabled = true;
        call('callClose', { id: c.id, reason: reason, note: note.value.trim() }).then(function (r) {
          btn.disabled = false;
          if (r.err) return toast(errText(r.err));
          s.close(); toast(t('mdt_call_closed_ok', n)); loadMe(); callDetail(c.id);
        });
      }, true, function () { return s; }),
    ]);
  }
  function createCall() {
    var level = null, s;
    var sel = el('select', { 'aria-label': t('mdt_create_type') }, (ME.callTypes || []).map(function (id) { return el('option', { value: id, text: t('mdt_calltype_' + id) }); }));
    var txt = el('textarea', { rows: '4', maxlength: '300', placeholder: t('mdt_create_text_ph'), 'aria-label': t('mdt_create_text_ph') });
    s = sheet(t('mdt_create_title'), [
      el('div', { class: 'fields' }, [field(t('mdt_create_type'), sel)]),
      el('h3', { text: t('mdt_create_level') }),
      seg([1, 2, 3].map(function (v) { return { v: v, label: t('mdt_level_' + v) }; }), null, function (v) { level = v; }),
      el('h3', { text: t('mdt_call_description') }), txt,
      el('p', { class: 'foot', text: t('mdt_create_hint') }),
      acts(t('mdt_create_btn'), function (btn) {
        if (!sel.value) return toast(errText('champ_requis'));
        btn.disabled = true;
        var d = { type: sel.value, text: txt.value.trim() };
        if (level) d.level = level;
        call('callCreate', d).then(function (r) {
          btn.disabled = false;
          if (r.err) return toast(errText(r.err));
          s.close(); toast(t('mdt_call_created', num('A', r.id))); loadMe();
          if (r.id) callDetail(r.id); else dispatch('open');
        });
      }, false, function () { return s; }),
    ]);
  }

  // ---------------------------------------------------------------- Rapports
  function reportStatusPill(r) {
    if (r.archived) return pill(t('mdt_rstatus_archived'), 'bad');
    return r.status === 'published' ? pill(t('mdt_rstatus_published'), 'ok') : pill(t('mdt_rstatus_draft'), 'lv2');
  }
  function reportRow(r) {
    return row(num('R', r.id) + ' · ' + r.title, [t('mdt_rtype_' + r.type), r.author, fmtDT(r.factsAt)].filter(Boolean).join(' · '), reportStatusPill(r), function () { reportView(r.id); });
  }
  function reports(filter, type, q) {
    filter = filter || 'all'; type = type || ''; q = q || '';
    var k = fresh(); clear(); viewKey = 'reports';
    var rights = ME.rights || {};
    view.appendChild(el('h2', { text: t('mdt_nav_reports') }));
    var opts = ['all', 'mine', 'drafts'];
    if (rights['reports.archive']) opts.push('archived');
    view.appendChild(el('div', { class: 'center' }, [seg(opts.map(function (v) { return { v: v, label: t('mdt_reports_filter_' + v) }; }), filter, function (v) { reports(v, sel.value, input.value.trim()); })]));
    var input = el('input', { type: 'text', maxlength: '40', value: q, placeholder: t('mdt_reports_search_ph'), 'aria-label': t('mdt_reports_search_ph') });
    var sel = el('select', { 'aria-label': t('mdt_report_type') }, [el('option', { value: '', text: t('mdt_reports_filter_all') })].concat(
      (ME.reportTypes || []).map(function (ty) { return el('option', { value: ty, text: t('mdt_rtype_' + ty) }); })));
    sel.value = type;
    function go() {
      var v = input.value.trim();
      if (v && v.length < 2) return toast(t('mdt_cit_short'));
      reports(filter, sel.value, v);
    }
    input.addEventListener('keydown', function (e) { if (e.key === 'Enter') go(); });
    sel.addEventListener('change', go);
    view.appendChild(el('div', { class: 'toolbar search' }, [el('span', { class: 'grow' }, [input]), sel,
      el('button', { class: 'btn', type: 'button', text: '+ ' + t('mdt_reports_new'), on: { click: function () { reportEdit({}); } } })]));
    view.appendChild(pager('reports', { filter: filter, type: type, q: q }, reportRow, q || type ? t('mdt_reports_nomatch') : t('mdt_reports_empty'), k));
  }
  function linkList(items, label, onClick, right) {
    return list(items.map(function (x) { return row(label(x), '', right ? right(x) : null, onClick ? function () { onClick(x); } : null); }), t('mdt_none'));
  }
  function reportView(id) {
    var k = loading(); viewKey = 'report';
    call('reportGet', { id: id }).then(function (d) {
      if (!k()) return;
      if (d.err) return fail(d.err, function () { reportView(id); });
      var r = d.report || {}, rights = ME.rights || {}, n = num('R', r.id);
      clear();
      view.appendChild(backBtn(t('mdt_nav_reports'), function () { reports(); }));
      view.appendChild(el('div', { class: 'head' }, [
        el('span', { class: 'num', text: n }),
        el('h2', { text: r.title }),
        el('div', { class: 'pills' }, [reportStatusPill(r)]),
        el('p', { class: 'sub', text: t('mdt_report_by', r.author || t('mdt_none'), fmtDT(r.createdAt)) }),
      ]));
      if (r.archived) view.appendChild(el('p', { class: 'alert', text: t('mdt_report_archived_by', r.archivedBy || t('mdt_none'), r.archivedReason || t('mdt_none')) }));
      view.appendChild(el('div', { class: 'sp' }));
      view.appendChild(kv([
        [t('mdt_report_type'), r.type ? t('mdt_rtype_' + r.type) : ''],
        [t('mdt_report_facts_at'), fmtDT(r.factsAt)],
        [t('mdt_report_place'), r.place],
        r.callId ? [t('mdt_report_call'), el('button', { class: 'link', type: 'button', text: num('A', r.callId), on: { click: function () { callDetail(r.callId); } } })] : null,
      ]));
      view.appendChild(el('h3', { text: t('mdt_report_body') }));
      view.appendChild(el('p', { class: 'textcard', text: r.body || t('mdt_none') }));
      function people(x) { return x.name; }
      [['agents', null], ['civilians', citizen], ['suspects', citizen]].forEach(function (g) {
        var items = r[g[0]] || [];
        if (!items.length) return;
        view.appendChild(el('h3', { text: t('mdt_report_' + g[0]) }));
        view.appendChild(linkList(items, people, g[1] ? function (x) { if (x.ref) g[1](x.ref); } : null));
      });
      if ((r.evidence || []).length) {
        view.appendChild(el('h3', { text: t('mdt_report_evidence') }));
        view.appendChild(linkList(r.evidence, function (x) { return num('P', x.id) + ' · ' + x.title; }, function (x) { evidenceView(x.id); },
          function (x) { return x.status ? evStatusPill(x.status) : null; }));
      }
      var a = el('div', { class: 'actions' });
      if (r.editable && !r.archived) a.appendChild(el('button', { class: 'btn', type: 'button', text: t('mdt_report_edit'), on: { click: function () { reportEdit(r); } } }));
      if (!r.archived && (rights['reports.archive'] || (r.status === 'draft' && r.editable))) {
        a.appendChild(el('button', { class: 'btn danger', type: 'button', text: t('mdt_report_archive'), on: { click: function () {
          var s, input = el('input', { type: 'text', maxlength: '200', placeholder: t('mdt_archive_reason_ph'), 'aria-label': t('mdt_archive_reason_ph') });
          s = sheet(t('mdt_archive_title', n), [input, acts(t('mdt_archive_confirm'), function (btn) {
            var reason = input.value.trim();
            if (reason.length < 3) return toast(errText('champ_requis'));
            btn.disabled = true;
            call('reportArchive', { id: r.id, reason: reason }).then(function (res) {
              btn.disabled = false;
              if (res.err) return toast(errText(res.err));
              s.close(); toast(t('mdt_report_archived_ok')); reportView(r.id);
            });
          }, true, function () { return s; })]);
        } } }));
      }
      if (a.firstChild) view.appendChild(a);
      if ((r.history || []).length) {
        view.appendChild(el('details', { class: 'hist' }, [el('summary', { text: t('mdt_report_history') }),
          list(r.history.map(function (h) { return row(t('mdt_report_history_row', fmtDT(h.at), h.by || t('mdt_none'))); }), t('mdt_none'))]));
      }
    });
  }
  var LINK_KINDS = [['agents', 'agent', 'agent'], ['civilians', 'civilian', 'citizen'], ['suspects', 'suspect', 'citizen'], ['evidence', 'evidence', 'evidence']];
  function reportEdit(src) {
    var k = fresh(); clear(); viewKey = 'editor';
    var types = ME.reportTypes || [];
    var st = {
      id: src.id || null, status: src.status || 'draft', callId: src.callId || null,
      agents: (src.agents || []).slice(), civilians: (src.civilians || []).slice(), suspects: (src.suspects || []).slice(), evidence: (src.evidence || []).slice(),
    };
    var maxLinks = Number(ME.maxLinks) || 30;
    function total() { return st.agents.length + st.civilians.length + st.suspects.length + st.evidence.length; }
    view.appendChild(backBtn(st.id ? num('R', st.id) : t('mdt_nav_reports'), function () { if (st.id) reportView(st.id); else reports(); }));
    view.appendChild(el('h2', { text: st.id ? num('R', st.id) : t('mdt_reports_new') }));

    var title = el('input', { type: 'text', maxlength: '80', value: src.title || '', 'aria-label': t('mdt_report_title') });
    var type = el('select', { 'aria-label': t('mdt_report_type') }, types.map(function (ty) { return el('option', { value: ty, text: t('mdt_rtype_' + ty) }); }));
    if (src.type && types.indexOf(src.type) >= 0) type.value = src.type;
    var facts = el('input', { type: 'datetime-local', value: src.factsAt || nowLocal(), 'aria-label': t('mdt_report_facts_at') });
    var place = el('input', { type: 'text', maxlength: '100', value: src.place || '', 'aria-label': t('mdt_report_place') });
    view.appendChild(el('div', { class: 'fields' }, [
      field(t('mdt_report_title'), title), field(t('mdt_report_type'), type),
      field(t('mdt_report_facts_at'), facts), field(t('mdt_report_place'), place)]));

    var body = el('textarea', { rows: '12', maxlength: String(ME.reportMax || 3500), placeholder: t('mdt_report_body_ph'), 'aria-label': t('mdt_report_body') });
    body.value = src.body || '';
    var counter = el('p', { class: 'counter' });
    function count() { counter.textContent = body.value.length + ' / 8000'; }
    body.addEventListener('input', count); count();
    view.appendChild(el('h3', { text: t('mdt_report_body') }));
    view.appendChild(body);
    view.appendChild(counter);

    LINK_KINDS.forEach(function (g) {
      var key = g[0], box = el('div', { class: 'list' });
      function render() {
        box.textContent = '';
        st[key].forEach(function (x, i) {
          var label = key === 'evidence' ? num('P', x.id) + ' · ' + x.title : x.name;
          box.appendChild(row(label, '', el('button', { class: 'del', type: 'button', text: t('mdt_report_remove_link'), on: { click: function () { st[key].splice(i, 1); render(); } } })));
        });
        box.appendChild(el('button', { class: 'addrow', type: 'button', text: t('mdt_report_add_' + g[1]), on: { click: function () {
          if (total() >= maxLinks) return toast(t('mdt_report_max_links', maxLinks));
          pick(g[2], t('mdt_report_add_' + g[1]), function (x, label) {
            var dup = st[key].some(function (y) { return key === 'evidence' ? y.id === x.id : y.ref === x.ref; });
            if (dup) return;
            st[key].push(key === 'evidence' ? { id: x.id, title: x.title } : { ref: x.ref, name: label });
            render();
          });
        } } }));
      }
      view.appendChild(el('h3', { text: t('mdt_report_' + key) }));
      view.appendChild(box);
      render();
    });
    if (st.callId) {
      view.appendChild(el('h3', { text: t('mdt_report_call') }));
      view.appendChild(list([row(num('A', st.callId))], ''));
    }

    function save(publish, btn) {
      var d = {
        title: title.value.trim(), type: type.value, factsAt: facts.value, place: place.value.trim(), body: body.value.trim(), publish: publish,
        agents: st.agents.map(function (x) { return x.ref; }), civilians: st.civilians.map(function (x) { return x.ref; }),
        suspects: st.suspects.map(function (x) { return x.ref; }), evidence: st.evidence.map(function (x) { return x.id; }),
      };
      if (st.id) d.id = st.id;
      if (st.callId) d.callId = st.callId;
      if (!d.title || (publish && !d.body)) return toast(errText('champ_requis'));
      if (bytes(d) > MAX_DATA) return toast(errText('trop_long'));
      btn.disabled = true;
      call('reportSave', d).then(function (r) {
        btn.disabled = false;
        if (!k()) return;
        if (r.err) return toast(errText(r.err));
        var id = r.id || st.id;
        toast(publish ? t('mdt_report_published', num('R', id)) : t('mdt_report_saved'));
        reportView(id);
      });
    }
    var bar = el('div', { class: 'bar' }, [el('button', { class: 'btn ghost', type: 'button', text: t('mdt_cancel'), on: { click: function () { if (st.id) reportView(st.id); else reports(); } } }), el('span', { class: 'grow' })]);
    if (st.status === 'published') {
      bar.appendChild(el('button', { class: 'btn', type: 'button', text: has('mdt_report_save') ? t('mdt_report_save') : t('mdt_report_publish'), on: { click: function (e) { save(true, e.currentTarget); } } }));
    } else {
      bar.appendChild(el('button', { class: 'btn ghost', type: 'button', text: t('mdt_report_save_draft'), on: { click: function (e) { save(false, e.currentTarget); } } }));
      bar.appendChild(el('button', { class: 'btn', type: 'button', text: t('mdt_report_publish'), on: { click: function (e) { save(true, e.currentTarget); } } }));
    }
    view.appendChild(bar);
    title.focus();
  }

  // ---------------------------------------------------------------- Preuves
  function evStatusPill(st) { return pill(t('mdt_ev_status_' + st), st === 'stored' ? 'ok' : st === 'destroyed' ? 'bad' : ''); }
  function thumb(url, type, big) {
    var box = el(big ? 'button' : 'span', { class: 'thumb', type: big ? 'button' : false });
    function icon() { box.textContent = ''; box.appendChild(svgIcon(EV_ICONS[type] || EV_ICONS.other)); }
    if (typeof url === 'string' && url.indexOf('https://') === 0) {
      var img = el('img', { alt: '', referrerpolicy: 'no-referrer', loading: 'lazy' });
      img.addEventListener('error', icon);
      img.src = url;
      box.appendChild(img);
      if (big) box.addEventListener('click', function () { lightbox(url); });
    } else icon();
    return box;
  }
  function evRow(x) {
    var n = row(num('P', x.id) + ' · ' + x.title, [t('mdt_ev_type_' + x.type), x.holder, x.date].filter(Boolean).join(' · '),
      evStatusPill(x.status), function () { evidenceView(x.id); }, thumb(x.image || x.thumb, x.type));
    return n;
  }
  function evidence(opts) {
    opts = opts || {};
    var k = fresh(); clear(); viewKey = 'evidence';
    if (opts.back) view.appendChild(backBtn(opts.backLabel, opts.back));
    view.appendChild(el('h2', { text: opts.label || t('mdt_nav_evidence') }));
    var input = el('input', { type: 'text', maxlength: '40', value: opts.q || '', placeholder: t('mdt_ev_search_ph'), 'aria-label': t('mdt_ev_search_ph') });
    function go() {
      var q = input.value.trim();
      if (q && q.length < 2) return toast(t('mdt_cit_short'));
      evidence({ q: q, reportId: opts.reportId, ref: opts.ref, label: opts.label, back: opts.back, backLabel: opts.backLabel });
    }
    input.addEventListener('keydown', function (e) { if (e.key === 'Enter') go(); });
    view.appendChild(el('div', { class: 'toolbar search' }, [el('span', { class: 'grow' }, [input]),
      el('button', { class: 'btn', type: 'button', text: '+ ' + t('mdt_ev_new'), on: { click: function () { evidenceCreate({ reportId: opts.reportId, ref: opts.ref }); } } })]));
    view.appendChild(pager('evidence', { q: opts.q, reportId: opts.reportId, ref: opts.ref }, evRow, opts.q ? t('mdt_pick_empty') : t('mdt_ev_empty'), k));
  }
  function hostOk(url) {
    var domains = ME.imageDomains || [];
    if (url.length > 300 || !/^https:\/\/[^\s"'<>\\]+$/.test(url)) return false;
    var host = url.slice(8).split(/[/?#]/)[0].toLowerCase();
    if (!host || host.indexOf('@') >= 0 || host.indexOf(':') >= 0) return false;
    return domains.some(function (d) { d = String(d).toLowerCase(); return host === d || host.slice(-(d.length + 1)) === '.' + d; });
  }
  function evidenceCreate(pre) {
    pre = pre || {};
    var type = 'photo', images = [], link = { reportId: pre.reportId || null, reportLabel: pre.reportId ? num('R', pre.reportId) : '', ref: pre.ref || null, refLabel: pre.refLabel || '' }, s;
    var maxImg = Number(ME.maxImages) || 5;
    var title = el('input', { type: 'text', maxlength: '80', 'aria-label': t('mdt_ev_title') });
    var desc = el('textarea', { rows: '4', maxlength: '1000', 'aria-label': t('mdt_ev_description') });
    var place = el('input', { type: 'text', maxlength: '100', 'aria-label': t('mdt_ev_place') });
    var url = el('input', { type: 'text', maxlength: '300', placeholder: t('mdt_ev_image_ph'), 'aria-label': t('mdt_ev_image_ph'), dir: 'ltr' });
    var thumbs = el('div', { class: 'thumbs' });
    function renderThumbs() {
      thumbs.textContent = '';
      images.forEach(function (u, i) {
        thumbs.appendChild(el('span', { class: 't' }, [thumb(u, 'photo'), el('button', { class: 'x', type: 'button', text: '×', 'aria-label': t('mdt_report_remove_link'), on: { click: function () { images.splice(i, 1); renderThumbs(); } } })]));
      });
    }
    function addImg() {
      var u = url.value.trim();
      if (!u) return;
      if (images.length >= maxImg) return toast(t('mdt_ev_max_images', maxImg));
      if (!hostOk(u)) return toast(errText('image'));
      if (images.indexOf(u) < 0) images.push(u);
      url.value = ''; renderThumbs();
    }
    url.addEventListener('keydown', function (e) { if (e.key === 'Enter') addImg(); });
    var links = el('div', { class: 'list' });
    function renderLinks() {
      links.textContent = '';
      [['report', 'reportId', 'reportLabel', 'mdt_ev_report', 'mdt_ev_link_report'], ['citizen', 'ref', 'refLabel', 'mdt_ev_citizen', 'mdt_ev_link_citizen']].forEach(function (g) {
        if (link[g[1]]) {
          links.appendChild(row(link[g[2]], t(g[3]), el('button', { class: 'del', type: 'button', text: t('mdt_report_remove_link'), on: { click: function () { link[g[1]] = null; renderLinks(); } } })));
        } else {
          links.appendChild(el('button', { class: 'addrow', type: 'button', text: t(g[4]), on: { click: function () {
            pick(g[0], t(g[4]), function (x, label) { link[g[1]] = g[0] === 'report' ? x.id : x.ref; link[g[2]] = label; renderLinks(); });
          } } }));
        }
      });
    }
    renderLinks();
    s = sheet(t('mdt_ev_new'), [
      seg(['photo', 'object', 'document', 'other'].map(function (v) { return { v: v, label: t('mdt_ev_type_' + v) }; }), type, function (v) { type = v; }),
      el('h3', { text: t('mdt_ev_title') }), title,
      el('h3', { text: t('mdt_ev_description') }), desc,
      el('h3', { text: t('mdt_ev_images') }),
      el('div', { class: 'stack' }, [el('div', { class: 'toolbar' }, [el('span', { class: 'grow' }, [url]), el('button', { class: 'btn ghost', type: 'button', text: t('mdt_ev_image_add'), on: { click: addImg } })]), thumbs]),
      el('p', { class: 'foot', text: t('mdt_ev_image_hint', (ME.imageDomains || []).join(', ')) }),
      el('h3', { text: t('mdt_ev_place') }), place,
      el('h3', { text: t('mdt_ev_reports') }), links,
      acts(t('mdt_ev_new'), function (btn) {
        var d = { type: type, title: title.value.trim(), description: desc.value.trim(), images: images.slice(), place: place.value.trim() };
        if (link.reportId) d.reportId = link.reportId;
        if (link.ref) d.ref = link.ref;
        if (!d.title) return toast(errText('champ_requis'));
        if (type === 'photo' && !images.length) return toast(t('mdt_ev_need_image'));
        if (bytes(d) > MAX_DATA) return toast(errText('trop_long'));
        btn.disabled = true;
        call('evidenceCreate', d).then(function (r) {
          btn.disabled = false;
          if (r.err) return toast(errText(r.err));
          s.close(); toast(t('mdt_ev_created', num('P', r.id)));
          if (r.id) evidenceView(r.id); else evidence();
        });
      }, false, function () { return s; }),
    ]);
  }
  function evidenceView(id) {
    var k = loading(); viewKey = 'evidence:item';
    call('evidenceGet', { id: id }).then(function (d) {
      if (!k()) return;
      if (d.err) return fail(d.err, function () { evidenceView(id); });
      var x = d.item || {}, n = num('P', x.id);
      clear();
      view.appendChild(backBtn(t('mdt_nav_evidence'), function () { evidence(); }));
      view.appendChild(el('div', { class: 'head' }, [
        el('span', { class: 'num', text: n }),
        el('h2', { text: x.title }),
        el('div', { class: 'pills' }, [evStatusPill(x.status), x.archived ? pill(t('mdt_rstatus_archived'), 'bad') : null]),
      ]));
      if ((x.images || []).length) view.appendChild(el('div', { class: 'gallery' }, x.images.map(function (u) { return thumb(u, x.type, true); })));
      view.appendChild(el('div', { class: 'sp' }));
      view.appendChild(kv([
        [t('mdt_report_type'), t('mdt_ev_type_' + x.type)],
        [t('mdt_ev_holder'), x.holder],
        [t('mdt_ev_created_by'), [x.createdBy, x.date].filter(Boolean).join(' · ')],
        [t('mdt_ev_place'), x.place],
        [t('mdt_ev_citizen'), x.citizen ? el('button', { class: 'link', type: 'button', text: x.citizen.name, on: { click: function () { citizen(x.citizen.ref); } } }) : ''],
      ]));
      if (x.description) {
        view.appendChild(el('h3', { text: t('mdt_ev_description') }));
        view.appendChild(el('p', { class: 'textcard', text: x.description }));
      }
      view.appendChild(el('h3', { text: t('mdt_ev_reports') }));
      view.appendChild(linkList(x.reports || [], function (r) { return num('R', r.id) + ' · ' + r.title; }, function (r) { reportView(r.id); }));

      function done(key, arg) {
        return function (r) {
          if (r.err) { toast(errText(r.err)); return false; }
          toast(t(key, arg)); evidenceView(x.id); return true;
        };
      }
      var a = el('div', { class: 'actions' });
      if (!x.archived) {
        a.appendChild(el('button', { class: 'btn ghost', type: 'button', text: t('mdt_ev_link_report'), on: { click: function () {
          pick('report', t('mdt_ev_link_report'), function (r) { call('evidenceLink', { id: x.id, reportId: r.id }).then(done('mdt_ev_linked')); });
        } } }));
        a.appendChild(el('button', { class: 'btn ghost', type: 'button', text: t('mdt_ev_link_citizen'), on: { click: function () {
          pick('citizen', t('mdt_ev_link_citizen'), function (c) { call('evidenceLink', { id: x.id, ref: c.ref }).then(done('mdt_ev_linked')); });
        } } }));
        if (x.isHolder || x.canManage) {
          a.appendChild(el('button', { class: 'btn ghost', type: 'button', text: t('mdt_ev_transfer'), on: { click: function () {
            pick('unit', t('mdt_ev_transfer'), function (u, label) { call('evidenceTransfer', { id: x.id, agentRef: u.ref }).then(done('mdt_ev_transferred', label)); });
          } } }));
        }
        if (x.canManage && x.status === 'stored') {
          [['released', 'mdt_ev_release', 'mdt_ev_released'], ['destroyed', 'mdt_ev_destroy', 'mdt_ev_destroyed']].forEach(function (g) {
            a.appendChild(el('button', { class: 'btn danger', type: 'button', text: t(g[1]), on: { click: function () {
              reasonSheet(t(g[1]) + ' · ' + n, t(g[1]), function (reason) { return call('evidenceStatus', { id: x.id, status: g[0], reason: reason }).then(done(g[2])); });
            } } }));
          });
        }
        if (x.canManage) {
          a.appendChild(el('button', { class: 'btn danger', type: 'button', text: t('mdt_ev_archive'), on: { click: function () {
            reasonSheet(t('mdt_archive_title', n), t('mdt_archive_confirm'), function (reason) { return call('evidenceArchive', { id: x.id, reason: reason }).then(done('mdt_ev_archived')); });
          } } }));
        }
      }
      if (a.firstChild) view.appendChild(a);
      view.appendChild(el('h3', { text: t('mdt_ev_chain') }));
      view.appendChild(list((d.log || []).map(function (l) {
        return row(t('mdt_evlog_' + l.action), [l.date, l.actor, l.detail].filter(Boolean).join(' · '));
      }), t('mdt_none')));
    });
  }

  // ---------------------------------------------------------------- Caméras
  function cameras() {
    var k = loading(); viewKey = 'cameras';
    if (!(ME.rights || {}).cameras) {
      clear(); view.appendChild(el('div', { class: 'dutycard' }, [el('p', { text: t('mdt_need_grade') })]));
      return;
    }
    call('cameras').then(function (d) {
      if (!k()) return;
      if (d.err) return fail(d.err, cameras);
      clear();
      view.appendChild(el('h2', { text: t('mdt_nav_cameras') }));
      var order = [], groups = {};
      (d.list || []).forEach(function (c) {
        var g = c.group || '';
        if (!groups[g]) { groups[g] = []; order.push(g); }
        groups[g].push(c);
      });
      if (!order.length) return view.appendChild(list([], t('mdt_cam_empty')));
      order.forEach(function (g) {
        if (g) view.appendChild(el('h3', { text: g }));
        view.appendChild(list(groups[g].map(function (c) {
          var b = el('button', { class: 'btn sm', type: 'button', text: t('mdt_cam_view'), disabled: !c.online });
          b.addEventListener('click', function () {
            b.disabled = true;
            call('cameraOpen', { id: c.id }).then(function (r) {
              setTimeout(function () { b.disabled = false; }, 2000);
              if (r.err) toast(errText(r.err));
            });
          });
          return row(c.label, '', el('span', { class: 'rt' }, [pill(t(c.online ? 'mdt_cam_online' : 'mdt_cam_offline'), c.online ? 'ok' : ''), b]));
        }), ''));
      });
    });
  }

  // ---------------------------------------------------------------- Mandats
  function warrants() {
    var k = loading(); viewKey = 'warrants';
    call('warrants').then(function (d) {
      if (!k()) return;
      if (d.err) return fail(d.err, warrants);
      clear();
      view.appendChild(el('h2', { text: t('mdt_warrants_title') }));
      view.appendChild(list((d.list || []).map(function (w) {
        return row(w.name, w.reason + ' · ' + w.date + ' · ' + t('mdt_warrants_by', w.officer || ''), pill(t('mdt_warrants_wanted'), 'bad'), function () { citizen(w.ref); });
      }), t('mdt_warrants_empty')));
      view.appendChild(el('p', { class: 'foot', text: t('mdt_warrants_hint') }));
    });
  }

  // ---------------------------------------------------------------- Citoyens
  function citizens() {
    fresh(); clear(); viewKey = 'citizens';
    view.appendChild(el('h2', { text: t('mdt_cit_title') }));
    var input = el('input', { type: 'text', placeholder: t('mdt_cit_ph'), 'aria-label': t('mdt_cit_ph') });
    var res = el('div');
    function go() {
      var q = input.value.trim();
      if (q.length < 2) { toast(t('mdt_cit_short')); return; }
      call('search', { q: q }).then(function (d) {
        while (res.firstChild) res.removeChild(res.firstChild);
        if (d.err) return res.appendChild(el('p', { class: 'empty', text: errText(d.err) }));
        res.appendChild(list((d.list || []).map(function (c) { return row(c.name, c.dob ? t('mdt_cit_born', c.dob) : '', null, function () { citizen(c.ref); }); }), t('mdt_cit_none', q)));
      });
    }
    input.addEventListener('keydown', function (e) { if (e.key === 'Enter') go(); });
    view.appendChild(el('div', { class: 'search' }, [input, el('button', { class: 'btn', type: 'button', text: t('mdt_cit_search'), on: { click: go } })]));
    view.appendChild(res);
    input.focus();
  }

  function citizen(ref) {
    var k = loading(); viewKey = 'citizen';
    Promise.all([call('citizen', { ref: ref }), penal ? Promise.resolve(penal) : call('penal')]).then(function (r) {
      if (!k()) return;
      var d = r[0];
      if (!r[1].err) penal = r[1];
      var pen = penal || { list: [] };
      if (d.err) return fail(d.err, function () { citizen(ref); });
      clear();
      view.appendChild(backBtn(t('mdt_cit_back'), function () { setTab('citizens'); }));
      view.appendChild(el('div', { class: 'head' }, [el('span', { class: 'avatar', text: initials(d.name) }), el('h2', { text: d.name })]));
      view.appendChild(el('h3', { text: t('mdt_cit_identity') }));
      view.appendChild(kv([
        [t('mdt_cit_dob'), d.dob],
        [t('mdt_cit_sex'), d.sex === 'f' ? t('mdt_cit_female') : d.sex === 'm' ? t('mdt_cit_male') : ''],
        [t('mdt_cit_height'), d.height ? t('mdt_cit_cm', d.height) : ''],
        [t('mdt_cit_vehicles'), (d.vehicles || []).join(', ')],
      ]));
      if (d.jail) view.appendChild(el('p', { class: 'alert', text: t('mdt_cit_jail', d.jail.minutes, d.jail.reason || '') }));
      (d.warrants || []).forEach(function (w) {
        view.appendChild(el('div', { class: 'alert', style: 'display:flex;justify-content:space-between;align-items:center;gap:12px' }, [
          el('span', { text: t('mdt_cit_warrant', w.reason, w.date) }),
          el('button', { class: 'btn', type: 'button', text: t('mdt_cit_warrant_close'), on: { click: function () {
            call('closeWarrant', { id: w.id }).then(function (res) { if (res.err) return toast(errText(res.err)); toast(t('mdt_cit_warrant_closed')); citizen(ref); });
          } } }),
        ]));
      });

      view.appendChild(el('h3', { text: t('mdt_rec_title') }));
      view.appendChild(list((d.records || []).map(function (c) {
        return row((c.offenses || []).join(', '), c.date + ' · ' + t('mdt_warrants_by', c.officer || '') + (c.note ? ' · ' + c.note : ''), c.sentence ? pill(t('mdt_rec_min', c.sentence), 'bad') : pill(t('mdt_rec_nosentence')));
      }), t('mdt_rec_empty')));

      // Rapports liés (v2) + nouveau rapport avec ce citoyen comme suspect.
      view.appendChild(el('h3', { text: t('mdt_nav_reports') }));
      var rl = list((d.reports || []).map(function (x) {
        return row(num('R', x.id) + ' · ' + x.title, [t(x.kind === 'suspect' ? 'mdt_report_suspects' : 'mdt_report_civilians'), x.date].filter(Boolean).join(' · '), null, function () { reportView(x.id); });
      }), t('mdt_reports_empty'));
      rl.appendChild(el('button', { class: 'addrow', type: 'button', text: t('mdt_reports_new'), on: { click: function () { reportEdit({ suspects: [{ ref: ref, name: d.name }] }); } } }));
      view.appendChild(rl);
      if ((d.evidence || []).length) {
        view.appendChild(el('h3', { text: t('mdt_nav_evidence') }));
        var el2 = linkList(d.evidence, function (x) { return num('P', x.id) + ' · ' + x.title; }, function (x) { evidenceView(x.id); });
        el2.appendChild(el('button', { class: 'addrow', type: 'button', text: t('mdt_more'), on: { click: function () {
          evidence({ ref: ref, label: t('mdt_nav_evidence') + ' · ' + d.name, back: function () { citizen(ref); }, backLabel: d.name });
        } } }));
        view.appendChild(el2);
      }

      // Ajout au casier
      var picked = {};
      var checks = el('div', { class: 'checks' }, (pen.list || []).map(function (f) {
        var c = el('input', { type: 'checkbox' });
        c.addEventListener('change', function () { if (c.checked) picked[f.id] = true; else delete picked[f.id]; });
        return el('label', {}, [c, f.label]);
      }));
      var sentence = el('input', { type: 'number', min: '0', max: String(pen.maxSentence || 120), value: '0', 'aria-label': t('mdt_rec_sentence_aria'), style: 'width:140px' });
      var note = el('input', { type: 'text', placeholder: t('mdt_rec_note_ph'), maxlength: '500', 'aria-label': t('mdt_rec_note_ph') });
      var add = el('button', { class: 'btn', type: 'button', text: t('mdt_rec_add') });
      add.addEventListener('click', function () {
        var ids = Object.keys(picked);
        if (!ids.length) { toast(t('mdt_rec_pick')); return; }
        add.disabled = true;
        call('addRecord', { ref: ref, ids: ids, sentence: Number(sentence.value) || 0, note: note.value }).then(function (res) {
          add.disabled = false;
          if (res.err) return toast(errText(res.err));
          toast(t('mdt_rec_added')); citizen(ref);
        });
      });
      view.appendChild(el('h3', { text: t('mdt_rec_add') }));
      view.appendChild(el('div', { class: 'form' }, [checks, el('div', { class: 'formrow' }, [el('span', { text: t('mdt_rec_sentence') }), sentence, note, add])]));
      view.appendChild(el('p', { class: 'foot', text: t('mdt_rec_max', pen.maxSentence || 120) }));

      view.appendChild(el('h3', { text: t('mdt_fines_title') }));
      view.appendChild(list((d.fines || []).map(function (f) {
        return row(money(f.amount), (f.offenses || []).join(', ') + ' · ' + f.date, pill(t(f.paid ? 'mdt_fines_paid' : 'mdt_fines_unpaid'), f.paid ? 'ok' : 'bad'));
      }), t('mdt_fines_empty')));

      view.appendChild(el('h3', { text: t('mdt_war_add') }));
      var wr = el('input', { type: 'text', placeholder: t('mdt_war_reason_ph'), maxlength: '300', 'aria-label': t('mdt_war_reason_ph') });
      var wb = el('button', { class: 'btn', type: 'button', text: t('mdt_war_issue') });
      wb.addEventListener('click', function () {
        if (!wr.value.trim()) { toast(t('mdt_war_need_reason')); return; }
        wb.disabled = true;
        call('addWarrant', { ref: ref, reason: wr.value }).then(function (res) {
          wb.disabled = false;
          if (res.err) return toast(errText(res.err));
          toast(t('mdt_war_issued')); citizen(ref);
        });
      });
      view.appendChild(el('div', { class: 'formrow' }, [wr, wb]));

      view.appendChild(el('h3', { text: t('mdt_notes_title') }));
      view.appendChild(list((d.notes || []).map(function (n) { return row(n.text, n.date + ' · ' + t('mdt_warrants_by', n.officer || '')); }), t('mdt_notes_empty')));
      var ntext = el('input', { type: 'text', placeholder: t('mdt_notes_ph'), maxlength: '500', 'aria-label': t('mdt_notes_ph') });
      var nbtn = el('button', { class: 'btn', type: 'button', text: t('mdt_notes_add') });
      nbtn.addEventListener('click', function () {
        if (!ntext.value.trim()) return;
        nbtn.disabled = true;
        call('addNote', { ref: ref, text: ntext.value }).then(function (res) {
          nbtn.disabled = false;
          if (res.err) return toast(errText(res.err));
          toast(t('mdt_notes_added')); citizen(ref);
        });
      });
      view.appendChild(el('div', { class: 'search', style: 'margin-top:10px' }, [ntext, nbtn]));
    });
  }

  // ---------------------------------------------------------------- Véhicules
  function vehicles() {
    fresh(); clear(); viewKey = 'vehicles';
    view.appendChild(el('h2', { text: t('mdt_veh_title') }));
    var input = el('input', { type: 'text', placeholder: t('mdt_veh_ph'), 'aria-label': t('mdt_veh_ph') });
    var res = el('div');
    function go() {
      var q = input.value.trim();
      if (q.length < 2) { toast(t('mdt_cit_short')); return; }
      call('vehicle', { plate: q }).then(function (d) {
        while (res.firstChild) res.removeChild(res.firstChild);
        if (d.err) return res.appendChild(el('p', { class: 'empty', text: errText(d.err) }));
        res.appendChild(list((d.list || []).map(function (v) {
          return row(v.plate, v.owner ? t('mdt_veh_owner', v.owner) : t('mdt_veh_owner_unknown'), null, v.ref ? function () { citizen(v.ref); } : null);
        }), t('mdt_veh_empty')));
      });
    }
    input.addEventListener('keydown', function (e) { if (e.key === 'Enter') go(); });
    view.appendChild(el('div', { class: 'search' }, [input, el('button', { class: 'btn', type: 'button', text: t('mdt_cit_search'), on: { click: go } })]));
    view.appendChild(res);
    input.focus();
  }

  // ---------------------------------------------------------------- Amendes
  function fines(unpaid) {
    var k = loading(); viewKey = 'fines';
    call('fines', { unpaid: !!unpaid }).then(function (d) {
      if (!k()) return;
      if (d.err) return fail(d.err, function () { fines(unpaid); });
      clear();
      view.appendChild(el('h2', { text: t('mdt_fines_title') }));
      view.appendChild(el('div', { class: 'center' }, [seg([{ v: false, label: t('mdt_fines_all') }, { v: true, label: t('mdt_fines_only_unpaid') }], !!unpaid, fines)]));
      view.appendChild(list((d.list || []).map(function (f) {
        return row(f.name + ' · ' + money(f.amount), (f.offenses || []).join(', ') + ' · ' + f.date + ' · ' + t('mdt_warrants_by', f.officer || ''),
          pill(t(f.paid ? 'mdt_fines_paid' : 'mdt_fines_unpaid'), f.paid ? 'ok' : 'bad'), function () { citizen(f.ref); });
      }), t('mdt_fines_empty')));
    });
  }

  // ---------------------------------------------------------------- Code pénal
  function penalView() {
    var k = loading(); viewKey = 'penal';
    (penal ? Promise.resolve(penal) : call('penal')).then(function (d) {
      if (!k()) return;
      if (d.err) return fail(d.err, penalView);
      penal = d;
      clear();
      view.appendChild(el('h2', { text: t('mdt_penal_title') }));
      var cards = (d.list || []).map(function (f) {
        var sev = f.amount < 500 ? 1 : f.amount < 2000 ? 2 : 3;
        return el('div', { class: 'card sev' + sev }, [
          el('div', { class: 'l' }, [el('b', { text: f.label }), el('span', { text: t('mdt_penal_sev' + sev) })]),
          el('div', { class: 'a', text: money(f.amount) }),
        ]);
      });
      view.appendChild(cards.length ? el('div', { class: 'cards' }, cards) : el('p', { class: 'empty', text: t('mdt_penal_empty') }));
      view.appendChild(el('p', { class: 'foot', text: t('mdt_penal_max', d.maxSentence || 120) }));
    });
  }

  // ---------------------------------------------------------------- navigation
  var TABS = {
    home: home,
    dispatch: gate(function () { dispatch('open'); }),
    citizens: citizens,
    vehicles: vehicles,
    reports: gate(function () { reports(); }),
    evidence: gate(function () { evidence(); }),
    warrants: warrants,
    fines: function () { fines(false); },
    penal: penalView,
    cameras: gate(cameras),
    units: unitsView,
  };
  function setTab(name) {
    if (!TABS[name]) name = 'home';
    tab = name;
    closeSheets(); menuOpen(false);
    document.querySelectorAll('nav button').forEach(function (b) { b.classList.toggle('on', b.dataset.tab === name); });
    view.scrollTop = 0;
    TABS[name]();
  }
  document.querySelectorAll('nav button').forEach(function (b) { b.addEventListener('click', function () { setTab(b.dataset.tab); }); });
})();
