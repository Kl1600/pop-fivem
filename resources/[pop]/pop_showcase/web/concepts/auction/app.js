/* Concept enchères : nouvelles offres en direct, compte à rebours, enchère du joueur. */
(function () {
  'use strict';
  fillIcons();
  var NAMES = ['Marcus Jones', 'Ana Ruiz', 'Camille Lefèvre', 'Nick Gross', 'Lina Park', 'Tom Hale'];
  var top = 154000, left = 134, rows = [];
  function money(n) { return n.toLocaleString('fr-FR') + ' $'; }
  function time() { var d = new Date(); return [d.getHours(), d.getMinutes(), d.getSeconds()].map(function (x) { return (x < 10 ? '0' : '') + x; }).join(':'); }
  function add(name, amount, fresh) {
    rows.unshift({ name: name, amount: amount, t: time(), fresh: fresh });
    rows = rows.slice(0, 7);
    var tb = document.getElementById('rows');
    tb.innerHTML = '';
    rows.forEach(function (r, i) {
      var tr = document.createElement('tr');
      tr.className = (r.fresh && i === 0 ? 'new' : '') + (i === 6 ? ' old' : '');
      tr.innerHTML = '<td>18/12/2026</td><td>' + r.t + '</td><td></td><td>+ ' + money(r.amount) + '</td>';
      tr.children[2].textContent = r.name;
      tb.appendChild(tr);
    });
    document.getElementById('leader').textContent = name;
    document.getElementById('top').textContent = money(top);
  }
  for (var i = 0; i < 7; i++) { top -= 2000; }
  for (var k = 0; k < 7; k++) { top += 2000; add(NAMES[k % NAMES.length], 2000 + (k % 3) * 1000, false); }
  setInterval(function () {
    var inc = 1000 * (1 + Math.floor(Math.random() * 4));
    top += inc;
    add(NAMES[Math.floor(Math.random() * NAMES.length)], inc, true);
    document.getElementById('viewers').textContent = 40 + Math.floor(Math.random() * 20);
  }, 3000);
  setInterval(function () {
    left = left <= 0 ? 180 : left - 1;
    var m = Math.floor(left / 60), s = left % 60;
    document.getElementById('clock').textContent = '0' + m + ':' + (s < 10 ? '0' : '') + s;
    document.getElementById('tbar').style.width = (left / 180 * 100) + '%';
  }, 1000);
  document.getElementById('bid').addEventListener('click', function () {
    var v = parseInt(document.getElementById('amt').value.replace(/\D/g, ''), 10) || 0;
    if (v > top) { add('Toi', v - top, true); top = v; document.getElementById('top').textContent = money(top); }
  });
})();
