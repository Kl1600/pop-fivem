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

  // Fir garland with red / gold / white baubles along the top of the window.
  (function garland() {
    var svg = document.getElementById('garland');
    var ns = 'http://www.w3.org/2000/svg';
    var path = document.createElementNS(ns, 'path');
    var dPath = 'M0 6';
    for (var x = 0; x <= 620; x += 62) dPath += ' Q ' + (x + 31) + ' 26 ' + (x + 62) + ' 6';
    path.setAttribute('d', dPath);
    path.setAttribute('fill', 'none');
    path.setAttribute('stroke', '#1F5D3A');
    path.setAttribute('stroke-width', '7');
    path.setAttribute('stroke-linecap', 'round');
    svg.appendChild(path);
    var colors = ['#B3283A', '#E8C170', '#F2F2F2', '#F57893'];
    for (var i = 0; i < 10; i++) {
      var c = document.createElementNS(ns, 'circle');
      c.setAttribute('cx', String(31 + i * 62));
      c.setAttribute('cy', '22');
      c.setAttribute('r', '5');
      c.setAttribute('fill', colors[i % colors.length]);
      svg.appendChild(c);
    }
  })();

  // Light snowfall inside the window (CSS animation only, no loop in JS).
  (function snow() {
    var box = document.getElementById('snow');
    for (var i = 0; i < 26; i++) {
      var f = el('span', 'adv-flake');
      var size = 2 + Math.random() * 4;
      f.style.left = (Math.random() * 100) + '%';
      f.style.width = f.style.height = size + 'px';
      f.style.animationDuration = (6 + Math.random() * 7) + 's';
      f.style.animationDelay = (-Math.random() * 12) + 's';
      f.style.setProperty('--drift', ((Math.random() * 60) - 30) + 'px');
      box.appendChild(f);
    }
  })();

  function render() {
    list.textContent = '';
    days.forEach(function (d) {
      var card = el('div', 'adv-day is-' + d.state);
      var tag = el('div', 'adv-tag');
      tag.appendChild(el('div', 'adv-num', String(d.day)));
      tag.appendChild(el('div', 'adv-month', Pop.t('day_label', d.day).replace(String(d.day), '').trim()));
      card.appendChild(tag);
      if (d.state === 'open') card.appendChild(el('div', 'adv-gift', '🎁'));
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
