/* pop_license : QCM du code, HUD d'examen, carte de permis. Affichage seulement : le serveur juge tout. */
(function () {
  'use strict';

  var $ = function (id) { return document.getElementById(id); };
  var LETTERS = ['A', 'B', 'C', 'D', 'E', 'F'];
  var TYPES = ['theory', 'car', 'bike', 'truck'];
  var ICONS = {
    theory: '<path d="M4 5.5A2.5 2.5 0 0 1 6.5 3H20v15H6.5A2.5 2.5 0 0 0 4 20.5z"/><path d="M4 20.5A2.5 2.5 0 0 0 6.5 23H20v-5"/>',
    car: '<path d="M5 16.5V12l2-5h10l2 5v4.5"/><path d="M3.5 16.5h17v2h-17zM5 12h14"/><circle cx="8" cy="14.3" r=".6"/><circle cx="16" cy="14.3" r=".6"/>',
    bike: '<circle cx="5.5" cy="16" r="3.5"/><circle cx="18.5" cy="16" r="3.5"/><path d="M5.5 16l4-6h5l4 6M9.5 10L8 7H6M14.5 10l1.5-3h2.5"/>',
    truck: '<path d="M2.5 6h11v10h-11zM13.5 9.5h4l3 3.5v3h-7"/><circle cx="6.5" cy="17.5" r="1.8"/><circle cx="17" cy="17.5" r="1.8"/>'
  };

  function svg(paths) {
    return '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">' + paths + '</svg>';
  }

  function clock(seconds) {
    seconds = Math.max(0, Math.floor(seconds));
    var m = Math.floor(seconds / 60), s = seconds % 60;
    return m + ':' + (s < 10 ? '0' : '') + s;
  }

  function el(tag, className, text) {
    var node = document.createElement(tag);
    if (className) node.className = className;
    if (text !== undefined) node.textContent = text;
    return node;
  }

  /* ---------------- Sons (Web Audio, bip court) ---------------- */

  var audio = null;
  Pop.on('sound', function (d) {
    var volume = Number(d.volume) || 0;
    if (volume <= 0) return;
    try {
      audio = audio || new (window.AudioContext || window.webkitAudioContext)();
      var osc = audio.createOscillator(), gain = audio.createGain(), t = audio.currentTime;
      osc.type = 'sine';
      osc.frequency.setValueAtTime(d.name === 'fault' ? 440 : 880, t);
      gain.gain.setValueAtTime(Math.min(1, volume), t);
      gain.gain.exponentialRampToValueAtTime(0.0001, t + 0.18);
      osc.connect(gain).connect(audio.destination);
      osc.start(t);
      osc.stop(t + 0.2);
    } catch (e) { /* audio indisponible */ }
  });

  /* ---------------- Code de la route ---------------- */

  var theory = $('theory');
  var th = null; // { token, questions, answers, index, left, done, submitting }
  var thTimer = null;

  function stopTheoryTimer() {
    if (thTimer) clearInterval(thTimer);
    thTimer = null;
  }

  function renderQuestion() {
    var q = th.questions[th.index], total = th.questions.length;
    $('th-progress').textContent = Pop.t('theory_progress', th.index + 1, total);
    $('th-bar').style.width = ((th.index + 1) / total * 100) + '%';
    $('th-question').textContent = Pop.t(q.id);
    var list = $('th-answers');
    list.textContent = '';
    for (var n = 1; n <= q.answers; n++) {
      var btn = el('button', 'th-answer' + (th.answers[th.index + 1] === n ? ' is-selected' : ''));
      btn.type = 'button';
      btn.setAttribute('role', 'radio');
      btn.setAttribute('aria-checked', th.answers[th.index + 1] === n ? 'true' : 'false');
      btn.appendChild(el('span', 'letter', LETTERS[n - 1] || String(n)));
      btn.appendChild(el('span', '', Pop.t(q.id + '_a' + n)));
      btn.addEventListener('click', choose.bind(null, n));
      list.appendChild(btn);
    }
    var last = th.index === total - 1;
    $('th-prev').disabled = th.index === 0;
    $('th-next').classList.toggle('pop-hidden', last);
    $('th-submit').classList.toggle('pop-hidden', !last);
  }

  function choose(n) {
    if (!th || th.done) return;
    th.answers[th.index + 1] = n;
    renderQuestion();
  }

  function renderTime() {
    $('th-time').textContent = clock(th.left);
    $('th-timer').classList.toggle('is-low', th.left <= 30);
  }

  function showResult(r) {
    if (!th || !r) return;
    th.done = true;
    stopTheoryTimer();
    $('th-score').textContent = r.score;
    $('th-total').textContent = '/ ' + r.total;
    $('th-score').parentNode.classList.toggle('is-passed', !!r.passed);
    $('th-verdict').textContent = r.passed
      ? Pop.t('theory_passed', r.score, r.total)
      : Pop.t('theory_failed', r.score, r.total, r.pass);
    $('th-bar').style.width = '100%';
    $('th-quiz').classList.add('pop-hidden');
    $('th-timer').classList.add('pop-hidden');
    $('th-result').classList.remove('pop-hidden');
  }

  // Envoie les réponses données (les autres comptent fausses). Une seule fois par session.
  function submit() {
    if (!th || th.done || th.submitting) return;
    th.submitting = true;
    stopTheoryTimer();
    var session = th;
    Pop.post('theorySubmit', { token: session.token, answers: session.answers }).then(function (res) {
      if (th !== session) return;
      if (res && res.ok) {
        showResult(res.result);
      } else {
        th.done = true;
        Pop.show(theory, false);
        Pop.post('close');
      }
    });
  }

  Pop.on('theory', function (d) {
    stopTheoryTimer();
    if (!d.show) {
      Pop.show(theory, false);
      th = null;
      return;
    }
    th = {
      token: String(d.token || ''), questions: Array.isArray(d.questions) ? d.questions : [],
      answers: {}, index: 0, left: Number(d.timeLimit) || 0, done: false, submitting: false
    };
    if (!th.questions.length) return;
    $('th-quiz').classList.remove('pop-hidden');
    $('th-timer').classList.remove('pop-hidden');
    $('th-result').classList.add('pop-hidden');
    renderQuestion();
    renderTime();
    thTimer = setInterval(function () {
      th.left -= 1;
      renderTime();
      if (th.left <= 0) submit();
    }, 1000);
    Pop.show(theory, true);
  });

  Pop.on('theoryResult', function (d) { showResult(d); });

  $('th-prev').addEventListener('click', function () {
    if (th && th.index > 0) { th.index -= 1; renderQuestion(); }
  });
  $('th-next').addEventListener('click', function () {
    if (th && th.index < th.questions.length - 1) { th.index += 1; renderQuestion(); }
  });
  $('th-submit').addEventListener('click', submit);
  $('th-close').addEventListener('click', function () {
    Pop.show(theory, false);
    Pop.post('close');
  });

  // Échap avant la fin : le kit envoie 'close' ; on envoie d'abord les réponses données.
  window.addEventListener('keydown', function (e) {
    if (e.key !== 'Escape') return;
    if (th && !th.done) submit();
    Pop.show(theory, false);
    if (card.classList.contains('is-visible')) hideCard();
  });

  /* ---------------- HUD d'examen ---------------- */

  var exam = $('exam');
  var ex = { index: 1, total: 0, faults: 0, maxFaults: 0, limit: 0, speed: 0, left: 0, unit: 'kmh' };
  var exTimer = null;

  function renderExam() {
    $('ex-checkpoint').textContent = Pop.t('exam_checkpoint', ex.index, ex.total);
    $('ex-faults').textContent = Pop.t('exam_faults', ex.faults, ex.maxFaults);
    $('ex-faults-row').classList.toggle('has-faults', ex.faults > 0);
    $('ex-limit').textContent = ex.limit;
    $('ex-speed').textContent = ex.speed;
    $('ex-unit').textContent = Pop.t(ex.unit === 'mph' ? 'unit_mph' : 'unit_kmh');
    $('ex-time').textContent = clock(ex.left);
    exam.classList.toggle('is-over', ex.speed > ex.limit);
  }

  Pop.on('exam', function (d) {
    if (d.show === false) {
      if (exTimer) clearInterval(exTimer);
      exTimer = null;
      Pop.show(exam, false);
      return;
    }
    ['index', 'total', 'faults', 'maxFaults', 'limit', 'speed'].forEach(function (k) {
      if (typeof d[k] === 'number') ex[k] = d[k];
    });
    if (typeof d.unit === 'string') ex.unit = d.unit;
    if (typeof d.label === 'string') $('ex-label').textContent = d.label;
    if (d.show) {
      ex.speed = 0;
      ex.left = Number(d.timeLeft) || 0;
      if (exTimer) clearInterval(exTimer);
      exTimer = setInterval(function () {
        ex.left = Math.max(0, ex.left - 1);
        $('ex-time').textContent = clock(ex.left);
      }, 1000);
      Pop.show(exam, true);
    } else if (typeof d.timeLeft === 'number') {
      ex.left = d.timeLeft;
    }
    renderExam();
    if (d.flash) {
      var row = $('ex-faults-row');
      row.classList.remove('is-flash');
      void row.offsetWidth; // relance l'animation
      row.classList.add('is-flash');
    }
  });

  /* ---------------- Carte de permis ---------------- */

  var card = $('card');
  var cd = null; // { target, canRevoke, licenses, pending }
  var cardTimer = null;

  function hideCard() {
    if (cardTimer) clearTimeout(cardTimer);
    cardTimer = null;
    Pop.show(card, false);
    document.body.classList.remove('card-open');
    cd = null;
  }

  function formatDate(ts) {
    var n = Number(ts);
    if (!n) return '';
    try { return new Date(n * 1000).toLocaleDateString(Pop.t('date_locale')); } catch (e) { return new Date(n * 1000).toLocaleDateString(); }
  }

  function renderCard() {
    var rows = $('cd-rows');
    rows.textContent = '';
    TYPES.forEach(function (type) {
      var lic = cd.licenses[type];
      var state = lic ? (lic.status === 'valid' ? 'valid' : 'revoked') : 'none';
      var li = el('li', 'cd-row is-' + state);
      li.insertAdjacentHTML('beforeend', svg(ICONS[type]));
      li.appendChild(el('span', 'lbl', Pop.t('lic_' + type)));
      if (lic) li.appendChild(el('span', 'date', formatDate(state === 'revoked' && lic.revokedAt ? lic.revokedAt : lic.issuedAt)));
      if (cd.canRevoke && state === 'valid' && type !== 'theory') {
        var btn = el('button', 'cd-revoke', Pop.t('revoke'));
        btn.type = 'button';
        btn.addEventListener('click', askRevoke.bind(null, type));
        li.appendChild(btn);
      } else {
        li.appendChild(el('span', 'cd-status is-' + state, Pop.t('status_' + state)));
      }
      rows.appendChild(li);
    });
    rows.classList.remove('pop-hidden');
    $('cd-confirm').classList.add('pop-hidden');
    $('cd-close').classList.toggle('pop-hidden', !cd.canRevoke);
  }

  function askRevoke(type) {
    if (!cd) return;
    cd.pending = type;
    $('cd-confirm-text').textContent = Pop.t('revoke_confirm', Pop.t('lic_' + type));
    $('cd-rows').classList.add('pop-hidden');
    $('cd-confirm').classList.remove('pop-hidden');
  }

  Pop.on('card', function (d) {
    if (!d.show) { hideCard(); return; }
    if (cardTimer) clearTimeout(cardTimer);
    cardTimer = null;
    cd = { target: d.target, canRevoke: !!d.canRevoke, licenses: d.licenses || {}, pending: null };
    $('cd-name').textContent = d.name || '';
    renderCard();
    document.body.classList.add('card-open');
    Pop.show(card, true);
    if (Number(d.duration) > 0) cardTimer = setTimeout(hideCard, Number(d.duration));
  });

  $('cd-cancel').addEventListener('click', function () { if (cd) renderCard(); });
  $('cd-ok').addEventListener('click', function () {
    if (!cd || !cd.pending) return;
    var session = cd, type = cd.pending;
    $('cd-ok').disabled = true;
    Pop.post('revoke', { target: session.target, licType: type }).then(function (res) {
      $('cd-ok').disabled = false;
      if (cd !== session) return;
      if (res && res.ok && res.card) {
        cd.licenses = res.card.licenses || {};
        cd.canRevoke = !!res.card.canRevoke;
        $('cd-name').textContent = res.card.name || '';
      }
      cd.pending = null;
      renderCard();
    });
  });
  $('cd-close').addEventListener('click', function () {
    hideCard();
    Pop.post('close');
  });
})();
