/* POP Garage : concept « garage » du showcase branché sur le jeu (véhicules du joueur, sortie, rangement). */
(function () {
  'use strict';
  fillIcons();
  var $ = function (id) { return document.getElementById(id); };
  // Silhouettes de profil du concept (berline, coupé, SUV, moto), affichées si la photo ne charge pas.
  var SHAPES = {
    sedan: 'M8 40 L20 40 M44 40 L106 40 M130 40 L142 40 L142 32 Q140 26 128 24 L104 22 L86 12 Q80 9 70 9 L50 9 Q42 10 36 16 L26 24 Q12 26 8 32 Z',
    coupe: 'M8 40 L20 40 M44 40 L106 40 M130 40 L144 40 L144 33 Q142 27 124 25 L98 23 L80 14 Q74 12 64 12 L50 13 Q40 15 32 22 L18 26 Q8 28 8 34 Z',
    suv: 'M8 40 L20 40 M44 40 L106 40 M130 40 L142 40 L142 26 Q141 20 132 19 L110 18 L96 6 Q92 4 84 4 L36 4 Q28 4 24 10 L16 20 Q8 21 8 28 Z',
    bike: 'M36 40 L60 22 L92 22 L114 40 M60 22 L70 10 L84 10 M92 22 L100 12 L108 12'
  };
  function shape(kind) {
    kind = SHAPES[kind] ? kind : 'sedan';
    var w = kind === 'bike' ? '<circle cx="36" cy="40" r="11"/><circle cx="114" cy="40" r="11"/>' : '<circle cx="32" cy="40" r="11"/><circle cx="118" cy="40" r="11"/>';
    return '<svg viewBox="0 0 150 54" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linejoin="round" stroke-linecap="round" aria-hidden="true"><path d="' + SHAPES[kind] + '"/>' + w + '</svg>';
  }
  // Photos : catalogue public de FiveM (nom de modèle en minuscules) ; sans réseau, la silhouette reste.
  var IMG = 'https://docs.fivem.net/vehicles/';
  function photo(model, cls) {
    var img = document.createElement('img');
    img.className = cls; img.alt = '';
    img.onload = function () { if (img.parentNode) img.parentNode.classList.add('has-img'); };
    img.onerror = function () { img.remove(); };
    if (/^[a-z0-9_]+$/.test(model || '')) img.src = IMG + model + '.webp';
    return img;
  }

  var CARS = [], sel = 0, fee = false, canStore = false;
  var STATE = { in: ['ui_in', 'ok'], out: ['ui_out', 'out'], lost: ['ui_lost', 'lost'], impound: ['ui_impound', 'lost'] };

  function specs(c) {
    var rows = [
      [Pop.t('ui_speed'), Math.round(c.speed) + ' km/h', Math.min(100, c.speed / 2.6)],
      [Pop.t('ui_accel'), Math.round(Math.min(100, c.accel * 200)) + ' / 100', Math.min(100, c.accel * 200)],
      [Pop.t('ui_brake'), Math.round(Math.min(100, c.brake * 60)) + ' / 100', Math.min(100, c.brake * 60)],
      [Pop.t('ui_seats'), String(c.seats), Math.min(100, c.seats * 20)]
    ];
    var el = $('specs'); el.textContent = '';
    rows.forEach(function (r) {
      var li = document.createElement('li');
      var row = document.createElement('div'); row.className = 'row';
      var a = document.createElement('span'); a.textContent = r[0];
      var b = document.createElement('b'); b.textContent = r[1];
      row.appendChild(a); row.appendChild(b);
      var tr = document.createElement('div'); tr.className = 'tr';
      var fill = document.createElement('span'); fill.style.width = r[2] + '%';
      tr.appendChild(fill); li.appendChild(row); li.appendChild(tr); el.appendChild(li);
    });
  }

  function render() {
    var list = $('cars'); list.textContent = '';
    $('count').textContent = '· ' + CARS.length;
    $('store').disabled = !canStore;
    var c = CARS[sel];
    if (!c) {
      ['vBrand', 'vName', 'vDesc', 'vState', 'vPlate'].forEach(function (id) { $(id).textContent = ''; });
      $('vName').textContent = Pop.t('ui_none');
      $('out').disabled = true; $('out').textContent = Pop.t('ui_take');
      $('specs').textContent = ''; $('hero').textContent = '';
      return;
    }
    $('vBrand').textContent = c.brand || '';
    $('vName').textContent = c.label || c.plate;
    $('vDesc').textContent = Pop.t('ui_desc', Math.round(c.fuel), Math.round(c.engine / 10), Math.round(c.body / 10));
    $('vPlate').textContent = c.plate;
    var st = STATE[c.state] || STATE.out;
    $('vState').textContent = Pop.t(st[0]); $('vState').className = 'pill ' + st[1];
    var out = $('out');
    if (c.state === 'lost' && fee !== false) { out.textContent = Pop.t('ui_return', fee); out.disabled = false; }
    else { out.textContent = Pop.t('ui_take'); out.disabled = c.state !== 'in'; }
    specs(c);
    var hero = $('hero'); hero.textContent = ''; hero.className = 'hero';
    hero.appendChild(photo(c.model, 'h-img'));
    CARS.forEach(function (v, i) {
      var b = document.createElement('button');
      b.type = 'button';
      b.className = 'car' + (i === sel ? ' is-on' : '');
      var dot = document.createElement('span'); dot.className = 'dot ' + (v.state === 'in' ? '' : v.state);
      var pic = document.createElement('span'); pic.className = 'pic'; pic.innerHTML = shape(v.kind); pic.appendChild(photo(v.model, 'c-img'));
      var rowEl = document.createElement('span'); rowEl.className = 'c-row';
      var nb = document.createElement('b'); nb.textContent = v.label || v.plate;
      var pl = document.createElement('span'); pl.textContent = v.plate;
      rowEl.appendChild(nb); rowEl.appendChild(pl);
      b.appendChild(dot); b.appendChild(pic); b.appendChild(rowEl);
      b.addEventListener('click', function () { sel = i; render(); });
      list.appendChild(b);
    });
  }

  Pop.on('open', function (m) {
    var d = m.data || {};
    Pop.locale = d.locale || {};
    document.documentElement.dir = d.rtl ? 'rtl' : 'ltr';
    Pop.translate();
    $('gTitle').textContent = d.garage || Pop.t('ui_title');
    CARS = d.list || []; fee = d.fee; canStore = !!d.canStore;
    sel = Math.max(0, CARS.findIndex(function (v) { return v.state === 'in'; }));
    render();
    $('stage').classList.add('on');
  });
  Pop.on('close', function () { $('stage').classList.remove('on'); });
  $('out').addEventListener('click', function () { if (CARS[sel]) Pop.post('take', { plate: CARS[sel].plate }); });
  $('store').addEventListener('click', function () { Pop.post('store'); });
  document.addEventListener('keydown', function (e) {
    if (!CARS.length) return;
    if (e.key === 'ArrowRight') { sel = (sel + 1) % CARS.length; render(); }
    if (e.key === 'ArrowLeft') { sel = (sel + CARS.length - 1) % CARS.length; render(); }
  });
})();
