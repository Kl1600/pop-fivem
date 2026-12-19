/* POP Dialog : choix au clic, aux chiffres 1 à 9, ou aux flèches + Entrée. Échap ferme sans choisir. */
(function () {
  'use strict';
  var $ = function (id) { return document.getElementById(id); };
  var box = $('dlg'), list = $('opts'), sel = 0, count = 0, open = false;

  function mark() { Array.prototype.forEach.call(list.children, function (n, i) { n.classList.toggle('sel', i === sel); }); }
  function choose(i) { if (!open) return; open = false; Pop.post('choose', { index: i + 1 }); }

  Pop.on('open', function (m) {
    var d = m.data || {};
    document.documentElement.dir = d.rtl ? 'rtl' : 'ltr';
    $('name').textContent = d.name || '';
    $('role').textContent = d.role || '';
    $('text').textContent = d.text || '';
    list.textContent = '';
    (d.options || []).forEach(function (o, i) {
      var b = document.createElement('button');
      b.type = 'button'; b.className = 'opt';
      var k = document.createElement('kbd'); k.textContent = String(i + 1);
      var t = document.createElement('span'); t.textContent = o.label;
      b.appendChild(k); b.appendChild(t);
      b.addEventListener('click', function () { choose(i); });
      b.addEventListener('mouseenter', function () { sel = i; mark(); });
      list.appendChild(b);
    });
    count = (d.options || []).length; sel = 0; mark(); open = true;
    box.classList.add('on'); document.body.classList.add('on');
  });
  Pop.on('close', function () { open = false; box.classList.remove('on'); document.body.classList.remove('on'); });
  window.addEventListener('keydown', function (e) {
    if (!open) return;
    var n = parseInt(e.key, 10);
    if (n >= 1 && n <= count) return choose(n - 1);
    if (e.key === 'ArrowDown') { sel = (sel + 1) % count; mark(); }
    else if (e.key === 'ArrowUp') { sel = (sel + count - 1) % count; mark(); }
    else if (e.key === 'Enter') choose(sel);
  });
})();
