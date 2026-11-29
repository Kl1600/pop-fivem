/* pop_mechanic NUI : tablette de diagnostic, ticket papier, sons générés (Web Audio).
 * Vanilla JS, hors ligne. Textes : data-i18n + t() (table de langue reçue du Lua). */
(function () {
  'use strict';

  const $ = (id) => document.getElementById(id);
  const t = (...args) => Pop.t(...args);
  const STATUSES = ['ok', 'worn', 'critical'];
  const REASONS = ['paid', 'refused', 'expired', 'cancelled'];
  const SVG_NS = 'http://www.w3.org/2000/svg';

  /* ---------------- Outils ---------------- */

  function applyI18n(root) {
    (root || document).querySelectorAll('[data-i18n]').forEach((el) => {
      el.textContent = t(el.getAttribute('data-i18n'));
    });
  }

  // Une table Lua vide arrive en [] : on normalise.
  const toArray = (v) => (Array.isArray(v) ? v : (v && typeof v === 'object' ? Object.values(v) : []));
  const toObject = (v) => (v && typeof v === 'object' && !Array.isArray(v) ? v : {});
  const int = (v) => { const n = Number(v); return Number.isFinite(n) ? Math.floor(n) : 0; };
  const isInt = (v) => Number.isInteger(Number(v)) && v !== null && v !== '';
  const money = (n) => t('price', int(n));

  function node(tag, cls, text) {
    const el = document.createElement(tag);
    if (cls) el.className = cls;
    if (text !== undefined) el.textContent = text;
    return el;
  }
  function clear(el) { while (el.firstChild) el.removeChild(el.firstChild); }

  // Erreur renvoyée par le Lua : une clé de langue (paramètres facultatifs dans args).
  function errorText(r) {
    const key = (r && typeof r.error === 'string') ? r.error : 'error';
    const args = r && Array.isArray(r.args) ? r.args : [];
    return t(key, ...args).replace(/\s*%[sd]/g, '').trim();
  }

  // Roue : 'wheel_front' / 'wheel_rear' pour un 2 roues, sinon 'wheel_<index>' (même règle que le Lua).
  function wheelKey(index, wheels) {
    if (int(wheels) === 2) return int(index) === 0 ? 'wheel_front' : 'wheel_rear';
    return 'wheel_' + int(index);
  }
  function lineLabel(line, wheels) {
    if (line.type === 'diagnostic') return t('line_diagnostic');
    if (line.type === 'tyre') return t('line_tyre', t(wheelKey(line.wheel, wheels)));
    return t('sys_' + line.type);
  }
  const doneKey = (line) => (line.type === 'tyre' ? 'tyre_' + int(line.wheel) : line.type);

  /* ---------------- Sons (Web Audio, générés à la première lecture) ---------------- */

  const Sound = (() => {
    let ctx = null;
    let loopSrc = null;
    const cache = {};

    function makeBuffer(seconds, fill) {
      const sr = ctx.sampleRate;
      const buf = ctx.createBuffer(1, Math.floor(sr * seconds), sr);
      const d = buf.getChannelData(0);
      fill(d, sr);
      for (let i = 0; i < d.length; i++) d[i] = Math.max(-1, Math.min(1, d[i]));
      return buf;
    }

    // Clic métallique : bruit très court + résonance amortie.
    function click(d, sr, at, amp, ring, ringDecay, noiseDecay) {
      const start = Math.floor(at * sr);
      const end = Math.min(d.length, start + Math.floor(sr * Math.max(ringDecay, noiseDecay) * 6));
      for (let i = Math.max(0, start); i < end; i++) {
        const dt = (i - start) / sr;
        d[i] += amp * ((Math.random() * 2 - 1) * Math.exp(-dt / noiseDecay) +
          0.6 * Math.sin(2 * Math.PI * ring * dt) * Math.exp(-dt / ringDecay));
      }
    }

    const GENERATORS = {
      // Cliquet : deux séries de 5 crans par seconde (boucle).
      ratchet: () => makeBuffer(1.0, (d, sr) => {
        [0, 0.5].forEach((base) => {
          for (let k = 0; k < 5; k++) click(d, sr, base + 0.04 + k * 0.07, 0.55 - k * 0.04, 3200 - k * 120, 0.01, 0.003);
        });
      }),
      // Soudure : souffle aigu + grésillements + léger bourdonnement 100 Hz (200 périodes : boucle sans raccord).
      weld: () => makeBuffer(2.0, (d, sr) => {
        let prev = 0;
        let lp = 0;
        for (let i = 0; i < d.length; i++) {
          const w = Math.random() * 2 - 1;
          lp += ((w - prev) - lp) * 0.5;
          prev = w;
          d[i] = lp * 0.18 + 0.03 * Math.sin(2 * Math.PI * 100 * i / sr);
        }
        for (let k = 0; k < 70; k++) click(d, sr, Math.random() * 1.95, 0.15 + Math.random() * 0.35, 5000 + Math.random() * 3000, 0.002, 0.0015);
      }),
      // Bip de fin de lecture : deux tons courts.
      beep: () => makeBuffer(0.3, (d, sr) => {
        [[0, 0.08], [0.13, 0.21]].forEach(([a, b]) => {
          for (let i = Math.floor(a * sr); i < Math.floor(b * sr); i++) {
            const s = i / sr;
            const env = Math.max(0, Math.min(1, (s - a) / 0.005, (b - s) / 0.01));
            d[i] += 0.45 * env * Math.sin(2 * Math.PI * 1760 * s);
          }
        });
      }),
      // Imprimante à ticket : moteur + deux passes d'aiguilles.
      print: () => makeBuffer(0.9, (d, sr) => {
        for (let i = 0; i < d.length; i++) {
          const s = i / sr;
          const env = Math.max(0, Math.min(1, s / 0.05, (0.9 - s) / 0.08));
          d[i] += 0.04 * env * Math.sin(2 * Math.PI * 90 * s);
        }
        [[0.05, 0.38], [0.48, 0.8]].forEach(([a, b]) => {
          for (let x = a; x < b; x += 1 / 110) click(d, sr, x, 0.22, 2400, 0.002, 0.0012);
        });
      })
    };

    function ensure() {
      if (!ctx) {
        const AC = window.AudioContext || window.webkitAudioContext;
        if (!AC) return false;
        ctx = new AC();
      }
      if (ctx.state === 'suspended') ctx.resume();
      return true;
    }

    function stop() {
      if (!loopSrc) return;
      try { loopSrc.stop(); } catch (e) { /* déjà arrêté */ }
      loopSrc = null;
    }

    function play(name, volume, loop) {
      if (!Object.prototype.hasOwnProperty.call(GENERATORS, name)) return;
      const vol = Math.max(0, Math.min(1, Number(volume) || 0));
      if (vol <= 0 || !ensure()) return;
      if (!cache[name]) cache[name] = GENERATORS[name]();

      const src = ctx.createBufferSource();
      const gain = ctx.createGain();
      src.buffer = cache[name];
      src.loop = !!loop;
      gain.gain.value = vol;
      src.connect(gain);
      gain.connect(ctx.destination);
      if (loop) { stop(); loopSrc = src; } // un seul son en boucle à la fois
      src.onended = () => { gain.disconnect(); if (loopSrc === src) loopSrc = null; };
      src.start();
    }

    return { play, stop };
  })();

  Pop.on('sound:play', (d) => Sound.play(d.name, d.volume, d.loop));
  Pop.on('sound:stop', () => Sound.stop());

  /* ---------------- Tablette de diagnostic ---------------- */

  const tablet = $('tablet');
  const car = $('car');
  const T = { quote: null, checked: new Set(), players: [], target: null, zone: null, sending: false, loading: false, token: 0 };

  const WHEEL_POS = {
    car: { 0: [18, 62], 1: [166, 62], 2: [18, 162], 3: [166, 162], 4: [18, 252], 5: [166, 252] },
    bike: { 0: [92, 2], 4: [92, 306] }
  };
  // Centres des coches (x = 100 : la mise à l'échelle des motos ne les déplace pas).
  const CENTERS = { engine: [100, 66], body: [100, 136], battery: [100, 202], tank: [100, 302] };

  const wheelsOf = (q) => int(q.wheels) || 4;
  function visibleWheels(n) {
    if (n === 2) return [0, 4];
    if (n >= 6) return [0, 1, 2, 3, 4, 5];
    return [0, 1, 4, 5];
  }

  function zoneState(zone) {
    const sys = toObject(T.quote.systems);
    const done = toObject(T.quote.done);
    if (zone.indexOf('wheel-') === 0) {
      const i = int(zone.slice(6));
      const burst = toArray(toObject(sys.tyres).burst).map(int);
      return { status: burst.indexOf(i) !== -1 ? 'critical' : 'ok', done: !!done['tyre_' + i] };
    }
    const s = toObject(sys[zone]).status;
    return { status: STATUSES.indexOf(s) !== -1 ? s : 'ok', done: !!done[zone] };
  }

  function zoneName(zone) {
    if (zone.indexOf('wheel-') === 0) return t('line_tyre', t(wheelKey(int(zone.slice(6)), wheelsOf(T.quote))));
    return t('sys_' + zone);
  }

  function shownZones() {
    const q = T.quote;
    const zones = ['engine', 'body', q.electric ? 'battery' : 'tank'];
    visibleWheels(wheelsOf(q)).forEach((i) => zones.push('wheel-' + i));
    return zones;
  }

  function renderCar() {
    const bike = wheelsOf(T.quote) === 2;
    const shown = shownZones();
    const checks = $('checks');
    clear(checks);

    if (bike) $('shell').setAttribute('transform', 'translate(100 0) scale(0.42 1) translate(-100 0)');
    else $('shell').removeAttribute('transform');
    car.classList.toggle('is-bike', bike);

    car.querySelectorAll('[data-zone]').forEach((el) => {
      const zone = el.getAttribute('data-zone');
      if (shown.indexOf(zone) === -1) { el.setAttribute('class', 'zone is-off'); return; }

      let center = CENTERS[zone];
      if (zone.indexOf('wheel-') === 0) {
        const p = (bike ? WHEEL_POS.bike : WHEEL_POS.car)[int(zone.slice(6))];
        const h = bike ? 52 : 42;
        el.setAttribute('x', p[0]);
        el.setAttribute('y', p[1]);
        el.setAttribute('height', h);
        center = [p[0] + 8, p[1] + h / 2];
      }

      const st = zoneState(zone);
      el.setAttribute('class', 'zone ' + (st.done ? 'z-done' : 'z-' + st.status) + (T.zone === zone ? ' is-selected' : ''));
      if (st.done && center) {
        const path = document.createElementNS(SVG_NS, 'path');
        path.setAttribute('d', 'M' + (center[0] - 5) + ' ' + center[1] + ' l3.5 3.5 l7 -7');
        checks.appendChild(path);
      }
    });
  }

  function renderZoneInfo() {
    const zone = T.zone && shownZones().indexOf(T.zone) !== -1 ? T.zone : null;
    if (!zone) {
      $('zone-name').textContent = t('ui_touch_zone');
      $('zone-status').textContent = '';
      return;
    }
    const st = zoneState(zone);
    $('zone-name').textContent = zoneName(zone);
    $('zone-status').textContent = st.done ? t('ui_done') : t('status_' + st.status);
  }

  function renderHeader() {
    const q = T.quote;
    $('tab-model').textContent = q.model ? String(q.model) : '';
    $('tab-plate').textContent = q.plate ? String(q.plate) : '';
    const place = $('tab-place');
    place.textContent = t(q.inWorkshop ? 'ui_workshop' : 'ui_field');
    place.classList.toggle('is-accent', !!q.inWorkshop);

    const hasMileage = q.mileage !== null && q.mileage !== undefined && Number.isFinite(Number(q.mileage));
    const hasFuel = q.fuel !== null && q.fuel !== undefined && Number.isFinite(Number(q.fuel));
    $('tab-mileage').hidden = !hasMileage;
    $('tab-fuel').hidden = !hasFuel;
    $('tab-info').hidden = !hasMileage && !hasFuel;
    if (hasMileage) $('tab-mileage-v').textContent = t('ui_mileage_value', Math.round(Number(q.mileage)));
    if (hasFuel) $('tab-fuel-v').textContent = Math.round(Number(q.fuel)) + ' %';
  }

  function renderTotal() {
    const total = toArray(T.quote.lines).reduce((sum, l) => sum + (T.checked.has(int(l.id)) ? int(l.amount) : 0), 0);
    $('quote-total').textContent = money(total);
  }

  function renderSend() {
    $('send').disabled = T.sending || T.checked.size === 0 || T.target === null;
  }

  function renderQuote() {
    const q = T.quote;
    const list = $('quote-lines');
    const lines = toArray(q.lines);
    const done = toObject(q.done);
    const wheels = wheelsOf(q);
    clear(list);

    lines.forEach((line) => {
      const id = int(line.id);
      const li = node('li');
      const label = node('label', 'q-label');
      const cb = document.createElement('input');
      cb.type = 'checkbox';
      cb.checked = T.checked.has(id);
      cb.addEventListener('change', () => {
        if (cb.checked) T.checked.add(id); else T.checked.delete(id);
        renderTotal();
        renderSend();
      });
      label.appendChild(cb);
      label.appendChild(node('span', 'q-name', lineLabel(line, wheels)));
      if (done[doneKey(line)]) label.appendChild(node('span', 'badge is-accent', t('ui_done')));
      label.appendChild(node('span', 'q-amount', money(line.amount)));
      li.appendChild(label);
      list.appendChild(li);
    });

    $('quote-empty').hidden = lines.some((l) => l.type !== 'diagnostic');
    renderTotal();
  }

  function renderPlayers() {
    const list = $('customers');
    clear(list);
    T.players.forEach((p) => {
      const id = int(p.id);
      const li = node('li');
      const btn = node('button', 'btn cust' + (T.target === id ? ' is-selected' : ''));
      btn.type = 'button';
      btn.appendChild(node('span', 'cust-name', p.name !== undefined && p.name !== null ? String(p.name) : String(id)));
      if (p.hasKey) btn.appendChild(node('span', 'badge is-accent', t('ui_key_holder')));
      btn.addEventListener('click', () => { T.target = id; renderPlayers(); renderSend(); });
      li.appendChild(btn);
      list.appendChild(li);
    });
    $('customers-empty').hidden = T.loading || T.players.length > 0;
  }

  function setPlayers(list) {
    T.players = toArray(list).filter((p) => p && isInt(p.id)).slice(0, 8);
    if (!T.players.some((p) => int(p.id) === T.target)) {
      const holder = T.players.find((p) => p.hasKey); // présélection : celui qui a les clés
      T.target = holder ? int(holder.id) : null;
    }
  }

  function setTabletError(text) {
    $('tab-error').textContent = text || '';
    $('tab-error').hidden = !text;
  }

  function renderTablet() {
    if (!T.quote) return;
    renderHeader();
    renderCar();
    renderZoneInfo();
    renderQuote();
    renderPlayers();
    renderSend();
  }

  function hideTablet() {
    T.token++; // ignore les réponses en vol
    T.sending = false;
    Pop.show(tablet, false);
  }

  Pop.on('tablet:open', (d) => {
    if (d.locale) Pop.setLocale(d.locale);
    const q = toObject(d.data);
    const ids = toArray(q.lines).map((l) => int(l.id));
    const same = T.quote && T.quote.quoteId === q.quoteId;

    if (same) T.checked = new Set(ids.filter((id) => T.checked.has(id)));
    else { T.checked = new Set(ids); T.zone = null; T.target = null; }

    T.quote = q;
    T.sending = false;
    T.players = [];
    T.loading = true;
    setTabletError('');
    renderTablet();
    Pop.show(tablet, true);

    const token = ++T.token;
    // q.players : aperçu hors jeu uniquement (le Lua ne l'envoie pas).
    const load = Array.isArray(q.players) ? Promise.resolve({ players: q.players }) : Pop.post('getPlayers', {});
    load.then((r) => {
      if (token !== T.token) return;
      T.loading = false;
      setPlayers(r && r.players);
      renderPlayers();
      renderSend();
    });
  });

  Pop.on('tablet:close', hideTablet);

  car.addEventListener('click', (e) => {
    const el = e.target.closest('[data-zone]');
    if (!el || !T.quote || el.classList.contains('is-off')) return;
    T.zone = el.getAttribute('data-zone');
    renderCar();
    renderZoneInfo();
  });

  $('send').addEventListener('click', () => {
    if ($('send').disabled || !T.quote) return;
    const token = T.token;
    const lines = toArray(T.quote.lines).map((l) => int(l.id)).filter((id) => T.checked.has(id));
    T.sending = true;
    renderSend();
    setTabletError('');
    // Aucun montant envoyé : ids de lignes et cible seulement.
    Pop.post('sendInvoice', { quoteId: int(T.quote.quoteId), lines, target: T.target }).then((r) => {
      if (token !== T.token) return;
      T.sending = false;
      renderSend();
      if (!r || !r.ok) setTabletError(errorText(r));
      // ok : le Lua ferme la tablette (tablet:close).
    });
  });

  $('tab-close').addEventListener('click', () => {
    hideTablet();
    Pop.post('close');
  });

  // Échap : le kit envoie déjà 'close' au Lua ; on masque la tablette tout de suite.
  // Le ticket, lui, attend invoiceClosed (refus côté Lua) pour afficher son tampon.
  window.addEventListener('keydown', (e) => {
    if (e.key === 'Escape' && tablet.classList.contains('is-visible')) hideTablet();
  });

  /* ---------------- Ticket papier ---------------- */

  const ticket = $('ticket');
  const choices = Array.from(ticket.querySelectorAll('[data-choice]'));
  const K = { invoice: null, remaining: 0, timer: null, hideTimer: null, fadeTimer: null, closing: false, paying: false, reason: null };

  function clearTicketTimers() {
    clearInterval(K.timer);
    clearTimeout(K.hideTimer);
    clearTimeout(K.fadeTimer);
    K.timer = K.hideTimer = K.fadeTimer = null;
  }

  function setTicketError(text) {
    $('tk-error').textContent = text || '';
    $('tk-error').hidden = !text;
  }

  function renderChoices() {
    const accounts = toArray(K.invoice && K.invoice.accounts);
    choices.forEach((btn) => {
      const c = btn.getAttribute('data-choice');
      btn.hidden = c !== 'refuse' && accounts.indexOf(c) === -1;
      btn.disabled = K.paying || K.closing;
    });
  }

  function renderExpires() {
    $('tk-expires').textContent = t('ui_expires', Math.max(0, K.remaining));
  }

  function renderTicket() {
    const inv = K.invoice;
    if (!inv) return;
    const garage = inv.garage ? String(inv.garage) : '';
    $('tk-garage').textContent = garage;
    $('tk-garage').hidden = !garage;
    $('tk-no').textContent = t('ui_ticket_no', int(inv.id));
    $('tk-mech').textContent = inv.mechanic ? String(inv.mechanic) : '';
    $('tk-plate').textContent = inv.plate ? String(inv.plate) : '';
    $('tk-total').textContent = money(inv.total);

    const list = $('tk-lines');
    clear(list);
    toArray(inv.lines).forEach((line) => {
      const li = node('li', 'tk-line');
      li.appendChild(node('span', 'name', lineLabel(line, inv.wheels)));
      li.appendChild(node('span', 'dots'));
      li.appendChild(node('span', 'amount', money(line.amount)));
      list.appendChild(li);
    });

    const stamp = $('tk-stamp');
    stamp.textContent = K.reason ? t('stamp_' + K.reason) : '';
    stamp.classList.toggle('is-on', !!K.reason);
    renderExpires();
    renderChoices();
  }

  function hideTicket() {
    clearTicketTimers();
    Pop.show(ticket, false);
    K.fadeTimer = setTimeout(() => {
      K.invoice = null;
      K.closing = false;
      K.paying = false;
      K.reason = null;
      clear($('tk-lines'));
      $('tk-stamp').classList.remove('is-on');
      setTicketError('');
    }, 160);
  }

  Pop.on('ticket:open', (d) => {
    if (d.locale) Pop.setLocale(d.locale);
    clearTicketTimers();
    K.invoice = toObject(d.data);
    K.remaining = Math.max(0, int(K.invoice.timeout));
    K.closing = false;
    K.paying = false;
    K.reason = null;
    setTicketError('');
    renderTicket();
    Pop.show(ticket, true);

    // Compte à rebours (affichage seul) ; 3 s après la fin, le ticket se masque seul.
    K.timer = setInterval(() => {
      K.remaining--;
      renderExpires();
      if (K.remaining <= 0) {
        clearInterval(K.timer);
        K.timer = null;
        K.hideTimer = setTimeout(hideTicket, 3000);
      }
    }, 1000);
  });

  Pop.on('ticket:close', (d) => {
    if (!K.invoice || K.closing || int(d.id) !== int(K.invoice.id)) return;
    clearTicketTimers();
    K.closing = true;
    K.reason = REASONS.indexOf(d.reason) !== -1 ? d.reason : 'cancelled';
    setTicketError('');
    renderTicket();
    K.hideTimer = setTimeout(hideTicket, 1200); // tampon visible, puis fondu
  });

  choices.forEach((btn) => {
    btn.addEventListener('click', () => {
      if (!K.invoice || K.paying || K.closing) return;
      const id = int(K.invoice.id);
      K.paying = true;
      setTicketError('');
      renderChoices();
      Pop.post('answerInvoice', { id, choice: btn.getAttribute('data-choice') }).then((r) => {
        if (!K.invoice || int(K.invoice.id) !== id) return;
        K.paying = false;
        if (!r || !r.ok) setTicketError(errorText(r)); // ex. not_enough_money : le ticket reste
        renderChoices();
        // ok : la fermeture arrive par ticket:close.
      });
    });
  });

  /* ---------------- Langue ---------------- */

  // Toute nouvelle table de langue (pop:ready, pop:locale ou message) re-remplit l'interface.
  const baseSetLocale = Pop.setLocale;
  Pop.setLocale = function (table) {
    baseSetLocale(table);
    applyI18n();
    renderTablet();
    renderTicket();
  };

  applyI18n();
})();
