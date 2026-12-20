/* POP OS : gestionnaire de fenêtres (objet global WM). Une seule fenêtre par appli, 8 au plus. */
(function () {
  'use strict';

  const MAX = 8;
  const DESIGN_REM = 15.12; // 1.4vh en 1080p : les tailles des applis sont données pour cette base
  const wins = {};
  let desk = null;
  let focused = null;
  let z = 10;

  const rem = () => parseFloat(getComputedStyle(document.documentElement).fontSize) || DESIGN_REM;
  const isRtl = () => document.documentElement.dir === 'rtl';
  const osEl = () => document.getElementById('os');

  // Zone utile : sous la barre de menus, au-dessus du Dock.
  function area() {
    const r = rem();
    const top = Math.round(1.75 * r);
    const dock = document.getElementById('dock');
    let bottom = window.innerHeight - 5 * r;
    if (dock && dock.offsetParent !== null) bottom = dock.getBoundingClientRect().top - 0.5 * r;
    return { top: top, left: 0, width: window.innerWidth, height: Math.max(200, Math.round(bottom - top)) };
  }

  // La barre de titre reste visible : sous la barre de menus, et au moins 6rem à l'écran.
  function clampPos(win, x, y) {
    const r = rem();
    const a = area();
    const keep = 6 * r;
    return {
      x: Math.round(Math.max(keep - win.w, Math.min(x, window.innerWidth - keep))),
      y: Math.round(Math.max(a.top, Math.min(y, window.innerHeight - 3 * r)))
    };
  }

  function place(win) {
    const s = win.el.style;
    s.left = win.x + 'px';
    s.top = win.y + 'px';
    s.width = win.w + 'px';
    s.height = win.h + 'px';
  }

  function winButton(parent, kind, label) {
    const b = OS.el('button', 'wb wb-' + kind, parent);
    b.type = 'button';
    b.tabIndex = -1;
    if (label) b.setAttribute('aria-label', label);
    b.appendChild(OS.svg(kind));
    return b;
  }

  function open(appId, data) {
    if (!OS.running || !desk) return null;
    const def = OS.apps.get(appId);
    if (!def) { OS.toast('app_unavailable', [], 'error'); return null; }

    const cur = wins[appId];
    if (cur) {
      if (cur.minimized) restore(appId); else focus(appId);
      if (data && typeof def.reopen === 'function') {
        try { def.reopen(data, cur); } catch (e) { console.error(e); }
      }
      return cur;
    }
    if (Object.keys(wins).length >= MAX) { OS.toast('wm_too_many', [], 'error'); return null; }

    const r = rem();
    const k = r / DESIGN_REM;
    const a = area();
    const w = Math.round(Math.min((def.width || 720) * k, a.width - 2 * r));
    const h = Math.round(Math.min((def.height || 480) * k, a.height));
    const minW = Math.min(Math.round((def.minWidth || 360) * k), w);
    const minH = Math.min(Math.round((def.minHeight || 240) * k), h);
    const off = Object.keys(wins).length * 1.5 * r;

    const el = OS.el('section', 'win', desk);
    el.setAttribute('data-app', appId);
    const bar = OS.el('header', 'win-bar', el);
    const btns = OS.el('div', 'win-btns', bar);
    const bClose = winButton(btns, 'close', Pop.t('close'));
    const bMin = winButton(btns, 'min', Pop.t('menu_minimize'));
    const bMax = winButton(btns, 'max', Pop.t('menu_maximize'));
    const title = OS.el('div', 'win-title', bar, OS.apps.name(appId));
    title.dir = 'auto';
    OS.el('div', 'win-bar-end', bar);
    const body = OS.el('div', 'win-body', el);
    const grip = OS.el('div', 'win-grip', el);

    const win = {
      id: appId, def: def, el: el, bar: bar, body: body, data: data || {},
      x: 0, y: 0, w: w, h: h, minW: minW, minH: minH,
      minimized: false, maximized: false, prev: null, closing: false
    };
    win.setTitle = (text) => { title.textContent = text ? String(text) : OS.apps.name(appId); };
    win.close = () => close(appId);

    const p = clampPos(win, a.left + (a.width - w) / 2 + (isRtl() ? -off : off), a.top + (a.height - h) / 2 + off);
    win.x = p.x;
    win.y = p.y;
    wins[appId] = win;
    place(win);

    el.addEventListener('pointerdown', () => focus(appId), true);
    bClose.addEventListener('click', (e) => { e.stopPropagation(); close(appId); });
    bMin.addEventListener('click', (e) => { e.stopPropagation(); minimize(appId); });
    bMax.addEventListener('click', (e) => { e.stopPropagation(); toggleMaximize(appId); });
    bar.addEventListener('dblclick', (e) => { if (!e.target.closest('.win-btns')) toggleMaximize(appId); });
    bar.addEventListener('pointerdown', (e) => startDrag(win, e));
    grip.addEventListener('pointerdown', (e) => startResize(win, e));

    focus(appId);
    requestAnimationFrame(() => el.classList.add('is-visible'));

    const ctx = {
      data: win.data,
      api: OS.api,
      t: Pop.t,
      toast: OS.toast,
      profile: OS.profile,
      dialog: {
        confirm: (key, args) => OS.dialog.confirm(key, args, win),
        alert: (key, args) => OS.dialog.alert(key, args, win),
        prompt: (key, value, max) => OS.dialog.prompt(key, value, max, win)
      }
    };
    try { def.mount(win, ctx); } catch (e) { console.error(e); }
    OS.emit('wm:change');
    return win;
  }

  /* ---------- Déplacement : transform pendant le glisser, aucune mise en page ---------- */

  function startDrag(win, e) {
    if (e.button !== 0 || win.maximized || e.target.closest('.win-btns')) return;
    const bar = win.bar;
    const sx = e.clientX;
    const sy = e.clientY;
    let dx = 0;
    let dy = 0;
    bar.setPointerCapture(e.pointerId);
    osEl().classList.add('is-dragging');

    const move = (ev) => {
      const p = clampPos(win, win.x + ev.clientX - sx, win.y + ev.clientY - sy);
      dx = p.x - win.x;
      dy = p.y - win.y;
      win.el.style.transform = 'translate(' + dx + 'px, ' + dy + 'px)';
    };
    const up = () => {
      bar.removeEventListener('pointermove', move);
      bar.removeEventListener('pointerup', up);
      bar.removeEventListener('pointercancel', up);
      win.el.style.transform = '';
      win.x += dx;
      win.y += dy;
      place(win);
      osEl().classList.remove('is-dragging');
    };
    bar.addEventListener('pointermove', move);
    bar.addEventListener('pointerup', up);
    bar.addEventListener('pointercancel', up);
  }

  /* ---------- Redimensionnement : poignée bas droite (bas gauche en RTL) ---------- */

  function startResize(win, e) {
    if (e.button !== 0 || win.maximized) return;
    e.preventDefault();
    e.stopPropagation();
    focus(win.id);
    const grip = e.currentTarget;
    const sx = e.clientX;
    const sy = e.clientY;
    const sw = win.w;
    const sh = win.h;
    const sLeft = win.x;
    const rtl = isRtl();
    const a = area();
    grip.setPointerCapture(e.pointerId);
    osEl().classList.add('is-dragging');

    const move = (ev) => {
      const dx = ev.clientX - sx;
      const dy = ev.clientY - sy;
      let w = rtl ? sw - dx : sw + dx;
      w = Math.max(win.minW, Math.min(w, rtl ? sLeft + sw : window.innerWidth - sLeft));
      const h = Math.max(win.minH, Math.min(sh + dy, a.top + a.height - win.y));
      win.w = Math.round(w);
      win.h = Math.round(h);
      if (rtl) win.x = sLeft + sw - win.w;
      place(win);
    };
    const up = () => {
      grip.removeEventListener('pointermove', move);
      grip.removeEventListener('pointerup', up);
      grip.removeEventListener('pointercancel', up);
      osEl().classList.remove('is-dragging');
    };
    grip.addEventListener('pointermove', move);
    grip.addEventListener('pointerup', up);
    grip.addEventListener('pointercancel', up);
  }

  /* ---------- États ---------- */

  function focus(appId) {
    const win = wins[appId];
    if (!win || win.minimized) return;
    if (focused === appId && win.el.classList.contains('is-focus')) return;
    z += 1;
    win.el.style.zIndex = String(z);
    focused = appId;
    Object.keys(wins).forEach((id) => wins[id].el.classList.toggle('is-focus', id === appId));
    OS.emit('wm:focus', appId);
  }

  function focusTop() {
    let best = null;
    let bz = -1;
    Object.keys(wins).forEach((id) => {
      const w = wins[id];
      const wz = Number(w.el.style.zIndex) || 0;
      if (!w.minimized && wz > bz) { bz = wz; best = id; }
    });
    focused = null;
    if (best) focus(best);
    else {
      Object.keys(wins).forEach((id) => wins[id].el.classList.remove('is-focus'));
      OS.emit('wm:focus', null);
    }
  }

  function dockTarget(appId) {
    const icons = document.querySelectorAll('.dock-item');
    for (let i = 0; i < icons.length; i += 1) {
      if (icons[i].getAttribute('data-app') === appId) return icons[i];
    }
    return null;
  }

  // Réduction : 150 ms vers l'icône du Dock.
  function minimize(appId) {
    const win = wins[appId];
    if (!win || win.minimized) return;
    win.minimized = true;
    const r = win.el.getBoundingClientRect();
    const icon = dockTarget(appId);
    let tx = 0;
    let ty = window.innerHeight - r.top;
    if (icon) {
      const ir = icon.getBoundingClientRect();
      tx = ir.left + ir.width / 2 - (r.left + r.width / 2);
      ty = ir.top + ir.height / 2 - (r.top + r.height / 2);
    }
    win.el.classList.add('is-anim');
    win.el.style.transform = 'translate(' + Math.round(tx) + 'px, ' + Math.round(ty) + 'px) scale(0.08)';
    win.el.classList.remove('is-visible');
    setTimeout(() => {
      win.el.classList.remove('is-anim');
      if (win.minimized) win.el.style.display = 'none';
    }, 160);
    if (focused === appId) focusTop();
    OS.emit('wm:change');
  }

  function restore(appId) {
    const win = wins[appId];
    if (!win || !win.minimized) return;
    win.minimized = false;
    win.el.style.display = '';
    win.el.classList.add('is-anim');
    void win.el.offsetWidth; // repart de l'état réduit pour l'animation
    win.el.style.transform = '';
    win.el.classList.add('is-visible');
    setTimeout(() => win.el.classList.remove('is-anim'), 160);
    focus(appId);
    OS.emit('wm:change');
  }

  function toggleMaximize(appId) {
    const win = wins[appId];
    if (!win || win.minimized) return;
    if (win.maximized && win.prev) {
      win.x = win.prev.x; win.y = win.prev.y; win.w = win.prev.w; win.h = win.prev.h;
      win.maximized = false;
    } else {
      const a = area();
      win.prev = { x: win.x, y: win.y, w: win.w, h: win.h };
      win.x = a.left; win.y = a.top; win.w = a.width; win.h = a.height;
      win.maximized = true;
    }
    win.el.classList.toggle('is-max', win.maximized);
    place(win);
    focus(appId);
  }

  function destroy(win, instant) {
    try { if (typeof win.def.unmount === 'function') win.def.unmount(win); } catch (e) { console.error(e); }
    win.el.querySelectorAll('iframe').forEach((f) => { f.src = 'about:blank'; f.remove(); });
    delete wins[win.id];
    if (instant) win.el.remove();
    else {
      win.el.classList.remove('is-visible');
      win.el.style.pointerEvents = 'none';
      setTimeout(() => win.el.remove(), 160);
    }
    if (focused === win.id) focusTop();
    OS.emit('wm:change');
  }

  // force = true : sans demander canClose (appli retirée, extinction).
  function close(appId, force) {
    const win = wins[appId];
    if (!win) return Promise.resolve(true);
    if (win.closing) return Promise.resolve(false);
    win.closing = true;
    const ask = (force || typeof win.def.canClose !== 'function')
      ? Promise.resolve(true)
      : Promise.resolve().then(() => win.def.canClose(win)).catch(() => true);
    return ask.then((ok) => {
      win.closing = false;
      if (!ok || wins[appId] !== win) return false;
      destroy(win, false);
      return true;
    });
  }

  function closeAll() {
    Object.keys(wins).forEach((id) => destroy(wins[id], true));
    focused = null;
    z = 10;
    OS.emit('wm:focus', null);
  }

  // Enregistrement immédiat de ce qui peut l'être (Notes) avant une extinction.
  function flushAll() {
    Object.keys(wins).forEach((id) => {
      const d = wins[id].def;
      if (typeof d.flush === 'function') {
        try { d.flush(); } catch (e) { console.error(e); }
      }
    });
  }

  /* ---------- Raccourcis de la fenêtre au premier plan ---------- */

  window.addEventListener('keydown', (e) => {
    if (!OS.running || !(e.ctrlKey || e.metaKey) || e.altKey || !focused) return;
    const k = String(e.key).toLowerCase();
    const win = wins[focused];
    if (!win) return;
    if (k === 'w') { e.preventDefault(); close(focused); return; }
    if ((k === 's' || k === 'n') && typeof win.def.shortcut === 'function') {
      e.preventDefault();
      win.def.shortcut(k, win);
    }
  });

  window.WM = {
    setDesk(el) { desk = el; },
    open: open,
    close: close,
    minimize: minimize,
    restore: restore,
    toggleMaximize: toggleMaximize,
    focus: focus,
    closeAll: closeAll,
    flushAll: flushAll,
    isOpen: (id) => Object.prototype.hasOwnProperty.call(wins, id),
    isMinimized: (id) => !!(wins[id] && wins[id].minimized),
    get: (id) => wins[id] || null,
    list: () => Object.keys(wins),
    focused: () => focused
  };
})();
