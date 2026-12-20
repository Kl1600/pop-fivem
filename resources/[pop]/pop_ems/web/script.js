/* pop_ems : NUI v2 (bipeur, diagnostic v1, soins, sac, pharmacie, radio, moniteur, puce de touche, sons).
   Vanilla JS, s'appuie sur kit/pop.js. Tout le texte affiché passe par textContent et les locales. */
(function () {
  'use strict';

  var $ = function (id) { return document.getElementById(id); };
  var PAGER_FULL_MS = 8000;
  var DIAG_MS = 6000;
  var PANEL_MS = 200;
  var MONITOR_PULSE_MS = 4000;
  var ZONES = ['head', 'torso', 'larm', 'rarm', 'lleg', 'rleg'];
  var PART = { head: 'head', torso: 'torso', larm: 'leftArm', rarm: 'rightArm', lleg: 'leftLeg', rleg: 'rightLeg' };
  var BANDAGE_ZONES = { torso: true, larm: true, rarm: true, lleg: true, rleg: true };
  var ACTIONS = ['diagnose', 'bandage', 'kit', 'revive', 'load', 'stretcher', 'wheelchair', 'bodybag'];
  var ITEMS = ['bandage', 'kit', 'defib'];
  var STATUSES = ['available', 'busy', 'break'];
  var PAY = ['society', 'player', 'free'];

  var pagerEl = $('pager');
  var diagEl = $('diag');
  var careEl = $('care');
  var bagEl = $('bag');
  var pharmEl = $('pharmacy');
  var radioEl = $('radio');
  var monEl = $('monitor');
  var hintEl = $('hint');
  var FOCUS = { care: careEl, bag: bagEl, pharmacy: pharmEl, radio: radioEl };

  var pagerTimer = null, diagTimer = null;
  var seen = {};          // ids d'appels déjà signalés (bip + vibration une seule fois)
  var lastPager = null;

  /* ---------------- Outils ---------------- */

  // Texte traduit ; '%%' (format Lua) devient '%'.
  function tr() {
    return Pop.t.apply(null, arguments).replace(/%%/g, '%');
  }

  // Remplit node avec un texte traduit : chaque %s / %d devient un <bdi> (chiffres et noms isolés en RTL).
  function fill(node, key) {
    var args = Array.prototype.slice.call(arguments, 2);
    var text = typeof Pop.locale[key] === 'string' ? Pop.locale[key] : String(key);
    while (node.firstChild) node.removeChild(node.firstChild);
    text.split(/(%%|%[sd])/).forEach(function (part) {
      if (!part) return;
      if (part === '%%') { node.appendChild(document.createTextNode('%')); return; }
      if ((part === '%s' || part === '%d') && args.length) {
        var b = document.createElement('bdi');
        b.textContent = String(args.shift());
        node.appendChild(b);
        return;
      }
      node.appendChild(document.createTextNode(part));
    });
    return node;
  }

  function el(tag, className, parent, localeKey) {
    var node = document.createElement(tag);
    if (className) node.className = className;
    if (localeKey) node.textContent = tr(localeKey);
    if (parent) parent.appendChild(node);
    return node;
  }

  function clear(node) { while (node.firstChild) node.removeChild(node.firstChild); }

  function int(v) {
    v = Number(v);
    return isFinite(v) ? Math.round(v) : 0;
  }

  function clamp(v) { return Math.max(0, Math.min(100, int(v))); }

  function has(list, v) { return list.indexOf(v) !== -1; }

  // Fondu (150 ms kit, 200 ms panneaux) puis retrait du flux.
  function fade(node, visible, ms) {
    clearTimeout(node.fadeTimer);
    if (visible) {
      node.classList.remove('pop-hidden');
      void node.offsetWidth; // applique display avant de lancer la transition
      Pop.show(node, true);
    } else {
      Pop.show(node, false);
      node.fadeTimer = setTimeout(function () { node.classList.add('pop-hidden'); }, (ms || 150) + 10);
    }
  }

  function isHidden(node) { return node.classList.contains('pop-hidden') || !node.classList.contains('is-visible'); }

  // Un seul panneau avec focus à la fois : en ouvrir un ferme les autres.
  function openPanel(name) {
    Object.keys(FOCUS).forEach(function (k) {
      if (k !== name && !isHidden(FOCUS[k])) fade(FOCUS[k], false, PANEL_MS);
    });
    if (isHidden(FOCUS[name])) fade(FOCUS[name], true, PANEL_MS);
  }

  function closePanel(name) {
    if (!isHidden(FOCUS[name])) fade(FOCUS[name], false, PANEL_MS);
  }

  /* ---------------- Sons (WebAudio, aucun fichier) ---------------- */

  var audioCtx = null, noiseBuf = null, flatTone = null;
  var volume = 0.3;

  function ctx() {
    var Ctx = window.AudioContext || window.webkitAudioContext;
    if (!Ctx) return null;
    audioCtx = audioCtx || new Ctx();
    if (audioCtx.state === 'suspended') audioCtx.resume();
    return audioCtx;
  }

  function vol(v) {
    v = Number(v);
    return isFinite(v) ? Math.max(0, Math.min(1, v)) : volume;
  }

  // Enveloppe : attaque 5 ms, tenue, relâche 10 ms.
  function envelope(ac, t, dur, peak) {
    var g = ac.createGain();
    g.gain.setValueAtTime(0, t);
    g.gain.linearRampToValueAtTime(peak, t + 0.005);
    g.gain.setValueAtTime(peak, Math.max(t + 0.005, t + dur - 0.01));
    g.gain.linearRampToValueAtTime(0, t + dur);
    g.connect(ac.destination);
    return g;
  }

  function tone(freq, offset, dur, peak, type) {
    var ac = ctx();
    if (!ac) return;
    var t = ac.currentTime + offset;
    var osc = ac.createOscillator();
    osc.type = type || 'sine';
    osc.frequency.value = freq;
    osc.connect(envelope(ac, t, dur, peak));
    osc.start(t);
    osc.stop(t + dur + 0.02);
  }

  function noise(dur, peak, filterType, freq, q, freqEnd) {
    var ac = ctx();
    if (!ac) return;
    if (!noiseBuf) {
      noiseBuf = ac.createBuffer(1, ac.sampleRate, ac.sampleRate);
      var data = noiseBuf.getChannelData(0);
      for (var i = 0; i < data.length; i++) data[i] = Math.random() * 2 - 1;
    }
    var t = ac.currentTime;
    var src = ac.createBufferSource();
    src.buffer = noiseBuf;
    var filter = ac.createBiquadFilter();
    filter.type = filterType;
    filter.frequency.setValueAtTime(freq, t);
    if (freqEnd) filter.frequency.exponentialRampToValueAtTime(freqEnd, t + dur);
    filter.Q.value = q || 1;
    src.connect(filter);
    filter.connect(envelope(ac, t, dur, peak));
    src.start(t);
    src.stop(t + dur + 0.02);
  }

  var SOUNDS = {
    monitor: function (v) { tone(1000, 0, 0.08, v * 0.5, 'sine'); },
    charge: function (v) {
      var ac = ctx();
      if (!ac) return;
      var t = ac.currentTime;
      var osc = ac.createOscillator();
      osc.type = 'sine';
      osc.frequency.setValueAtTime(600, t);
      osc.frequency.exponentialRampToValueAtTime(2400, t + 1.6);
      osc.connect(envelope(ac, t, 1.6, v * 0.3));
      osc.start(t);
      osc.stop(t + 1.65);
    },
    shock: function (v) { noise(0.12, v * 0.9, 'lowpass', 1400, 0.7); },
    zip: function (v) { noise(0.25, v * 0.5, 'bandpass', 2200, 1.2, 5200); },
    squelch: function (v) { noise(0.06, v * 0.5, 'highpass', 2500, 0.7); },
    pager: function (v) { tone(2200, 0, 0.09, v * 0.25, 'square'); tone(2200, 0.14, 0.09, v * 0.25, 'square'); }
  };

  function play(name, v) {
    try { if (SOUNDS[name]) SOUNDS[name](vol(v)); } catch (e) { /* son facultatif */ }
  }

  // Tonalité continue de ligne plate, coupée par flatOff().
  function flatOn(v) {
    if (flatTone) return;
    try {
      var ac = ctx();
      if (!ac) return;
      var t = ac.currentTime;
      var osc = ac.createOscillator();
      var g = ac.createGain();
      osc.type = 'sine';
      osc.frequency.value = 1000;
      g.gain.setValueAtTime(0, t);
      g.gain.linearRampToValueAtTime(vol(v) * 0.25, t + 0.02);
      osc.connect(g);
      g.connect(ac.destination);
      osc.start(t);
      flatTone = { osc: osc, gain: g };
    } catch (e) { flatTone = null; }
  }

  function flatOff() {
    if (!flatTone) return;
    try {
      var t = audioCtx.currentTime;
      flatTone.gain.gain.cancelScheduledValues(t);
      flatTone.gain.gain.setValueAtTime(flatTone.gain.gain.value, t);
      flatTone.gain.gain.linearRampToValueAtTime(0, t + 0.03);
      flatTone.osc.stop(t + 0.05);
    } catch (e) { /* déjà arrêté */ }
    flatTone = null;
  }

  /* ---------------- ECG (diagnostic, soins, moniteur) ---------------- */

  // Battements réguliers, ou ligne plate sans pouls. Quatre battements pour défiler sans à-coup.
  var BEAT = 'H14 L17 9 L20 14 L23 3 L26 22 L29 12 L32 14 H40';
  function shift(seg, dx) {
    return seg.replace(/([HL])(\d+)/g, function (m, c, n) { return c + (Number(n) + dx); });
  }
  function setEcg(holder, pulse) {
    var path = holder.querySelector('.ecg-line path');
    var flat = pulse <= 0;
    path.setAttribute('d', flat ? 'M0 12 H160' : 'M0 14 ' + [0, 40, 80, 120].map(function (dx) { return shift(BEAT, dx); }).join(' '));
    holder.classList.toggle('is-flat', flat);
    // Un battement = 40 unités ; 80 unités défilent par cycle d'animation.
    holder.style.setProperty('--ecg-speed', flat ? '1s' : (2 * 60 / Math.max(30, pulse)).toFixed(2) + 's');
  }

  /* ---------------- Bipeur ---------------- */

  function buzz() {
    pagerEl.classList.remove('is-buzz');
    void pagerEl.offsetWidth; // relance l'animation
    pagerEl.classList.add('is-buzz');
  }

  function expand() {
    pagerEl.classList.remove('is-mini');
    clearTimeout(pagerTimer);
    pagerTimer = setTimeout(function () { pagerEl.classList.add('is-mini'); }, PAGER_FULL_MS);
  }

  function statusText(c) {
    if (c.mine || c.status === 'mine') return tr('call_status_mine');
    if (c.status === 'taken') return tr('call_status_taken', c.medic || '');
    var ago = int(c.ago);
    return tr('call_status_pending') + ' · ' + (ago <= 0 ? tr('call_age_now') : tr('call_age', ago));
  }

  function renderPager(data, silent) {
    data = data || {};
    lastPager = data;
    var calls = (Array.isArray(data.calls) ? data.calls : []).filter(Boolean);

    // Un seul appel affiché : le plus récent en attente.
    var shown = null, isNew = false, current = {};
    calls.forEach(function (c) {
      if (!shown && c.status === 'pending') shown = c;
      current[c.id] = true;
      if (!seen[c.id]) isNew = true;
    });
    seen = current;

    if (!shown) {
      clearTimeout(pagerTimer);
      if (!isHidden(pagerEl)) fade(pagerEl, false);
      return;
    }

    var more = calls.length - 1;
    var mine = !!(shown.mine || shown.status === 'mine');

    $('pagerCall').textContent = tr('pager_call', int(shown.id));
    $('pagerMore').textContent = more > 0 ? tr('pager_more', more) : '';
    pagerEl.classList.toggle('has-more', more > 0);
    $('pagerLed').classList.toggle('is-on', !mine);
    $('pagerStreet').textContent = shown.street || '';
    $('pagerSep').hidden = !shown.street;
    $('pagerDist').textContent = tr('call_distance', int(shown.distance));
    var status = $('pagerStatus');
    status.textContent = statusText(shown);
    status.classList.toggle('is-mine', mine);
    $('pagerKey').textContent = data.acceptKey || 'Y';
    $('pagerKeyRow').hidden = false;

    var wasHidden = isHidden(pagerEl);
    if (wasHidden) fade(pagerEl, true);
    if (silent) return;
    if (isNew || wasHidden) {
      expand();
      buzz();
      if (data.sound) play('pager', data.volume);
    }
  }

  /* ---------------- Diagnostic v1 (message 'diagnosis', gardé) ---------------- */

  function hideDiag() {
    clearTimeout(diagTimer);
    diagTimer = null;
    if (!isHidden(diagEl)) fade(diagEl, false);
  }

  function setLine(li, text, bad) {
    li.querySelector('span').textContent = text;
    li.classList.toggle('is-bad', !!bad);
  }

  // Valeur de chaque zone (sans détail : le torse reflète la santé générale).
  function zoneValues(d) {
    var health = clamp(d.health);
    var zones = d.zones && typeof d.zones === 'object' ? d.zones : null;
    var out = {};
    ZONES.forEach(function (z) {
      var raw = zones ? zones[z] : undefined;
      out[z] = (raw === undefined || raw === null) ? (!zones && z === 'torso' ? health : 100) : clamp(raw);
    });
    return out;
  }

  function paintZone(node, v) {
    node.classList.toggle('is-light', v < 85 && v >= 50);
    node.classList.toggle('is-severe', v < 50);
  }

  function pulseOf(d, dead) {
    var pulse = Number(d.pulse);
    if (!isFinite(pulse)) pulse = dead ? 0 : Math.round(65 + (100 - clamp(d.health)) * 0.5);
    return Math.max(0, Math.round(pulse));
  }

  function startTimer(ms) {
    var ring = $('diagTimer');
    ring.style.transition = 'none';
    ring.style.strokeDashoffset = '0';
    void ring.getBoundingClientRect();
    ring.style.transition = 'stroke-dashoffset ' + ms + 'ms linear';
    ring.style.strokeDashoffset = '50.27';
  }

  function renderDiag(d) {
    d = d || {};
    if (d.show === false) { hideDiag(); return; }
    var vals = zoneValues(d);
    ZONES.forEach(function (z) { paintZone($('z-' + z), vals[z]); });

    var dead = !!(d.unconscious || d.dead);
    var pulse = pulseOf(d, dead);
    setLine($('vConscious'), tr(dead ? 'diag_unconscious' : 'diag_conscious'), dead);
    setLine($('vPulse'), pulse > 0 ? tr('diag_pulse', pulse) : tr('diag_pulse_none'), pulse <= 0 || pulse < 45 || pulse > 120);
    setLine($('vBleed'), tr(d.bleeding ? 'diag_bleeding' : 'diag_no_bleeding'), !!d.bleeding);
    setEcg($('vPulse'), pulse);

    var ms = Number(d.duration) > 0 ? Number(d.duration) : DIAG_MS;
    fade(diagEl, true);
    startTimer(ms);
    clearTimeout(diagTimer);
    diagTimer = setTimeout(hideDiag, ms);
  }

  /* ---------------- Soins : silhouette cliquable + gestes ---------------- */

  var care = { data: null, pick: null, zones: {} };

  // Silhouette v1 réutilisée : copie sans id, zones marquées par data-zone.
  (function buildCareBody() {
    var svg = $('bodySvg').cloneNode(true);
    svg.removeAttribute('id');
    ZONES.forEach(function (z) {
      var path = svg.querySelector('#z-' + z);
      path.removeAttribute('id');
      path.setAttribute('data-zone', z);
      care.zones[z] = path;
      path.addEventListener('click', function () {
        if (!care.data) return;
        care.pick = care.pick === z ? null : z;
        drawCare();
      });
    });
    $('careFigure').appendChild(svg);
  })();

  // Gestes utiles pour la zone choisie (purement visuel, rien n'est envoyé à Lua).
  function suggestions(diag, vals, dead) {
    var s = {};
    var z = care.pick;
    if (!z) return s;
    if (BANDAGE_ZONES[z] && diag.bleeding) s.bandage = true;
    if (z === 'torso' && dead) s.revive = true;
    if (vals[z] < 50) s.kit = true;
    return s;
  }

  function drawCare() {
    var d = care.data;
    if (!d) return;
    var diag = d.diag && typeof d.diag === 'object' ? d.diag : {};
    var vals = zoneValues(diag);
    var dead = !!(diag.dead || diag.unconscious);

    ZONES.forEach(function (z) {
      paintZone(care.zones[z], vals[z]);
      care.zones[z].classList.toggle('is-picked', care.pick === z);
    });
    careEl.classList.toggle('has-pick', !!care.pick);

    var line = $('careZone');
    if (care.pick) fill(line, 'care_zone', tr('part_' + PART[care.pick]), vals[care.pick]);
    else line.textContent = tr('care_zone_pick');
    line.classList.toggle('is-picked', !!care.pick);
    line.classList.toggle('is-bad', !!care.pick && vals[care.pick] < 50);

    var pulse = pulseOf(diag, dead);
    setLine($('cConscious'), tr(dead ? 'diag_unconscious' : 'diag_conscious'), dead);
    setLine($('cPulse'), pulse > 0 ? tr('diag_pulse', pulse) : tr('diag_pulse_none'), pulse <= 0 || pulse < 45 || pulse > 120);
    setLine($('cBleed'), tr(diag.bleeding ? 'diag_bleeding' : 'diag_no_bleeding'), !!diag.bleeding);
    setEcg($('cPulse'), pulse);
    $('cBagged').hidden = !diag.bagged;

    var hint = suggestions(diag, vals, dead);
    var list = $('careActions');
    clear(list);
    (Array.isArray(d.actions) ? d.actions : []).forEach(function (a) {
      if (!a || !has(ACTIONS, a.id)) return;
      var btn = el('button', 'ems-act pop-glass-field', list);
      btn.type = 'button';
      btn.disabled = !a.enabled;
      btn.classList.toggle('is-suggest', !!(a.enabled && hint[a.id]));
      el('span', 'ems-act-label', btn, 'menu_' + a.id);
      el('span', 'ems-act-hint', btn, 'menu_hint_' + a.id);
      btn.addEventListener('click', function () {
        if (btn.disabled || !care.data) return;
        care.data = null; // un seul envoi
        Pop.post('careAction', { id: a.id });
        closePanel('care');
      });
    });
  }

  function renderCare(d) {
    d = d || {};
    if (d.show === false) { care.data = null; closePanel('care'); return; }
    if (isHidden(careEl)) care.pick = null; // nouvelle ouverture : aucune zone choisie
    care.data = d;
    drawCare();
    openPanel('care');
  }

  $('careClose').addEventListener('click', function () { Pop.post('close'); hideFocus(); });

  /* ---------------- Sac médical ---------------- */

  var bag = { stock: {}, max: {}, pending: false };

  function counts(t) {
    var out = {};
    if (t && typeof t === 'object') {
      ITEMS.forEach(function (k) { if (t[k] !== undefined && t[k] !== null) out[k] = Math.max(0, int(t[k])); });
    }
    return out;
  }

  function drawBag() {
    var list = $('bagList');
    clear(list);
    ITEMS.forEach(function (key) {
      if (bag.stock[key] === undefined) return; // objet désactivé : non envoyé
      var n = bag.stock[key];
      var max = Math.max(1, bag.max[key] || n);
      var row = el('div', 'ems-row pop-glass-field', list);
      row.classList.toggle('is-empty', n <= 0);
      var top = el('div', 'ems-row-top', row);
      el('span', 'ems-row-name', top, 'item_' + key);
      fill(el('span', 'ems-row-meta', top), 'bag_left', n);
      var bottom = el('div', 'ems-row-bottom', row);
      var gauge = el('div', 'ems-gauge', bottom);
      el('i', '', gauge).style.transform = 'scaleX(' + Math.min(1, n / max) + ')';
      var btn = el('button', 'ems-btn', bottom, 'bag_take');
      btn.type = 'button';
      btn.disabled = n <= 0 || bag.pending;
      btn.addEventListener('click', function () {
        if (btn.disabled) return;
        bag.pending = true;
        drawBag();
        Pop.post('bagTake', { key: key }).then(function (r) {
          bag.pending = false;
          if (r && r.ok && r.stock) {
            var s = counts(r.stock);
            Object.keys(s).forEach(function (k) { if (bag.stock[k] !== undefined) bag.stock[k] = s[k]; });
          }
          drawBag();
        });
      });
    });
  }

  function renderBag(d) {
    d = d || {};
    if (d.show === false) { closePanel('bag'); return; }
    bag.stock = counts(d.stock);
    bag.max = counts(d.max);
    bag.pending = false;
    drawBag();
    openPanel('bag');
  }

  /* ---------------- Pharmacie ---------------- */

  var pharm = { items: [], max: 1, pay: 'society', amount: {}, pending: false };

  function drawPharmacy() {
    var list = $('pharmacyList');
    clear(list);
    pharm.items.forEach(function (it) {
      var key = it.key;
      var n = pharm.amount[key] || 1;
      var row = el('div', 'ems-row pop-glass-field', list);
      var top = el('div', 'ems-row-top', row);
      el('span', 'ems-row-name', top, 'item_' + key);
      fill(el('span', 'ems-row-meta', top), 'price', it.price);
      var bottom = el('div', 'ems-row-bottom', row);
      var step = el('span', 'ems-step pop-glass-chip', bottom);
      var minus = el('button', '', step);
      minus.type = 'button';
      minus.textContent = '\u2212';
      minus.disabled = n <= 1;
      el('bdi', '', step).textContent = String(n);
      var plus = el('button', '', step);
      plus.type = 'button';
      plus.textContent = '+';
      plus.disabled = n >= pharm.max;
      minus.addEventListener('click', function () { pharm.amount[key] = Math.max(1, n - 1); drawPharmacy(); });
      plus.addEventListener('click', function () { pharm.amount[key] = Math.min(pharm.max, n + 1); drawPharmacy(); });
      var buy = el('button', 'ems-btn', bottom, 'pharmacy_buy');
      buy.type = 'button';
      buy.disabled = pharm.pending;
      buy.addEventListener('click', function () {
        if (buy.disabled) return;
        pharm.pending = true;
        drawPharmacy();
        Pop.post('pharmacyBuy', { key: key, amount: n }).then(function () {
          pharm.pending = false;
          drawPharmacy();
        });
      });
    });
    $('pharmacyPay').textContent = tr('pharmacy_pay_' + pharm.pay);
  }

  function renderPharmacy(d) {
    d = d || {};
    if (d.show === false) { closePanel('pharmacy'); return; }
    pharm.max = Math.max(1, int(d.maxAmount) || 1);
    pharm.pay = has(PAY, d.payWith) ? d.payWith : 'society';
    pharm.items = (Array.isArray(d.items) ? d.items : []).filter(function (it) {
      return it && has(ITEMS, it.key) && isFinite(Number(it.price)) && Number(it.price) >= 0;
    }).map(function (it) { return { key: it.key, price: int(it.price) }; });
    if (isHidden(pharmEl)) pharm.amount = {};
    pharm.pending = false;
    drawPharmacy();
    openPanel('pharmacy');
  }

  /* ---------------- Radio et statut ---------------- */

  var radio = { channel: null, status: null, units: [], pending: false };
  var chips = radioEl.querySelectorAll('[data-status]');

  function drawRadio() {
    var ch = $('radioChannel');
    if (radio.channel !== null) fill(ch, 'radio_channel', radio.channel);
    else ch.textContent = tr('radio_no_channel');

    Array.prototype.forEach.call(chips, function (c) {
      c.classList.toggle('is-active', c.getAttribute('data-status') === radio.status);
    });

    var list = $('radioUnits');
    clear(list);
    var others = radio.units.filter(function (u) { return u && !u.mine; });
    if (!others.length) {
      el('li', 'is-none', list, 'units_none');
      return;
    }
    others.forEach(function (u) {
      var li = el('li', '', list);
      el('i', 's-dot is-' + (has(STATUSES, u.status) ? u.status : 'break'), li);
      var text = el('span', 'ems-unit-text', li);
      el('bdi', 'ems-unit-name', text).textContent = String(u.name || '');
      if (u.station) el('bdi', 'ems-unit-station', text).textContent = String(u.station);
    });
  }

  function renderRadio(d) {
    d = d || {};
    if (d.show === false) { closePanel('radio'); return; }
    radio.channel = (d.channel === null || d.channel === undefined || !isFinite(Number(d.channel))) ? null : int(d.channel);
    if (has(STATUSES, d.status)) radio.status = d.status;
    radio.units = Array.isArray(d.units) ? d.units : [];
    drawRadio();
    openPanel('radio'); // déjà ouvert : seul le contenu change
  }

  Array.prototype.forEach.call(chips, function (c) {
    c.addEventListener('click', function () {
      var status = c.getAttribute('data-status');
      if (radio.pending || status === radio.status || !has(STATUSES, status)) return;
      radio.pending = true;
      Pop.post('setStatus', { status: status }).then(function (r) {
        radio.pending = false;
        if (r && r.ok && has(STATUSES, r.status)) {
          radio.status = r.status;
          drawRadio();
        }
      });
    });
  });

  /* ---------------- Moniteur (réanimation) ---------------- */

  var mon = { mode: null, bpm: 0, beat: null, hide: null, flash: null, vol: null };

  // Place le moniteur juste au-dessus de la barre de progression du kit.
  function mountMonitor() {
    if (monEl.mounted) return;
    var hud = document.querySelector('.pop-hud');
    var progress = hud && hud.querySelector('.pop-progress');
    if (progress) {
      hud.insertBefore(monEl, progress);
      monEl.classList.remove('is-floating');
      monEl.mounted = true;
    } else {
      monEl.classList.add('is-floating');
    }
  }

  function drawMonitorValue() {
    var value = $('monValue');
    if (mon.mode === 'pulse') fill(value, 'diag_pulse', mon.bpm);
    else value.textContent = tr('diag_pulse_none');
    monEl.classList.toggle('is-dead', mon.mode !== 'pulse');
  }

  function stopMonitor() {
    clearInterval(mon.beat);
    clearTimeout(mon.hide);
    clearTimeout(mon.flash);
    mon.beat = mon.hide = null;
    mon.mode = null;
    flatOff();
    monEl.classList.remove('is-shock');
    $('monCharge').style.transition = 'none';
    $('monCharge').style.transform = 'scaleX(0)';
    if (!isHidden(monEl)) fade(monEl, false);
  }

  function renderMonitor(d) {
    d = d || {};
    var mode = d.mode;
    if (mode === 'stop') { stopMonitor(); return; }
    if (!has(['flat', 'charge', 'shock', 'pulse'], mode)) return;
    var v = d.volume !== undefined ? vol(d.volume) : (mon.vol !== null ? mon.vol : volume);
    var sound = d.sound !== false;
    var charge = $('monCharge');

    mountMonitor();
    clearTimeout(mon.hide);
    if (isHidden(monEl)) fade(monEl, true);

    if (mode === 'flat' || mode === 'charge' || mode === 'shock') {
      clearInterval(mon.beat);
      mon.beat = null;
      setEcg($('monTrace'), 0);
    }

    if (mode === 'flat') {
      charge.style.transition = 'none';
      charge.style.transform = 'scaleX(0)';
      if (sound) flatOn(v);
    } else if (mode === 'charge') {
      charge.style.transition = 'none';
      charge.style.transform = 'scaleX(0)';
      void charge.offsetWidth;
      charge.style.transition = 'transform 1600ms linear';
      charge.style.transform = 'scaleX(1)';
      if (sound) play('charge', v);
    } else if (mode === 'shock') {
      flatOff();
      monEl.classList.add('is-shock');
      clearTimeout(mon.flash);
      mon.flash = setTimeout(function () { monEl.classList.remove('is-shock'); }, 120);
      charge.style.transition = 'none';
      charge.style.transform = 'scaleX(0)';
      if (sound) play('shock', v);
    } else if (mode === 'pulse') {
      flatOff();
      mon.bpm = Math.max(30, Math.min(220, int(d.bpm) || 72));
      setEcg($('monTrace'), mon.bpm);
      clearInterval(mon.beat);
      if (sound) {
        play('monitor', v);
        mon.beat = setInterval(function () { play('monitor', v); }, Math.round(60000 / mon.bpm));
      }
      mon.hide = setTimeout(stopMonitor, MONITOR_PULSE_MS);
    }
    mon.mode = mode;
    drawMonitorValue();
  }

  /* ---------------- Puce de touche ---------------- */

  var hintLabel = null;

  function renderHint(d) {
    d = d || {};
    if (!d.show) { hintLabel = null; if (!isHidden(hintEl)) fade(hintEl, false); return; }
    hintLabel = typeof d.label === 'string' ? d.label : '';
    $('hintKey').textContent = String(d.key || 'G').slice(0, 12);
    $('hintLabel').textContent = hintLabel ? tr(hintLabel) : '';
    if (isHidden(hintEl)) fade(hintEl, true);
  }

  /* ---------------- Fermeture ---------------- */

  // Échap (le kit prévient déjà Lua avec 'close') : on cache tout de suite les panneaux avec focus.
  function hideFocus() {
    care.data = null;
    Object.keys(FOCUS).forEach(closePanel);
  }

  Array.prototype.forEach.call(document.querySelectorAll('[data-close]'), function (b) {
    b.addEventListener('click', function () { Pop.post('close'); hideFocus(); });
  });

  window.addEventListener('keydown', function (e) {
    if (e.key === 'Escape') hideFocus();
  });

  /* ---------------- Messages Lua ---------------- */

  Pop.on('pager', function (msg) { renderPager(msg.data); });
  Pop.on('diagnosis', function (msg) { renderDiag(msg.data); });
  Pop.on('care', function (msg) { renderCare(msg.data); });
  Pop.on('bag', function (msg) { renderBag(msg.data); });
  Pop.on('pharmacy', function (msg) { renderPharmacy(msg.data); });
  Pop.on('radio', function (msg) { renderRadio(msg.data); });
  Pop.on('monitor', function (msg) { renderMonitor(msg.data); });
  Pop.on('hint', function (msg) { renderHint(msg.data); });
  Pop.on('sound', function (msg) {
    var d = msg.data || {};
    if (d.volume !== undefined) { volume = vol(d.volume); mon.vol = volume; }
    if (typeof d.name === 'string') play(d.name, d.volume);
  });

  // Changement de langue : textes formatés recalculés sans re-sonner.
  Pop.on('pop:locale', function () {
    if (lastPager) renderPager(lastPager, true);
    if (care.data && !isHidden(careEl)) drawCare();
    if (!isHidden(bagEl)) drawBag();
    if (!isHidden(pharmEl)) drawPharmacy();
    if (!isHidden(radioEl)) drawRadio();
    if (mon.mode) drawMonitorValue();
    if (hintLabel) $('hintLabel').textContent = tr(hintLabel);
  });
})();
