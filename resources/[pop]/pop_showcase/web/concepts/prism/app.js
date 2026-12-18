/* Concept « Acide » : récolte et anneau animés, bascule, curseur, couleur en direct. */
(function () {
  'use strict';
  fillIcons();

  var t = 0;
  setInterval(function () {
    t = (t + 1) % 200;
    var pct = Math.round(t / 2);
    document.getElementById('hBar').style.width = pct + '%';
    document.getElementById('hPct').textContent = pct + ' %';
    var s = Math.round(t / 10);
    document.getElementById('hNow').textContent = '00:' + (s < 10 ? '0' : '') + s;
    document.getElementById('qRing').style.strokeDashoffset = 327 - 327 * ((t % 50) / 50);
  }, 100);

  var tg = document.getElementById('tg');
  tg.addEventListener('click', function () {
    tg.classList.toggle('is-on');
    tg.querySelector('b').textContent = tg.classList.contains('is-on') ? 'Activées' : 'Désactivées';
  });

  var vol = document.getElementById('vol');
  function paintVol() { vol.style.setProperty('--v', vol.value + '%'); document.getElementById('volV').textContent = vol.value; }
  vol.addEventListener('input', paintVol);
  paintVol();

  var hex = document.getElementById('hexIn');
  hex.addEventListener('input', function () {
    if (/^#[0-9a-f]{6}$/i.test(hex.value)) document.getElementById('chipC').style.background = hex.value;
  });
})();
