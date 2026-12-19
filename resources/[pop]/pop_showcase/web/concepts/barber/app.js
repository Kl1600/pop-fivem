/* Concept barbier : catégories, variantes, couleurs et panier recalculé. */
(function () {
  'use strict';
  fillIcons();

  var CATS = [
    { id: 'hair', icon: 'scissors', name: 'COUPES', items: ['Dégradé bas', 'Buzz cut', 'Mi-long', 'Plaqué', 'Crête', 'Tresses', 'Chignon', 'Afro', 'Undercut', 'Mulet', 'Ondulé', 'Rasé'], base: 120 },
    { id: 'beard', icon: 'beard', name: 'BARBES', items: ['Trois jours', 'Bouc', 'Collier', 'Pleine', 'Moustache', 'Ancre', 'Favoris', 'Rasé net'], base: 80 },
    { id: 'brows', icon: 'eye', name: 'SOURCILS', items: ['Naturels', 'Fins', 'Épais', 'Arqués', 'Droits', 'Fendus'], base: 40 },
    { id: 'makeup', icon: 'lipstick', name: 'MAQUILLAGE', items: ['Smoky', 'Liner', 'Gloss', 'Mat', 'Blush', 'Paillettes'], base: 60 },
    { id: 'tattoo', icon: 'tattoo', name: 'TATOUAGES', items: ['Nuque', 'Tempe', 'Joue', 'Gorge', 'Front', 'Sous l’œil'], base: 250 },
    { id: 'care', icon: 'brush', name: 'SOINS', items: ['Gommage', 'Masque', 'Hydratation', 'Rasage chaud'], base: 35 }
  ];
  var ICONS = { hair: 'scissors', beard: 'beard', brows: 'eye', makeup: 'lipstick', tattoo: 'tattoo', care: 'brush' };
  var COLORS = ['#0f0e0d', '#3b2416', '#6b4423', '#a8743f', '#d9b27a', '#e8e3d8', '#8e1b2c', '#2f4f7f'];

  var cat = 0, variant = 2, color = 1;
  var cart = [ { key: 'beard-0', name: 'Barbe · Trois jours', price: 80 }, { key: 'care-3', name: 'Soins · Rasage chaud', price: 35 } ];

  function price(c, i) { return c.base + (i % 4) * 30; }
  function money(n) { return n.toLocaleString('fr-FR') + ' $'; }

  function renderRail() {
    var rail = document.getElementById('rail');
    rail.innerHTML = '';
    CATS.forEach(function (c, i) {
      var b = document.createElement('button');
      b.type = 'button';
      b.title = c.name;
      b.className = i === cat ? 'is-on' : '';
      b.innerHTML = ICON(c.icon);
      b.addEventListener('click', function () { cat = i; variant = 0; render(); });
      rail.appendChild(b);
    });
  }

  function renderVariants() {
    var c = CATS[cat];
    document.getElementById('catName').textContent = c.name;
    document.getElementById('catCount').textContent = c.items.length + ' STYLES';
    var el = document.getElementById('variants');
    el.innerHTML = '';
    c.items.forEach(function (name, i) {
      var b = document.createElement('button');
      b.type = 'button';
      b.className = 'v' + (i === variant ? ' is-on' : '');
      b.innerHTML = '<span class="v-n">' + (i < 9 ? '0' : '') + (i + 1) + '</span><span class="v-art">' + ICON(ICONS[c.id]) + '</span>' +
        '<span><span class="v-name"></span><br><span class="v-price">' + money(price(c, i)) + '</span></span>';
      b.querySelector('.v-name').textContent = name;
      b.addEventListener('click', function () { variant = i; addToCart(); render(); });
      el.appendChild(b);
    });
  }

  function renderSwatches() {
    var el = document.getElementById('swatches');
    el.innerHTML = '';
    COLORS.forEach(function (hex, i) {
      var b = document.createElement('button');
      b.type = 'button';
      b.className = 'sw' + (i === color ? ' is-on' : '');
      b.style.background = hex;
      b.addEventListener('click', function () { color = i; renderSwatches(); });
      el.appendChild(b);
    });
  }

  function addToCart() {
    var c = CATS[cat];
    var key = c.id;
    cart = cart.filter(function (it) { return it.key.split('-')[0] !== key; });
    var label = c.name.charAt(0) + c.name.slice(1).toLowerCase();
    cart.unshift({ key: key + '-' + variant, name: label.replace(/s$/, '') + ' · ' + c.items[variant], price: price(c, variant) });
  }

  function renderCart() {
    var el = document.getElementById('cartList');
    el.innerHTML = '';
    cart.forEach(function (it, i) {
      var li = document.createElement('li');
      li.innerHTML = '<span class="bul"></span><span></span><em>' + money(it.price) + '</em><button type="button" title="Retirer">' + ICON('x') + '</button>';
      li.querySelector('span:nth-child(2)').textContent = it.name;
      li.querySelector('button').addEventListener('click', function () { cart.splice(i, 1); renderCart(); });
      el.appendChild(li);
    });
    document.getElementById('cartCount').textContent = cart.length + ' ARTICLE' + (cart.length > 1 ? 'S' : '');
    document.getElementById('total').textContent = money(cart.reduce(function (s, it) { return s + it.price; }, 0));
  }

  function render() { renderRail(); renderVariants(); renderCart(); }

  var range = document.getElementById('opacity');
  range.addEventListener('input', function () { document.getElementById('opVal').textContent = range.value + ' %'; });
  document.querySelectorAll('.seg button').forEach(function (b) {
    b.addEventListener('click', function () { document.querySelectorAll('.seg button').forEach(function (x) { x.classList.toggle('is-on', x === b); }); });
  });
  document.querySelectorAll('.cam button').forEach(function (b) {
    b.addEventListener('click', function () { document.querySelectorAll('.cam button').forEach(function (x) { x.classList.toggle('is-on', x === b); }); });
  });

  addToCart();
  renderSwatches();
  render();

  // Actions : achat, mémoriser, caméra
  document.querySelector('.buy').addEventListener('click', function () {
    if (!cart.length) return toast('Le panier est vide');
    var total = cart.reduce(function (s, it) { return s + it.price; }, 0);
    cart = [];
    renderCart();
    toast('Paiement de ' + money(total) + ' accepté · facture envoyée');
  });
  document.querySelector('.ghost').addEventListener('click', function () { toast('Look mémorisé dans tes favoris'); });
  document.querySelectorAll('.cam button').forEach(function (b) {
    b.addEventListener('click', function () { toast('Caméra : ' + b.textContent.trim().toLowerCase()); });
  });
})();
