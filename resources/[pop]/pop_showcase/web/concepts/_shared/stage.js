/* Met la scène de 1920 x 1080 à l'échelle de la fenêtre (1080p, 1440p, ultra-large), centrée. */
(function () {
  'use strict';
  function fit() {
    var s = document.getElementById('stage');
    if (!s) return;
    var k = Math.min(window.innerWidth / 1920, window.innerHeight / 1080);
    var x = (window.innerWidth - 1920 * k) / 2;
    var y = (window.innerHeight - 1080 * k) / 2;
    s.style.transform = 'translate(' + x + 'px,' + y + 'px) scale(' + k + ')';
  }
  window.addEventListener('resize', fit);
  document.addEventListener('DOMContentLoaded', fit);
  fit();
})();

/* ?only=<partie> : n'affiche qu'une interface de la page (un bouton du menu F1 = une interface). */
(function () {
  'use strict';
  var only = new URLSearchParams(window.location.search).get('only');
  if (!only) return;
  document.querySelectorAll('[data-part]').forEach(function (el) {
    if (el.getAttribute('data-part').split(' ').indexOf(only) < 0) el.hidden = true;
  });
})();

/* Échap ramène à la liste du menu F1, même quand le clavier est dans cette page. */
document.addEventListener('keydown', function (e) {
  if (e.key === 'Escape' && window.parent !== window) window.parent.postMessage({ action: 'showcase:back' }, '*');
});
