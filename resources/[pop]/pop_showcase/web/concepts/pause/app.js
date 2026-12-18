/* Concept menu pause « Atlas » : onglets (clic, Q / E, flèches), filtres de légende. */
(function () {
  'use strict';
  fillIcons();
  var tabs = Array.prototype.slice.call(document.querySelectorAll('#tabs button'));
  var cur = 0;
  function show(i) {
    cur = (i + tabs.length) % tabs.length;
    var v = tabs[cur].dataset.v;
    tabs.forEach(function (b, k) { b.classList.toggle('is-on', k === cur); });
    document.querySelectorAll('.view').forEach(function (s) { s.hidden = s.dataset.view !== v; });
  }
  tabs.forEach(function (b, i) { b.addEventListener('click', function () { show(i); }); });
  document.addEventListener('keydown', function (e) {
    if (e.key === 'e' || e.key === 'E' || e.key === 'ArrowRight') show(cur + 1);
    else if (e.key === 'q' || e.key === 'Q' || e.key === 'ArrowLeft') show(cur - 1);
  });
  document.querySelectorAll('#legend li').forEach(function (li) {
    li.addEventListener('click', function () { li.classList.toggle('is-on'); });
  });
  show(0);
})();
