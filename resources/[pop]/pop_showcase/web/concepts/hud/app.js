/* Concept HUD : notifications qui arrivent en boucle, progression, compteur vivant. */
(function () {
  'use strict';
  fillIcons();

  var FEED = [
    { type: 'info', icon: 'bell', title: 'Nouveau contrat', text: 'Regarde le tableau de l’atelier' },
    { type: 'warn', icon: 'alert', title: 'Moteur endommagé', text: 'Répare-le avant de repartir' },
    { type: 'err', icon: 'cash', title: 'Pas assez d’argent', text: 'Il te manque 2 400 $' },
    { type: 'ok', icon: 'check', title: 'Véhicule rangé', text: 'Sultan RS · garage Legion' },
    { type: 'info', icon: 'phone', title: 'Marcus Jones', text: 'On se retrouve au port à 20 h ?' },
    { type: 'ok', icon: 'card', title: 'Virement reçu', text: '+ 1 200 $ de Fleeca' }
  ];
  var list = document.getElementById('notes');
  var next = 0;

  function push() {
    var n = FEED[next % FEED.length];
    next++;
    var li = document.createElement('li');
    li.className = 'note ' + n.type;
    li.innerHTML = '<span class="n-ico">' + ICON(n.icon) + '</span><div><b></b><span></span></div>';
    li.querySelector('b').textContent = n.title;
    li.querySelector('div span').textContent = n.text;
    list.insertBefore(li, list.firstChild);
    var items = list.querySelectorAll('.note:not(.out)');
    if (items.length > 4) {
      var last = items[items.length - 1];
      last.classList.add('out');
      setTimeout(function () { last.remove(); }, 360);
    }
  }
  for (var i = 0; i < 4; i++) push();
  setInterval(push, 2600);

  // Progression de crochetage, qui recommence.
  var p = 0;
  setInterval(function () {
    p = p >= 100 ? 0 : p + 1;
    document.getElementById('pgFill').style.width = p + '%';
    document.getElementById('pgVal').textContent = p + ' %';
  }, 60);

  // Compteur qui respire un peu.
  var t = 0;
  setInterval(function () {
    t += 0.15;
    var speed = Math.round(108 + Math.sin(t) * 6);
    var rpm = Math.round(68 + Math.sin(t * 1.7) * 12);
    document.getElementById('speed').textContent = speed;
    document.getElementById('rpm').style.width = rpm + '%';
    document.getElementById('rpmTxt').textContent = rpm + ' %';
  }, 120);
})();
