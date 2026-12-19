/* Concept kit menthe : sélection dans le radial, le dialogue et le menu, case, curseur. */
(function () {
  'use strict';
  fillIcons();
  function group(sel) {
    var items = document.querySelectorAll(sel);
    items.forEach(function (el) {
      el.addEventListener('mouseenter', function () {
        if (el.classList.contains('c')) return;
        items.forEach(function (x) { x.classList.toggle('is-on', x === el); });
      });
    });
  }
  group('.hx'); group('.choice'); group('.m-item');
  document.querySelector('.box').parentElement.addEventListener('click', function () { document.querySelector('.box').classList.toggle('is-on'); });
  var lvl = document.getElementById('lvl');
  lvl.addEventListener('input', function () { document.getElementById('lv').textContent = lvl.value; });
  document.addEventListener('keydown', function (e) {
    var n = parseInt(e.key, 10);
    var ch = document.querySelectorAll('.choice');
    if (n >= 1 && n <= ch.length) ch.forEach(function (x, i) { x.classList.toggle('is-on', i === n - 1); });
  });

  // Radial : clic = action
  document.querySelectorAll('.hx').forEach(function (b) {
    b.addEventListener('click', function () {
      if (b.classList.contains('c')) return toast('Menu fermé');
      toast('Ouvre : ' + b.querySelector('span').textContent);
    });
  });
  // Dialogue : chaque réponse fait parler le vendeur
  var REPLIES = ['Très bien, suis-moi au catalogue.', 'Pas de souci, prends les clés de la démo.', 'Je vais chercher mon responsable.', 'À bientôt !'];
  document.querySelectorAll('.choice').forEach(function (c, i) {
    c.addEventListener('click', function () { document.querySelector('.npc h2').textContent = REPLIES[i]; });
  });
  document.addEventListener('keydown', function (e) {
    var n = parseInt(e.key, 10);
    if (n >= 1 && n <= 4) document.querySelector('.npc h2').textContent = REPLIES[n - 1];
  });
  // Menu
  document.querySelectorAll('.m-item').forEach(function (m) {
    m.addEventListener('click', function () { toast(m.querySelector('b').textContent); });
  });
  document.querySelector('.menu .x').addEventListener('click', function () { toast('Menu fermé'); });
  // Skill-check : E quand l'aiguille est dans la zone orange (130° à 173° depuis midi)
  var t0 = performance.now();
  document.addEventListener('keydown', function (e) {
    if (e.key !== 'e' && e.key !== 'E') return;
    var angle = ((performance.now() - t0) / 1600 * 360) % 360;
    var ok = angle >= 130 && angle <= 173;
    toast(ok ? 'Réussi !' : 'Raté, réessaie');
  });
  // Saisie
  var acts = document.querySelectorAll('.input .acts button');
  acts[1].addEventListener('click', function () {
    var name = document.querySelector('.input input[type=text]').value.trim();
    toast(name ? name + ' recruté(e) · niveau ' + document.getElementById('lvl').value : 'Indique un nom');
  });
  acts[0].addEventListener('click', function () { toast('Recrutement annulé'); });
  var sel = document.querySelector('.select');
  var RANKS = ['Agent stagiaire', 'Agent', 'Sergent', 'Lieutenant'];
  var r = 0;
  sel.style.cursor = 'pointer';
  sel.addEventListener('click', function () { r = (r + 1) % RANKS.length; sel.querySelector('b').textContent = RANKS[r]; });
})();
