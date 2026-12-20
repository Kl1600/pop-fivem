/* POP OS : noyau. État, appels Lua (OS.api), traduction, dates, utilitaires, dialogues, toasts.
   Règle : toute donnée est affichée par textContent, jamais par innerHTML. */
(function () {
  'use strict';

  const OS = {
    boot: null,
    profile: { name: '', address: '', wallpaper: '' },
    lang: 'en',
    limits: {},
    unread: 0,
    appsInfo: [],
    wallpapers: [],
    running: false
  };
  window.OS = OS;

  OS.NATIVE = ['files', 'editor', 'notes', 'browser', 'mail', 'management', 'calculator', 'settings'];
  OS.ID_RE = /^[a-z0-9_]{1,32}$/;

  /* ---------- Lua ---------- */

  // Réponse toujours sous forme de table : { ok = true, ... } ou { ok = false, err = 'cle' }.
  OS.api = (name, data) => Pop.post(name, data === undefined ? {} : data)
    .then((r) => (r && typeof r === 'object') ? r : { ok: false, err: 'error' });

  OS.t = (key, ...args) => Pop.t(key, ...args);

  OS.errKey = (r) => (r && typeof r.err === 'string' && r.err) ? r.err : 'error';

  // Toast d'erreur à partir d'une réponse serveur. args : valeurs pour %d (ex. limite atteinte).
  OS.fail = (r, args) => OS.toast(OS.errKey(r), args, 'error');

  OS.limit = (name, fallback) => {
    const v = Number(OS.limits && OS.limits[name]);
    return Number.isFinite(v) && v > 0 ? v : fallback;
  };

  // Les tables Lua arrivent en tableau JSON, ou en objet si elles sont vides ou creuses.
  OS.list = (v) => {
    if (Array.isArray(v)) return v;
    if (v && typeof v === 'object') return Object.keys(v).map((k) => v[k]);
    return [];
  };

  // Les messages Lua sont { action, ...données } ; on accepte aussi { action, data = {...} }.
  OS.payload = (d) => (d && d.data && typeof d.data === 'object' && !Array.isArray(d.data)) ? d.data : (d || {});

  /* ---------- Bus d'événements interne ---------- */

  const bus = {};
  OS.on = (name, fn) => { (bus[name] = bus[name] || []).push(fn); };
  OS.off = (name, fn) => {
    const l = bus[name];
    if (!l) return;
    const i = l.indexOf(fn);
    if (i >= 0) l.splice(i, 1);
  };
  OS.emit = (name, data) => {
    (bus[name] || []).slice().forEach((fn) => {
      try { fn(data); } catch (e) { console.error(e); }
    });
  };

  /* ---------- DOM ---------- */

  OS.el = (tag, cls, parent, text) => {
    const n = document.createElement(tag);
    if (cls) n.className = cls;
    if (text !== undefined && text !== null) n.textContent = String(text);
    if (parent) parent.appendChild(n);
    return n;
  };

  // Élément dont le texte suit la langue (data-locale, retraduit par le kit).
  OS.loc = (tag, cls, parent, key) => {
    const n = OS.el(tag, cls, parent, Pop.t(key));
    n.setAttribute('data-locale', key);
    return n;
  };

  OS.clear = (n) => { while (n && n.firstChild) n.removeChild(n.firstChild); };

  // Conservé pour les rares cas d'attributs construits à la main ; l'affichage passe par textContent.
  OS.escape = (s) => String(s).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', '\'': '&#39;' }[c]));

  // Bouton : opts = { key, icon, cls, title, onClick }
  OS.button = (parent, opts) => {
    const o = opts || {};
    const b = OS.el('button', 'btn' + (o.cls ? ' ' + o.cls : ''), parent);
    b.type = 'button';
    if (o.icon) b.appendChild(OS.svg(o.icon));
    if (o.key) OS.loc('span', 'btn-label', b, o.key);
    if (o.titleKey) b.title = Pop.t(o.titleKey);
    if (o.onClick) b.addEventListener('click', o.onClick);
    return b;
  };

  // Champ : opts = { tag, type, placeholderKey, max, dir, cls, value, readOnly }
  OS.field = (parent, opts) => {
    const o = opts || {};
    const n = OS.el(o.tag || 'input', 'field' + (o.cls ? ' ' + o.cls : ''), parent);
    if (n.tagName === 'INPUT') n.type = o.type || 'text';
    if (o.placeholderKey) n.placeholder = Pop.t(o.placeholderKey);
    if (o.max) n.maxLength = o.max;
    n.dir = o.dir || 'auto';
    n.spellcheck = false;
    n.autocomplete = 'off';
    if (o.value !== undefined && o.value !== null) n.value = String(o.value);
    if (o.readOnly) n.readOnly = true;
    return n;
  };

  // Champ de recherche avec loupe.
  OS.searchField = (parent) => {
    const wrap = OS.el('label', 'search', parent);
    wrap.appendChild(OS.svg('search'));
    return OS.field(wrap, { type: 'search', placeholderKey: 'search', max: 60 });
  };

  /* ---------- Icônes de l'interface (SVG en ligne, trait) ---------- */

  const SVG_NS = 'http://www.w3.org/2000/svg';
  const PATHS = {
    close: 'M4.5 4.5l7 7M11.5 4.5l-7 7',
    min: 'M3.5 8h9',
    max: 'M8 3.5v9M3.5 8h9',
    plus: 'M8 3v10M3 8h10',
    back: 'M10 3L5 8l5 5',
    forward: 'M6 3l5 5-5 5',
    search: 'M7 2.5a4.5 4.5 0 1 0 0 9a4.5 4.5 0 1 0 0-9zM10.4 10.4L14 14',
    doc: 'M4.5 1.8h5l2.5 2.5v9.9h-7.5zM9.5 1.8v2.5H12M6.5 8h4M6.5 10.8h4',
    note: 'M3.5 2.5h9v11h-9zM3.5 5h9M6 8h4M6 10.5h4',
    pin: 'M6 2h4l-.6 4.2 2.1 2.3H4.5l2.1-2.3zM8 8.5V14',
    trash: 'M3 4.5h10M6.3 4.5V2.8h3.4v1.7M4.5 4.5l.7 9h5.6l.7-9',
    reply: 'M6.5 3.5L3 7l3.5 3.5M3.5 7h5.5a4 4 0 0 1 4 4v1.5',
    compose: 'M2.8 13.2l.6-3 7.3-7.3 2.4 2.4-7.3 7.3zM9.5 4.1l2.4 2.4',
    pen: 'M2.8 13.2l.6-3 7.3-7.3 2.4 2.4-7.3 7.3z',
    gps: 'M8 14.2s-4.6-4.3-4.6-7.6a4.6 4.6 0 0 1 9.2 0c0 3.3-4.6 7.6-4.6 7.6zM8 4.9a1.7 1.7 0 1 0 0 3.4a1.7 1.7 0 1 0 0-3.4z',
    phone: 'M5.6 2.5l1.6 3.1-1.3 1.2a7.3 7.3 0 0 0 3.3 3.3l1.2-1.3 3.1 1.6-.6 2.4c-5.6.4-10.4-4.4-10-10z',
    inbox: 'M2.5 9l1.8-5.5h7.4L13.5 9v3.5h-11zM2.5 9h3.2l.8 1.6h3l.8-1.6h3.2',
    send: 'M2.5 7.7L13.5 2.5 9.8 13.5 7.6 9.2zM7.6 9.2l5.9-6.7',
    image: 'M2.5 3.5h11v9h-11zM2.5 10.5l3.2-3 2.6 2.4 1.8-1.6 3.4 3M10.5 6.2a.7.7 0 1 0 0 .01',
    user: 'M8 2.6a2.7 2.7 0 1 0 0 5.4a2.7 2.7 0 1 0 0-5.4zM3 13.5c.6-2.6 2.6-4 5-4s4.4 1.4 5 4',
    info: 'M8 2a6 6 0 1 0 0 12A6 6 0 1 0 8 2zM8 7.2v4M8 4.9v.2',
    home: 'M2.5 7.5L8 3l5.5 4.5M4 6.5v7h8v-7',
    list: 'M3 4h10M3 8h10M3 12h10',
    tag: 'M2.5 2.5h5.3l5.7 5.7-5.3 5.3-5.7-5.7zM5.2 5.2v.01'
  };
  OS.svg = (name, cls) => {
    const s = document.createElementNS(SVG_NS, 'svg');
    s.setAttribute('viewBox', '0 0 16 16');
    s.setAttribute('class', 'ic' + (cls ? ' ' + cls : ''));
    s.setAttribute('aria-hidden', 'true');
    const p = document.createElementNS(SVG_NS, 'path');
    p.setAttribute('d', PATHS[name] || '');
    s.appendChild(p);
    return s;
  };

  /* ---------- Applis : registre ---------- */

  const registry = {};
  OS.apps = {
    register(def) {
      if (!def || typeof def.id !== 'string' || !OS.ID_RE.test(def.id)) return false;
      registry[def.id] = def;
      return true;
    },
    unregister(id) { delete registry[id]; },
    get(id) { return Object.prototype.hasOwnProperty.call(registry, id) ? registry[id] : null; },
    name(id) {
      const d = OS.apps.get(id);
      if (!d) return '';
      return d.nameKey ? Pop.t(d.nameKey) : String(d.name || d.id);
    }
  };

  // Icône d'appli (Dock, accueil du Navigateur). Natives : img/icons/<id>.svg. Tierces : url nui:// ou nom d'icône native.
  OS.appIcon = (def, box) => {
    box.classList.add('app-icon');
    let src = '';
    if (def && typeof def.icon === 'string') {
      if (/^nui:\/\/[a-z0-9_-]+\/[^\s"'()]+$/i.test(def.icon) || /^img\/icons\/[a-z0-9_]+\.svg$/.test(def.icon)) src = def.icon;
      else if (OS.NATIVE.indexOf(def.icon) >= 0) src = 'img/icons/' + def.icon + '.svg';
    }
    if (!src) src = 'img/icons/app.svg';
    if (def && def.external) {
      box.classList.add('is-external');
      if (typeof def.color === 'string' && /^#[0-9a-f]{3,8}$/i.test(def.color)) box.style.backgroundColor = def.color;
    }
    const img = OS.el('img', '', box);
    img.alt = '';
    img.draggable = false;
    img.src = src;
    return img;
  };

  /* ---------- Formats ---------- */

  let dtf = null;
  let nf = null;
  let mf = null;
  OS.setLang = (lang) => {
    OS.lang = (typeof lang === 'string' && /^[a-zA-Z-]{2,10}$/.test(lang)) ? lang : 'en';
    dtf = null;
    nf = null;
    mf = null;
  };

  OS.date = (epoch) => {
    const n = Number(epoch);
    if (!Number.isFinite(n) || n <= 0) return '';
    if (!dtf) {
      try { dtf = new Intl.DateTimeFormat(OS.lang, { dateStyle: 'short', timeStyle: 'short' }); } catch (e) { dtf = new Intl.DateTimeFormat('en', { dateStyle: 'short', timeStyle: 'short' }); }
    }
    return dtf.format(new Date(n * 1000));
  };

  OS.number = (v) => {
    if (!nf) {
      try { nf = new Intl.NumberFormat(OS.lang, { maximumFractionDigits: 0 }); } catch (e) { nf = new Intl.NumberFormat('en', { maximumFractionDigits: 0 }); }
    }
    return nf.format(Number(v) || 0);
  };

  // Montant en dollars, au format de la langue (aucun texte en dur).
  OS.money = (v) => {
    if (!mf) {
      try { mf = new Intl.NumberFormat(OS.lang, { style: 'currency', currency: 'USD', maximumFractionDigits: 0 }); } catch (e) { mf = null; }
    }
    return mf ? mf.format(Number(v) || 0) : OS.number(v);
  };

  OS.debounce = (fn, ms) => {
    let t = null;
    const d = (...a) => {
      clearTimeout(t);
      t = setTimeout(() => { t = null; fn(...a); }, ms);
    };
    d.cancel = () => { clearTimeout(t); t = null; };
    return d;
  };

  // Coupe une chaîne en caractères (pas en unités UTF-16).
  OS.cut = (s, n) => {
    const a = Array.from(String(s || ''));
    return a.length > n ? a.slice(0, n).join('') : a.join('');
  };

  /* ---------- Non lus (pastille du Dock, appli Mail) ---------- */

  OS.setUnread = (n) => {
    const v = Math.max(0, Math.floor(Number(n) || 0));
    OS.unread = v;
    OS.emit('unread', v);
  };

  /* ---------- Toasts système (haut droite, 3 s) ---------- */

  OS.toast = (key, args, type) => {
    const box = document.getElementById('os-toasts');
    if (!box || !OS.running) return;
    const list = Array.isArray(args) ? args : (args === undefined || args === null ? [] : [args]);
    while (box.children.length >= 3) box.removeChild(box.firstChild);
    const n = OS.el('div', 'os-toast is-' + (type || 'info'), box, Pop.t(key, ...list));
    n.dir = 'auto';
    requestAnimationFrame(() => n.classList.add('is-visible'));
    setTimeout(() => {
      n.classList.remove('is-visible');
      setTimeout(() => n.remove(), 160);
    }, 3000);
  };

  /* ---------- Dialogues : feuille dans la fenêtre concernée (jamais window.confirm) ---------- */

  function sheet(opts, win) {
    const host = (win && win.el && win.el.isConnected) ? win.el : document.getElementById('desk');
    if (!host) return Promise.resolve(null);
    const old = host.querySelector(':scope > .sheet-wrap');
    if (old && old.resolveWith) old.resolveWith(null);

    return new Promise((resolve) => {
      const wrap = OS.el('div', 'sheet-wrap', host);
      const card = OS.el('div', 'sheet', wrap);
      const text = OS.el('p', 'sheet-text', card, opts.text);
      text.dir = 'auto';
      let input = null;
      if (opts.input) {
        input = OS.field(card, { max: opts.max || 60, value: opts.value });
      }
      const actions = OS.el('div', 'sheet-actions', card);
      let done = false;
      const finish = (v) => {
        if (done) return;
        done = true;
        wrap.classList.remove('is-visible');
        setTimeout(() => wrap.remove(), 160);
        resolve(v);
      };
      wrap.resolveWith = finish;
      if (opts.cancel) OS.button(actions, { key: 'cancel', onClick: () => finish(null) });
      const ok = OS.button(actions, {
        key: opts.okKey || 'confirm',
        cls: opts.danger ? 'is-danger-fill' : 'is-primary',
        onClick: () => finish(input ? input.value : true)
      });
      card.addEventListener('keydown', (e) => {
        if (e.key === 'Enter' && !e.shiftKey) { e.preventDefault(); ok.click(); }
      });
      wrap.addEventListener('pointerdown', (e) => e.stopPropagation());
      requestAnimationFrame(() => {
        wrap.classList.add('is-visible');
        if (input) { input.focus(); input.select(); } else ok.focus();
      });
    });
  }

  OS.dialog = {
    confirm(key, args, win) {
      const list = Array.isArray(args) ? args : [];
      return sheet({ text: Pop.t(key, ...list), cancel: true, danger: true }, win).then((v) => v === true);
    },
    alert(key, args, win) {
      const list = Array.isArray(args) ? args : [];
      return sheet({ text: Pop.t(key, ...list), okKey: 'close' }, win).then(() => true);
    },
    // Renvoie le texte saisi, ou null si annulé.
    prompt(key, value, max, win) {
      return sheet({ text: Pop.t(key), cancel: true, input: true, value: value || '', max: max }, win)
        .then((v) => (typeof v === 'string' ? v : null));
    }
  };
})();
