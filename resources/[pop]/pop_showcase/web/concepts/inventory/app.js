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

  fillIcons();
  renderEquip();

  /* ---------------- Silhouette homme / femme ---------------- */
  // Moitié gauche du corps (x de 0 à 100), le côté droit est le miroir. Courbes de Catmull-Rom.
  var BODY = {
    m: [[100,82],[90,84],[86,98],[70,104],[54,110],[44,124],[40,150],[36,200],[32,250],[30,292],[26,316],[24,334],[30,344],[38,336],[40,312],[44,290],[48,248],[54,202],[58,168],[60,210],[62,250],[60,286],[62,330],[64,380],[66,430],[68,480],[66,506],[62,518],[90,520],[92,500],[92,470],[94,420],[96,370],[98,322],[100,306]],
    f: [[100,84],[92,86],[88,100],[76,106],[62,112],[54,126],[50,150],[46,198],[42,246],[40,286],[36,310],[34,328],[40,338],[46,330],[48,306],[52,284],[56,244],[60,200],[62,172],[64,200],[70,236],[66,262],[56,296],[56,340],[62,390],[66,438],[68,482],[68,506],[64,518],[90,520],[92,500],[92,470],[94,424],[96,376],[98,330],[100,312]]
  };
  var HEAD = {
    m: 'M100 10 C120 10 132 26 132 48 C132 70 118 86 100 86 C82 86 68 70 68 48 C68 26 80 10 100 10 Z',
    f: 'M100 10 C124 10 136 30 134 54 C133 74 136 92 128 104 C122 96 118 90 116 86 C111 88 106 89 100 89 C94 89 89 88 84 86 C82 90 78 96 72 104 C64 92 67 74 66 54 C64 30 76 10 100 10 Z'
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
  function bodyPath(g) {
    var left = BODY[g];
    var right = left.slice().reverse().map(function (p) { return [200 - p[0], p[1]]; });
    return curve(left.concat(right.slice(1))) + ' Z ' + HEAD[g];
  }
  function setGender(g) {
    var d = bodyPath(g);
    document.getElementById('hBody').setAttribute('d', d);
    document.getElementById('hclipPath').setAttribute('d', d);
    document.querySelectorAll('#genderSeg button').forEach(function (b) { b.classList.toggle('is-on', b.dataset.g === g); });
  }
  document.querySelectorAll('#genderSeg button').forEach(function (b) {
    b.addEventListener('click', function () { setGender(b.dataset.g); });
  });
  // En jeu, la vitrine envoie le sexe du modèle du joueur (mp_f_freemode_01 = femme).
  window.addEventListener('message', function (e) {
    if (e.data && e.data.action === 'showcase:gender') setGender(e.data.female ? 'f' : 'm');
  });
  var q = new URLSearchParams(window.location.search).get('g');
  setGender(q === 'f' ? 'f' : 'm');
  render();
})();
