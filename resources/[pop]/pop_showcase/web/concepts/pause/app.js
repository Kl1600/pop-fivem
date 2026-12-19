/* Concept menu pause « Atlas » : onglets, vraie carte du jeu, point GPS réel, réglages qui changent. */
(function () {
  'use strict';
  fillIcons();
  var stage = document.getElementById('stage');
  var tabs = Array.prototype.slice.call(document.querySelectorAll('#tabs button'));
  var cur = 0;

  var PLACES = {
    bennys: { name: 'Benny’s Original<br>Motor Works', short: 'Benny’s', addr: 'Strawberry Ave · Strawberry', dist: '2,4 km', time: '4 min', open: '24 h / 24' },
    pillbox: { name: 'Pillbox Hill<br>Medical Center', short: 'Pillbox Hill', addr: 'Elgin Ave · Pillbox Hill', dist: '3,1 km', time: '5 min', open: '24 h / 24' },
    impound: { name: 'Fourrière<br>de Davis', short: 'la fourrière', addr: 'Innocence Blvd · Davis', dist: '4,8 km', time: '7 min', open: '8 h à 22 h' }
  };
  var place = 'bennys';

  // Position du cadre en fractions de l'écran, pour y placer la carte du jeu.
  function sendMap(on) {
    if (!window.SHOWCASE_IN_GAME) return;
    if (!on) { game('map', { on: false }); return; }
    var r = document.getElementById('map').getBoundingClientRect();
    var W = window.innerWidth, H = window.innerHeight;
    game('map', { on: true, x: r.left / W, y: r.top / H, w: r.width / W, h: r.height / H });
  }

  function show(i) {
    cur = (i + tabs.length) % tabs.length;
    var v = tabs[cur].dataset.v;
    tabs.forEach(function (b, k) { b.classList.toggle('is-on', k === cur); });
    document.querySelectorAll('.view').forEach(function (s) { s.hidden = s.dataset.view !== v; });
    stage.classList.toggle('map-mode', v === 'map');
    // Laisser le temps à la mise en page avant de mesurer le cadre.
    requestAnimationFrame(function () { sendMap(v === 'map'); });
  }
  tabs.forEach(function (b, i) { b.addEventListener('click', function () { show(i); }); });
  document.addEventListener('keydown', function (e) {
    if (e.key === 'e' || e.key === 'E' || e.key === 'ArrowRight') show(cur + 1);
    else if (e.key === 'q' || e.key === 'Q' || e.key === 'ArrowLeft') show(cur - 1);
  });
  document.addEventListener('showcase:env', function () { show(cur); });
  window.addEventListener('resize', function () { if (tabs[cur].dataset.v === 'map') sendMap(true); });

  // Légende
  document.querySelectorAll('#legend li').forEach(function (li) {
    li.addEventListener('click', function () {
      li.classList.toggle('is-on');
      toast((li.classList.contains('is-on') ? 'Affichés : ' : 'Masqués : ') + li.querySelector('span').textContent);
    });
  });

  // Destinations
  function pick(id) {
    place = id;
    var p = PLACES[id];
    document.getElementById('dName').innerHTML = p.name;
    document.getElementById('dAddr').textContent = p.addr;
    document.getElementById('dDist').textContent = p.dist;
    document.getElementById('dTime').textContent = p.time;
    document.getElementById('dOpen').textContent = p.open;
    document.querySelectorAll('#recent li').forEach(function (li) { li.classList.toggle('is-on', li.dataset.place === id); });
  }
  document.querySelectorAll('#recent li').forEach(function (li) {
    li.addEventListener('click', function () { pick(li.dataset.place); });
  });
  document.getElementById('gpsOn').addEventListener('click', function () {
    game('waypoint', { place: place });
    toast('Point GPS placé : ' + PLACES[place].short);
  });
  document.getElementById('gpsOff').addEventListener('click', function () {
    game('waypoint', { off: true });
    toast('Itinéraire retiré');
  });
  document.getElementById('zIn').addEventListener('click', function () { game('mapZoom', { delta: 1 }); });
  document.getElementById('zOut').addEventListener('click', function () { game('mapZoom', { delta: -1 }); });

  // Réglages : chaque ‹ › fait défiler ses valeurs
  var VALUES = [['90 %', '100 %', '110 %', '125 %'], ['Toujours', 'En véhicule', 'Jamais'], ['Français', 'English', 'Español', 'Deutsch', 'العربية'], ['Activées', 'Importantes', 'Désactivées']];
  var idx = [1, 0, 0, 0];
  document.querySelectorAll('.opts .sel').forEach(function (sel, k) {
    var b = sel.querySelectorAll('button');
    function step(d) { idx[k] = (idx[k] + d + VALUES[k].length) % VALUES[k].length; sel.querySelector('b').textContent = VALUES[k][idx[k]]; }
    b[0].addEventListener('click', function () { step(-1); });
    b[1].addEventListener('click', function () { step(1); });
  });

  // Missions : clic pour suivre
  document.querySelectorAll('.jobs li').forEach(function (li) {
    li.addEventListener('click', function () {
      if (li.classList.contains('done')) return;
      document.querySelectorAll('.jobs li').forEach(function (x) { x.classList.toggle('cur', x === li); });
      toast('Mission suivie : ' + li.querySelector('b').textContent);
    });
  });

  document.getElementById('map').addEventListener('wheel', function (e) { game('mapZoom', { delta: e.deltaY < 0 ? 1 : -1 }); });

  document.getElementById('quit').addEventListener('click', function () { toast('Désactivé dans la vitrine'); });

  show(0);
})();
