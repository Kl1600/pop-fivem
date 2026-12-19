/* pop_showcase : hub F1 et pilotage des écrans présentés. Vanilla JS, aucune dépendance. */
(function () {
  'use strict';

  var IN_GAME = typeof GetParentResourceName === 'function';
  var RES = IN_GAME ? GetParentResourceName() : 'pop_showcase';
  var $ = function (id) { return document.getElementById(id); };

  var entries = window.SHOWCASE.entries;
  var state = {
    index: 0,
    lang: 'fr',
    current: null,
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
    // Démo locale d'une vraie NUI (appels interceptés, rien n'est enregistré)
    if (entry.page) return entry.page;
    // En jeu : la NUI d'une autre ressource se charge par son adresse cfx-nui.
    return IN_GAME ? 'https://cfx-nui-' + entry.resource + '/' + entry.path : '../../' + entry.resource + '/' + entry.path;
  }

  var GAME_CALLS = { map: true, mapZoom: true, waypoint: true, spawnVehicle: true, storeVehicle: true, pedHeading: true };

  /* ---------------- Liste ---------------- */

  // Une seule liste : les vrais scripts d'abord, puis les concepts.
  function visible() {
    return entries.filter(function (e) { return e.group === 'prod'; })
      .concat(entries.filter(function (e) { return e.group !== 'prod'; }));
  }

  function isAvailable(entry) {
    if (entry.group === 'concept' || !IN_GAME) return true;
    return state.resources[entry.resource] !== false;
  }

  function pad(n) { return (n < 10 ? '0' : '') + n; }

  function renderList() {
    var list = $('list');
    list.innerHTML = '';
    var all = visible();
    all.forEach(function (e, i) {
      var li = document.createElement('li');
      li.className = 'row' + (i === state.index ? ' is-active' : '') + (isAvailable(e) ? '' : ' is-off');
      li.innerHTML = '<span class="idx">' + pad(i + 1) + '</span><span><span class="name"></span><span class="meta"></span></span>';
      li.querySelector('.name').textContent = e.title;
      li.querySelector('.meta').textContent = (e.group === 'prod' ? 'En production · ' : 'Concept · ') + e.da;
      li.addEventListener('mouseenter', function () { select(i); });
      li.addEventListener('click', function () { select(i); show(); });
      list.appendChild(li);
    });
    $('count').textContent = all.length;
  }

  function select(i) {
    var n = visible().length;
    state.index = (i + n) % n;
    document.querySelectorAll('.row').forEach(function (r, k) { r.classList.toggle('is-active', k === state.index); });
    var active = document.querySelectorAll('.row')[state.index];
    if (active) active.scrollIntoView({ block: 'nearest' });
  }

  /* ---------------- Interface ouverte ---------------- */

  function sendToFrame(msg) {
    var w = $('frame').contentWindow;
    if (w) w.postMessage(msg, '*');
  }

  function playDemo() {
    var e = state.current;
    if (!e) return;
    if (e.group === 'concept') {
      sendToFrame({ action: 'showcase:env', inGame: IN_GAME });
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
    // Relance le rappel discret en bas de l'écran.
    var hint = $('hint');
    hint.style.animation = 'none';
    void hint.offsetWidth;
    hint.style.animation = '';
  }

  function setLang(lang) {
    state.lang = lang;
    if (state.current) loadFrame();
  }

  function show() {
    var e = visible()[state.index];
    if (!e || !isAvailable(e)) return;
    // Vraie interface du serveur : la liste se ferme, l'interface s'ouvre, et la liste revient à sa fermeture.
    if (e.launch) { if (IN_GAME) post('launch', { id: e.launch }); return; }
    state.current = e;
    // Comme en jeu : la souris agit sur l'interface, sauf pour celles qui modifieraient le vrai personnage.
    $('stage').classList.toggle('is-locked', !!e.locked);
    $('hintLang').hidden = e.group === 'concept' || !!e.nolang;
    $('hub').hidden = true;
    $('stage').hidden = false;
    if (IN_GAME && window.SHOWCASE.pedcam[e.id]) post('pedcam', { on: true });
    loadFrame();
    window.focus();
  }

  function back() {
    if (IN_GAME && state.current && state.current.id === 'pause') post('map', { on: false });
    if (IN_GAME && state.current && window.SHOWCASE.pedcam[state.current.id]) post('pedcam', { on: false });
    state.current = null;
    $('frame').onload = null;
    $('frame').src = 'about:blank';
    $('stage').hidden = true;
    $('hub').hidden = false;
    renderList();
    window.focus();
  }

  /* ---------------- Ouverture / fermeture ---------------- */

  function open(data) {
    state.lang = (data && data.lang) || 'fr';
    state.resources = (data && data.resources) || {};
    state.female = !!(data && data.female);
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
    if (!d) return;
    // Les concepts renvoient Échap ici (le clavier reste dans leur page quand on clique dedans).
    if (ev.source === $('frame').contentWindow) {
      if (d.action === 'showcase:back' && state.current) back();
      // Actions réelles demandées par un concept : liste fermée, vérifiée aussi côté Lua.
      else if (d.action === 'showcase:call' && IN_GAME && GAME_CALLS[d.name]) post(d.name, d.data || {});
      return;
    }
    if (d.action === 'open') open(d);
    else if (d.action === 'close') close(false);
  });

  // Une vraie NUI de script garde le clavier après un clic : on le reprend pour qu'Échap ramène à la liste.
  window.addEventListener('blur', function () {
    if (state.current && state.current.group === 'prod') setTimeout(function () { window.focus(); }, 0);
  });

  /* ---------------- Clavier ---------------- */

  document.addEventListener('keydown', function (ev) {
    var k = ev.key;
    if (!$('stage').hidden) {
      if (k === 'Escape' || k === 'Backspace') { ev.preventDefault(); back(); }
      else if ((k === 'l' || k === 'L') && state.current && state.current.group === 'prod' && !state.current.nolang) {
        var langs = ['fr', 'en', 'ar'];
        setLang(langs[(langs.indexOf(state.lang) + 1) % langs.length]);
      }
      return;
    }
    if ($('hub').hidden) return;
    if (k === 'ArrowDown') { ev.preventDefault(); select(state.index + 1); }
    else if (k === 'ArrowUp') { ev.preventDefault(); select(state.index - 1); }
    else if (k === 'Enter') show();
    else if (k === 'Escape') close(true);
  });

  // Aperçu hors jeu : la vitrine s'ouvre seule.
  if (!IN_GAME) open({ lang: 'fr' });
})();
