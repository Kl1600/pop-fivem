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

