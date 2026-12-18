/* Concept menu pause : focus des tuiles au clavier (flèches, Q / E) et à la souris, onglets synchronisés. */
(function () {
  'use strict';
  fillIcons();
  var tiles = Array.prototype.slice.call(document.querySelectorAll('.tile'));
  var tabs = Array.prototype.slice.call(document.querySelectorAll('#tabs button'));
  var cur = 0;

  function focus(i) {
    cur = (i + tiles.length) % tiles.length;
    tiles.forEach(function (t, k) { t.classList.toggle('is-focus', k === cur); });
    tabs.forEach(function (b, k) { b.classList.toggle('is-active', k === cur); });
  }
  tiles.forEach(function (t, i) { t.addEventListener('mouseenter', function () { focus(i); }); });
  tabs.forEach(function (b, i) { b.addEventListener('click', function () { focus(i); }); });
  document.addEventListener('keydown', function (e) {
    if (e.key === 'ArrowRight' || e.key === 'e' || e.key === 'E') focus(cur + 1);
    else if (e.key === 'ArrowLeft' || e.key === 'q' || e.key === 'Q') focus(cur - 1);
  });
  focus(0);
})();
