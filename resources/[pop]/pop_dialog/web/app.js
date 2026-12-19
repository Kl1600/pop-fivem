/* POP Dialog : concept « kit menthe » du showcase. Choix au clic, aux chiffres 1 à 9, aux flèches + Entrée. */
(function () {
  'use strict';
  fillIcons();
  var $ = function (id) { return document.getElementById(id); };
  var box = $('choices'), sel = 0, count = 0, open = false;

  function mark() { Array.prototype.forEach.call(box.children, function (n, i) { n.classList.toggle('is-on', i === sel); }); }
  function choose(i) { if (!open) return; open = false; Pop.post('choose', { index: i + 1 }); }

  Pop.on('open', function (m) {
    var d = m.data || {};
    document.documentElement.dir = d.rtl ? 'rtl' : 'ltr';
    $('who').textContent = [d.name, d.role].filter(Boolean).join(' · ');
    $('text').textContent = d.text || '';
    box.textContent = '';
    (d.options || []).forEach(function (o, i) {
      var b = document.createElement('button');
      b.type = 'button';
      b.className = 'choice' + (o.dim ? ' dim' : '');
      var n = document.createElement('span'); n.className = 'n'; n.textContent = String(i + 1);
      b.appendChild(n); b.appendChild(document.createTextNode(o.label));
      b.addEventListener('click', function () { choose(i); });
      b.addEventListener('mouseenter', function () { sel = i; mark(); });
      box.appendChild(b);
    });
    count = (d.options || []).length; sel = 0; mark(); open = true;
    $('npc').classList.add('on');
  });
  Pop.on('close', function () { open = false; $('npc').classList.remove('on'); });
  window.addEventListener('keydown', function (e) {
    if (!open) return;
    var n = parseInt(e.key, 10);
    if (n >= 1 && n <= count) return choose(n - 1);
    if (e.key === 'ArrowDown') { sel = (sel + 1) % count; mark(); }
    else if (e.key === 'ArrowUp') { sel = (sel + count - 1) % count; mark(); }
    else if (e.key === 'Enter') choose(sel);
  });
})();
