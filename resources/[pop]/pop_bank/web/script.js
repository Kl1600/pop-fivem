/* pop_bank : NUI banque, distributeur et chèque. Vanilla JS, aucun texte en dur (Pop.t). */
(function () {
  'use strict';

  function $(id) { return document.getElementById(id); }

  var bank = $('bank');
  var cheque = $('cheque');

  var state = null;          // état §4.2
  var tab = 'account';
  var pending = null;        // virement en attente de confirmation
  var hist = {
    personal: { page: 0, items: [], more: false },
    company: { page: 0, items: [], more: false }
  };
  var cq = { ref: null, currency: '$' };

  var IN_TYPES = { deposit: true, transfer_in: true, cheque_in: true };

  /* ---------------- Outils ---------------- */

  function locale() {
    var l = Pop.t('date_locale');
    return l === 'date_locale' ? 'en-US' : l;
  }

  // Devise + séparateur de milliers (espace fine en fr, virgule sinon), comme le Lua.
  function money(n, currency) {
    n = Math.floor(Number(n) || 0);
    var sep = locale() === 'fr-FR' ? '\u202F' : ',';
    var s = String(Math.abs(n)).replace(/\B(?=(\d{3})+(?!\d))/g, sep);
    var cur = currency !== undefined ? currency : (state && state.currency) || '$';
    return (n < 0 ? '-' : '') + cur + s;
  }

  function digits(v) { return String(v || '').replace(/\D/g, '').slice(0, 9); }

  function el(tag, cls, text) {
    var node = document.createElement(tag);
    if (cls) node.className = cls;
    if (text !== undefined && text !== null) node.textContent = text;
    return node;
  }

  function icon(name) {
    var ns = 'http://www.w3.org/2000/svg';
    var svg = document.createElementNS(ns, 'svg');
    svg.setAttribute('class', 'ico');
    var use = document.createElementNS(ns, 'use');
    use.setAttribute('href', '#i-' + name);
    svg.appendChild(use);
    return svg;
  }

  // Marques de sens (RLM, LRM, ALM) retirées : la date reste lisible dans un bloc LTR isolé.
  function clean(s) { return String(s).replace(/[\u200e\u200f\u061c]/g, ''); }

  function dateText(t) {
    if (!t) return '';
    var d = new Date(t * 1000);
    try {
      return clean(d.toLocaleString(locale(), {
        day: '2-digit', month: '2-digit', year: 'numeric', hour: '2-digit', minute: '2-digit',
        hourCycle: 'h23', numberingSystem: 'latn'
      }));
    } catch (e) {
      return clean(d.toLocaleString());
    }
  }

  function dayText() {
    var d = new Date();
    try {
      return clean(d.toLocaleDateString(locale(), { day: '2-digit', month: '2-digit', year: 'numeric', numberingSystem: 'latn' }));
    } catch (e) {
      return clean(d.toLocaleDateString());
    }
  }

  function setErr(id, text) { $(id).textContent = text || ''; }

  function errText(r) {
    if (!r) return '';
    return r.message || Pop.t(r.error || 'error');
  }

  // Appel NUI → Lua : boutons désactivés pendant l'appel (anti double clic), erreur sous le bouton.
  function call(name, data, buttons, errId, onOk) {
    buttons = buttons || [];
    buttons.forEach(function (b) { b.disabled = true; });
    if (errId) setErr(errId, '');
    return Pop.post(name, data).then(function (r) {
      buttons.forEach(function (b) { b.disabled = false; });
      if (!r) return null;
      if (r.ok) {
        if (r.state) applyState(r.state);
        if (onOk) onOk(r);
      } else if (errId) {
        setErr(errId, errText(r));
      }
      return r;
    });
  }

  /* ---------------- Traductions ---------------- */

  function translateExtras() {
    document.querySelectorAll('[data-ph]').forEach(function (node) {
      node.placeholder = Pop.t(node.getAttribute('data-ph'));
    });
    $('bkCopy').title = Pop.t('account_number');
    if (state) render();
  }

  var baseSetLocale = Pop.setLocale;
  Pop.setLocale = function (table) {
    baseSetLocale(table);
    document.documentElement.lang = locale().slice(0, 2);
    translateExtras();
  };

  /* ---------------- Rendu ---------------- */

  function historyRow(it) {
    var incoming = IN_TYPES[it.type] === true;
    var row = el('div', 'bk-item');
    var ic = el('div', 'bk-item-icon' + (incoming ? ' is-in' : ''));
    ic.appendChild(icon(incoming ? 'in' : 'out'));
    row.appendChild(ic);

    var main = el('div', 'bk-item-main');
    var title = Pop.t('tx_' + it.type);
    if (title === 'tx_' + it.type) title = Pop.t('tx_other');
    main.appendChild(el('div', 'bk-item-title', it.other ? title + ' · ' + it.other : title));
    var sub = el('div', 'bk-item-sub');
    sub.appendChild(el('span', 'num', dateText(it.time)));
    if (it.note) {
      sub.appendChild(el('span', 'bk-dot', '•'));
      sub.appendChild(el('span', '', it.note));
    }
    main.appendChild(sub);
    row.appendChild(main);

    row.appendChild(el('div', 'bk-item-amount num' + (incoming ? ' is-in' : ''), (incoming ? '+' : '-') + money(it.amount)));
    return row;
  }

  function renderList(container, items, emptyKey) {
    container.textContent = '';
    if (!items || !items.length) {
      container.appendChild(el('div', 'bk-empty', Pop.t(emptyKey)));
      return;
    }
    items.forEach(function (it) { container.appendChild(historyRow(it)); });
  }

  function renderQuick() {
    var box = $('accQuick');
    box.textContent = '';
    var list = (state.quick || []).filter(function (n) {
      return state.kind !== 'atm' || n <= state.limits.atmMax;
    });
    list.forEach(function (n) {
      var b = el('button', 'bk-chip num', money(n));
      b.type = 'button';
      b.addEventListener('click', function () { $('accAmount').value = String(n); });
      box.appendChild(b);
    });
    box.style.display = list.length ? '' : 'none';
  }

  function renderServices() {
    var box = $('svList');
    box.textContent = '';
    var entries = [];
    if (state.card && state.card.enabled && !state.card.has) {
      entries.push({ icon: 'card', label: Pop.t('order_card', money(state.card.price)), action: 'orderCard', data: {} });
    }
    if (state.cheques && state.cheques.enabled) {
      entries.push({ icon: 'cheque', label: Pop.t('order_checkbook', money(state.cheques.price)), action: 'orderCheckbook', data: { company: false } });
      if (state.company) {
        entries.push({ icon: 'company', label: Pop.t('order_checkbook_company', money(state.cheques.companyPrice)), action: 'orderCheckbook', data: { company: true } });
      }
    }
    if (!entries.length) {
      box.appendChild(el('div', 'bk-empty', Pop.t('history_empty')));
      return;
    }
    entries.forEach(function (e) {
      var row = el('div', 'bk-item');
      var ic = el('div', 'bk-item-icon');
      ic.appendChild(icon(e.icon));
      row.appendChild(ic);
      var main = el('div', 'bk-item-main');
      main.appendChild(el('div', 'bk-item-title', e.label));
      row.appendChild(main);
      var b = el('button', 'bk-btn is-primary', Pop.t('confirm'));
      b.type = 'button';
      b.addEventListener('click', function () { call(e.action, e.data, [b], 'svErr'); });
      row.appendChild(b);
      box.appendChild(row);
    });
  }

  function renderCompany() {
    var c = state.company;
    if (!c) return;
    $('coLabel').textContent = c.label || '';
    $('coAccount').textContent = c.account || '';
    var bal = $('coBalance');
    var off = c.balance === -1 || c.balance === undefined || c.balance === null;
    bal.textContent = off ? Pop.t('company_unavailable') : money(c.balance);
    bal.classList.toggle('is-off', off);
    $('coDeposit').disabled = off;
    $('coWithdraw').disabled = off;
  }

  function visibleTabs() {
    if (!state || state.kind === 'atm') return { account: true };
    return {
      account: true,
      transfer: true,
      history: true,
      company: !!state.company,
      cheques: !!state.cheques,
      services: true
    };
  }

  function render() {
    if (!state) return;
    var atm = state.kind === 'atm';
    bank.classList.toggle('is-atm', atm);
    $('bkIcon').firstElementChild.setAttribute('href', atm ? '#i-atm' : '#i-bank');
    $('bkLabel').textContent = atm ? Pop.t('atm_title') : (state.label || Pop.t('bank_title'));
    $('bkAccount').textContent = state.account || '';
    $('bkBalance').textContent = money(state.balance);
    var hasCash = typeof state.cash === 'number' && state.cash >= 0;
    $('bkCashRow').style.display = hasCash ? '' : 'none';
    $('bkCash').textContent = hasCash ? money(state.cash) : '';
    document.querySelectorAll('[data-cur]').forEach(function (n) { n.textContent = state.currency || '$'; });

    var tabs = visibleTabs();
    document.querySelectorAll('.bk-tab').forEach(function (b) {
      b.style.display = tabs[b.getAttribute('data-tab')] ? '' : 'none';
    });
    if (!tabs[tab]) selectTab('account');

    renderQuick();
    if (atm) renderList($('accHistory'), state.history, 'history_empty');
    renderCompany();
    renderServices();
    renderHistory('personal');
    renderHistory('company');
  }

  function applyState(s) {
    if (!s) return;
    state = s;
    if (hist.personal.page <= 1) {
      hist.personal.items = s.history || [];
    }
    render();
  }

  /* ---------------- Onglets ---------------- */

  function selectTab(name) {
    tab = name;
    document.querySelectorAll('.bk-tab').forEach(function (b) {
      b.classList.toggle('is-active', b.getAttribute('data-tab') === name);
    });
    document.querySelectorAll('.bk-pane').forEach(function (p) {
      p.classList.toggle('is-active', p.getAttribute('data-pane') === name);
    });
    if (name === 'history') loadHistory('personal', 1);
    if (name === 'company') loadHistory('company', 1);
    if (name === 'cheques') loadChecks();
  }

  document.querySelectorAll('.bk-tab').forEach(function (b) {
    b.addEventListener('click', function () { selectTab(b.getAttribute('data-tab')); });
  });

  /* ---------------- Compte ---------------- */

  function amountOf(id) { return parseInt(digits($(id).value), 10) || 0; }

  ['accAmount', 'trAmount', 'coAmount', 'cqAmount'].forEach(function (id) {
    $(id).addEventListener('input', function (e) { e.target.value = digits(e.target.value); });
  });

  function accountOp(name) {
    var amount = amountOf('accAmount');
    if (amount < 1) return setErr('accErr', Pop.t('invalid_amount'));
    call(name, { amount: amount }, [$('accDeposit'), $('accWithdraw')], 'accErr', function () {
      $('accAmount').value = '';
    });
  }
  $('accDeposit').addEventListener('click', function () { accountOp('deposit'); });
  $('accWithdraw').addEventListener('click', function () { accountOp('withdraw'); });

  /* ---------------- Virement ---------------- */

  function resetTransfer() {
    pending = null;
    bank.classList.remove('is-confirm');
  }

  $('trSend').addEventListener('click', function () {
    var target = $('trTarget').value.trim();
    var amount = amountOf('trAmount');
    setErr('trErr', '');
    if (!target) return setErr('trErr', Pop.t('target_not_found'));
    if (amount < 1) return setErr('trErr', Pop.t('invalid_amount'));
    pending = { target: target, amount: amount, note: $('trNote').value.trim().slice(0, 60) };
    $('trConfirmText').textContent = Pop.t('transfer_confirm', money(amount), target);
    $('trConfirmNote').textContent = pending.note;
    bank.classList.add('is-confirm');
  });
  $('trBack').addEventListener('click', resetTransfer);
  $('trGo').addEventListener('click', function () {
    if (!pending) return;
    call('transfer', pending, [$('trGo'), $('trBack')], 'trErr', function () {
      $('trTarget').value = '';
      $('trAmount').value = '';
      $('trNote').value = '';
      resetTransfer();
    }).then(function (r) {
      if (r && !r.ok) resetTransfer();
    });
  });

  /* ---------------- Historique ---------------- */

  function renderHistory(scope) {
    var h = hist[scope];
    var list = scope === 'company' ? $('coList') : $('hiList');
    var more = scope === 'company' ? $('coMore') : $('hiMore');
    renderList(list, h.items, 'history_empty');
    more.hidden = !h.more;
  }

  // Page reçue (réponse du callback ou message 'history') : page 1 remplace, page suivante ajoute.
  function applyHistory(d) {
    var h = hist[d.scope === 'company' ? 'company' : 'personal'];
    var page = Number(d.page) || 1;
    if (page === 1) {
      h.items = d.items || [];
    } else if (page === h.page + 1) {
      h.items = h.items.concat(d.items || []);
    } else {
      return;
    }
    h.page = page;
    h.more = !!d.more;
    renderHistory(d.scope === 'company' ? 'company' : 'personal');
  }

  function loadHistory(scope, page) {
    var more = scope === 'company' ? $('coMore') : $('hiMore');
    call('history', { scope: scope, page: page }, [more], scope === 'company' ? 'coErr' : 'hiErr', function (r) {
      applyHistory({ scope: scope, page: r.page, items: r.items, more: r.more });
    });
  }

  $('hiMore').addEventListener('click', function () { loadHistory('personal', hist.personal.page + 1); });
  $('coMore').addEventListener('click', function () { loadHistory('company', hist.company.page + 1); });

  /* ---------------- Entreprise ---------------- */

  function companyOp(name) {
    var amount = amountOf('coAmount');
    if (amount < 1) return setErr('coErr', Pop.t('invalid_amount'));
    call(name, { amount: amount }, [$('coDeposit'), $('coWithdraw')], 'coErr', function () {
      $('coAmount').value = '';
      loadHistory('company', 1);
    });
  }
  $('coDeposit').addEventListener('click', function () { companyOp('companyDeposit'); });
  $('coWithdraw').addEventListener('click', function () { companyOp('companyWithdraw'); });

  /* ---------------- Chèques portés ---------------- */

  function renderChecks(checks) {
    var box = $('chList');
    box.textContent = '';
    if (!checks || !checks.length) {
      box.appendChild(el('div', 'bk-empty', Pop.t('cheques_empty')));
      return;
    }
    checks.forEach(function (c) {
      var row = el('div', 'bk-item');
      var ic = el('div', 'bk-item-icon is-in');
      ic.appendChild(icon('cheque'));
      row.appendChild(ic);
      var main = el('div', 'bk-item-main');
      main.appendChild(el('div', 'bk-item-title', Pop.t('cheque_line', money(c.amount), c.payee || '')));
      var subText = c.companyLabel ? Pop.t('cheque_company', c.companyLabel) : (c.memo || c.checkId);
      main.appendChild(el('div', 'bk-item-sub', subText));
      row.appendChild(main);
      var b = el('button', 'bk-btn is-primary', Pop.t('cheque_cash'));
      b.type = 'button';
      b.addEventListener('click', function () {
        call('depositCheque', { checkId: c.checkId }, [b], 'chErr', loadChecks);
      });
      row.appendChild(b);
      box.appendChild(row);
    });
  }

  function loadChecks() {
    call('getChecks', {}, [], 'chErr', function (r) { renderChecks(r.checks); });
  }

  /* ---------------- Copier le n° de compte (pas de presse-papiers en NUI : sélection) ---------------- */

  $('bkCopy').addEventListener('click', function () {
    var node = $('bkAccount');
    var range = document.createRange();
    range.selectNodeContents(node);
    var sel = window.getSelection();
    sel.removeAllRanges();
    sel.addRange(range);
    try { document.execCommand('copy'); } catch (e) { /* sélection seulement */ }
    var btn = $('bkCopy');
    btn.classList.add('is-done');
    setTimeout(function () { btn.classList.remove('is-done'); }, 900);
  });

  /* ---------------- Fermeture ---------------- */

  function hideAll() {
    Pop.show(bank, false);
    Pop.show(cheque, false);
    resetTransfer();
  }

  $('bkClose').addEventListener('click', function () {
    hideAll();
    Pop.post('close');
  });
  window.addEventListener('keydown', function (e) {
    if (e.key === 'Escape') hideAll(); // le kit envoie déjà 'close' au Lua
  });

  /* ---------------- Chèque ---------------- */

  function openCheque(d) {
    cq.ref = d.ref;
    cq.currency = d.currency || '$';
    $('cqDate').textContent = dayText();
    $('cqCur').textContent = cq.currency;
    $('cqPayee').value = '';
    $('cqAmount').value = '';
    $('cqWords').value = '';
    $('cqMemo').value = '';
    $('cqSignature').value = d.holder || '';
    var banner = $('cqBanner');
    banner.textContent = d.companyLabel ? Pop.t('cheque_company_banner', d.companyLabel) : '';
    banner.classList.toggle('is-on', !!d.companyLabel);
    $('cqRemaining').textContent = Pop.t('cheque_remaining', d.remaining);
    setErr('cqErr', '');
    Pop.show(bank, false);
    Pop.show(cheque, true);
    setTimeout(function () { $('cqPayee').focus(); }, 160);
  }

  $('cqCancel').addEventListener('click', function () {
    Pop.show(cheque, false);
    Pop.post('chequeCancel');
  });

  $('cqSign').addEventListener('click', function () {
    var payee = $('cqPayee').value.trim();
    var amount = amountOf('cqAmount');
    if (payee.length < 2) return setErr('cqErr', Pop.t('cheque_invalid_payee'));
    if (amount < 1) return setErr('cqErr', Pop.t('invalid_amount'));
    call('writeCheque', { ref: cq.ref, payee: payee, amount: amount, memo: $('cqMemo').value.trim().slice(0, 60) },
      [$('cqSign'), $('cqCancel')], 'cqErr', function () { Pop.show(cheque, false); });
  });

  /* ---------------- Messages Lua ---------------- */

  Pop.on('open', function (d) {
    hist.personal = { page: 0, items: [], more: false };
    hist.company = { page: 0, items: [], more: false };
    resetTransfer();
    ['accAmount', 'trTarget', 'trAmount', 'trNote', 'coAmount'].forEach(function (id) { $(id).value = ''; });
    ['accErr', 'trErr', 'hiErr', 'coErr', 'chErr', 'svErr'].forEach(function (id) { setErr(id, ''); });
    applyState(d.state);
    selectTab('account');
    Pop.show(cheque, false);
    Pop.show(bank, true);
  });
  Pop.on('state', function (d) { applyState(d.state); });
  Pop.on('history', applyHistory);
  Pop.on('checks', function (d) { renderChecks(d.checks); });
  Pop.on('cheque', openCheque);
  Pop.on('close', hideAll);

  translateExtras();
})();
