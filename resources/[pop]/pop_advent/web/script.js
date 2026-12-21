/* pop_advent NUI: calendar window, E prompt and notifications (AllSide look). */
(function () {
  'use strict';

  var win = document.getElementById('calendar');
  var list = document.getElementById('days');
  var prompt = document.getElementById('prompt');
  var toasts = document.getElementById('toasts');
  var open = false;
  var days = [];

  function el(tag, cls, text) {
    var n = document.createElement(tag);
    if (cls) n.className = cls;
    if (text !== undefined) n.textContent = text;
    return n;
  }

  function render() {
    list.textContent = '';
    days.forEach(function (d) {
      var card = el('div', 'adv-day is-' + d.state);
      card.appendChild(el('div', 'adv-num', String(d.day)));
      card.appendChild(el('div', 'adv-month', Pop.t('day_label', d.day).replace(String(d.day), '').trim()));
      if (d.state === 'today') {
        var btn = el('button', 'adv-btn', Pop.t('open_button'));
        btn.addEventListener('click', function () { btn.disabled = true; Pop.post('adv:openBox'); });
        card.appendChild(btn);
      } else if (d.state === 'open') {
        card.appendChild(el('div', 'adv-reward', d.reward || ''));
        card.appendChild(el('div', 'adv-state', Pop.t('box_open')));
      } else {
        card.appendChild(el('div', 'adv-state', Pop.t(d.state === 'later' ? 'box_later' : 'box_missed')));
      }
      list.appendChild(card);
    });
  }

  function close() {
    if (!open) return;
    open = false;
    Pop.show(win, false);
    Pop.post('adv:close');
  }

  Pop.on('adv:open', function (d) {
    days = d.days || [];
    render();
    open = true;
    Pop.show(win, true);
  });
  Pop.on('adv:close', function () { open = false; Pop.show(win, false); });
  Pop.on('adv:opened', function (d) {
    days.forEach(function (x) { if (x.day === d.day) { x.state = 'open'; x.reward = d.reward; } });
    render();
  });
  window.addEventListener('keydown', function (e) {
    if (open && (e.key === 'Escape' || e.key === 'Backspace')) close();
  });

  Pop.on('adv:prompt', function (d) {
    if (d.show) {
      document.getElementById('prompt-key').textContent = d.key || 'E';
      document.getElementById('prompt-label').textContent = d.label || '';
    }
    Pop.show(prompt, d.show);
  });

  Pop.on('adv:notify', function (d) {
    while (toasts.children.length >= 3) toasts.removeChild(toasts.firstChild);
    var t = el('div', 'adv-toast pop-fade is-' + (d.type || 'info'), d.message || '');
    toasts.appendChild(t);
    requestAnimationFrame(function () { Pop.show(t, true); });
    setTimeout(function () {
      Pop.show(t, false);
      setTimeout(function () { if (t.parentNode) t.parentNode.removeChild(t); }, 200);
    }, Math.max(1500, d.duration || 5000));
  });
})();
