// pop_vehicleshop : catalogue NUI. Textes via T() / data-i18n (i18n.js), aucun texte en dur.
(function () {
  'use strict';

  var RES = typeof GetParentResourceName === 'function' ? GetParentResourceName() : null;
  var LANG = { fr: 'fr-FR', en: 'en-US', es: 'es-ES', de: 'de-DE', ar: 'ar' };
  var CONFIRM_MS = 4000;
  var ROTATE_MS = 50;

  var $ = function (id) { return document.getElementById(id); };
  var el = {
    panel: $('panel'), shopName: $('shopName'), btnClose: $('btnClose'),
    balCash: $('balCash'), balBank: $('balBank'), tabs: $('tabs'),
    list: $('list'), empty: $('empty'), detail: $('detail'),
    vName: $('vName'), vPrice: $('vPrice'), loading: $('loading'),
    sSpeed: $('sSpeed'), sSeats: $('sSeats'),
    bSpeed: $('bSpeed'), bAccel: $('bAccel'), bBrake: $('bBrake'),
    colorName: $('colorName'), colors: $('colors'), payment: $('payment'),
    btnTest: $('btnTest'), btnBuy: $('btnBuy'), noMoney: $('noMoney'),
    testdrive: $('testdrive'), tdTime: $('tdTime'),
    prompt: $('prompt'), promptKey: $('promptKey'), promptLabel: $('promptLabel'),
    progress: $('progress'), pgLabel: $('pgLabel'), pgCancel: $('pgCancel'), pgKey: $('pgKey'), pgFill: $('pgFill'),
    receipt: $('receipt'), rcShop: $('rcShop'), rcVehicle: $('rcVehicle'), rcPlate: $('rcPlate'),
    rcPayment: $('rcPayment'), rcDate: $('rcDate'), rcPrice: $('rcPrice'), rcKeys: $('rcKeys'),
    notifs: $('notifs')
  };
  var FADE_MS = 150;

  var S = {
    open: false, locale: 'en', currency: 'USD', speedUnit: 'kmh',
    balance: { cash: 0, bank: 0 }, categories: [], vehicles: [], colors: [],
    cat: null, model: null, color: 1, payment: 'bank', stats: null,
    loading: false, pending: false, confirm: false, confirmTimer: null,
    seq: 0, money: null, number: null, tdRemaining: null,
    rcData: null, rcTimer: null, rcFade: null
  };

  // ---------- Échange avec le Lua ----------
  // Hors jeu (aperçu navigateur) : pas de requête, réponses factices pour que l'interface reste utilisable.
  function mock(name, body) {
    if (name === 'select') {
      var n = String(body.model || '').length;
      return { ok: true, stats: { speed: 150 + n * 9, speedPct: 40 + n * 4, accelPct: 30 + n * 5, brakePct: 35 + n * 3, seats: n % 2 ? 2 : 4 } };
    }
    return { ok: true };
  }

  function post(name, body) {
    body = body || {};
    if (!RES) return Promise.resolve(mock(name, body));
    return fetch('https://' + RES + '/' + name, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json; charset=UTF-8' },
      body: JSON.stringify(body)
    }).then(function (r) { return r.text(); })
      .then(function (t) { try { return JSON.parse(t); } catch (e) { return t; } })
      .catch(function () { return null; });
  }

  // ---------- Formats ----------
  function makeFormats() {
    var lang = LANG[S.locale] || S.locale || 'en-US';
    try {
      S.money = new Intl.NumberFormat(lang, { style: 'currency', currency: S.currency, currencyDisplay: 'narrowSymbol', maximumFractionDigits: 0 });
    } catch (e) {
      try { S.money = new Intl.NumberFormat(lang, { maximumFractionDigits: 0 }); } catch (e2) { S.money = null; }
    }
    try { S.number = new Intl.NumberFormat(lang, { maximumFractionDigits: 0 }); } catch (e3) { S.number = null; }
  }
  function money(n) { n = Number(n) || 0; return S.money ? S.money.format(n) : String(Math.round(n)); }
  function num(n) { n = Number(n) || 0; return S.number ? S.number.format(n) : String(Math.round(n)); }
  function pct(n) { n = Number(n) || 0; return Math.max(0, Math.min(100, n)) + '%'; }
  function clock(sec) {
    sec = Math.max(0, Math.floor(Number(sec) || 0));
    var s = sec % 60;
    return Math.floor(sec / 60) + ':' + (s < 10 ? '0' : '') + s;
  }

  // ---------- Échelle ----------
  function rescale() {
    var r = Math.min(window.innerWidth / 1920, window.innerHeight / 1080) || 1;
    document.documentElement.style.setProperty('--rsp', String(r));
  }

  // ---------- Données ----------
  function vehicle(model) {
    for (var i = 0; i < S.vehicles.length; i++) if (S.vehicles[i].model === model) return S.vehicles[i];
    return null;
  }
  function colorById(index) {
    for (var i = 0; i < S.colors.length; i++) if (S.colors[i].index === index) return S.colors[i];
    return null;
  }
  function inCategory(id) {
    return S.vehicles.filter(function (v) { return v.category === id; });
  }

  // ---------- Rendu ----------
  function renderBalance() {
    el.balCash.textContent = money(S.balance.cash);
    el.balBank.textContent = money(S.balance.bank);
  }

  function renderTabs() {
    el.tabs.textContent = '';
    S.categories.forEach(function (c) {
      var b = document.createElement('button');
      b.type = 'button';
      b.className = 'tab' + (c.id === S.cat ? ' is-active' : '');
      b.setAttribute('role', 'tab');
      b.setAttribute('aria-selected', c.id === S.cat ? 'true' : 'false');
      b.textContent = c.label;
      b.addEventListener('click', function () { if (c.id !== S.cat) setCategory(c.id); });
      el.tabs.appendChild(b);
    });
  }

  function renderList() {
    var items = inCategory(S.cat);
    el.list.textContent = '';
    el.empty.hidden = items.length > 0;
    items.forEach(function (v) {
      var li = document.createElement('li');
      var b = document.createElement('button');
      b.type = 'button';
      b.className = 'item' + (v.model === S.model ? ' is-active' : '');
      b.setAttribute('data-model', v.model);
      var name = document.createElement('span');
      name.className = 'item-name';
      name.textContent = v.label || v.model;
      var price = document.createElement('span');
      price.className = 'item-price';
      price.textContent = money(v.price);
      b.appendChild(name);
      b.appendChild(price);
      b.addEventListener('click', function () { if (v.model !== S.model) select(v.model); });
      li.appendChild(b);
      el.list.appendChild(li);
    });
  }

  function markActiveItem() {
    var nodes = el.list.querySelectorAll('.item');
    for (var i = 0; i < nodes.length; i++) {
      nodes[i].classList.toggle('is-active', nodes[i].getAttribute('data-model') === S.model);
    }
  }

  function renderColors() {
    el.colors.textContent = '';
    S.colors.forEach(function (c) {
      var b = document.createElement('button');
      b.type = 'button';
      b.className = 'swatch' + (c.index === S.color ? ' is-active' : '');
      b.style.background = c.hex;
      b.title = T('color_' + c.id);
      b.setAttribute('aria-label', b.title);
      b.addEventListener('click', function () { setColor(c.index); });
      el.colors.appendChild(b);
    });
    var cur = colorById(S.color);
    el.colorName.textContent = cur ? T('color_' + cur.id) : '';
  }

  function renderPayment() {
    var btns = el.payment.querySelectorAll('button');
    for (var i = 0; i < btns.length; i++) {
      btns[i].classList.toggle('is-active', btns[i].getAttribute('data-pay') === S.payment);
    }
  }

  function renderStats() {
    var st = S.stats;
    el.bSpeed.style.width = pct(st && st.speedPct);
    el.bAccel.style.width = pct(st && st.accelPct);
    el.bBrake.style.width = pct(st && st.brakePct);
    el.sSpeed.textContent = st ? num(st.speed) + ' ' + T('unit_' + S.speedUnit) : '';
    el.sSeats.textContent = st ? num(st.seats) : '';
  }

  function renderDetail() {
    var v = vehicle(S.model);
    el.detail.hidden = !v;
    if (!v) return;
    el.vName.textContent = v.label || v.model;
    el.vPrice.textContent = money(v.price);
    el.loading.hidden = !S.loading;
    el.detail.classList.toggle('is-loading', S.loading);
    renderStats();
  }

  function renderButtons() {
    var v = vehicle(S.model);
    var blocked = !v || S.loading || S.pending;
    var poor = !!v && (Number(S.balance[S.payment]) || 0) < v.price;
    if (poor && S.confirm) resetConfirm();
    el.btnTest.disabled = blocked;
    el.btnBuy.disabled = blocked || poor;
    el.noMoney.hidden = !poor;
    el.btnBuy.textContent = S.confirm && v ? T('ui_confirm_buy', money(v.price)) : T('ui_buy');
  }

  // Textes dynamiques à refaire quand la langue arrive après l'ouverture.
  function refreshTexts() {
    if (!S.open) return;
    renderColors();
    renderStats();
    renderButtons();
  }

  // ---------- Actions ----------
  function resetConfirm() {
    S.confirm = false;
    if (S.confirmTimer) { clearTimeout(S.confirmTimer); S.confirmTimer = null; }
  }

  // model (facultatif) : véhicule à sélectionner s'il est dans la catégorie, sinon le premier.
  function setCategory(id, model) {
    S.cat = id;
    renderTabs();
    var items = inCategory(id);
    S.model = null;
    renderList();
    var wanted = model && vehicle(model);
    if (wanted && wanted.category === id) select(model);
    else if (items.length) select(items[0].model);
    else { resetConfirm(); renderDetail(); renderButtons(); }
  }

  function select(model) {
    resetConfirm();
    S.model = model;
    S.stats = null;
    S.loading = true;
    var seq = ++S.seq;
    markActiveItem();
    renderDetail();
    renderButtons();
    post('select', { model: model }).then(function (res) {
      if (seq !== S.seq || !S.open) return;
      S.loading = false;
      S.stats = res && res.ok && res.stats ? res.stats : null;
      renderDetail();
      renderButtons();
    });
  }

  function setColor(index) {
    if (index === S.color) return;
    S.color = index;
    renderColors();
    post('color', { index: index });
  }

  function setPayment(pay) {
    if (pay !== 'cash' && pay !== 'bank') return;
    S.payment = pay;
    resetConfirm();
    renderPayment();
    renderButtons();
  }

  function test() {
    if (el.btnTest.disabled || !S.model) return;
    resetConfirm();
    S.pending = true;
    renderButtons();
    post('test', { model: S.model, color: S.color }).then(function () {
      S.pending = false;
      renderButtons();
    });
  }

  function buy() {
    var v = vehicle(S.model);
    if (el.btnBuy.disabled || !v) return;
    if (!S.confirm) {
      S.confirm = true;
      S.confirmTimer = setTimeout(function () { resetConfirm(); renderButtons(); }, CONFIRM_MS);
      renderButtons();
      return;
    }
    resetConfirm();
    S.pending = true;
    renderButtons();
    post('buy', { model: v.model, color: S.color, payment: S.payment }).then(function () {
      S.pending = false;
      renderButtons();
    });
  }

  // ---------- Ouverture / fermeture ----------
  function open(d) {
    S.locale = typeof d.locale === 'string' ? d.locale : 'en';
    S.currency = typeof d.currency === 'string' ? d.currency : 'USD';
    S.speedUnit = d.speedUnit === 'mph' ? 'mph' : 'kmh';
    S.balance = d.balance || { cash: 0, bank: 0 };
    S.categories = Array.isArray(d.categories) ? d.categories : [];
    S.vehicles = Array.isArray(d.vehicles) ? d.vehicles : [];
    S.colors = Array.isArray(d.colors) ? d.colors : [];
    // Retour après une signature annulée : même véhicule, même couleur, même paiement.
    var sel = d.select && typeof d.select === 'object' ? d.select : null;
    var selVeh = sel && vehicle(sel.model);
    S.color = sel && colorById(sel.color) ? sel.color : (S.colors.length ? S.colors[0].index : 1);
    S.payment = sel && (sel.payment === 'cash' || sel.payment === 'bank') ? sel.payment : 'bank';
    S.pending = false;
    S.stats = null;
    resetConfirm();
    if (typeof d.accent === 'string' && d.accent) document.documentElement.style.setProperty('--accent', d.accent);
    document.documentElement.lang = LANG[S.locale] || S.locale;
    makeFormats();

    el.shopName.textContent = d.shop && d.shop.label ? d.shop.label : '';
    renderBalance();
    renderColors();
    renderPayment();
    S.open = true;
    el.prompt.hidden = true;
    el.panel.hidden = false;
    if (selVeh) setCategory(selVeh.category, selVeh.model);
    else setCategory(S.categories.length ? S.categories[0].id : null);
  }

  function hide(notify) {
    if (!S.open) return;
    S.open = false;
    S.seq++;
    S.loading = false;
    S.pending = false;
    resetConfirm();
    drag.acc = 0;
    stopDrag();
    el.panel.hidden = true;
    if (notify) post('close', {});
  }

  function testdrive(d) {
    if (!d.show) { el.testdrive.hidden = true; S.tdRemaining = null; return; }
    S.tdRemaining = d.remaining;
    el.tdTime.textContent = T('ui_test_remaining', clock(d.remaining));
    el.testdrive.hidden = false;
  }

  function prompt(d) {
    if (!d.show || S.open) { el.prompt.hidden = true; return; }
    el.promptKey.textContent = d.key != null ? String(d.key) : '';
    var label = d.label != null ? String(d.label) : '';
    if (Number(d.count) > 1) label += ' (' + d.index + '/' + d.count + ')';
    el.promptLabel.textContent = label;
    el.prompt.hidden = false;
  }

  // ---------- Barre de progression du bridge (pop:progress) ----------
  function progress(d) {
    if (!d.show) { el.progress.hidden = true; return; }
    el.pgLabel.textContent = d.label != null ? String(d.label) : '';
    el.pgCancel.hidden = !d.cancelKey;
    el.pgKey.textContent = d.cancelKey ? String(d.cancelKey) : '';
    var fill = el.pgFill;
    fill.style.transition = 'none';
    fill.style.width = '0';
    el.progress.hidden = false;
    void fill.offsetWidth; // repart de 0 avant la transition
    fill.style.transition = 'width ' + Math.max(0, Number(d.duration) || 0) + 'ms linear';
    fill.style.width = '100%';
  }

  // ---------- Notifications du bridge (pop:notify) ----------
  // { message, type, duration } : petite carte verre sombre qui disparaît seule.
  var NOTIF_MAX = 4;
  function notify(d) {
    var msg = d.message != null ? String(d.message) : '';
    if (!msg) return;
    var card = document.createElement('div');
    var type = typeof d.type === 'string' ? d.type.replace(/[^a-z]/g, '') : 'info';
    card.className = 'notif glass notif-' + (type || 'info');
    card.textContent = msg;
    el.notifs.appendChild(card);
    while (el.notifs.children.length > NOTIF_MAX) el.notifs.removeChild(el.notifs.firstChild);
    setTimeout(function () {
      card.classList.add('is-out');
      setTimeout(function () { if (card.parentNode) card.parentNode.removeChild(card); }, FADE_MS);
    }, Math.max(1000, Number(d.duration) || 5000));
  }

  // ---------- Facture papier ----------
  function formatDate(sec) {
    var date = sec ? new Date(sec * 1000) : new Date();
    try {
      return new Intl.DateTimeFormat(LANG[S.locale] || S.locale || 'en-US',
        { day: '2-digit', month: '2-digit', year: 'numeric', hour: '2-digit', minute: '2-digit' }).format(date);
    } catch (e) { return date.toLocaleString(); }
  }

  function fillReceipt() {
    var r = S.rcData;
    if (!r) return;
    el.rcShop.textContent = r.shop || '';
    el.rcVehicle.textContent = r.vehicle || '';
    el.rcPlate.textContent = r.plate || '';
    el.rcPayment.textContent = T(r.payment === 'cash' ? 'ui_cash' : 'ui_card');
    el.rcDate.textContent = formatDate(Number(r.date) || 0);
    el.rcPrice.textContent = money(r.price);
    el.rcKeys.hidden = r.keys === false;
  }

  function hideReceipt() {
    if (S.rcTimer) { clearTimeout(S.rcTimer); S.rcTimer = null; }
    el.receipt.classList.add('is-out');
    S.rcFade = setTimeout(function () {
      S.rcFade = null;
      el.receipt.hidden = true;
      el.receipt.classList.remove('is-out');
      S.rcData = null;
    }, FADE_MS);
  }

  function receipt(r) {
    if (!r || typeof r !== 'object') return;
    if (S.rcTimer) clearTimeout(S.rcTimer);
    if (S.rcFade) { clearTimeout(S.rcFade); S.rcFade = null; }
    if (typeof r.locale === 'string') S.locale = r.locale;
    if (typeof r.currency === 'string') S.currency = r.currency;
    makeFormats();
    S.rcData = r;
    fillReceipt();
    el.receipt.classList.remove('is-out');
    el.receipt.hidden = false;
    S.rcTimer = setTimeout(hideReceipt, Math.max(1000, Number(r.duration) || 8000));
  }

  // ---------- Rotation (glisser hors du panneau) ----------
  var drag = { on: false, x: 0, acc: 0, last: 0, timer: null };

  function flushRotate() {
    if (drag.timer) { clearTimeout(drag.timer); drag.timer = null; }
    if (!drag.acc) return;
    var delta = Math.max(-30, Math.min(30, drag.acc * 0.4));
    drag.acc = 0;
    drag.last = Date.now();
    post('rotate', { delta: delta });
  }

  function stopDrag() {
    if (!drag.on) return;
    drag.on = false;
    document.body.classList.remove('is-dragging');
    flushRotate();
  }

  document.addEventListener('mousedown', function (e) {
    if (!S.open || e.button !== 0 || el.panel.contains(e.target)) return;
    drag.on = true;
    drag.x = e.clientX;
    drag.acc = 0;
    document.body.classList.add('is-dragging');
  });

  document.addEventListener('mousemove', function (e) {
    if (!drag.on) return;
    drag.acc += e.clientX - drag.x;
    drag.x = e.clientX;
    var wait = ROTATE_MS - (Date.now() - drag.last);
    if (wait <= 0) flushRotate();
    else if (!drag.timer) drag.timer = setTimeout(flushRotate, wait);
  });

  document.addEventListener('mouseup', stopDrag);
  window.addEventListener('blur', stopDrag);

  // ---------- Événements ----------
  el.btnClose.addEventListener('click', function () { hide(true); });
  el.btnTest.addEventListener('click', test);
  el.btnBuy.addEventListener('click', buy);
  el.payment.addEventListener('click', function (e) {
    var b = e.target.closest('button[data-pay]');
    if (b) setPayment(b.getAttribute('data-pay'));
  });

  document.addEventListener('keydown', function (e) {
    if ((e.key === 'Escape' || e.keyCode === 27) && S.open) {
      e.preventDefault();
      hide(true);
    }
  });

  document.addEventListener('i18n:ready', function () {
    refreshTexts();
    if (S.tdRemaining != null && !el.testdrive.hidden) {
      el.tdTime.textContent = T('ui_test_remaining', clock(S.tdRemaining));
    }
    fillReceipt();
  });

  window.addEventListener('message', function (e) {
    var d = e.data;
    if (!d || typeof d !== 'object') return;
    switch (d.action) {
      case 'open': open(d); break;
      case 'close': hide(false); break;
      case 'testdrive': testdrive(d); break;
      case 'pop:prompt': prompt(d); break;
      case 'pop:progress': progress(d); break;
      case 'pop:notify': notify(d); break;
      case 'receipt': receipt(d.data); break;
    }
  });

  window.addEventListener('resize', rescale);
  rescale();

  // Aperçu navigateur : ouvrir index.html#demo affiche un catalogue d'exemple (jamais en jeu).
  if (!RES && window.location.hash === '#demo') {
    window.postMessage({
      action: 'open', locale: 'fr', currency: 'USD', speedUnit: 'kmh',
      shop: { id: 'pdm', label: 'Premium Deluxe Motorsport' },
      balance: { cash: 12500, bank: 80000 },
      categories: [{ id: 'compacts', label: 'Compacts' }, { id: 'sports', label: 'Sports' }],
      vehicles: [
        { model: 'blista', label: 'Blista', category: 'compacts', price: 15000 },
        { model: 'brioso', label: 'Brioso R/A', category: 'compacts', price: 18000 },
        { model: 'sultan', label: 'Sultan', category: 'sports', price: 40000 },
        { model: 'jester', label: 'Jester', category: 'sports', price: 120000 }
      ],
      colors: [
        { index: 1, id: 'black', hex: '#0d1116' }, { index: 2, id: 'white', hex: '#f0f0f0' },
        { index: 3, id: 'red', hex: '#c00e1a' }, { index: 4, id: 'blue', hex: '#2354a1' }
      ]
    }, '*');
  }

  // Aperçu navigateur : index.html#demo-receipt affiche la barre de progression puis la facture.
  if (!RES && window.location.hash === '#demo-receipt') {
    window.postMessage({ action: 'pop:progress', show: true, label: T('progress_signing'), duration: 4000, cancelKey: 'X' }, '*');
    setTimeout(function () {
      window.postMessage({ action: 'pop:progress', show: false }, '*');
      window.postMessage({ action: 'receipt', data: {
        locale: 'fr', currency: 'USD', duration: 8000, shop: 'Premium Deluxe Motorsport',
        vehicle: 'Sultan', plate: 'POP 4821', price: 40000, payment: 'bank', date: Math.floor(Date.now() / 1000)
      } }, '*');
    }, 4000);
  }
})();
