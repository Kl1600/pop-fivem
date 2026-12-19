/* POP Skillcheck : l'aiguille tourne, le joueur valide quand elle est dans la zone. Une erreur = échec. */
(function () {
  'use strict';
  var el = function (id) { return document.getElementById(id); };
  var box = el('sc'), zoneEl = el('zone'), needle = el('needle');
  var game = null, angle = 0, zoneStart = 0, round = 0, last = 0, raf = 0, locked = false;

  function arc(a0, a1) {
    var r = 80, rad = function (a) { return (a - 90) * Math.PI / 180; };
    var x0 = 100 + r * Math.cos(rad(a0)), y0 = 100 + r * Math.sin(rad(a0));
    var x1 = 100 + r * Math.cos(rad(a1)), y1 = 100 + r * Math.sin(rad(a1));
    return 'M' + x0 + ' ' + y0 + ' A' + r + ' ' + r + ' 0 ' + (a1 - a0 > 180 ? 1 : 0) + ' 1 ' + x1 + ' ' + y1;
  }
  function newZone() {
    // Zone placée au moins 100° devant l'aiguille, pour laisser le temps de réagir.
    zoneStart = (angle + 100 + Math.random() * (360 - 100 - game.zone - 20)) % 360;
    zoneEl.setAttribute('d', arc(zoneStart, zoneStart + game.zone));
  }
  function dots() {
    var d = el('dots'); d.textContent = '';
    for (var i = 0; i < game.rounds; i++) { var n = document.createElement('i'); if (i < round) n.className = 'ok'; d.appendChild(n); }
  }
  function frame(t) {
    var dt = last ? (t - last) / 1000 : 0; last = t;
    angle = (angle + dt * 360 * game.speed * (1 + round * 0.08)) % 360;
    needle.setAttribute('transform', 'rotate(' + angle + ' 100 100)');
    raf = requestAnimationFrame(frame);
  }
  function inZone() {
    var d = (angle - zoneStart + 360) % 360;
    return d <= game.zone;
  }
  function finish(ok) {
    locked = true;
    cancelAnimationFrame(raf);
    setTimeout(function () { box.classList.remove('on', 'hit', 'miss'); Pop.post('result', { ok: ok }); game = null; }, ok ? 250 : 450);
  }
  function press() {
    if (!game || locked) return;
    if (inZone()) {
      round++; dots();
      box.classList.add('hit'); setTimeout(function () { box.classList.remove('hit'); }, 160);
      if (round >= game.rounds) return finish(true);
      newZone();
    } else {
      var d = el('dots').children[round]; if (d) d.className = 'bad';
      box.classList.add('miss');
      finish(false);
    }
  }

  Pop.on('open', function (m) {
    game = m.data; Pop.locale = game.locale || {};
    angle = 0; round = 0; last = 0; locked = false;
    el('title').textContent = game.title;
    el('hint').textContent = Pop.t('ui_hint', game.key);
    el('key').textContent = game.key;
    dots(); newZone();
    box.classList.add('on');
    raf = requestAnimationFrame(frame);
  });
  Pop.on('close', function () { cancelAnimationFrame(raf); game = null; box.classList.remove('on'); });
  window.addEventListener('keydown', function (e) {
    if (e.repeat) return;
    var k = e.key.toLowerCase();
    if (k === ' ' || (game && k === String(game.key).toLowerCase())) press();
  });
  window.addEventListener('mousedown', function (e) { if (e.button === 0) press(); });
})();
