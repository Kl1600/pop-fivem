/* POP Notepad : écrire (carnet, imprimante) et lire un document. Tout texte vient des locales. */
(function () {
  'use strict';

  var $ = function (id) { return document.getElementById(id); };
  var write = $('write'), read = $('read');
  var title = $('wTitle'), text = $('wText');
  var state = { mode: 'notepad', copies: 1, maxCopies: 1, paper: 0, maxText: 1500, busy: false };

  function scale() {
    document.documentElement.style.setProperty('--rsp', Math.min(window.innerWidth / 1920, window.innerHeight / 1080) * 1.25);
  }
  window.addEventListener('resize', scale); scale();

  function count() {
    $('wCount').textContent = Pop.t('ui_chars', text.value.length, state.maxText);
  }

  function setCopies(n) {
    state.copies = Math.max(1, Math.min(n, state.maxCopies, Math.max(state.paper, 1)));
    $('wCopies').textContent = state.copies;
  }

  function hideAll() { Pop.show(write, false); Pop.show(read, false); }

  Pop.on('write', function (d) {
    state.mode = d.mode === 'printer' ? 'printer' : 'notepad';
    state.maxCopies = d.maxCopies || 1;
    state.paper = d.paper || 0;
    state.maxText = d.maxText || 1500;
    state.busy = false;
    title.maxLength = d.maxTitle || 60;
    text.maxLength = state.maxText;
    title.value = ''; text.value = '';
    title.placeholder = Pop.t('ui_title_ph');
    text.placeholder = Pop.t('ui_text_ph');

    var printer = state.mode === 'printer';
    $('wKicker').textContent = Pop.t(printer ? 'ui_printer' : 'ui_notepad');
    $('wPaper').textContent = printer ? Pop.t('ui_paper', state.paper) : '';
    $('wCopiesBox').style.display = printer ? '' : 'none';
    $('wSubmit').textContent = Pop.t(printer ? 'ui_print' : 'ui_tear');
    $('wSubmit').disabled = false;
    setCopies(1);
    count();
    Pop.show(read, false);
    Pop.show(write, true);
    setTimeout(function () { text.focus(); }, 60);
  });

  Pop.on('read', function (d) {
    var doc = d.doc || {};
    $('rTitle').textContent = doc.title || Pop.t('ui_untitled');
    $('rText').textContent = doc.text || '';
    var sign = [];
    if (doc.author) sign.push(Pop.t('ui_by', doc.author));
    if (doc.date) sign.push(doc.date);
    $('rSign').textContent = sign.join(' · ');
    $('rSheet').classList.toggle('mono', !!doc.mono);
    $('rSheet').scrollTop = 0;
    Pop.show(write, false);
    Pop.show(read, true);
  });

  Pop.on('hide', hideAll);

  text.addEventListener('input', count);
  $('wMinus').addEventListener('click', function () { setCopies(state.copies - 1); });
  $('wPlus').addEventListener('click', function () { setCopies(state.copies + 1); });

  function submit() {
    if (state.busy) return;
    state.busy = true;
    $('wSubmit').disabled = true;
    Pop.post('submit', { title: title.value, text: text.value, copies: state.copies }).then(function (r) {
      state.busy = false;
      $('wSubmit').disabled = false;
      if (r && r.ok) hideAll();
    });
  }
  $('wSubmit').addEventListener('click', submit);
  text.addEventListener('keydown', function (e) { if (e.key === 'Enter' && (e.ctrlKey || e.metaKey)) submit(); });
  title.addEventListener('keydown', function (e) { if (e.key === 'Enter') { e.preventDefault(); text.focus(); } });

  function closeUi() { hideAll(); Pop.post('close'); }
  $('wClose').addEventListener('click', closeUi);
  $('rClose').addEventListener('click', closeUi);
  // Échap : géré par le kit (Pop.post('close')), on masque tout de suite
  window.addEventListener('keydown', function (e) { if (e.key === 'Escape') hideAll(); });
})();
