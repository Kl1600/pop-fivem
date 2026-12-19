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

/* Outils communs des concepts : message bref à l'écran et actions réelles en jeu (via le menu F1). */
(function () {
  'use strict';
  window.SHOWCASE_IN_GAME = false;
  window.addEventListener('message', function (e) {
    if (e.data && e.data.action === 'showcase:env') {
      window.SHOWCASE_IN_GAME = !!e.data.inGame;
      document.documentElement.classList.toggle('in-game', window.SHOWCASE_IN_GAME);
      document.dispatchEvent(new CustomEvent('showcase:env'));
    }
  });
  window.game = function (name, data) {
    if (window.parent !== window) window.parent.postMessage({ action: 'showcase:call', name: name, data: data || {} }, '*');
  };
  var timer = null;
  window.toast = function (text) {
    var el = document.getElementById('sc-toast');
    if (!el) {
      el = document.createElement('div');
      el.id = 'sc-toast';
      el.style.cssText = 'position:fixed;left:50%;top:5vh;transform:translateX(-50%);z-index:99;padding:.7em 1.1em;border-radius:.45em;' +
        'background:rgba(12,12,14,.88);color:#f3f3f3;font:600 15px/1.3 Inter,system-ui,sans-serif;border:1px solid rgba(255,255,255,.12);' +
        'transition:opacity .2s;pointer-events:none;white-space:nowrap';
      document.body.appendChild(el);
    }
    el.textContent = text;
    el.style.opacity = '1';
    clearTimeout(timer);
    timer = setTimeout(function () { el.style.opacity = '0'; }, 1800);
  };
})();
