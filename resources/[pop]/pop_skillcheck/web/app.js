/* POP Skillcheck : concept « kit menthe » du showcase. L'aiguille tourne ; la touche dans la zone orange valide la manche. */
(function () {
  'use strict';
  var $ = function (id) { return document.getElementById(id); };
  var box = $('sk'), zoneEl = $('zone'), needle = $('needle');
  var C = 2 * Math.PI * 80; // circonférence du cercle de la zone
  var game = null, angle = 0, zoneStart = 0, round = 0, last = 0, raf = 0, locked = false;

  // La zone est un arc du cercle (stroke-dasharray), tourné pour démarrer à zoneStart (0° = midi).
  function newZone() {
    zoneStart = (angle + 100 + Math.random() * (360 - 100 - game.zone - 20)) % 360;
    var len = C * game.zone / 360;
    zoneEl.style.strokeDasharray = len + ' ' + (C - len);
    zoneEl.style.transform = 'rotate(' + (zoneStart - 90) + 'deg)';
  }
  function score() { $('score').textContent = Pop.t('ui_round', round, game.rounds); }
  function frame(t) {
    var dt = last ? (t - last) / 1000 : 0; last = t;
    angle = (angle + dt * 360 * game.speed * (1 + round * 0.08)) % 360;
    needle.style.transform = 'rotate(' + angle + 'deg)';
    raf = requestAnimationFrame(frame);
  }
  function inZone() { return (angle - zoneStart + 360) % 360 <= game.zone; }
  function finish(ok) {
    locked = true;
    cancelAnimationFrame(raf);
    setTimeout(function () { box.classList.remove('on', 'hit', 'miss'); Pop.post('result', { ok: ok }); game = null; }, ok ? 250 : 450);
  }
  function press() {
    if (!game || locked) return;
    if (inZone()) {
      round++; score();
      box.classList.add('hit'); setTimeout(function () { box.classList.remove('hit'); }, 160);
      if (round >= game.rounds) return finish(true);
      newZone();
    } else {
      box.classList.add('miss');
      finish(false);
    }
  }

  Pop.on('open', function (m) {
    game = m.data; Pop.locale = game.locale || {};
    angle = 0; round = 0; last = 0; locked = false;
    $('key').textContent = game.key;
    $('hint').textContent = Pop.t('ui_hint', game.key);
    score(); newZone();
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
