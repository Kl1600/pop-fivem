// Traductions de la NUI : textes reçus du Lua (GetLocaleTable, via le callback 'pop:ready' du bridge).
// HTML : data-i18n="clé" (texte), data-i18n-title, data-i18n-placeholder, data-i18n-aria (attributs).
// JS : window.T('clé', ...) remplace les %s / %d dans l'ordre. Clé inconnue : la clé elle-même.
// Utilisé par la page principale et par l'iframe du coffre (html/standby/index.html).
(function () {
  'use strict';

  var table = {};

  var format = function (text, args) {
    var i = 0;
    return String(text).replace(/%%|%0?\d*[sd]/g, function (m) {
      if (m === '%%') return '%';
      var v = args[i++];
      return v === undefined || v === null ? '' : String(v);
    });
  };

  var T = function (key) {
    var text = typeof table[key] === 'string' ? table[key] : String(key);
    return arguments.length > 1 ? format(text, Array.prototype.slice.call(arguments, 1)) : text;
  };

  var ATTRS = [['data-i18n-title', 'title'], ['data-i18n-placeholder', 'placeholder'], ['data-i18n-aria', 'aria-label']];

  var translate = function (root) {
    root = root || document;
    root.querySelectorAll('[data-i18n]').forEach(function (el) {
      el.textContent = T(el.getAttribute('data-i18n'));
    });
    ATTRS.forEach(function (pair) {
      root.querySelectorAll('[' + pair[0] + ']').forEach(function (el) {
        el.setAttribute(pair[1], T(el.getAttribute(pair[0])));
      });
    });
  };

  var setLocale = function (locale) {
    if (!locale || typeof locale !== 'object') return;
    table = locale;
    document.documentElement.dir = table._rtl ? 'rtl' : 'ltr';
    translate(document);
    // Les textes déjà calculés en JS avant l'arrivée de la langue se mettent à jour sur cet événement.
    window.dispatchEvent(new Event('pop:i18n'));
  };

  window.T = T;
  window.PopI18n = { t: T, translate: translate, setLocale: setLocale };

  var load = function () {
    // Iframe du coffre : même origine que la page principale, on reprend sa table si elle est déjà là.
    try {
      if (window.parent && window.parent !== window && window.parent.PopI18n && window.parent.PopI18n.table
          && Object.keys(window.parent.PopI18n.table()).length > 0) {
        setLocale(window.parent.PopI18n.table());
        return;
      }
    } catch (e) { /* origine différente : on demande au Lua */ }
    var res = typeof GetParentResourceName === 'function' ? GetParentResourceName() : 'pop_inventory';
    fetch('https://' + res + '/pop:ready', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json; charset=UTF-8' },
      body: '{}',
    }).then(function (r) { return r.json(); }).then(function (cfg) {
      if (cfg && cfg.locale) setLocale(cfg.locale);
    }).catch(function () { /* hors jeu : textes d'origine */ });
  };

  window.PopI18n.table = function () { return table; };

  // Changement de langue envoyé par le bridge (message 'pop:locale').
  window.addEventListener('message', function (event) {
    var d = event.data;
    if (d && d.action === 'pop:locale' && d.locale) setLocale(d.locale);
  });

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', load);
  } else {
    load();
  }
})();
