/* pop_iceskate NUI: confirmation, key hints and notifications in the AllSide look.
   Used only when Unbbound is not running (Unbbound shows its own components). */
(function () {
  'use strict';

  var confirmBox = document.getElementById('confirm');
  var hints = document.getElementById('hints');
  var toasts = document.getElementById('toasts');
  var confirmOpen = false;

  function answer(accepted) {
    if (!confirmOpen) return;
    confirmOpen = false;
    Pop.show(confirmBox, false);
    Pop.post('ice:confirm', { accepted: accepted });
  }

  // Tuning command: copy a line to the clipboard.
  Pop.on('ice:copy', function (d) {
    var text = d.text || '';
    var area = document.createElement('textarea');
    area.value = text;
    area.style.position = 'fixed';
    area.style.opacity = '0';
    document.body.appendChild(area);
    window.focus();
    area.focus();
    area.select();
    var ok = false;
    try { ok = document.execCommand('copy'); } catch (e) { ok = false; }
    document.body.removeChild(area);
    if (!ok && navigator.clipboard) navigator.clipboard.writeText(text).catch(function () {});
    Pop.post('ice:copied');
  });

  Pop.on('ice:accent', function (d) { Pop.setAccent(d.color); });

  Pop.on('ice:confirm', function (d) {
    document.getElementById('confirm-over').textContent = d.overtitle || '';
    document.getElementById('confirm-title').textContent = d.title || '';
    document.getElementById('confirm-desc').textContent = d.description || '';
    document.getElementById('confirm-yes').textContent = d.confirm || Pop.t('confirm');
    document.getElementById('confirm-no').textContent = d.cancel || Pop.t('cancel');
    confirmOpen = true;
    Pop.show(confirmBox, true);
  });

  document.getElementById('confirm-yes').addEventListener('click', function () { answer(true); });
  document.getElementById('confirm-no').addEventListener('click', function () { answer(false); });
  window.addEventListener('keydown', function (e) {
    if (!confirmOpen) return;
    if (e.key === 'Escape') answer(false);
    else if (e.key === 'Enter') answer(true);
  });

  // Counter interaction: d.options = ['Louer 15 min', ...], d.selected = 1-based index.
  var interact = document.getElementById('interact');
  Pop.on('ice:interact', function (d) {
    if (!d.show) { Pop.show(interact, false); return; }
    document.getElementById('interact-key').textContent = d.key || 'E';
    document.getElementById('interact-title').textContent = d.title || '';
    var list = document.getElementById('interact-options');
    list.textContent = '';
    (d.options || []).forEach(function (label, i) {
      var row = document.createElement('div');
      row.className = 'ice-option' + (i + 1 === d.selected ? ' is-selected' : '');
      row.textContent = label;
      list.appendChild(row);
    });
    document.getElementById('interact-wheel').textContent = d.wheel ? Pop.t('wheel_hint') : '';
    Pop.show(interact, true);
  });

  // d.items = [{ keys: ['Z'], label: 'Pousser' }, ...]
  Pop.on('ice:hints', function (d) {
    if (!d.show) { Pop.show(hints, false); return; }
    hints.textContent = '';
    (d.items || []).forEach(function (item) {
      var hint = document.createElement('div');
      hint.className = 'ice-hint';
      var keys = document.createElement('span');
      keys.className = 'ice-keys';
      (item.keys || []).forEach(function (k) {
        var key = document.createElement('span');
        key.className = 'ice-key';
        key.textContent = k;
        keys.appendChild(key);
      });
      var label = document.createElement('span');
      label.textContent = item.label || '';
      hint.appendChild(keys);
      hint.appendChild(label);
      hints.appendChild(hint);
    });
    Pop.show(hints, true);
  });

  Pop.on('ice:notify', function (d) {
    while (toasts.children.length >= 3) toasts.removeChild(toasts.firstChild);
    var toast = document.createElement('div');
    toast.className = 'ice-toast pop-fade is-' + (d.type || 'info');
    toast.textContent = d.message || '';
    toasts.appendChild(toast);
    requestAnimationFrame(function () { Pop.show(toast, true); });
    setTimeout(function () {
      Pop.show(toast, false);
      setTimeout(function () { if (toast.parentNode) toast.parentNode.removeChild(toast); }, 200);
    }, Math.max(1500, d.duration || 5000));
  });
})();
