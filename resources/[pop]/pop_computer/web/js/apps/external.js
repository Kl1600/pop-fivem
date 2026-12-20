/* POP OS : applis tierces (exports.pop_computer:RegisterApp). Page dans un iframe sandbox="allow-scripts".
   Un message n'est accepté que s'il vient de l'iframe de l'appli ; l'appId utilisé est celui de l'iframe. */
(function () {
  'use strict';

  const MAX_DATA = 4096;
  const frames = {}; // appId -> iframe
  let known = [];

  function accent() {
    return getComputedStyle(document.documentElement).getPropertyValue('--pop-accent').trim();
  }

  function post(appId, msg) {
    const f = frames[appId];
    if (f && f.contentWindow) f.contentWindow.postMessage(msg, '*');
  }

  function clampSize(v, lo, hi, def) {
    const n = Number(v);
    return Number.isFinite(n) ? Math.max(lo, Math.min(hi, Math.round(n))) : def;
  }

  function makeDef(info) {
    const id = info.id;
    let onMsg = null;
    return {
      id: id,
      external: true,
      name: typeof info.name === 'string' && info.name ? info.name : id,
      icon: typeof info.icon === 'string' ? info.icon : '',
      color: typeof info.color === 'string' ? info.color : '',
      width: clampSize(info.width, 360, 1400, 720),
      height: clampSize(info.height, 240, 900, 480),
      minWidth: 360,
      minHeight: 240,
      dock: true,

      mount(win, ctx) {
        const wrap = OS.el('div', 'app-frame', win.body);
        const page = typeof info.page === 'string' ? info.page : '';
        if (!/^nui:\/\/[a-z0-9_-]+\/[^\s"'<>]+$/i.test(page)) {
          OS.loc('div', 'frame-msg', wrap, 'app_unavailable');
          return;
        }
        const msg = OS.loc('div', 'frame-msg', wrap, 'loading');
        const frame = document.createElement('iframe');
        frame.className = 'frame';
        frame.setAttribute('sandbox', 'allow-scripts');
        frame.setAttribute('referrerpolicy', 'no-referrer');
        frames[id] = frame;
        const initData = ctx.data && typeof ctx.data === 'object' ? ctx.data : {};

        frame.addEventListener('load', () => {
          msg.remove();
          post(id, { type: 'pop-app:init', locale: OS.lang, rtl: document.documentElement.dir === 'rtl', accent: accent(), data: initData });
        });

        onMsg = (e) => {
          if (!frames[id] || e.source !== frames[id].contentWindow) return;
          const m = e.data;
          if (!m || typeof m !== 'object' || m.type !== 'pop-app:call') return;
          const callId = m.id;
          const action = typeof m.action === 'string' ? m.action.slice(0, 64) : '';
          let json = '';
          try { json = JSON.stringify(m.data === undefined ? {} : m.data); } catch (err) { json = ''; }
          if (!action || !json || json.length > MAX_DATA) {
            post(id, { type: 'pop-app:result', id: callId, ok: false, err: 'app_error' });
            return;
          }
          OS.api('app:call', { appId: id, action: action, data: JSON.parse(json) }).then((r) => {
            post(id, { type: 'pop-app:result', id: callId, ok: r.ok === true, data: r.data, err: r.ok ? undefined : OS.errKey(r) });
          });
        };
        window.addEventListener('message', onMsg);
        frame.src = page;
        wrap.appendChild(frame);
      },

      reopen(data) {
        if (data && typeof data === 'object') post(id, { type: 'pop-app:event', name: 'open', data: data });
      },

      unmount() {
        if (onMsg) window.removeEventListener('message', onMsg);
        onMsg = null;
        delete frames[id];
      }
    };
  }

  OS.external = {
    // Liste des applis tierces autorisées (message apps / boot.apps).
    sync(list) {
      const ids = [];
      OS.list(list).forEach((info) => {
        if (!info || typeof info.id !== 'string' || !OS.ID_RE.test(info.id) || OS.NATIVE.indexOf(info.id) >= 0) return;
        ids.push(info.id);
        const cur = OS.apps.get(info.id);
        if (!cur || cur.external) OS.apps.register(makeDef(info));
      });
      known.forEach((id) => {
        if (ids.indexOf(id) < 0) {
          const d = OS.apps.get(id);
          if (d && d.external && !WM.isOpen(id)) OS.apps.unregister(id);
        }
      });
      known = ids;
    },

    // Push serveur -> appli, seulement si elle est au premier plan.
    event(appId, name, data) {
      if (typeof appId !== 'string' || WM.focused() !== appId || !frames[appId]) return;
      post(appId, { type: 'pop-app:event', name: String(name || ''), data: data === undefined ? null : data });
    }
  };
})();
