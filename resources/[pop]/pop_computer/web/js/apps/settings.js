/* POP OS : Réglages. Fond d'écran, compte (lecture seule), à propos. */
(function () {
  'use strict';

  const SECTIONS = [['wallpaper', 'image', 'settings_wallpaper'], ['account', 'user', 'settings_account'], ['about', 'info', 'settings_about']];
  let st = null;

  function show(section) {
    const s = st;
    s.section = section;
    s.side.querySelectorAll('[data-section]').forEach((b) => b.classList.toggle('is-active', b.getAttribute('data-section') === section));
    OS.clear(s.pane);
    const def = SECTIONS.find((x) => x[0] === section) || SECTIONS[0];
    OS.loc('h2', 'pane-title', s.pane, def[2]);
    if (section === 'wallpaper') renderWallpapers();
    else if (section === 'account') renderAccount();
    else renderAbout();
  }

  function renderWallpapers() {
    const s = st;
    const grid = OS.el('div', 'wp-grid', s.pane);
    OS.wallpapers.forEach((id) => {
      const b = OS.el('button', 'wp-thumb wp-' + id + (OS.profile.wallpaper === id ? ' is-sel' : ''), grid);
      b.type = 'button';
      b.setAttribute('data-wp', id);
      const img = OS.el('span', 'wp-img', b);
      img.style.backgroundImage = 'url("img/wallpapers/' + id + '.webp")';
      b.addEventListener('click', () => pick(id));
    });
  }

  function pick(id) {
    const s = st;
    const before = OS.profile.wallpaper;
    if (id === before || s.busy) return;
    s.busy = true;
    OS.setWallpaper(id);
    mark(id);
    OS.api('settings:set', { wallpaper: id }).then((r) => {
      s.busy = false;
      if (r.ok) return;
      OS.fail(r);
      OS.setWallpaper(before);
      if (st === s) mark(before);
    });
  }

  function mark(id) {
    if (!st) return;
    st.pane.querySelectorAll('[data-wp]').forEach((b) => b.classList.toggle('is-sel', b.getAttribute('data-wp') === id));
  }

  function renderAccount() {
    const kv = OS.el('div', 'kv', st.pane);
    OS.loc('span', 'muted', kv, 'settings_name');
    OS.el('span', 'kv-value', kv, OS.profile.name).dir = 'auto';
    OS.loc('span', 'muted', kv, 'settings_address');
    OS.el('span', 'kv-value', kv, OS.profile.address).dir = 'ltr';
  }

  function renderAbout() {
    const box = OS.el('div', 'about', st.pane);
    const logo = OS.el('img', 'about-logo', box);
    logo.src = 'img/logo.svg';
    logo.alt = '';
    OS.loc('div', 'about-name', box, 'os_name');
    OS.el('div', 'muted', box, Pop.t('about_text', String((OS.boot && OS.boot.version) || '')));
  }

  OS.apps.register({
    id: 'settings',
    nameKey: 'app_settings',
    icon: 'img/icons/settings.svg',
    width: 720, height: 480, minWidth: 480, minHeight: 320,
    dock: true,

    mount(win) {
      const root = OS.el('div', 'split app-settings', win.body);
      const side = OS.el('aside', 'sidebar', root);
      SECTIONS.forEach((x) => {
        const b = OS.el('button', 'side-item', side);
        b.type = 'button';
        b.setAttribute('data-section', x[0]);
        b.appendChild(OS.svg(x[1]));
        OS.loc('span', 'side-label', b, x[2]);
        b.addEventListener('click', () => show(x[0]));
      });
      const pane = OS.el('div', 'pane pane-pad', root);
      st = { side: side, pane: pane, section: 'wallpaper', busy: false };
      show('wallpaper');
    },

    unmount() { st = null; }
  });
})();
