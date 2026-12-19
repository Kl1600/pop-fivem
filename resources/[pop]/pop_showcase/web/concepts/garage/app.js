/* Concept garage : liste de véhicules, fiche et caractéristiques qui suivent la sélection. */
(function () {
  'use strict';
  fillIcons();
  // Silhouettes de profil dessinées pour la vitrine (berline, coupé, SUV, moto).
  var SHAPES = {
    sedan: 'M8 40 L20 40 M44 40 L106 40 M130 40 L142 40 L142 32 Q140 26 128 24 L104 22 L86 12 Q80 9 70 9 L50 9 Q42 10 36 16 L26 24 Q12 26 8 32 Z',
    coupe: 'M8 40 L20 40 M44 40 L106 40 M130 40 L144 40 L144 33 Q142 27 124 25 L98 23 L80 14 Q74 12 64 12 L50 13 Q40 15 32 22 L18 26 Q8 28 8 34 Z',
    suv: 'M8 40 L20 40 M44 40 L106 40 M130 40 L142 40 L142 26 Q141 20 132 19 L110 18 L96 6 Q92 4 84 4 L36 4 Q28 4 24 10 L16 20 Q8 21 8 28 Z',
    bike: 'M36 40 L60 22 L92 22 L114 40 M60 22 L70 10 L84 10 M92 22 L100 12 L108 12'
  };
  function shape(kind, wheels) {
    var w = kind === 'bike' ? '<circle cx="36" cy="40" r="11"/><circle cx="114" cy="40" r="11"/>' : '<circle cx="32" cy="40" r="11"/><circle cx="118" cy="40" r="11"/>';
    return '<svg viewBox="0 0 150 54" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linejoin="round" stroke-linecap="round" aria-hidden="true"><path d="' + SHAPES[kind] + '"/>' + w + '</svg>';
  }
  var CARS = [
    { model: 'sultanrs', brand: 'Karin', name: 'Sultan RS', plate: '42 GEO 18', kind: 'sedan', out: false, desc: 'Une compacte nerveuse, quatre roues motrices et un turbo qui ne pardonne pas.', s: [206, 74, 5.1, 66, 3.2, 40, 4, 50] },
    { model: 'infernus', brand: 'Pegassi', name: 'Infernus', plate: 'POP 001', kind: 'coupe', out: false, desc: 'Le coupé des grands soirs : bas, large et très rapide.', s: [248, 92, 3.4, 90, 2.1, 22, 2, 25] },
    { model: 'baller', brand: 'Gallivanter', name: 'Baller', plate: '7 ZRT 31', kind: 'suv', out: true, desc: 'Un grand SUV confortable pour la famille ou l’équipe.', s: [178, 58, 7.8, 40, 6.5, 72, 4, 90] },
    { model: 'tornado', brand: 'Declasse', name: 'Tornado', plate: 'OLD 66', kind: 'sedan', out: false, desc: 'Un classique, doux et bruyant, idéal pour une balade.', s: [152, 48, 10.2, 28, 7.4, 64, 4, 55] },
    { model: 'bati', brand: 'Pegassi', name: 'Bati 801', plate: 'MOTO 12', kind: 'bike', out: false, desc: 'Une sportive qui se faufile partout en ville.', s: [230, 86, 3.0, 94, 1.5, 12, 2, 8] },
    { model: 'schafter2', brand: 'Benefactor', name: 'Schafter', plate: 'BIZ 404', kind: 'sedan', out: false, desc: 'Berline d’affaires, discrète et bien équipée.', s: [196, 70, 6.1, 58, 4.4, 52, 4, 60] }
  ];
  var sel = 0;
  // Vraies images des véhicules GTA : catalogue public de FiveM, chargé en jeu (rien n'est livré dans le script).
  // Si l'image ne charge pas (hors ligne), la silhouette dessinée reste affichée.
  var IMG = 'https://docs.fivem.net/vehicles/';
  function photo(model, cls) {
    return '<img class="' + cls + '" src="' + IMG + model + '.webp" alt="" onload="this.parentNode.classList.add(\'has-img\')" onerror="this.remove()">';
  }

  function specs(c) {
    var rows = [
      ['Vitesse max', c.s[0] + ' km/h', c.s[1]],
      ['0 à 100 km/h', String(c.s[2]).replace('.', ',') + ' s', c.s[3]],
      ['Freinage 100 à 0', String(c.s[4]).replace('.', ',') + ' s', c.s[5]],
      ['Places · coffre', c.s[6] + ' · ' + c.s[7] + ' kg', Math.min(100, c.s[7])]
    ];
    var el = document.getElementById('specs');
    el.innerHTML = '';
    rows.forEach(function (r) {
      var li = document.createElement('li');
      li.innerHTML = '<div class="row"><span>' + r[0] + '</span><b>' + r[1] + '</b></div><div class="tr"><span style="width:' + r[2] + '%"></span></div>';
      el.appendChild(li);
    });
  }

  function render() {
    var c = CARS[sel];
    document.getElementById('vBrand').textContent = c.brand;
    document.getElementById('vName').textContent = c.name;
    document.getElementById('vDesc').textContent = c.desc;
    document.getElementById('vPlate').textContent = c.plate;
    var st = document.getElementById('vState');
    st.textContent = c.out ? 'Déjà sorti' : 'Au garage';
    st.className = 'pill ' + (c.out ? 'out' : 'ok');
    document.getElementById('out').disabled = c.out;
    specs(c);
    var hero = document.getElementById('hero');
    hero.className = 'hero';
    hero.innerHTML = photo(c.model, 'h-img');
    var list = document.getElementById('cars');
    list.innerHTML = '';
    CARS.forEach(function (v, i) {
      var b = document.createElement('button');
      b.type = 'button';
      b.className = 'car' + (i === sel ? ' is-on' : '');
      b.innerHTML = '<span class="dot' + (v.out ? ' out' : '') + '"></span><span class="pic">' + shape(v.kind) + photo(v.model, 'c-img') + '</span>' + '<span class="c-row"><b></b><span></span></span>';
      b.querySelector('b').textContent = v.name;
      b.querySelector('.c-row span').textContent = v.plate;
      b.addEventListener('click', function () { sel = i; render(); });
      list.appendChild(b);
    });
    document.getElementById('count').textContent = '· ' + CARS.length;
  }
  document.getElementById('out').addEventListener('click', function () {
    var c = CARS[sel];
    if (c.out) return;
    CARS.forEach(function (v) { if (v.out === 'me') v.out = false; });
    c.out = 'me';
    game('spawnVehicle', { model: c.model, plate: c.plate });
    toast(c.name + ' sorti du garage');
    render();
  });
  document.getElementById('store').addEventListener('click', function () {
    var c = CARS.find(function (v) { return v.out === 'me'; });
    if (!c) return toast('Aucun véhicule sorti');
    c.out = false;
    game('storeVehicle');
    toast(c.name + ' rangé au garage');
    render();
  });
  document.addEventListener('keydown', function (e) {
    if (e.key === 'ArrowRight') { sel = (sel + 1) % CARS.length; render(); }
    if (e.key === 'ArrowLeft') { sel = (sel + CARS.length - 1) % CARS.length; render(); }
  });
  render();
})();
