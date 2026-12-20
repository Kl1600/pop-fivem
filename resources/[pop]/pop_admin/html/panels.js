/* pop_admin : coquille commune des panneaux du mode Grand (à la souris), même gabarit que la gestion des rôles.
   Chaque page (p-*.js) s'enregistre avec PanelUI.register(page, { title, sub, side, render, onData, onOpen?, onClose? }).
   Affichage uniquement en textContent (fonction el) : aucune donnée reçue n'est injectée en HTML. */
(function () {
  'use strict';
  const $ = (s) => document.querySelector(s);
  const post = (n, d) => window.AdminPost(n, d);
  const pages = {};
  let cur = null, args = {};

  function el(tag, cls, text) { const n = document.createElement(tag); if (cls) n.className = cls; if (text != null) n.textContent = String(text); return n; }

  function button(label, cls, onClick) {
    const b = el('button', 'r-btn' + (cls ? ' ' + cls : ''), label); b.type = 'button';
    if (onClick) b.addEventListener('click', onClick);
    return b;
  }

  // Action sensible : premier clic = « Cliquer encore pour confirmer », second clic = action.
  function twoClick(label, cls, onConfirm) {
    const b = button(label, cls);
    let armed = false, t = null;
    b.addEventListener('click', () => {
      if (!armed) {
        armed = true; b.textContent = T('ui_confirm_click'); b.classList.add('armed');
        t = setTimeout(() => { armed = false; b.textContent = label; b.classList.remove('armed'); }, 4000);
        return;
      }
      clearTimeout(t); armed = false; b.textContent = label; b.classList.remove('armed');
      onConfirm();
    });
    return b;
  }

  function page() { return cur ? pages[cur] : null; }
  function isOpen() { return !$('#panel').classList.contains('hidden'); }

  function ctx() {
    return {
      $, el, post, S: window.AdminState, args, rerender: render,
      can: (p) => window.AdminCan(p), fmt: window.AdminFmt, button, twoClick,
      open, close,
    };
  }

  // Rendu complet de la page. Le champ qui avait le focus (attribut data-keep) le retrouve après le rendu.
  function render() {
    const p = page();
    if (!p || !isOpen()) return;
    const a = document.activeElement;
    const keep = a && a.dataset ? a.dataset.keep : null;
    let s0 = null, s1 = null;
    if (keep) { try { s0 = a.selectionStart; s1 = a.selectionEnd; } catch (e) { s0 = null; } }
    const side = $('#p-side'), main = $('#p-main');
    side.textContent = ''; main.textContent = ''; main.className = 'r-main';
    p.render(ctx());
    if (keep) {
      const n = $(`#panel [data-keep="${keep}"]`);
      if (n) { n.focus(); if (s0 != null) { try { n.setSelectionRange(s0, s1); } catch (e) { /* select */ } } }
    }
  }

  function leave() {
    const p = page();
    if (p && p.onClose) p.onClose(ctx());
  }

  function open(name, a) {
    const p = pages[name];
    if (!p) return;
    if (isOpen()) leave();
    cur = name; args = a || {};
    $('#p-title').textContent = p.title || '';
    $('#p-sub').textContent = p.sub || '';
    $('#p-side').classList.toggle('hidden', p.side === false);
    $('#panel').classList.remove('hidden');
    post('panelOpen', { open: true, page: name });
    if (p.onOpen) p.onOpen(ctx());
    render();
  }

  function hide() {
    if (isOpen()) leave();
    $('#panel').classList.add('hidden');
    $('#p-side').textContent = ''; $('#p-main').textContent = '';
    cur = null; args = {};
  }

  function close() {
    hide();
    post('panelOpen', { open: false });
    if (window.AdminRender) window.AdminRender();
  }

  function data(action, msg) {
    const p = page();
    if (!p || !isOpen() || !p.onData) return;
    p.onData(action, msg, ctx());
  }

  // Langue reçue après coup : titre et page refaits.
  window.addEventListener('pop:i18n', () => {
    const p = page();
    if (!p || !isOpen()) return;
    $('#p-title').textContent = p.title || '';
    $('#p-sub').textContent = p.sub || '';
    render();
  });

  $('#p-close').addEventListener('click', close);
  // Échap ferme le panneau (et pas le menu en dessous) : même code que roles.js.
  document.addEventListener('keydown', (e) => {
    if (e.key === 'Escape' && isOpen()) { e.preventDefault(); e.stopPropagation(); close(); }
  }, true);

  window.PanelUI = {
    register: (name, def) => { pages[name] = def; },
    open, hide, close, isOpen, data,
    page: () => cur,
  };
})();
