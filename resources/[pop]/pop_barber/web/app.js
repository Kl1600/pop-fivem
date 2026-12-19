/* POP Barber : concept « barbier » du showcase branché sur le jeu. Chaque choix s'applique en direct ; le panier
   liste les catégories modifiées, le serveur recalcule le prix. */
(function () {
  'use strict';
  fillIcons();
  var $ = function (id) { return document.getElementById(id); };
  var ICONS = { hair: 'scissors', beard: 'beard', eyebrows: 'eye', chest: 'shirt', makeup: 'brush', lipstick: 'lipstick', blush: 'brush' };
  var cats = [], cat = 0, state = {}, cart = {};

  function money(n) { return String(n).replace(/\B(?=(\d{3})+(?!\d))/g, ' ') + ' $'; }
  function pad(n) { return (n < 10 ? '0' : '') + n; }
  function cur() { return cats[cat]; }
  function preview() {
    var c = cur(), s = state[c.id];
    cart[c.id] = true;
    Pop.post('preview', { cat: c.id, index: s.index, color: s.color, opacity: s.opacity });
    $('before').classList.remove('is-on'); $('after').classList.add('is-on');
    renderCart();
  }

  function renderRail() {
    var rail = $('rail'); rail.textContent = '';
    cats.forEach(function (c, i) {
      var b = document.createElement('button');
      b.type = 'button'; b.title = c.label; b.className = i === cat ? 'is-on' : '';
      b.innerHTML = ICON(ICONS[c.id] || 'scissors');
      b.addEventListener('click', function () { cat = i; render(); });
      rail.appendChild(b);
    });
  }
  function renderVariants() {
    var c = cur(), s = state[c.id];
    $('catName').textContent = c.label;
    $('catCount').textContent = Pop.t('ui_styles', c.count);
    var el = $('variants'); el.textContent = '';
    var from = c.overlay ? -1 : 0;
    for (var i = from; i < c.count; i++) (function (i) {
      var b = document.createElement('button');
      b.type = 'button';
      b.className = 'v' + (i === s.index ? ' is-on' : '');
      b.innerHTML = '<span class="v-n"></span><span class="v-art">' + ICON(ICONS[c.id] || 'scissors') + '</span><span><span class="v-name"></span><br><span class="v-price"></span></span>';
      b.querySelector('.v-n').textContent = i < 0 ? '—' : pad(i + 1);
      b.querySelector('.v-name').textContent = i < 0 ? Pop.t('ui_none') : Pop.t('ui_style', pad(i + 1));
      b.querySelector('.v-price').textContent = money(c.price);
      b.addEventListener('click', function () { s.index = i; preview(); renderVariants(); });
      el.appendChild(b);
    })(i);
    var on = el.querySelector('.is-on'); if (on) on.scrollIntoView({ block: 'nearest' });
  }
  function renderOpts() {
    var c = cur(), s = state[c.id];
    $('colorOpt').classList.toggle('off', !c.colors.length);
    var sw = $('swatches'); sw.textContent = '';
    c.colors.forEach(function (hex, i) {
      var b = document.createElement('button');
      b.type = 'button'; b.className = 'sw' + (i === s.color ? ' is-on' : ''); b.style.background = hex;
      b.addEventListener('click', function () { s.color = i; preview(); renderOpts(); });
      sw.appendChild(b);
    });
    $('opOpt').classList.toggle('off', !c.opacity);
    $('opacity').value = s.opacity; $('opVal').textContent = s.opacity + ' %';
  }
  function renderCart() {
    var el = $('cartList'); el.textContent = '';
    var total = 0, n = 0;
    cats.forEach(function (c) {
      if (!cart[c.id]) return;
      n++; total += c.price;
      var li = document.createElement('li');
      li.innerHTML = '<span class="bul"></span><span></span><em></em><button type="button">' + ICON('x') + '</button>';
      li.children[1].textContent = c.label + ' · ' + (state[c.id].index < 0 ? Pop.t('ui_none') : Pop.t('ui_style', pad(state[c.id].index + 1)));
      li.querySelector('em').textContent = money(c.price);
      li.querySelector('button').addEventListener('click', function () {
        delete cart[c.id];
        state[c.id] = JSON.parse(JSON.stringify(c.current || { index: 0, color: 0, opacity: 100 }));
        Pop.post('drop', { cat: c.id });
        render();
      });
      el.appendChild(li);
    });
    if (!n) { var p = document.createElement('li'); p.className = 'empty'; p.textContent = '—'; el.appendChild(p); }
    $('cartCount').textContent = Pop.t('ui_items', n);
    $('total').textContent = money(total);
    $('buy').disabled = !n;
  }
  function render() { renderRail(); renderVariants(); renderOpts(); renderCart(); }

  Pop.on('open', function (m) {
    var d = m.data || {};
    Pop.locale = d.locale || {};
    document.documentElement.dir = d.rtl ? 'rtl' : 'ltr';
    Pop.translate();
    $('shop').textContent = (d.shop || '').toUpperCase();
    cats = d.cats || []; cat = 0; cart = {}; state = {};
    cats.forEach(function (c) {
      var v = c.current || {};
      state[c.id] = { index: typeof v.index === 'number' ? v.index : 0, color: v.color || 0, opacity: typeof v.opacity === 'number' ? v.opacity : 100 };
    });
    document.querySelectorAll('.cam button').forEach(function (x, i) { x.classList.toggle('is-on', i === 0); });
    render();
    $('stage').classList.add('on');
  });
  Pop.on('close', function () { $('stage').classList.remove('on'); });

  $('opacity').addEventListener('input', function () {
    var s = state[cur().id]; s.opacity = Number($('opacity').value); $('opVal').textContent = s.opacity + ' %';
  });
  $('opacity').addEventListener('change', preview);
  $('before').addEventListener('click', function () { $('before').classList.add('is-on'); $('after').classList.remove('is-on'); Pop.post('compare', { before: true }); });
  $('after').addEventListener('click', function () { $('after').classList.add('is-on'); $('before').classList.remove('is-on'); Pop.post('compare', { before: false }); });
  $('reset').addEventListener('click', function () {
    cart = {};
    cats.forEach(function (c) { state[c.id] = JSON.parse(JSON.stringify(c.current || { index: 0, color: 0, opacity: 100 })); });
    Pop.post('reset'); render();
  });
  $('buy').addEventListener('click', function () { Pop.post('buy'); });
  document.querySelectorAll('.cam button').forEach(function (b) {
    b.addEventListener('click', function () {
      document.querySelectorAll('.cam button').forEach(function (x) { x.classList.toggle('is-on', x === b); });
      Pop.post('camera', { mode: b.dataset.cam });
    });
  });
  window.addEventListener('keydown', function (e) {
    if (!$('stage').classList.contains('on')) return;
    var k = e.key.toLowerCase();
    if (k === 'a' || k === 'q') Pop.post('camera', { turn: -1 });
    else if (k === 'd') Pop.post('camera', { turn: 1 });
  });
  window.addEventListener('wheel', function (e) {
    if (!$('stage').classList.contains('on') || e.target.closest('.variants, .swatches, .c-list')) return;
    Pop.post('camera', { zoom: e.deltaY < 0 ? 1 : -1 });
  });
})();
