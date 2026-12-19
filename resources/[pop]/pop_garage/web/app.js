/* POP Garage : liste des véhicules, fiche, sortie. Textes du serveur en textContent. */
(function () {
  'use strict';
  var $ = function (id) { return document.getElementById(id); };
  var list = [], sel = -1, fee = false;
  var STATE = { in: 'ui_in', out: 'ui_out', lost: 'ui_lost', impound: 'ui_impound' };

  function pct(v, max) { return Math.max(0, Math.min(100, (Number(v) || 0) / max * 100)) + '%'; }
  function show(i) {
    sel = i;
    Array.prototype.forEach.call($('list').children, function (n, k) { n.classList.toggle('on', k === i); });
    var v = list[i]; if (!v) return $('detail').classList.remove('on');
    $('dstate').textContent = Pop.t(STATE[v.state] || 'ui_out'); $('dstate').className = 'state ' + v.state;
    $('dname').textContent = v.label || v.plate;
    $('dplate').textContent = v.plate;
    $('bfuel').style.width = pct(v.fuel, 100); $('beng').style.width = pct(v.engine, 1000); $('bbody').style.width = pct(v.body, 1000);
    var take = $('take');
    if (v.state === 'lost' && fee !== false) { take.textContent = Pop.t('ui_return', fee); take.disabled = false; }
    else { take.textContent = Pop.t('ui_take'); take.disabled = v.state !== 'in'; }
    $('detail').classList.add('on');
  }

  Pop.on('open', function (m) {
    var d = m.data || {};
    Pop.locale = d.locale || {};
    document.documentElement.dir = d.rtl ? 'rtl' : 'ltr';
    Pop.translate();
    $('gname').textContent = d.garage || '';
    list = d.list || []; fee = d.fee;
    var box = $('list'); box.textContent = '';
    if (!list.length) { var e = document.createElement('p'); e.className = 'empty'; e.textContent = Pop.t('ui_none'); box.appendChild(e); }
    list.forEach(function (v, i) {
      var b = document.createElement('button'); b.type = 'button'; b.className = 'veh';
      var dot = document.createElement('span'); dot.className = 'dot ' + v.state;
      var name = document.createElement('b'); name.textContent = v.label || v.plate;
      var pl = document.createElement('small'); pl.textContent = v.plate;
      b.appendChild(dot); b.appendChild(name); b.appendChild(pl);
      b.addEventListener('click', function () { show(i); });
      box.appendChild(b);
    });
    $('gar').classList.add('on');
    show(list.findIndex(function (v) { return v.state === 'in'; }));
  });
  Pop.on('close', function () { $('gar').classList.remove('on'); $('detail').classList.remove('on'); });
  $('take').addEventListener('click', function () { if (list[sel]) Pop.post('take', { plate: list[sel].plate }); });
  $('close').addEventListener('click', function () { Pop.post('close'); });
})();
