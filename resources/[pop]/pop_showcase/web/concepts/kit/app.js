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
})();
