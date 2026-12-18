/* pop_ems : NUI (bipeur d'appels, diagnostic). Vanilla JS, s'appuie sur kit/pop.js. */
(function () {
  'use strict';

  var $ = function (id) { return document.getElementById(id); };
  var PAGER_FULL_MS = 8000;
  var DIAG_MS = 6000;
  var ZONES = ['head', 'torso', 'larm', 'rarm', 'lleg', 'rleg'];

  var pagerEl = $('pager');
  var diagEl = $('diag');
  var pagerTimer = null, diagTimer = null;
  var seen = {};          // ids d'appels déjà signalés (bip + vibration une seule fois)
  var lastPager = null;
  var audioCtx = null;

  // Texte traduit ; '%%' (format Lua) devient '%'.
  function tr() {
    return Pop.t.apply(null, arguments).replace(/%%/g, '%');
  }

  function int(v) {
    v = Number(v);
    return isFinite(v) ? Math.round(v) : 0;
  }

  function clamp(v) { return Math.max(0, Math.min(100, int(v))); }

  // Fondu 150 ms (kit) puis retrait du flux.
  function fade(node, visible) {
    clearTimeout(node.fadeTimer);
    if (visible) {
      node.classList.remove('pop-hidden');
      void node.offsetWidth; // applique display avant de lancer le fondu
      Pop.show(node, true);
    } else {
      Pop.show(node, false);
      node.fadeTimer = setTimeout(function () { node.classList.add('pop-hidden'); }, 160);
    }
  }

  function isHidden(node) { return node.classList.contains('pop-hidden'); }

  /* ---------------- Son : bip court (WebAudio, aucun fichier) ---------------- */

  function beep(volume) {
    var Ctx = window.AudioContext || window.webkitAudioContext;
    if (!Ctx) return;
    try {
      audioCtx = audioCtx || new Ctx();
      if (audioCtx.state === 'suspended') audioCtx.resume();
      var vol = Math.max(0, Math.min(1, Number(volume)));
      if (!isFinite(vol)) vol = 0.3;
      var t = audioCtx.currentTime;
      [0, 0.14].forEach(function (offset) { // double bip de bipeur, 90 ms chacun
        var osc = audioCtx.createOscillator();
        var gain = audioCtx.createGain();
        osc.type = 'square';
        osc.frequency.value = 2200;
        gain.gain.setValueAtTime(0, t + offset);
        gain.gain.linearRampToValueAtTime(vol * 0.25, t + offset + 0.005);
        gain.gain.setValueAtTime(vol * 0.25, t + offset + 0.085);
        gain.gain.linearRampToValueAtTime(0, t + offset + 0.09);
        osc.connect(gain);
        gain.connect(audioCtx.destination);
        osc.start(t + offset);
        osc.stop(t + offset + 0.1);
      });
    } catch (e) { /* son facultatif */ }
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

    // Aucun appel en attente : bipeur caché (pas de mode réduit).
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
      if (data.sound) beep(data.volume);
    }
  }

  /* ---------------- Diagnostic ---------------- */

  function hideDiag() {
    clearTimeout(diagTimer);
    diagTimer = null;
    if (!isHidden(diagEl)) fade(diagEl, false);
  }

  function setLine(id, text, bad) {
    var span = $(id);
    span.textContent = text;
    span.parentNode.classList.toggle('is-bad', !!bad);
  }

  /* Tracé d'ECG : battements réguliers, ou ligne plate sans pouls. Deux périodes pour défiler sans à-coup. */
  var BEAT = 'H14 L17 9 L20 14 L23 3 L26 22 L29 12 L32 14 H40';
  function setEcg(pulse) {
    var li = $('vPulse');
    var flat = pulse <= 0;
    $('ecgPath').setAttribute('d', flat ? 'M0 12 H160' : 'M0 14 ' + [0, 40, 80, 120].map(function (dx) { return shift(BEAT, dx); }).join(' '));
    li.classList.toggle('is-flat', flat);
    // Un battement = 40 unités ; 80 unités défilent par cycle d'animation.
    li.style.setProperty('--ecg-speed', flat ? '1s' : (2 * 60 / Math.max(30, pulse)).toFixed(2) + 's');
  }
  function shift(seg, dx) {
    return seg.replace(/([HL])(\d+)/g, function (m, c, n) { return c + (Number(n) + dx); });
  }

  // Anneau de temps restant avant la fermeture automatique.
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
    if (d.show === false) { clearTimeout(diagTimer); hideDiag(); return; }
    var health = clamp(d.health);
    var zones = d.zones && typeof d.zones === 'object' ? d.zones : null;

    ZONES.forEach(function (z) {
      var raw = zones ? zones[z] : undefined;
      // Sans détail des zones : le torse reflète la santé générale.
      var v = (raw === undefined || raw === null) ? (!zones && z === 'torso' ? health : 100) : clamp(raw);
      var node = $('z-' + z);
      node.classList.toggle('is-light', v < 85 && v >= 50);
      node.classList.toggle('is-severe', v < 50);
    });

    var pulse = Number(d.pulse);
    if (!isFinite(pulse)) pulse = d.unconscious ? 0 : Math.round(65 + (100 - health) * 0.5);
    pulse = Math.max(0, Math.round(pulse));

    setLine('diagConscious', tr(d.unconscious ? 'diag_unconscious' : 'diag_conscious'), !!d.unconscious);
    setLine('diagPulse', pulse > 0 ? tr('diag_pulse', pulse) : tr('diag_pulse_none'), pulse <= 0 || pulse < 45 || pulse > 120);
    setLine('diagBleed', tr(d.bleeding ? 'diag_bleeding' : 'diag_no_bleeding'), !!d.bleeding);
    setEcg(pulse);

    var ms = Number(d.duration) > 0 ? Number(d.duration) : DIAG_MS;
    fade(diagEl, true);
    startTimer(ms);
    clearTimeout(diagTimer);
    diagTimer = setTimeout(hideDiag, ms);
  }

  /* ---------------- Messages Lua ---------------- */

  Pop.on('pager', function (msg) { renderPager(msg.data); });
  Pop.on('diagnosis', function (msg) { renderDiag(msg.data); });

  // Changement de langue : textes formatés recalculés sans re-sonner.
  Pop.on('pop:locale', function () {
    if (lastPager) renderPager(lastPager, true);
  });
})();
