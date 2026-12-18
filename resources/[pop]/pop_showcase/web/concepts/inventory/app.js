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
  render();
})();
