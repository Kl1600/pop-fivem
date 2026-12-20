/* POP OS : Calculatrice. Machine à états maison (aucun eval / Function), 12 chiffres significatifs. */
(function () {
  'use strict';

  const DIGITS = 12;
  let st = null;

  function decimalSep() {
    try {
      const part = new Intl.NumberFormat(OS.lang).formatToParts(1.5).find((p) => p.type === 'decimal');
      return part && part.value === ',' ? ',' : '.';
    } catch (e) { return '.'; }
  }

  // Nombre -> texte de 12 chiffres significatifs au plus (notation scientifique au-delà).
  function format(n) {
    if (!Number.isFinite(n)) return null;
    if (n === 0) return '0';
    const abs = Math.abs(n);
    if (abs >= 1e12 || abs < 1e-9) return n.toPrecision(6).replace(/\.?0+e/, 'e');
    return String(Number(n.toPrecision(DIGITS)));
  }

  function digitCount(s) { return s.replace(/[^0-9]/g, '').length; }

  function show() {
    const s = st;
    const text = s.error ? Pop.t('calc_error') : s.entry.replace('.', s.sep);
    s.display.textContent = text;
    s.display.classList.toggle('is-error', s.error);
    s.keys.querySelectorAll('.key.is-op').forEach((k) => k.classList.toggle('is-active', !s.error && s.fresh && s.op === k.getAttribute('data-k')));
  }

  function reset() {
    st.acc = null;
    st.op = null;
    st.entry = '0';
    st.fresh = true;
    st.error = false;
  }

  function compute(a, op, b) {
    switch (op) {
      case '+': return a + b;
      case '-': return a - b;
      case '*': return a * b;
      case '/': return b === 0 ? NaN : a / b;
      default: return b;
    }
  }

  function press(k) {
    const s = st;
    if (!s) return;
    if (k === 'C') { reset(); show(); return; }
    if (s.error) reset();

    if (/^[0-9]$/.test(k)) {
      if (s.fresh) { s.entry = k; s.fresh = false; } else if (digitCount(s.entry) < DIGITS) s.entry = s.entry === '0' ? k : (s.entry === '-0' ? '-' + k : s.entry + k);
    } else if (k === '.') {
      if (s.fresh) { s.entry = '0.'; s.fresh = false; } else if (s.entry.indexOf('.') < 0) s.entry += '.';
    } else if (k === 'back') {
      if (!s.fresh) {
        s.entry = s.entry.slice(0, -1);
        if (s.entry === '' || s.entry === '-') s.entry = '0';
      }
    } else if (k === 'neg') {
      if (s.entry !== '0') s.entry = s.entry.charAt(0) === '-' ? s.entry.slice(1) : '-' + s.entry;
    } else if (k === '%') {
      const v = format(Number(s.entry) / 100);
      if (v === null) s.error = true; else { s.entry = v; s.fresh = false; }
    } else if (k === '+' || k === '-' || k === '*' || k === '/') {
      if (s.op && !s.fresh) {
        const r = format(compute(s.acc, s.op, Number(s.entry)));
        if (r === null) { s.error = true; show(); return; }
        s.entry = r;
      }
      s.acc = Number(s.entry);
      s.op = k;
      s.fresh = true;
    } else if (k === '=') {
      if (s.op) {
        const r = format(compute(s.acc, s.op, Number(s.entry)));
        if (r === null) { s.error = true; show(); return; }
        s.entry = r;
        s.acc = null;
        s.op = null;
        s.fresh = true;
      }
    }
    show();
  }

  // Clavier physique, seulement quand la Calculatrice est au premier plan. Échap reste au kit (ferme l'ordinateur).
  function onKey(e) {
    if (!st || WM.focused() !== 'calculator' || e.ctrlKey || e.metaKey || e.altKey) return;
    if (e.target && /^(INPUT|TEXTAREA|SELECT)$/.test(e.target.tagName)) return;
    const map = { '+': '+', '-': '-', '*': '*', 'x': '*', '/': '/', '%': '%', '.': '.', ',': '.', 'Enter': '=', '=': '=', 'Backspace': 'back', 'Delete': 'C' };
    let k = null;
    if (/^[0-9]$/.test(e.key)) k = e.key;
    else if (Object.prototype.hasOwnProperty.call(map, e.key)) k = map[e.key];
    if (!k) return;
    e.preventDefault();
    press(k);
  }

  OS.apps.register({
    id: 'calculator',
    nameKey: 'app_calculator',
    icon: 'img/icons/calculator.svg',
    width: 300, height: 440, minWidth: 260, minHeight: 380,
    dock: true,

    mount(win) {
      const root = OS.el('div', 'app-calc', win.body);
      root.dir = 'ltr';
      const display = OS.el('div', 'calc-display', root);
      const keys = OS.el('div', 'calc-keys', root);
      st = { display: display, keys: keys, sep: decimalSep(), acc: null, op: null, entry: '0', fresh: true, error: false };

      // Symboles mathématiques (pas du texte de langue). Le séparateur décimal suit la langue.
      const layout = [
        ['C', 'C', 'is-fn'], ['neg', '\u00B1', 'is-fn'], ['%', '%', 'is-fn'], ['/', '\u00F7', 'is-op'],
        ['7', '7'], ['8', '8'], ['9', '9'], ['*', '\u00D7', 'is-op'],
        ['4', '4'], ['5', '5'], ['6', '6'], ['-', '\u2212', 'is-op'],
        ['1', '1'], ['2', '2'], ['3', '3'], ['+', '+', 'is-op'],
        ['0', '0', 'is-zero'], ['.', st.sep], ['=', '=', 'is-eq']
      ];
      layout.forEach((l) => {
        const b = OS.el('button', 'key' + (l[2] ? ' ' + l[2] : ''), keys, l[1]);
        b.type = 'button';
        b.tabIndex = -1;
        b.setAttribute('data-k', l[0]);
        b.addEventListener('click', () => press(l[0]));
      });
      window.addEventListener('keydown', onKey);
      show();
    },

    unmount() {
      window.removeEventListener('keydown', onKey);
      st = null;
    }
  });
})();
