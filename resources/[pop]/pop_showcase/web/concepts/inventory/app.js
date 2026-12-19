/* Concept inventaire : données de démo, sélection, filtres, glisser-déposer entre poches, coffre et barre rapide. */
(function () {
  'use strict';

  var CATS = { all: 'TOUT', weapon: 'ARMES', ammo: 'MUNITIONS', care: 'SOINS', food: 'NOURRITURE', misc: 'DIVERS' };
  var CAT_LABEL = { weapon: 'ARME', ammo: 'MUNITIONS', care: 'SOINS', food: 'NOURRITURE', misc: 'DIVERS' };

  function item(icon, name, cat, n, kg, extra) {
    var o = { icon: icon, name: name, cat: cat, n: n, kg: kg };
    for (var k in extra || {}) o[k] = extra[k];
    return o;
  }

  var pockets = [
    item('bread', 'Pain', 'food', 12, 0.1, { dur: 92 }), item('bottle', 'Eau', 'food', 8, 0.5, { dur: 80 }),
    item('can', 'Canette', 'food', 10, 0.33), item('burger', 'Burger', 'food', 6, 0.25, { dur: 64 }),
    item('bottle', 'Bière', 'food', 4, 0.5, { dur: 70 }), item('medkit', 'Kit de soin', 'care', 2, 0.5),
    item('bandage', 'Bandage', 'care', 5, 0.1), item('radio', 'Radio', 'misc', 1, 0.8, { locked: true }),
    item('eye', 'Jumelles', 'misc', 1, 0.6), item('flashlight', 'Lampe torche', 'misc', 1, 0.4, { dur: 18 }),
    item('key', 'Clés Sultan RS', 'misc', 1, 0.1, { fresh: true }),
    null, null, null, null, null, null, null, null, null
  ];
  var chest = [
    item('jerrican', 'Jerrican', 'misc', 1, 5), item('ammo', 'Munitions 9 mm', 'ammo', 60, 0.03),
    item('knife', 'Couteau', 'weapon', 1, 0.4, { dur: 22 }), item('can', 'Canette', 'food', 6, 0.33),
    item('bandage', 'Bandage', 'care', 3, 0.1),
    null, null, null, null, null, null, null, null, null, null, null, null, null, null, null
  ];
  var quick = [ item('gun', 'Pistolet', 'weapon', 1, 1.1), null, item('medkit', 'Kit de soin', 'care', 2, 0.5), null, null ];

  var EQ_TOP = [ { id: 'phone', icon: 'phone', name: 'TÉLÉPHONE', on: true, pip: true }, { id: 'outfit', icon: 'hanger', name: 'TENUE COMPLÈTE' } ];
  var EQ_L = [ { icon: 'hat', name: 'CHAPEAU', on: true, pip: true }, { icon: 'shirt', name: 'HAUT' }, { icon: 'glove', name: 'BRAS' }, { icon: 'pants', name: 'PANTALON' }, { icon: 'shoe', name: 'CHAUSSURES', on: true } ];
  var EQ_R = [ { icon: 'mask', name: 'MASQUE', on: true, pip: true }, { icon: 'glasses', name: 'LUNETTES' }, { icon: 'vest', name: 'GILET', on: true, pip: true }, { icon: 'watch', name: 'MONTRE', on: true, pip: true }, { icon: 'chain', name: 'CHAÎNE' } ];

  var lists = { pockets: pockets, chest: chest, quick: quick };
  var filter = 'all';
  var sel = { list: 'pockets', i: 0 };
  var qty = 1;

  function fmt(n) { return n.toFixed(1).replace('.', ','); }

  function slotHtml(it, opts) {
    if (!it) return opts && opts.num ? '<span class="num">' + opts.num + '</span>' : '';
    var h = '';
    if (opts && opts.num) h += '<span class="num">' + opts.num + '</span>';
    if (it.n > 1) h += '<span class="qty">×' + it.n + '</span>';
    if (it.fresh) h += '<span class="badge">NEUF</span>';
    if (it.locked) h += '<span class="lockico">' + ICON('lock') + '</span>';
    h += '<span class="art">' + ICON(it.icon) + '</span>';
    if (!opts || !opts.num) h += '<span class="nm">' + it.name + '</span><span class="wt">' + fmt(it.kg * it.n) + ' kg</span>';
    if (it.dur !== undefined) h += '<span class="dur' + (it.dur < 30 ? ' low' : '') + '"><span style="width:' + it.dur + '%"></span></span>';
    return h;
  }

  function renderGrid(name, el, isQuick) {
    el.innerHTML = '';
    lists[name].forEach(function (it, i) {
      var hidden = it && filter !== 'all' && name === 'pockets' && it.cat !== filter;
      var d = document.createElement('div');
      var show = hidden ? null : it;
      d.className = 'slot ' + (show ? 'filled' : 'empty') + (sel.list === name && sel.i === i && show ? ' is-sel' : '');
      d.innerHTML = slotHtml(show, isQuick ? { num: i + 1 } : null);
      d.dataset.list = name;
      d.dataset.i = i;
      if (show) {
        d.draggable = true;
        d.addEventListener('click', function () { select(name, i); });
        d.addEventListener('dragstart', function (ev) { ev.dataTransfer.setData('text/plain', name + ':' + i); });
      }
      d.addEventListener('dragover', function (ev) { ev.preventDefault(); d.classList.add('drop'); });
      d.addEventListener('dragleave', function () { d.classList.remove('drop'); });
      d.addEventListener('drop', function (ev) {
        ev.preventDefault(); d.classList.remove('drop');
        var from = ev.dataTransfer.getData('text/plain').split(':');
        move(from[0], +from[1], name, i);
      });
      el.appendChild(d);
    });
  }

  function move(fl, fi, tl, ti) {
    if (fl === tl && fi === ti) return;
    var a = lists[fl][fi], b = lists[tl][ti];
    if (b && a && b.name === a.name) { b.n += a.n; lists[fl][fi] = null; }
    else { lists[tl][ti] = a; lists[fl][fi] = b; }
    sel = { list: tl, i: ti };
    render();
  }

  function weight(list) { return list.reduce(function (s, it) { return s + (it ? it.kg * it.n : 0); }, 0); }

  function renderFilters() {
    var el = document.getElementById('filters');
    el.innerHTML = '';
    Object.keys(CATS).forEach(function (k) {
      var count = pockets.filter(function (it) { return it && (k === 'all' || it.cat === k); }).length;
      var b = document.createElement('button');
      b.type = 'button';
      b.className = filter === k ? 'is-active' : '';
      b.textContent = CATS[k] + ' ' + count;
      b.addEventListener('click', function () { filter = k; render(); });
      el.appendChild(b);
    });
  }

  function renderEquip() {
    function fill(el, it) {
      el.className = 'slot eq' + (el.classList.contains('wide') ? ' wide' : '') + (it.on ? ' on' : '');
      el.innerHTML = (it.pip ? '<span class="pip"></span>' : '') + '<span class="art">' + ICON(it.icon) + '</span><span class="nm">' + it.name + '</span>';
    }
    document.querySelectorAll('.eq-top .slot').forEach(function (el, i) { el.classList.add('wide'); fill(el, EQ_TOP[i]); });
    ['.eq-l', '.eq-r'].forEach(function (sel, c) {
      var col = document.querySelector(sel);
      col.innerHTML = '';
      (c ? EQ_R : EQ_L).forEach(function (it) { var d = document.createElement('div'); col.appendChild(d); fill(d, it); });
    });
  }

  function renderDetail() {
    var it = lists[sel.list][sel.i];
    if (!it) return;
    document.getElementById('dIcon').innerHTML = ICON(it.icon);
    document.getElementById('dCat').textContent = CAT_LABEL[it.cat];
    document.getElementById('dName').textContent = it.name;
    var where = sel.list === 'chest' ? 'dans le coffre' : sel.list === 'quick' ? 'en barre rapide' : 'en poche';
    document.getElementById('dMeta').textContent = fmt(it.kg) + ' kg l’unité · ' + it.n + ' ' + where + (it.dur !== undefined ? ' · état ' + it.dur + ' %' : '');
    qty = Math.min(qty, it.n) || 1;
    document.getElementById('qty').textContent = qty;
  }

  function select(list, i) { sel = { list: list, i: i }; qty = 1; render(); }

  function render() {
    renderFilters();
    renderGrid('pockets', document.getElementById('pockets'));
    renderGrid('chest', document.getElementById('chest'));
    renderGrid('quick', document.getElementById('quick'), true);
    var w = weight(pockets);
    document.getElementById('pocketWeight').textContent = fmt(w);
    document.getElementById('pocketBar').style.width = Math.min(100, w / 24 * 100) + '%';
    document.getElementById('pocketCount').textContent = pockets.filter(Boolean).length + ' / 20';
    document.getElementById('chestWeight').textContent = fmt(weight(chest));
    renderDetail();
  }

  document.getElementById('qPlus').addEventListener('click', function () { var it = lists[sel.list][sel.i]; if (it && qty < it.n) { qty++; renderDetail(); } });
  document.getElementById('qMinus').addEventListener('click', function () { if (qty > 1) { qty--; renderDetail(); } });


  /* ---------------- Actions ---------------- */
  var EAT = { food: true, care: true };
  function current() { return lists[sel.list][sel.i]; }
  function take(n) {
    var it = current();
    if (!it) return;
    it.n -= n;
    if (it.n <= 0) lists[sel.list][sel.i] = null;
    qty = 1;
    render();
  }
  function use() {
    var it = current();
    if (!it) return toast('Choisis un objet');
    if (EAT[it.cat]) { var n = qty; toast((it.cat === 'food' ? 'Consommé : ' : 'Utilisé : ') + n + ' × ' + it.name); take(n); }
    else if (it.cat === 'weapon') toast(it.name + ' en main');
    else toast(it.name + ' : utilisé');
  }
  function give() {
    var it = current();
    if (!it) return toast('Choisis un objet');
    var n = qty, name = it.name;
    take(n);
    toast('Donné à Marcus Jones : ' + n + ' × ' + name);
  }
  document.getElementById('btnUse').addEventListener('click', use);
  document.getElementById('btnGive').addEventListener('click', give);
  document.getElementById('btnSort').addEventListener('click', function () {
    var order = { weapon: 0, ammo: 1, care: 2, food: 3, misc: 4 };
    var items = pockets.filter(Boolean).sort(function (x, y) { return order[x.cat] - order[y.cat] || x.name.localeCompare(y.name); });
    for (var i = 0; i < pockets.length; i++) pockets[i] = items[i] || null;
    sel = { list: 'pockets', i: 0 };
    render();
    toast('Poches rangées');
  });
  document.getElementById('btnTake').addEventListener('click', function () {
    var moved = 0;
    chest.forEach(function (it, ci) {
      if (!it) return;
      var same = pockets.find(function (p) { return p && p.name === it.name; });
      if (same) { same.n += it.n; chest[ci] = null; moved++; return; }
      var free = pockets.indexOf(null);
      if (free >= 0) { pockets[free] = it; chest[ci] = null; moved++; }
    });
    render();
    toast(moved ? moved + ' objet' + (moved > 1 ? 's' : '') + ' pris dans le coffre' : 'Le coffre est vide');
  });
  document.addEventListener('dblclick', function (e) { if (e.target.closest('.slot.filled')) use(); });
  document.addEventListener('keydown', function (e) {
    if (e.key === 'e' || e.key === 'E') use();
    var n = parseInt(e.key, 10);
    if (n >= 1 && n <= 5) {
      var it = quick[n - 1];
      if (it) { sel = { list: 'quick', i: n - 1 }; render(); toast(it.name + ' en main'); } else toast('Emplacement ' + n + ' vide');
    }
  });
  document.querySelector('.equip').addEventListener('click', function (e) {
    var s = e.target.closest('.slot.eq');
    if (!s) return;
    s.classList.toggle('on');
    var nm = s.querySelector('.nm').textContent.toLowerCase();
    toast((s.classList.contains('on') ? 'Équipé : ' : 'Retiré : ') + nm);
  });

  fillIcons();
  renderEquip();

  /* ---------------- Silhouette homme / femme ---------------- */
  // Moitié gauche du corps (x de 0 à 100), le côté droit est le miroir. Courbes de Catmull-Rom.
  var BODY = {
    // Contour gauche du corps (sans la tête), du cou jusqu'à l'entrejambe ; le côté droit est le miroir.
    m: [[92,70],[90,88],[76,96],[60,102],[48,112],[42,128],[40,148],[38,180],[36,205],[34,222],[32,250],[30,275],[29,290],[26,302],[24,318],[27,330],[33,332],[36,320],[37,305],[38,292],[42,262],[46,232],[48,214],[52,180],[56,150],[60,140],[62,170],[66,205],[68,230],[64,258],[60,282],[60,320],[62,360],[66,395],[64,410],[62,440],[64,470],[70,500],[68,512],[60,524],[62,530],[86,530],[88,518],[88,500],[92,470],[92,440],[92,405],[94,380],[96,340],[98,312],[100,304]],
    f: [[93,72],[92,90],[80,98],[66,104],[56,114],[51,130],[49,150],[47,180],[45,205],[43,222],[41,250],[39,274],[38,288],[35,300],[33,316],[36,328],[42,330],[45,318],[46,304],[47,290],[50,262],[53,232],[55,214],[58,182],[62,152],[64,142],[66,170],[70,200],[73,226],[68,252],[60,278],[58,316],[61,356],[66,392],[64,410],[62,440],[65,470],[71,500],[69,512],[63,523],[65,529],[87,529],[88,517],[88,500],[92,470],[92,440],[92,406],[94,382],[96,344],[98,314],[100,306]]
  };
  // Combinaison claire : épaules, torse, bassin échancré (comme une tenue d'essayage).
  var SUIT = {
    m: [[100,96],[86,95],[70,102],[57,114],[57,138],[60,140],[62,170],[66,205],[68,230],[64,258],[61,278],[74,288],[88,298],[100,304]],
    f: [[100,98],[88,97],[74,104],[62,114],[61,138],[64,142],[66,170],[70,200],[73,226],[68,252],[61,276],[74,288],[88,300],[100,306]]
  };
  var HEAD = {
    m: 'M100 8 C116 8 126 20 126 38 C126 52 122 62 114 68 C110 72 105 74 100 74 C95 74 90 72 86 68 C78 62 74 52 74 38 C74 20 84 8 100 8 Z',
    f: 'M100 9 C116 9 125 21 125 38 C125 51 121 61 113 67 C109 71 105 73 100 73 C95 73 91 71 87 67 C79 61 75 51 75 38 C75 21 84 9 100 9 Z M76 30 C78 14 88 6 100 6 C114 6 124 14 126 30 C127 44 128 56 124 66 C122 50 118 36 112 28 C106 34 92 34 86 28 C80 36 77 50 76 66 C72 56 74 42 76 30 Z'
  };
  // Lignes de modelé : pectoraux, ligne centrale, abdominaux, genoux.
  var LINES = {
    m: 'M76 138 C86 150 96 148 100 144 C104 148 114 150 124 138 M100 150 V250 M84 190 C92 194 108 194 116 190 M86 220 C94 224 106 224 114 220 M70 396 C74 402 82 402 86 396 M130 396 C126 402 118 402 114 396',
    f: 'M76 150 C80 170 96 172 100 158 C104 172 120 170 124 150 M100 176 V246 M70 398 C74 404 82 404 86 398 M130 398 C126 404 118 404 114 398'
  };
  function curve(pts) {
    var d = 'M' + pts[0][0] + ' ' + pts[0][1];
    for (var i = 0; i < pts.length - 1; i++) {
      var p0 = pts[i - 1] || pts[i], p1 = pts[i], p2 = pts[i + 1], p3 = pts[i + 2] || p2;
      var c1x = p1[0] + (p2[0] - p0[0]) / 6, c1y = p1[1] + (p2[1] - p0[1]) / 6;
      var c2x = p2[0] - (p3[0] - p1[0]) / 6, c2y = p2[1] - (p3[1] - p1[1]) / 6;
      d += ' C' + c1x.toFixed(1) + ' ' + c1y.toFixed(1) + ' ' + c2x.toFixed(1) + ' ' + c2y.toFixed(1) + ' ' + p2[0] + ' ' + p2[1];
    }
    return d;
  }
  function mirrored(left) {
    var right = left.slice().reverse().map(function (p) { return [200 - p[0], p[1]]; });
    return curve(left.concat(right.slice(1))) + ' Z';
  }
  function setGender(g) {
    var body = mirrored(BODY[g]);
    document.getElementById('hBody').setAttribute('d', body);
    document.getElementById('hSuit').setAttribute('d', mirrored(SUIT[g]));
    document.getElementById('hHead').setAttribute('d', HEAD[g]);
    document.getElementById('hLines').setAttribute('d', LINES[g]);
    document.getElementById('hclipPath').setAttribute('d', body + ' ' + HEAD[g]);
    document.querySelectorAll('#genderSeg button').forEach(function (b) { b.classList.toggle('is-on', b.dataset.g === g); });
  }
  document.querySelectorAll('#genderSeg button').forEach(function (b) {
    b.addEventListener('click', function () { setGender(b.dataset.g); });
  });
  // En jeu, la vitrine envoie le sexe du modèle du joueur (mp_f_freemode_01 = femme).
  window.addEventListener('message', function (e) {
    if (e.data && e.data.action === 'showcase:gender') setGender(e.data.female ? 'f' : 'm');
    // En jeu : une caméra filme le vrai personnage au centre, la silhouette dessinée s'efface.
    if (e.data && e.data.action === 'showcase:pedcam') document.getElementById('holo').classList.toggle('is-live', !!e.data.on);
  });
  var q = new URLSearchParams(window.location.search).get('g');
  setGender(q === 'f' ? 'f' : 'm');
  render();
})();
