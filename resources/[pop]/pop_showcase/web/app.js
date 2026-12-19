/* pop_showcase : hub F1 et pilotage des écrans présentés. Vanilla JS, aucune dépendance. */
(function () {
  'use strict';

  var IN_GAME = typeof GetParentResourceName === 'function';
  var RES = IN_GAME ? GetParentResourceName() : 'pop_showcase';
  var $ = function (id) { return document.getElementById(id); };

  var entries = window.SHOWCASE.entries;
  var state = {
    group: 'prod',
    index: 0,
    lang: 'fr',
    current: null,
    interactive: false,
    resources: {},
    female: false
  };

  /* ---------------- Échanges avec le Lua ---------------- */

  function post(name, data) {
    return fetch('https://' + RES + '/' + name, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json; charset=UTF-8' },
      body: JSON.stringify(data || {})
    }).then(function (r) { return r.json(); }).catch(function () { return null; });
  }

  // Hors jeu (aperçu navigateur) : lecture simple des fichiers Lua de langue, pour tester la vitrine.
  function parseLuaLocale(text) {
    var out = {};
    var re = /(?:^|[\s,{])([A-Za-z_]\w*)\s*=\s*(?:'((?:[^'\\]|\\.)*)'|"((?:[^"\\]|\\.)*)"|(true|false))/g;
    var m;
    while ((m = re.exec(text))) {
      if (m[4]) out[m[1]] = m[4] === 'true';
      else out[m[1]] = (m[2] !== undefined ? m[2] : m[3]).replace(/\\'/g, "'").replace(/\\"/g, '"');
    }
    return out;
  }

  function getLocale(resource, lang) {
    if (IN_GAME) {
      return post('locale', { resource: resource, lang: lang }).then(function (r) { return r && r.ok ? r.locale : null; });
    }
    var base = '../../' + resource + '/locales/';
    return Promise.all([
      fetch(base + 'en.lua').then(function (r) { return r.text(); }).catch(function () { return ''; }),
      lang === 'en' ? Promise.resolve('') : fetch(base + lang + '.lua').then(function (r) { return r.text(); }).catch(function () { return ''; })
    ]).then(function (t) {
      var table = parseLuaLocale(t[0]);
      var extra = parseLuaLocale(t[1]);
      Object.keys(extra).forEach(function (k) { table[k] = extra[k]; });
      return table;
    });
  }

  function frameUrl(entry) {
    if (entry.group === 'concept') return entry.path;
    // En jeu : la NUI d'une autre ressource se charge par son adresse cfx-nui.
    return IN_GAME ? 'https://cfx-nui-' + entry.resource + '/' + entry.path : '../../' + entry.resource + '/' + entry.path;
  }

  /* ---------------- Hub ---------------- */

  function visible() {
    return entries.filter(function (e) { return e.group === state.group; });
  }

  function isAvailable(entry) {
    if (entry.group === 'concept' || !IN_GAME) return true;
    return state.resources[entry.resource] !== false;
  }

  function pad(n) { return (n < 10 ? '0' : '') + n; }

  function renderList() {
    var list = $('list');
    list.innerHTML = '';
    visible().forEach(function (e, i) {
      var li = document.createElement('li');
      li.className = 'row' + (i === state.index ? ' is-active' : '') + (isAvailable(e) ? '' : ' is-off');
      li.innerHTML = '<span class="idx">' + pad(i + 1) + '</span>' +
        '<span><span class="name"></span><span class="job"></span></span><span class="da"></span>';
      li.querySelector('.name').textContent = e.title;
      li.querySelector('.job').textContent = e.job;
      li.querySelector('.da').textContent = e.da;
      li.addEventListener('mouseenter', function () { select(i); });
      li.addEventListener('click', function () { select(i); show(); });
      list.appendChild(li);
    });
    $('countProd').textContent = entries.filter(function (e) { return e.group === 'prod'; }).length;
    $('countConcept').textContent = entries.filter(function (e) { return e.group === 'concept'; }).length;
    document.querySelectorAll('.tab').forEach(function (t) {
      t.classList.toggle('is-active', t.dataset.group === state.group);
    });
    renderPreview();
  }

  function renderPreview() {
    var e = visible()[state.index];
    if (!e) return;
    $('pvThumb').src = 'thumbs/' + e.id + '.jpg';
    $('pvThumb').alt = e.title;
    $('pvJob').textContent = e.job;
    $('pvDa').textContent = e.da;
    $('pvTitle').textContent = e.title;
    $('pvDesc').textContent = e.desc;
    var tags = $('pvTags');
    tags.innerHTML = '';
    (e.tags || []).forEach(function (t) {
      var li = document.createElement('li');
      li.textContent = t;
      tags.appendChild(li);
    });
    var ok = isAvailable(e);
    $('pvOpen').disabled = !ok;
    $('pvMissing').hidden = ok;
    // Relance l'animation d'apparition de la carte.
    var card = document.querySelector('.preview-card');
    card.style.animation = 'none';
    void card.offsetWidth;
    card.style.animation = '';
  }

  function select(i) {
    var n = visible().length;
    state.index = (i + n) % n;
    document.querySelectorAll('.row').forEach(function (r, k) { r.classList.toggle('is-active', k === state.index); });
    var active = document.querySelectorAll('.row')[state.index];
    if (active) active.scrollIntoView({ block: 'nearest' });
    renderPreview();
  }

  function setGroup(g) {
    state.group = g;
    state.index = 0;
    renderList();
  }

  /* ---------------- Écran présenté ---------------- */

  function sendToFrame(msg) {
    var w = $('frame').contentWindow;
    if (w) w.postMessage(msg, '*');
  }

  function playDemo() {
    var e = state.current;
    if (!e) return;
    if (e.group === 'concept') {
      sendToFrame({ action: 'showcase:lang', lang: state.lang });
      sendToFrame({ action: 'showcase:gender', female: state.female });
      if (IN_GAME && window.SHOWCASE.pedcam[e.id]) sendToFrame({ action: 'showcase:pedcam', on: true });
      return;
    }
    getLocale(e.resource, state.lang).then(function (locale) {
      if (locale) {
        sendToFrame({ action: 'pop:locale', locale: locale });
        sendToFrame({ action: 'locale', data: locale });
      }
      var delay = 120;
      (e.messages || []).forEach(function (m) {
        var msg = JSON.parse(JSON.stringify(m));
        if (e.localeMode === 'shop') msg.locale = state.lang;
        setTimeout(function () { sendToFrame(msg); }, delay);
        delay += 450;
      });
    });
  }

  function loadFrame() {
    var frame = $('frame');
    frame.onload = function () { setTimeout(playDemo, 250); };
    frame.src = frameUrl(state.current);
  }

  function setInteractive(on) {
    state.interactive = !!on;
    $('stage').classList.toggle('is-interactive', state.interactive);
    $('dkInteract').classList.toggle('is-active', state.interactive);
    if (!state.interactive) window.focus();
  }

  function setLang(lang) {
    state.lang = lang;
    document.querySelectorAll('.dk-lang').forEach(function (b) { b.classList.toggle('is-active', b.dataset.lang === lang); });
    if (state.current) loadFrame();
  }

  function show() {
    var e = visible()[state.index];
    if (!e || !isAvailable(e)) return;
    state.current = e;
    $('dkTitle').textContent = e.title;
    $('dkDa').textContent = e.job + ' · ' + e.da;
    $('dkLangs').hidden = e.group === 'concept' || !!e.nolang;
    $('dkInteract').hidden = !e.interactive;
    setInteractive(false);
    setDock(true);
    $('hub').hidden = true;
    $('stage').hidden = false;
    if (IN_GAME && window.SHOWCASE.pedcam[e.id]) post('pedcam', { on: true });
    loadFrame();
  }

  function back() {
    if (IN_GAME && state.current && window.SHOWCASE.pedcam[state.current.id]) post('pedcam', { on: false });
    state.current = null;
    $('frame').onload = null;
    $('frame').src = 'about:blank';
    $('stage').hidden = true;
    $('hub').hidden = false;
    renderList();
    window.focus();
  }

  function setDock(on) {
    $('dock').classList.toggle('is-hidden', !on);
    $('dkHint').hidden = on;
  }

  /* ---------------- Ouverture / fermeture ---------------- */

  function open(data) {
    state.lang = (data && data.lang) || 'fr';
    state.resources = (data && data.resources) || {};
    state.female = !!(data && data.female);
    setLang(state.lang);
    $('stage').hidden = true;
    $('hub').hidden = false;
    renderList();
  }

  function close(notify) {
    back();
    $('hub').hidden = true;
    if (notify) post('close');
  }

  window.addEventListener('message', function (ev) {
    var d = ev.data;
    if (!d || ev.source === $('frame').contentWindow) return;
    if (d.action === 'open') open(d);
    else if (d.action === 'close') close(false);
  });

  /* ---------------- Clavier et souris ---------------- */

  document.addEventListener('keydown', function (ev) {
    var k = ev.key;
    if (!$('stage').hidden) {
      if (k === 'Escape' || k === 'Backspace') { ev.preventDefault(); back(); }
      else if (k === 'r' || k === 'R') loadFrame();
      else if (k === 'h' || k === 'H') setDock($('dock').classList.contains('is-hidden'));
      else if ((k === 'i' || k === 'I') && state.current && state.current.interactive) setInteractive(!state.interactive);
      else if ((k === 'l' || k === 'L') && state.current && state.current.group === 'prod') {
        var langs = ['fr', 'en', 'ar'];
        setLang(langs[(langs.indexOf(state.lang) + 1) % langs.length]);
      }
      return;
    }
    if ($('hub').hidden) return;
    if (k === 'ArrowDown') { ev.preventDefault(); select(state.index + 1); }
    else if (k === 'ArrowUp') { ev.preventDefault(); select(state.index - 1); }
    else if (k === 'Enter') show();
    else if (k === 'Tab') { ev.preventDefault(); setGroup(state.group === 'prod' ? 'concept' : 'prod'); }
    else if (k === 'Escape') close(true);
  });

  document.querySelectorAll('.tab').forEach(function (t) {
    t.addEventListener('click', function () { setGroup(t.dataset.group); });
  });
  $('pvOpen').addEventListener('click', show);
  $('dkBack').addEventListener('click', back);
  $('dkReplay').addEventListener('click', loadFrame);
  $('dkHide').addEventListener('click', function () { setDock(false); });
  $('dkInteract').addEventListener('click', function () { setInteractive(!state.interactive); });
  document.querySelectorAll('.dk-lang').forEach(function (b) {
    b.addEventListener('click', function () { setLang(b.dataset.lang); });
  });

  // Aperçu hors jeu : la vitrine s'ouvre seule.
  if (!IN_GAME) open({ lang: 'fr' });
})();
