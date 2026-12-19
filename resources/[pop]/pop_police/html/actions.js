/* POP Police : actions de terrain. Les montants affichés viennent du serveur (Config.Fines) ;
   le serveur recalcule tout à l'envoi. */
(function () {
  'use strict';
  var RES = (typeof GetParentResourceName === 'function') ? GetParentResourceName() : 'pop_police';
  var $ = function (id) { return document.getElementById(id); };
  var post = function (name, data) {
    return fetch('https://' + RES + '/' + name, { method: 'POST', body: JSON.stringify(data || {}) }).catch(function () {});
  };
  var modals = ['paFine', 'paJailForm', 'paId', 'paBreath', 'paObj'];
  var fine = { target: null, picked: {}, fines: [], max: 8 };
  var jailTarget = null, jailTotal = 1, toastTimer = null;

  function money(n) { return String(n).replace(/\B(?=(\d{3})+(?!\d))/g, ' ') + ' $'; }
  function show(id) { modals.forEach(function (m) { $(m).classList.toggle('on', m === id); }); }
  function hideAll() { modals.forEach(function (m) { $(m).classList.remove('on'); }); }
  function close() { hideAll(); post('act:close'); }
  function esc(t) { var d = document.createElement('div'); d.textContent = t == null ? '' : String(t); return d.innerHTML; }
  function mmss(s) { s = Math.max(0, Math.floor(s)); var m = Math.floor(s / 60); return (m < 10 ? '0' : '') + m + ':' + ('0' + (s % 60)).slice(-2); }

  document.querySelectorAll('[data-pa-close]').forEach(function (b) { b.addEventListener('click', close); });
  window.addEventListener('keydown', function (e) {
    if (e.key === 'Escape' && modals.some(function (m) { return $(m).classList.contains('on'); })) close();
  });

  // ---- Amende
  function refreshFine() {
    var total = 0, n = 0;
    fine.fines.forEach(function (f) { if (fine.picked[f.id]) { total += f.amount; n++; } });
    $('paFineTotal').textContent = money(total);
    $('paFineSend').disabled = n === 0;
    document.querySelectorAll('#paFineLines .pa-line').forEach(function (l) { l.classList.toggle('on', !!fine.picked[l.dataset.id]); });
  }
  function openFine(d) {
    fine = { target: d.target, picked: {}, fines: d.fines || [], max: d.max || 8 };
    $('paFineWho').textContent = 'Amende · ' + d.name + ' (ID ' + d.target + ')';
    $('paFineNote').value = '';
    $('paFineLines').innerHTML = fine.fines.map(function (f) {
      return '<label class="pa-line" data-id="' + esc(f.id) + '"><input type="checkbox" value="' + esc(f.id) + '"><span>' + esc(f.label) + '</span><b>' + money(f.amount) + '</b></label>';
    }).join('');
    $('paFineLines').querySelectorAll('input').forEach(function (c) {
      c.addEventListener('change', function () {
        var count = Object.keys(fine.picked).length;
        if (c.checked && count >= fine.max) { c.checked = false; return; }
        if (c.checked) fine.picked[c.value] = true; else delete fine.picked[c.value];
        refreshFine();
      });
    });
    refreshFine();
    show('paFine');
  }
  $('paFineSend').addEventListener('click', function () {
    var ids = Object.keys(fine.picked);
    if (!ids.length) return;
    hideAll();
    post('act:fineSubmit', { target: fine.target, ids: ids, note: $('paFineNote').value });
  });

  // ---- Prison (formulaire)
  $('paJailSend').addEventListener('click', function () {
    var min = parseInt($('paJailMin').value, 10);
    if (!(min >= 1)) return;
    hideAll();
    post('act:jailSubmit', { target: jailTarget, minutes: min, reason: $('paJailReason').value });
  });

  // ---- Objets
  function openObjects(list) {
    $('paObjList').innerHTML = list.map(function (o) { return '<button type="button" class="pa-obj" data-id="' + esc(o.id) + '">' + esc(o.label) + '</button>'; }).join('');
    $('paObjList').querySelectorAll('.pa-obj').forEach(function (b) {
      b.addEventListener('click', function () { hideAll(); post('obj:pick', { id: b.dataset.id }); });
    });
    show('paObj');
  }

  window.addEventListener('message', function (ev) {
    var d = ev.data || {};
    switch (d.action) {
      case 'act:hide': hideAll(); break;
      case 'act:fineForm': openFine(d.data || {}); break;
      case 'act:jailForm':
        jailTarget = d.target;
        $('paJailMin').max = d.max || 120; $('paJailMin').value = 10; $('paJailReason').value = '';
        show('paJailForm'); setTimeout(function () { $('paJailMin').focus(); }, 50);
        break;
      case 'act:identity': {
        var p = d.data || {};
        $('paIdName').textContent = p.name || '';
        var rows = [['ID', p.id], ['Né(e) le', p.dob], ['Sexe', p.sex === 'f' ? 'Femme' : (p.sex === 'm' ? 'Homme' : p.sex)], ['Taille', p.height ? p.height + ' cm' : null], ['Métier', p.job], ['Amendes impayées', p.unpaid]];
        $('paIdKv').innerHTML = rows.filter(function (r) { return r[1] !== undefined && r[1] !== null && r[1] !== ''; })
          .map(function (r) { return '<dt>' + esc(r[0]) + '</dt><dd>' + esc(r[1]) + '</dd>'; }).join('');
        show('paId');
        break;
      }
      case 'act:breath': {
        var b = d.data || {};
        $('paBreathWho').textContent = 'Éthylotest · ' + (b.name || '');
        $('paBreathRate').textContent = (Number(b.rate) || 0).toFixed(2) + ' g/L';
        var over = (Number(b.rate) || 0) > (Number(b.limit) || 0.5);
        $('paBreathRate').className = 'pa-big ' + (over ? 'pa-bad' : 'pa-ok');
        $('paBreathVerdict').textContent = over ? 'Au-dessus de la limite (' + b.limit + ' g/L).' : 'Sous la limite (' + b.limit + ' g/L).';
        show('paBreath');
        break;
      }
      case 'obj:menu': openObjects(d.list || []); break;
      case 'obj:hint': $('paHint').classList.toggle('on', !!d.show); break;
      case 'act:fineReceived': {
        var f = d.data || {};
        $('paFineGot').innerHTML = '<div class="pa-lbl">Amende · agent ' + esc(f.officer) + '</div><div class="pa-total" style="margin-top:6px">' + money(f.total) + '</div>' +
          '<p class="pa-note">' + esc((f.lines || []).join(', ')) + '</p><p class="pa-note">' + (f.paid ? 'Prélevée sur ton compte en banque.' : 'Solde insuffisant : elle reste due.') + '</p>';
        $('paFineGot').classList.add('on');
        clearTimeout(toastTimer); toastTimer = setTimeout(function () { $('paFineGot').classList.remove('on'); }, 7000);
        break;
      }
      case 'jail:show':
        jailTotal = Math.max(1, d.seconds);
        $('paJailWhy').textContent = 'Motif : ' + (d.reason || 'non précisé') + (d.officer ? ' · agent ' + d.officer : '');
        $('paJailTasks').innerHTML = (d.tasks || []).map(function (t) { return '<div class="pa-task"><span>' + esc(t.label) + '</span><b>− ' + t.minutes + ' min</b></div>'; }).join('');
        $('paJail').classList.add('on');
        // fall through
      case 'jail:update':
        $('paJailTime').textContent = mmss(d.seconds);
        $('paJailBar').style.width = Math.max(0, Math.min(100, 100 - (d.seconds / jailTotal) * 100)) + '%';
        break;
      case 'jail:hide': $('paJail').classList.remove('on'); break;
    }
  });
})();
