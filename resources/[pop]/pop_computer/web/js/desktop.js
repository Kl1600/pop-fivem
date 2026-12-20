/* POP OS : démarrage, bureau, barre de menus, Dock, horloge, messages Lua. */
(function () {
  'use strict';

  const DOCK_ORDER = ['files', 'notes', 'browser', 'mail', 'management', 'calculator', 'settings'];
  const BOOT_MS = 800;

  let os, wall, wallImg, desk, dockBar, bootEl, appName, userEl, clockEl;
  let menuOpen = null;
  let bootTimer = null;
  let hideTimer = null;
  let dockHasEditor = false;

  /* ---------- Structure ---------- */

  function menuButton(parent, cmd, key) {
    const b = OS.loc('button', 'menu-item', parent, key);
    b.type = 'button';
    b.setAttribute('data-cmd', cmd);
    return b;
  }

  function build() {
    os = document.getElementById('os');
    OS.clear(os);

    wall = OS.el('div', 'wall', os);
    wallImg = OS.el('div', 'wall-img', wall);

    const bar = OS.el('header', 'menubar', os);
    bar.id = 'menubar';
    const start = OS.el('div', 'mb-side mb-start', bar);
    const logo = OS.el('button', 'mb-item mb-logo', start);
    logo.type = 'button';
    logo.setAttribute('data-menu', 'pop');
    const logoImg = OS.el('img', '', logo);
    logoImg.src = 'img/logo.svg';
    logoImg.alt = '';
    logoImg.draggable = false;
    appName = OS.el('span', 'mb-item mb-app', start);
    appName.dir = 'auto';
    const winMenu = OS.loc('button', 'mb-item', start, 'menu_window');
    winMenu.type = 'button';
    winMenu.setAttribute('data-menu', 'window');

    const end = OS.el('div', 'mb-side mb-end', bar);
    userEl = OS.el('span', 'mb-item mb-user', end);
    userEl.dir = 'auto';
    clockEl = OS.el('span', 'mb-item mb-clock', end);
    clockEl.dir = 'ltr';

    const mPop = OS.el('div', 'menu', os);
    mPop.setAttribute('data-for', 'pop');
    menuButton(mPop, 'about', 'menu_about');
    OS.el('div', 'menu-sep', mPop);
    menuButton(mPop, 'settings', 'menu_settings');
    OS.el('div', 'menu-sep', mPop);
    menuButton(mPop, 'shutdown', 'menu_shutdown');

    const mWin = OS.el('div', 'menu', os);
    mWin.setAttribute('data-for', 'window');
    menuButton(mWin, 'minimize', 'menu_minimize');
    menuButton(mWin, 'maximize', 'menu_maximize');
    OS.el('div', 'menu-sep', mWin);
    menuButton(mWin, 'closewin', 'menu_close_window');

    desk = OS.el('main', 'desk', os);
    desk.id = 'desk';
    WM.setDesk(desk);

    const dock = OS.el('nav', 'dock', os);
    dock.id = 'dock';
    dockBar = OS.el('div', 'dock-bar', dock);

    const toasts = OS.el('div', 'os-toasts', os);
    toasts.id = 'os-toasts';

    bootEl = OS.el('div', 'boot', os);
    const bootLogo = OS.el('img', 'boot-logo', bootEl);
    bootLogo.src = 'img/logo.svg';
    bootLogo.alt = '';
    OS.loc('span', 'boot-text', bootEl, 'booting');

    // Menus
    os.querySelectorAll('[data-menu]').forEach((b) => {
      b.addEventListener('click', (e) => {
        e.stopPropagation();
        const name = b.getAttribute('data-menu');
        if (menuOpen === name) closeMenus(); else openMenu(name, b);
      });
      b.addEventListener('pointerenter', () => {
        const name = b.getAttribute('data-menu');
        if (menuOpen && menuOpen !== name) openMenu(name, b);
      });
    });
    os.querySelectorAll('[data-cmd]').forEach((b) => {
      b.addEventListener('click', () => {
        if (b.disabled) return;
        closeMenus();
        command(b.getAttribute('data-cmd'));
      });
    });
    os.addEventListener('pointerdown', (e) => {
      if (menuOpen && !e.target.closest('.menu, [data-menu]')) closeMenus();
    }, true);
  }

  function openMenu(name, button) {
    closeMenus();
    const menu = os.querySelector('.menu[data-for="' + name + '"]');
    if (!menu) return;
    if (name === 'window') {
      const none = !WM.focused();
      menu.querySelectorAll('[data-cmd]').forEach((b) => { b.disabled = none; });
    }
    const r = button.getBoundingClientRect();
    if (document.documentElement.dir === 'rtl') {
      menu.style.left = 'auto';
      menu.style.right = Math.round(window.innerWidth - r.right) + 'px';
    } else {
      menu.style.right = 'auto';
      menu.style.left = Math.round(r.left) + 'px';
    }
    menu.classList.add('is-open');
    button.classList.add('is-open');
    menuOpen = name;
  }

  function closeMenus() {
    if (!os) return;
    os.querySelectorAll('.menu.is-open, [data-menu].is-open').forEach((n) => n.classList.remove('is-open'));
    menuOpen = null;
  }

  function command(cmd) {
    const id = WM.focused();
    switch (cmd) {
      case 'about': OS.dialog.alert('about_text', [String((OS.boot && OS.boot.version) || '')]); break;
      case 'settings': WM.open('settings'); break;
      case 'shutdown': WM.flushAll(); Pop.post('close'); break;
      case 'minimize': if (id) WM.minimize(id); break;
      case 'maximize': if (id) WM.toggleMaximize(id); break;
      case 'closewin': if (id) WM.close(id); break;
      default: break;
    }
  }

  /* ---------- Barre de menus ---------- */

  function updateAppName(id) {
    if (!appName) return;
    if (id && OS.apps.get(id)) {
      appName.removeAttribute('data-locale');
      appName.textContent = OS.apps.name(id);
    } else {
      appName.setAttribute('data-locale', 'os_name');
      appName.textContent = Pop.t('os_name');
    }
  }

  const pad = (n) => (n < 10 ? '0' : '') + n;
  function setTime(t) {
    if (!t || !clockEl) return;
    const h = Math.floor(Number(t.h));
    const m = Math.floor(Number(t.m));
    if (!Number.isFinite(h) || !Number.isFinite(m) || h < 0 || h > 23 || m < 0 || m > 59) return;
    clockEl.textContent = pad(h) + ':' + pad(m);
  }

  /* ---------- Fond d'écran : image webp au-dessus d'un dégradé de secours ---------- */

  function setWallpaper(id) {
    const list = OS.wallpapers;
    const wp = (typeof id === 'string' && list.indexOf(id) >= 0) ? id : (list[0] || 'pop_dusk');
    OS.profile.wallpaper = wp;
    wall.className = 'wall wp-' + wp;
    wallImg.style.backgroundImage = 'url("img/wallpapers/' + wp + '.webp")';
  }
  OS.setWallpaper = setWallpaper;

  /* ---------- Applis disponibles et Dock ---------- */

  function setApps(list) {
    OS.appsInfo = OS.list(list).filter((a) => a && typeof a.id === 'string' && OS.ID_RE.test(a.id));
    if (OS.external) OS.external.sync(OS.appsInfo.filter((a) => OS.NATIVE.indexOf(a.id) < 0));
  }

  OS.isAvailable = (id) => {
    if (id === 'editor') return !!OS.apps.get('editor');
    return OS.appsInfo.some((a) => a.id === id) && !!OS.apps.get(id);
  };

  function dockItem(id) {
    const def = OS.apps.get(id);
    const b = OS.el('button', 'dock-item', dockBar);
    b.type = 'button';
    b.setAttribute('data-app', id);
    OS.appIcon(def, OS.el('span', 'dock-icon', b));
    OS.el('span', 'dock-dot', b);
    if (id === 'mail') OS.el('span', 'dock-badge', b).dir = 'ltr';
    const tip = OS.el('span', 'dock-tip', b, OS.apps.name(id));
    tip.dir = 'auto';
    if (def.nameKey) tip.setAttribute('data-locale', def.nameKey);
    b.addEventListener('click', () => {
      if (!WM.isOpen(id)) WM.open(id);
      else if (WM.isMinimized(id)) WM.restore(id);
      else WM.focus(id);
    });
  }

  function renderDock() {
    if (!dockBar) return;
    OS.clear(dockBar);
    DOCK_ORDER.forEach((id) => { if (OS.isAvailable(id)) dockItem(id); });
    const ext = OS.appsInfo.filter((a) => OS.NATIVE.indexOf(a.id) < 0 && OS.apps.get(a.id));
    dockHasEditor = WM.isOpen('editor');
    if (ext.length || dockHasEditor) OS.el('div', 'dock-sep', dockBar);
    ext.forEach((a) => dockItem(a.id));
    if (dockHasEditor) dockItem('editor');
    updateDock();
  }

  function updateDock() {
    if (!dockBar) return;
    if (WM.isOpen('editor') !== dockHasEditor) { renderDock(); return; }
    dockBar.querySelectorAll('.dock-item').forEach((b) => {
      b.classList.toggle('is-open', WM.isOpen(b.getAttribute('data-app')));
    });
    const badge = dockBar.querySelector('.dock-badge');
    if (badge) {
      badge.textContent = OS.unread > 99 ? '99+' : String(OS.unread);
      badge.classList.toggle('is-on', OS.unread > 0);
    }
  }

  /* ---------- Ouverture / fermeture ---------- */

  Pop.on('open', (msg) => {
    const d = OS.payload(msg);
    const boot = d.boot;
    if (!boot || typeof boot !== 'object') return;
    clearTimeout(hideTimer);
    clearTimeout(bootTimer);
    WM.closeAll();
    closeMenus();

    OS.boot = boot;
    OS.setLang(boot.lang);
    const p = boot.profile || {};
    OS.profile = {
      name: typeof p.name === 'string' ? p.name : '',
      address: typeof p.address === 'string' ? p.address : '',
      wallpaper: typeof p.wallpaper === 'string' ? p.wallpaper : ''
    };
    OS.limits = (boot.limits && typeof boot.limits === 'object') ? boot.limits : {};
    OS.wallpapers = OS.list(boot.wallpapers).filter((w) => typeof w === 'string' && OS.ID_RE.test(w));
    OS.running = true;
    setApps(boot.apps);
    OS.setUnread(boot.unread);

    userEl.textContent = OS.profile.name;
    clockEl.textContent = '';
    setTime(d.time);
    setWallpaper(OS.profile.wallpaper);
    Pop.translate(os);
    updateAppName(null);
    renderDock();

    os.classList.add('is-on');
    bootEl.classList.add('is-visible');
    requestAnimationFrame(() => os.classList.add('is-visible'));
    bootTimer = setTimeout(() => bootEl.classList.remove('is-visible'), BOOT_MS);
  });

  Pop.on('close', () => {
    if (!OS.running) return;
    OS.running = false;
    clearTimeout(bootTimer);
    closeMenus();
    WM.closeAll();
    os.classList.remove('is-visible');
    hideTimer = setTimeout(() => {
      if (OS.running) return;
      os.classList.remove('is-on');
      wallImg.style.backgroundImage = '';
      OS.clear(document.getElementById('os-toasts'));
    }, 160);
  });

  Pop.on('time', (msg) => {
    const d = OS.payload(msg);
    setTime(d.time && typeof d.time === 'object' ? d.time : d);
  });

  Pop.on('mail:new', (msg) => {
    if (!OS.running) return;
    const d = OS.payload(msg);
    if (d.unread !== undefined) OS.setUnread(d.unread);
    const from = String(d.from_label || d.from || '');
    OS.toast('mail_new_toast', [from], 'info');
    const w = WM.get('mail');
    if (w && typeof w.def.onMessage === 'function') w.def.onMessage('mail:new', d);
  });

  Pop.on('apps', (msg) => {
    if (!OS.running) return;
    const d = OS.payload(msg);
    setApps(d.apps);
    WM.list().forEach((id) => { if (!OS.isAvailable(id)) WM.close(id, true); });
    renderDock();
  });

  Pop.on('app:event', (msg) => {
    if (!OS.running || !OS.external) return;
    const d = OS.payload(msg);
    OS.external.event(d.appId, d.name, d.data);
  });

  Pop.on('app:open', (msg) => {
    if (!OS.running) return;
    const d = OS.payload(msg);
    if (typeof d.appId === 'string' && OS.isAvailable(d.appId)) WM.open(d.appId, (d.data && typeof d.data === 'object') ? d.data : {});
    else OS.toast('app_unavailable', [], 'error');
  });

  OS.on('wm:focus', updateAppName);
  OS.on('wm:change', updateDock);
  OS.on('unread', updateDock);

  // Échap ferme tout l'ordinateur (kit) : on enregistre d'abord ce qui peut l'être.
  window.addEventListener('keydown', (e) => {
    if (e.key === 'Escape' && OS.running) { closeMenus(); WM.flushAll(); }
  }, true);

  build();
})();
