/* POP OS : Navigateur. Pages internes uniquement : Accueil, Annuaire, Petites annonces. Pas d'URL libre. */
(function () {
  'use strict';

  const PAGES = { home: 'browser_home', directory: 'browser_directory', ads: 'browser_ads' };
  let st = null;

  /* ---------- Navigation ---------- */

  function go(page, push) {
    const s = st;
    if (!PAGES[page]) return;
    if (push !== false) {
      s.history = s.history.slice(0, s.index + 1);
      if (s.history[s.history.length - 1] !== page) s.history.push(page);
      s.index = s.history.length - 1;
    }
    s.page = page;
    s.seq += 1;
    s.address.value = 'pop://' + Pop.t(PAGES[page]).toLowerCase();
    s.bBack.disabled = s.index <= 0;
    s.bFwd.disabled = s.index >= s.history.length - 1;
    s.tabs.forEach((t) => t.classList.toggle('is-active', t.getAttribute('data-page') === page));
    OS.clear(s.view);
    s.view.scrollTop = 0;
    if (page === 'home') renderHome();
    else if (page === 'directory') renderDirectory();
    else renderAds();
  }

  function step(delta) {
    const s = st;
    const i = s.index + delta;
    if (i < 0 || i >= s.history.length) return;
    s.index = i;
    go(s.history[i], false);
  }

  /* ---------- Accueil ---------- */

  function renderHome() {
    const home = OS.el('div', 'web-home', st.view);
    const logo = OS.el('img', 'web-logo', home);
    logo.src = 'img/logo.svg';
    logo.alt = '';
    OS.loc('p', 'web-welcome', home, 'browser_welcome');
    const links = OS.el('div', 'web-links', home);
    [['directory', 'list'], ['ads', 'tag']].forEach((l) => {
      const b = OS.el('button', 'web-link', links);
      b.type = 'button';
      b.appendChild(OS.svg(l[1]));
      OS.loc('span', 'ellipsis', b, PAGES[l[0]]);
      b.addEventListener('click', () => go(l[0]));
    });
  }

  /* ---------- Annuaire ---------- */

  function isOpen(map, i) {
    if (Array.isArray(map)) return map[i] === true;          // index Lua 1 -> JS 0
    if (map && typeof map === 'object') return map[String(i + 1)] === true;
    return null;
  }

  function renderDirectory() {
    const s = st;
    const dir = OS.list(OS.boot && OS.boot.directory);
    if (!dir.length) { OS.loc('div', 'empty', s.view, 'dir_empty'); return; }
    const grid = OS.el('div', 'cards', s.view);
    const pills = [];
    dir.forEach((b, i) => {
      if (!b || typeof b !== 'object') return;
      const card = OS.el('div', 'card', grid);
      const head = OS.el('div', 'card-head', card);
      OS.el('div', 'card-title', head, String(b.label || '')).dir = 'auto';
      const pill = OS.el('span', 'pill', head);
      pills.push({ i: i, el: pill });
      if (b.info) OS.el('div', 'muted', card, String(b.info)).dir = 'auto';
      if (b.phone) {
        const ph = OS.el('div', 'card-line', card);
        ph.appendChild(OS.svg('phone'));
        OS.el('span', '', ph, String(b.phone)).dir = 'ltr';
      }
      if (b.hasGps) {
        const actions = OS.el('div', 'card-actions', card);
        OS.button(actions, {
          key: 'web_gps', icon: 'gps',
          onClick: () => OS.api('web:gps', { index: i + 1 }).then((r) => { if (r && r.ok === false) OS.fail(r); })
        });
      }
    });
    const seq = s.seq;
    OS.api('web:directory', {}).then((r) => {
      if (st !== s || seq !== s.seq) return;
      if (!r.ok) return;
      pills.forEach((p) => {
        const open = isOpen(r.open, p.i);
        p.el.classList.toggle('is-open', open === true);
        p.el.textContent = Pop.t(open ? 'web_open' : 'web_closed');
      });
    });
  }

  /* ---------- Petites annonces ---------- */

  function categories() {
    return OS.list(OS.boot && OS.boot.categories).filter((c) => typeof c === 'string' && OS.ID_RE.test(c));
  }

  function renderAds() {
    const s = st;
    const head = OS.el('div', 'web-head', s.view);
    const chips = OS.el('div', 'chips', head);
    const cats = [''].concat(categories());
    cats.forEach((c) => {
      const b = OS.el('button', 'chip' + (s.category === c ? ' is-active' : ''), chips, Pop.t(c ? 'ad_cat_' + c : 'ads_all'));
      b.type = 'button';
      b.addEventListener('click', () => { s.category = c; go('ads', false); });
    });
    OS.button(head, { key: 'ads_new', icon: 'plus', cls: 'is-primary', onClick: () => renderAdForm() });
    const list = OS.el('div', 'ads', s.view);
    OS.loc('div', 'empty', list, 'loading');

    const seq = s.seq;
    OS.api('ads:list', s.category ? { category: s.category } : {}).then((r) => {
      if (st !== s || seq !== s.seq) return;
      OS.clear(list);
      if (!r.ok) { OS.fail(r); OS.loc('div', 'empty', list, 'ads_empty'); return; }
      const items = OS.list(r.items).filter((a) => a && Number.isInteger(a.id));
      if (!items.length) { OS.loc('div', 'empty', list, 'ads_empty'); return; }
      items.forEach((ad) => adCard(list, ad));
    });
  }

  function adCard(parent, ad) {
    const s = st;
    const card = OS.el('article', 'card ad', parent);
    const head = OS.el('div', 'card-head', card);
    OS.el('div', 'card-title', head, String(ad.title || '')).dir = 'auto';
    if (ad.price !== undefined && ad.price !== null && ad.price !== '') {
      OS.el('span', 'ad-price nowrap', head, OS.money(ad.price));
    }
    const meta = OS.el('div', 'ad-meta', card);
    OS.el('span', 'tag', meta, Pop.t('ad_cat_' + String(ad.category || 'other')));
    const author = OS.el('span', 'ellipsis', meta, String(ad.author || ''));
    author.dir = 'ltr';
    if (ad.expires_at) OS.el('span', 'nowrap', meta, Pop.t('ads_expires', OS.date(ad.expires_at)));
    OS.el('p', 'ad-body', card, String(ad.body || '')).dir = 'auto';
    const actions = OS.el('div', 'card-actions', card);
    if (ad.mine) {
      OS.button(actions, {
        key: 'delete', cls: 'is-danger', icon: 'trash',
        onClick: () => OS.dialog.confirm('ads_delete_confirm', [], s.win).then((ok) => {
          if (!ok || st !== s) return;
          OS.api('ads:delete', { id: ad.id }).then((r) => {
            if (st !== s) return;
            if (!r.ok) { OS.fail(r); return; }
            card.remove();
          });
        })
      });
    } else if (ad.author) {
      OS.button(actions, {
        key: 'ads_contact', icon: 'compose',
        onClick: () => WM.open('mail', { compose: { to: String(ad.author), subject: String(ad.title || '') } })
      });
    }
  }

  function formRow(parent, key) {
    const row = OS.el('label', 'form-row', parent);
    OS.loc('span', 'form-label', row, key);
    return row;
  }

  function renderAdForm() {
    const s = st;
    s.seq += 1;
    OS.clear(s.view);
    const form = OS.el('div', 'form', s.view);
    OS.loc('div', 'form-title', form, 'ads_new');

    const cat = OS.el('select', 'field', formRow(form, 'ads_category'));
    categories().forEach((c) => {
      const o = OS.el('option', '', cat, Pop.t('ad_cat_' + c));
      o.value = c;
    });
    if (s.category) cat.value = s.category;
    const title = OS.field(formRow(form, 'ads_title'), { max: OS.limit('adTitle', 60) });
    const body = OS.field(formRow(form, 'ads_body'), { tag: 'textarea', max: OS.limit('adBody', 500), cls: 'form-text' });
    const price = OS.field(formRow(form, 'ads_price'), { type: 'number', dir: 'ltr' });
    price.min = '0';
    price.max = String(OS.limit('adPriceMax', 99999999));
    price.step = '1';

    const fee = Number(OS.boot && OS.boot.adPrice) || 0;
    if (fee > 0) OS.el('div', 'muted', form, Pop.t('ads_cost', OS.number(fee)));

    const actions = OS.el('div', 'form-actions', form);
    OS.button(actions, { key: 'cancel', onClick: () => go('ads', false) });
    const publish = OS.button(actions, { key: 'ads_publish', cls: 'is-primary' });
    publish.addEventListener('click', () => {
      const t = title.value.trim();
      if (!t) { OS.toast('title_required', [], 'error'); title.focus(); return; }
      const data = { category: cat.value, title: t, body: body.value.trim() };
      const pv = price.value.trim();
      if (pv !== '') {
        const n = Math.floor(Number(pv));
        if (Number.isFinite(n) && n >= 0) data.price = Math.min(n, OS.limit('adPriceMax', 99999999));
      }
      publish.disabled = true;
      OS.api('ads:create', data).then((r) => {
        if (st !== s) return;
        publish.disabled = false;
        if (!r.ok) { OS.fail(r, [OS.limit('adBody', 500)]); return; }
        OS.toast('ads_published', [], 'success');
        go('ads', false);
      });
    });
    title.focus();
  }

  OS.apps.register({
    id: 'browser',
    nameKey: 'app_browser',
    icon: 'img/icons/browser.svg',
    width: 900, height: 600, minWidth: 520, minHeight: 360,
    dock: true,

    mount(win, ctx) {
      const root = OS.el('div', 'app-browser', win.body);
      const tb = OS.el('div', 'toolbar', root);
      const bBack = OS.button(tb, { icon: 'back', cls: 'is-icon is-flip', titleKey: 'back', onClick: () => step(-1) });
      const bFwd = OS.button(tb, { icon: 'forward', cls: 'is-icon is-flip', titleKey: 'forward', onClick: () => step(1) });
      const address = OS.field(tb, { readOnly: true, cls: 'address' });
      address.tabIndex = -1;

      const tabsBar = OS.el('div', 'tabs', root);
      const tabs = Object.keys(PAGES).map((p) => {
        const t = OS.loc('button', 'tab', tabsBar, PAGES[p]);
        t.type = 'button';
        t.setAttribute('data-page', p);
        t.addEventListener('click', () => go(p));
        return t;
      });
      const view = OS.el('div', 'web', root);

      st = { win: win, bBack: bBack, bFwd: bFwd, address: address, tabs: tabs, view: view, history: [], index: -1, page: 'home', category: '', seq: 0 };
      const start = ctx.data && PAGES[ctx.data.page] ? ctx.data.page : 'home';
      go(start);
    },

    reopen(data) { if (st && data && PAGES[data.page]) go(data.page); },

    unmount() { st = null; }
  });
})();
