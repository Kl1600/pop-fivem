/* Concept « Acide » : récolte et anneau animés, bascule, curseur, couleur en direct. */
(function () {
  'use strict';
  fillIcons();

  var t = 0;
  setInterval(function () {
    t = (t + 1) % 200;
    var pct = Math.round(t / 2);
    document.getElementById('hBar').style.width = pct + '%';
    document.getElementById('hPct').textContent = pct + ' %';
    var s = Math.round(t / 10);
    document.getElementById('hNow').textContent = '00:' + (s < 10 ? '0' : '') + s;
    document.getElementById('qRing').style.strokeDashoffset = 327 - 327 * ((t % 50) / 50);
  }, 100);

  var tg = document.getElementById('tg');
  tg.addEventListener('click', function () {
    tg.classList.toggle('is-on');
    tg.querySelector('b').textContent = tg.classList.contains('is-on') ? 'Activées' : 'Désactivées';
  });

  var vol = document.getElementById('vol');
  function paintVol() { vol.style.setProperty('--v', vol.value + '%'); document.getElementById('volV').textContent = vol.value; }
  vol.addEventListener('input', paintVol);
  paintVol();

  var hex = document.getElementById('hexIn');
  hex.addEventListener('input', function () {
    if (/^#[0-9a-f]{6}$/i.test(hex.value)) document.getElementById('chipC').style.background = hex.value;
  });

  // Invites : l'action choisie passe en vert
  var prompts = document.querySelectorAll('.prompt');
  prompts.forEach(function (p) {
    p.addEventListener('click', function () {
      prompts.forEach(function (x) { x.classList.toggle('ghosted', x !== p); });
      toast(p.textContent.trim());
    });
  });
  // QTE : appuie sur A pendant que l'anneau tourne
  var score = 0;
  document.addEventListener('keydown', function (e) {
    if (e.key === 'a' || e.key === 'A') { score++; toast('Réussi · ' + score + ' / 3'); if (score >= 3) { score = 0; toast('Braquage réussi'); } }
  });
  // Formulaire : vérification de la date
  var form = document.querySelector('.form');
  var dateField = form.querySelector('.field.err') || form.querySelectorAll('.field')[2];
  var dateInput = dateField.querySelector('input');
  function checkDate() {
    var m = /^(\d{2})\/(\d{2})\/(\d{4})$/.exec(dateInput.value.trim());
    var ok = false;
    if (m) { var d = new Date(+m[3], +m[2] - 1, +m[1]); ok = d.getDate() === +m[1] && d.getMonth() === +m[2] - 1; }
    dateField.classList.toggle('err', !ok);
    var small = dateField.querySelector('small');
    if (small) small.textContent = ok ? '' : 'Cette date n’existe pas.';
    return ok;
  }
  dateInput.addEventListener('input', checkDate);
  var fb = form.querySelectorAll('.f-actions .btn');
  fb[1].addEventListener('click', function () { toast(checkDate() ? 'Profil enregistré' : 'Corrige la date de naissance'); });
  fb[0].addEventListener('click', function () { toast('Modifications annulées'); });
  // Compétences
  var skills = document.querySelectorAll('.skill');
  skills.forEach(function (s) {
    s.style.cursor = 'pointer';
    s.addEventListener('click', function () { skills.forEach(function (x) { x.classList.toggle('is-on', x === s); }); });
  });
  // Confirmation
  var db = document.querySelectorAll('.dialog .btn');
  db[0].addEventListener('click', function () { toast('Personnage supprimé (démo)'); });
  db[1].addEventListener('click', function () { toast('Suppression annulée'); });
})();
