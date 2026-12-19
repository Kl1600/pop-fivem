/* Concept écran de chargement : progression simulée en boucle, étapes et astuces qui défilent. */
(function () {
  'use strict';
  fillIcons();
  var STEPS = ['Connexion au serveur…', 'Chargement des ressources…', 'Chargement de la carte…', 'Préparation du personnage…', 'Presque prêt…'];
  var TIPS = [
    'Astuce : appuie sur F1 si tu es admin pour ouvrir la vitrine des interfaces.',
    'Astuce : les mécanos diagnostiquent ton véhicule sur tablette avant de réparer.',
    'Astuce : à la fourrière, ton véhicule t’attend au guichet avec un reçu.',
    'Astuce : l’interface existe en arabe, de droite à gauche.'
  ];
  var p = 0, tip = 0;
  var ring = document.getElementById('ring');
  setInterval(function () {
    p = p >= 100 ? 0 : p + 1;
    ring.style.strokeDashoffset = 170 - 170 * p / 100;
    document.getElementById('pct').textContent = p + ' %';
    document.getElementById('step').textContent = STEPS[Math.min(STEPS.length - 1, Math.floor(p / 20))];
    document.getElementById('seek').style.width = (30 + (p % 50)) + '%';
  }, 90);
  setInterval(function () {
    var el = document.getElementById('tip');
    el.style.opacity = 0;
    setTimeout(function () { tip = (tip + 1) % TIPS.length; el.textContent = TIPS[tip]; el.style.opacity = 1; }, 400);
  }, 4000);

  var TRACKS = [['Vespucci Nights', 'POP Radio · Lo-fi'], ['Del Perro Drive', 'POP Radio · Synthwave'], ['Paleto Morning', 'POP Radio · Chill']];
  var track = 0, playing = true;
  var ctrls = document.querySelectorAll('.ctrls button');
  function setTrack(d) {
    track = (track + d + TRACKS.length) % TRACKS.length;
    document.querySelector('.track b').textContent = TRACKS[track][0];
    document.querySelector('.track > span').textContent = TRACKS[track][1];
  }
  ctrls[0].addEventListener('click', function () { setTrack(-1); });
  ctrls[2].addEventListener('click', function () { setTrack(1); });
  ctrls[1].addEventListener('click', function () {
    playing = !playing;
    ctrls[1].querySelector('.pause-ico').style.borderRightWidth = playing ? '3px' : '0';
    ctrls[1].querySelector('.pause-ico').style.borderLeftWidth = playing ? '3px' : '10px';
    toast(playing ? 'Lecture' : 'Pause');
  });
  document.querySelectorAll('.socials span').forEach(function (s) {
    s.style.cursor = 'pointer';
    s.addEventListener('click', function () { toast('Lien ' + s.textContent.toLowerCase() + ' copié'); });
  });
})();
