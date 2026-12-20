/* POP OS : Gestion. Page de pop_management dans un iframe, créé à l'ouverture, détruit à la fermeture.
   Aucun relais : la page parle directement à sa ressource. */
(function () {
  'use strict';

  let st = null;

  OS.apps.register({
    id: 'management',
    nameKey: 'app_management',
    icon: 'img/icons/management.svg',
    width: 1100, height: 680, minWidth: 640, minHeight: 400,
    dock: true,

    mount(win) {
      const wrap = OS.el('div', 'app-frame', win.body);
      const msg = OS.loc('div', 'frame-msg', wrap, 'mgmt_loading');
      const info = OS.appsInfo.find((a) => a.id === 'management');
      const page = info && typeof info.page === 'string' ? info.page : '';
      st = { wrap: wrap };
      if (!/^nui:\/\/[a-z0-9_-]+\/[^\s"'<>]+$/i.test(page)) {
        msg.setAttribute('data-locale', 'mgmt_unavailable');
        msg.textContent = Pop.t('mgmt_unavailable');
        return;
      }
      const frame = document.createElement('iframe');
      frame.className = 'frame';
      frame.setAttribute('sandbox', 'allow-scripts allow-same-origin allow-forms');
      frame.setAttribute('referrerpolicy', 'no-referrer');
      frame.addEventListener('load', () => { if (st) msg.remove(); });
      frame.src = page;
      wrap.appendChild(frame);
    },

    unmount() { st = null; }
  });
})();
