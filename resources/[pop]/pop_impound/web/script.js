/* pop_impound : registre (lecture seule), tickets papier (avis, reçu) et sons.
 * Affichage seul : aucun focus, aucun callback propre au script (seul pop:ready, géré par le kit).
 * Aucun texte en dur : tout vient de la table de langue reçue de Lua (GetLocaleTable).
 */
(function () {
  'use strict';

  var MAX_ROWS = 6;
  var MAX_TICKETS = 3;
  var FADE = 150;
  var STATUSES = { impounded: true, lost: true, destroyed: true };

  var ICON_RECEIPT = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" ' +
    'stroke-linecap="round" stroke-linejoin="round"><path d="M6 3h12v18l-2-1.5-2 1.5-2-1.5-2 1.5-2-1.5L6 21z"/>' +
    '<path d="M9 8h6M9 12h6"/></svg>';

  var side = document.getElementById('side');
  var tickets = document.getElementById('tickets');
  var registry = document.getElementById('registry');
  var regLot = document.getElementById('registry-lot');
  var regList = document.getElementById('registry-list');
  var regMore = document.getElementById('registry-more');
  var cashEl = document.getElementById('money-cash');
  var bankEl = document.getElementById('money-bank');

  var reg = { lot: '', currency: '', selected: null, money: { cash: 0, bank: 0 }, vehicles: [] };

  /* ---------------- Langue ---------------- */

  function t() { return Pop.t.apply(null, arguments); }

  function i18n(root) {
    (root || document).querySelectorAll('[data-i18n]').forEach(function (node) {
      node.textContent = t(node.getAttribute('data-i18n'));
    });
  }

  // Langue des dates et des nombres : clé date_locale des fichiers de langue du serveur (ex. 'fr-FR').
  function lang() {
    var l = Pop.locale || {};
    return typeof l.date_locale === 'string' && l.date_locale !== 'date_locale' ? l.date_locale : 'en-GB';
  }

  // Le kit appelle Pop.setLocale (pop:ready, pop:locale) : on complète avec data-i18n et le registre.
  var kitSetLocale = Pop.setLocale;
  Pop.setLocale = function (table) {
    kitSetLocale(table);
    var l = lang();
    if (l) document.documentElement.lang = l;
    i18n();
    if (reg.vehicles.length) renderRegistry();
  };

  function takeLocale(table) {
    if (table && typeof table === 'object') Pop.setLocale(table);
  }

  Pop.on('locale', function (d) { takeLocale(d.data || d.locale); });

  /* ---------------- Outils ---------------- */

  function num(n) {
    n = Number(n);
    return isFinite(n) ? n : 0;
  }

  function money(currency, n) {
    var text;
    try { text = num(n).toLocaleString(lang()); } catch (e) { text = num(n).toLocaleString(); }
    return String(currency || '') + text;
  }

  function el(tag, className, parent, text) {
    var node = document.createElement(tag);
    if (className) node.className = className;
    if (text !== undefined && text !== null) node.textContent = String(text);
    if (parent) parent.appendChild(node);
    return node;
  }

  // Fondu 150 ms (opacity), puis display:none : rien n'est rendu au repos.
  function fade(node, on) {
    clearTimeout(node.hideTimer);
    if (on) {
      node.classList.remove('pop-hidden');
      void node.offsetWidth;
      Pop.show(node, true);
    } else {
      Pop.show(node, false);
      node.hideTimer = setTimeout(function () { node.classList.add('pop-hidden'); }, FADE);
    }
  }

  // Le HUD du kit (prompt, progression) se place sous la colonne : jamais de chevauchement.
  function adoptHud() {
    var hud = document.querySelector('.pop-hud');
    if (hud && hud.parentNode !== side) side.appendChild(hud);
  }
  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', adoptHud);
  } else {
    adoptHud();
  }

  /* ---------------- Registre ---------------- */

  function renderRow(v) {
    var li = el('li', 'row' + (v.plate === reg.selected ? ' is-selected' : ''), regList);

    var top = el('div', 'row-top', li);
    el('span', 'row-label', top, v.label || v.plate);
    el('bdi', 'row-price', top, num(v.price) > 0 ? money(reg.currency, v.price) : t('free'));

    var meta = el('div', 'row-meta pop-small', li);
    el('bdi', 'plate', meta, v.plate).dir = 'ltr';
    var status = STATUSES[v.status] ? v.status : 'impounded';
    el('span', 'badge' + (status === 'impounded' ? ' is-accent' : ''), meta, t('status_' + status));

    var info = [];
    if (typeof v.reason === 'string' && v.reason !== '') info.push(t('reason_' + v.reason));
    if (typeof v.days === 'number') info.push(v.days > 0 ? t('days_ago', v.days) : t('today'));
    if (info.length) el('span', 'row-info', meta, info.join(' · '));
  }

  function renderRegistry() {
    regLot.textContent = reg.lot;
    regList.textContent = '';

    var list = reg.vehicles;
    var shown = list.slice(0, MAX_ROWS);
    var selIndex = -1;
    for (var i = 0; i < list.length; i++) {
      if (list[i].plate === reg.selected) { selIndex = i; break; }
    }
    // Le véhicule choisi reste toujours visible, même au-delà de la 6e ligne.
    if (selIndex >= MAX_ROWS) {
      shown = list.slice(0, MAX_ROWS - 1);
      shown.push(list[selIndex]);
    }
    shown.forEach(renderRow);

    var rest = list.length - shown.length;
    regMore.textContent = rest > 0 ? t('registry_more', rest) : '';
    regMore.classList.toggle('pop-hidden', rest <= 0);

    cashEl.textContent = money(reg.currency, reg.money.cash);
    bankEl.textContent = money(reg.currency, reg.money.bank);
  }

  Pop.on('registry', function (d) {
    takeLocale(d.locale);
    if (!d.show) {
      fade(registry, false);
      return;
    }
    if (Array.isArray(d.vehicles)) {
      reg.lot = typeof d.lot === 'string' ? d.lot : '';
      reg.currency = typeof d.currency === 'string' ? d.currency : '';
      reg.money = d.money && typeof d.money === 'object' ? d.money : { cash: 0, bank: 0 };
      reg.vehicles = d.vehicles.filter(function (v) { return v && typeof v.plate === 'string'; });
    }
    reg.selected = typeof d.selected === 'string' ? d.selected : null;
    renderRegistry();
    fade(registry, true);
  });

  /* ---------------- Tickets papier ---------------- */

  function line(parent, key, value, isPlate) {
    var row = el('div', 'line', parent);
    el('span', 'line-k', row, t(key));
    var v = el('bdi', 'line-v', row, value);
    if (isPlate) v.dir = 'ltr';
    return v;
  }

  function removeTicket(card) {
    clearTimeout(card.closeTimer);
    if (card.parentNode) card.parentNode.removeChild(card);
  }

  function renderTicket(d) {
    var kind = d.kind === 'receipt' ? 'receipt' : 'notice';
    var cur = d.currency;
    var card = el('article', 'ticket pop-fade');

    var head = el('div', 'head', card);
    el('span', 'icon', head).innerHTML = ICON_RECEIPT;
    el('span', 'title', head, t(kind + '_title'));

    var lines = el('div', 'ticket-lines', card);
    line(lines, 'ticket_plate', d.plate, true);
    line(lines, 'ticket_vehicle', d.label || '');

    if (kind === 'notice') {
      if (typeof d.reason === 'string' && d.reason !== '') line(lines, 'ticket_reason', t('reason_' + d.reason));
      line(lines, 'ticket_location', d.location || '');
      var price = line(lines, 'ticket_price', num(d.price) > 0 ? money(cur, d.price) : t('free'));
      if (num(d.perDay) > 0) el('span', 'line-sub pop-small', price, t('ticket_per_day', money(cur, d.perDay)));
    } else {
      line(lines, 'ticket_paid', num(d.price) > 0 ? money(cur, d.price) : t('free'));
      line(lines, 'ticket_method', t(d.method === 'bank' ? 'method_bank' : 'method_cash'));
      el('div', 'ticket-spot', card, t('ticket_spot', num(d.spot)));
    }

    var foot = el('div', 'ticket-foot pop-small', card);
    el('div', '', foot, t(kind + '_footer'));
    if (kind === 'receipt' && num(d.time) > 0) {
      var date = new Date(num(d.time) * 1000);
      var text;
      try { text = date.toLocaleString(lang()); } catch (e) { text = date.toLocaleString(); }
      el('div', 'num', foot, text);
    }
    return card;
  }

  Pop.on('ticket', function (d) {
    takeLocale(d.locale);
    var card = renderTicket(d);
    tickets.insertBefore(card, tickets.firstChild);
    while (tickets.children.length > MAX_TICKETS) removeTicket(tickets.lastChild);

    requestAnimationFrame(function () { Pop.show(card, true); });
    card.closeTimer = setTimeout(function () {
      Pop.show(card, false);
      card.closeTimer = setTimeout(function () { removeTicket(card); }, FADE);
    }, Math.max(1000, num(d.duration) || 9000));

    play('paper', d.sound);
  });

  /* ---------------- Sons (Web Audio, générés, aucun fichier) ---------------- */

  var ctx = null;
  var idleTimer = null;

  function audio() {
    var AC = window.AudioContext || window.webkitAudioContext;
    if (!AC) return null;
    if (!ctx) ctx = new AC();
    if (ctx.state === 'suspended') ctx.resume();
    // Mise en veille après le son : aucun traitement audio au repos.
    clearTimeout(idleTimer);
    idleTimer = setTimeout(function () { if (ctx) ctx.suspend(); }, 2000);
    return ctx;
  }

  var SOUNDS = {
    // Froissement de papier : bruit filtré, découpé en petits craquements (~0,45 s).
    paper: function (ac, volume) {
      var rate = ac.sampleRate;
      var n = Math.floor(rate * 0.45);
      var buffer = ac.createBuffer(1, n, rate);
      var data = buffer.getChannelData(0);
      var decay = Math.pow(0.5, 1 / (0.008 * rate)); // demi-vie 8 ms par craquement
      var chance = 28 / rate;                         // ~28 craquements par seconde
      var env = 0;
      for (var i = 0; i < n; i++) {
        if (Math.random() < chance) env = 0.4 + Math.random() * 0.6;
        env *= decay;
        data[i] = (Math.random() * 2 - 1) * env * Math.sin(Math.PI * i / n);
      }
      var src = ac.createBufferSource();
      src.buffer = buffer;
      var band = ac.createBiquadFilter();
      band.type = 'bandpass';
      band.frequency.value = 3000;
      band.Q.value = 0.7;
      var gain = ac.createGain();
      gain.gain.value = volume;
      src.connect(band);
      band.connect(gain);
      gain.connect(ac.destination);
      src.start();
    },

    // Bip de télécommande : deux impulsions courtes (~0,2 s).
    beep: function (ac, volume) {
      var now = ac.currentTime;
      var osc = ac.createOscillator();
      var gain = ac.createGain();
      var peak = volume * 0.6;
      osc.type = 'triangle';
      osc.frequency.value = 2400;
      gain.gain.setValueAtTime(0, now);
      [0, 0.11].forEach(function (at) {
        var t0 = now + at;
        gain.gain.setValueAtTime(0, t0);
        gain.gain.linearRampToValueAtTime(peak, t0 + 0.005);
        gain.gain.setValueAtTime(peak, t0 + 0.06);
        gain.gain.linearRampToValueAtTime(0, t0 + 0.07);
      });
      osc.connect(gain);
      gain.connect(ac.destination);
      osc.start(now);
      osc.stop(now + 0.2);
    }
  };

  function play(name, volume) {
    var v = Math.min(num(volume), 1);
    if (v <= 0 || !SOUNDS.hasOwnProperty(name)) return;
    var ac = audio();
    if (!ac) return;
    try { SOUNDS[name](ac, v); } catch (e) { /* son facultatif */ }
  }

  Pop.on('sound', function (d) { play(d.name, d.volume); });
})();
