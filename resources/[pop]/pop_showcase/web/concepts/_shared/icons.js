/* Jeu d'icônes au trait, 24 x 24, dessinées pour la vitrine (aucune police d'icônes, aucun emoji).
 * ICON('nom', 'classe') renvoie le SVG en texte ; la couleur suit currentColor. */
(function () {
  'use strict';
  var P = {
    burger: '<path d="M4 10a8 5 0 0 1 16 0z"/><path d="M3.5 13.5h17"/><path d="M4.5 16.5h15a0 0 0 0 1 0 0 2.5 2.5 0 0 1-2.5 2.5h-10a2.5 2.5 0 0 1-2.5-2.5z"/>',
    bread: '<path d="M5 11a7 5 0 0 1 14 0v6a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2z"/><path d="M9 9.5v3M12 9v3M15 9.5v3"/>',
    bottle: '<path d="M10 3h4v3l1.5 2.5V20a1 1 0 0 1-1 1h-5a1 1 0 0 1-1-1V8.5L10 6z"/><path d="M8.5 12h7"/>',
    can: '<rect x="7" y="4" width="10" height="16" rx="2"/><path d="M7 8h10M7 16h10"/>',
    medkit: '<rect x="3" y="7" width="18" height="13" rx="2"/><path d="M9 7V5h6v2M12 10.5v6M9 13.5h6"/>',
    bandage: '<rect x="2.5" y="8.5" width="19" height="7" rx="3.5" transform="rotate(-35 12 12)"/><path d="M10.5 11.5h.01M13.5 12.5h.01M12 10h.01M12 14h.01"/>',
    radio: '<rect x="6" y="8" width="12" height="13" rx="2"/><path d="M9 8 15 3M9 12h6M9 15h6"/>',
    flashlight: '<path d="M8 3h8l-1 6H9z"/><rect x="9" y="9" width="6" height="12" rx="1.5"/><path d="M12 13v2"/>',
    key: '<circle cx="7.5" cy="12" r="3.5"/><path d="M11 12h10M17 12v3M20 12v2"/>',
    phone: '<rect x="7" y="2.5" width="10" height="19" rx="2.5"/><path d="M11 18.5h2"/>',
    gun: '<path d="M3 8h16l1 3h-6l-1 2h-3l-1.5 6H5l1.5-6H3z"/>',
    knife: '<path d="M4 20 15 9l3-6-6 3L1 17"/><path d="M14 10l2 2"/>',
    jerrican: '<path d="M6 5h9l4 4v11a1 1 0 0 1-1 1H6a1 1 0 0 1-1-1V6a1 1 0 0 1 1-1z"/><path d="M8 3h4v2M8 11l8 7M16 11l-8 7"/>',
    ammo: '<path d="M6 9a2 2 0 0 1 4 0v11H6zM14 9a2 2 0 0 1 4 0v11h-4z"/><path d="M6 13h4M14 13h4"/>',
    hat: '<path d="M3 16c3 2 15 2 18 0"/><path d="M6 15.5 7 8a5 3 0 0 1 10 0l1 7.5"/>',
    mask: '<path d="M4 6c5-2 11-2 16 0 0 8-3 14-8 14S4 14 4 6z"/><path d="M8 11h2.5M13.5 11H16M10 16h4"/>',
    glasses: '<circle cx="7" cy="14" r="3.5"/><circle cx="17" cy="14" r="3.5"/><path d="M10.5 14h3M3.5 13 2 9M20.5 13 22 9"/>',
    shirt: '<path d="M8 3 3 6l2 4 2-1v12h10V9l2 1 2-4-5-3a3 3 0 0 1-8 0z"/>',
    vest: '<path d="M8 3h2l2 3 2-3h2l3 4v13H5V7z"/><path d="M12 6v14M8 12h2M14 12h2"/>',
    pants: '<path d="M6 3h12l1 18h-4.5L12 10l-2.5 11H5z"/>',
    shoe: '<path d="M3 17V9h5l2 3 8 1.5a3 3 0 0 1 3 3V17z"/><path d="M3 17h18v2H3z"/>',
    watch: '<circle cx="12" cy="12" r="5"/><path d="M9 7.5 10 3h4l1 4.5M9 16.5 10 21h4l1-4.5M12 10v2l1.5 1"/>',
    chain: '<path d="M5 4c0 9 3 13 7 13s7-4 7-13"/><circle cx="12" cy="19" r="2"/>',
    ear: '<path d="M7 9a5 5 0 0 1 10 0c0 3-3 4-3 7a3 3 0 0 1-6 0"/><path d="M10 9a2 2 0 0 1 4 0"/>',
    glove: '<path d="M7 21v-7L5 9.5a1.4 1.4 0 0 1 2.5-1.3L9 11V4.5a1.3 1.3 0 0 1 2.6 0V10V3.5a1.3 1.3 0 0 1 2.6 0V10V5a1.3 1.3 0 0 1 2.6 0v9l-1 7z"/>',
    hanger: '<path d="M12 7a2 2 0 1 1 2-2"/><path d="M12 7v2L3 16h18l-9-7"/>',
    map: '<path d="M3 6l6-2 6 2 6-2v14l-6 2-6-2-6 2z"/><path d="M9 4v14M15 6v14"/>',
    user: '<circle cx="12" cy="8" r="4"/><path d="M4 21a8 8 0 0 1 16 0"/>',
    target: '<circle cx="12" cy="12" r="8"/><circle cx="12" cy="12" r="3"/><path d="M12 2v3M12 19v3M2 12h3M19 12h3"/>',
    settings: '<circle cx="12" cy="12" r="3"/><path d="M12 2v3M12 19v3M4.9 4.9l2.1 2.1M17 17l2.1 2.1M2 12h3M19 12h3M4.9 19.1 7 17M17 7l2.1-2.1"/>',
    wrench: '<path d="M14.5 6.5a4 4 0 0 0 5 5L12 19a2.1 2.1 0 0 1-3-3l7.5-7.5a4 4 0 0 0-5-5l3 3z"/>',
    car: '<path d="M4 16v-4l2-5h12l2 5v4"/><path d="M3 16h18v3H3zM4 12h16"/><circle cx="7.5" cy="14" r=".6"/><circle cx="16.5" cy="14" r=".6"/>',
    bag: '<path d="M5 8h14l-1 13H6z"/><path d="M9 8V6a3 3 0 0 1 6 0v2"/>',
    scissors: '<circle cx="6" cy="6" r="3"/><circle cx="6" cy="18" r="3"/><path d="M8.5 7.5 20 18M8.5 16.5 20 6"/>',
    beard: '<path d="M5 6v4c0 6 3 10 7 10s7-4 7-10V6"/><path d="M9 13c2 1 4 1 6 0"/>',
    brush: '<path d="M14 4 20 10l-8 8-6-6z"/><path d="M6 12l-3 3 6 6 3-3"/>',
    lipstick: '<path d="M9 21V11h6v10z"/><path d="M10 11V6l4-3v8"/>',
    tattoo: '<path d="M5 19 19 5"/><path d="M15 5h4v4M9 15l-4 4"/><circle cx="16" cy="16" r="2"/>',
    bell: '<path d="M6 17V11a6 6 0 0 1 12 0v6l2 2H4z"/><path d="M10 21h4"/>',
    alert: '<path d="M12 3 2 20h20z"/><path d="M12 10v4M12 17h.01"/>',
    check: '<path d="M5 12.5 10 17 19 7"/>',
    x: '<path d="M6 6l12 12M18 6 6 18"/>',
    hand: '<path d="M8 13V5.5a1.5 1.5 0 0 1 3 0V12V4.5a1.5 1.5 0 0 1 3 0V12V6a1.5 1.5 0 0 1 3 0v9a6 6 0 0 1-6 6h-1a6 6 0 0 1-5-3l-2.5-4.5a1.5 1.5 0 0 1 2.5-1.5z"/>',
    door: '<path d="M5 21V4a1 1 0 0 1 1-1h12a1 1 0 0 1 1 1v17M3 21h18"/><path d="M15 12h.01"/>',
    eye: '<path d="M2 12s4-7 10-7 10 7 10 7-4 7-10 7S2 12 2 12z"/><circle cx="12" cy="12" r="3"/>',
    lock: '<rect x="5" y="11" width="14" height="10" rx="2"/><path d="M8 11V8a4 4 0 0 1 8 0v3"/>',
    fuel: '<path d="M4 21V5a2 2 0 0 1 2-2h7a2 2 0 0 1 2 2v16M3 21h13M4 10h11"/><path d="M15 8h2l2 2v7a1.5 1.5 0 0 0 3 0V8l-3-3"/>',
    engine: '<path d="M4 10h3l2-2h5l2 2h2v3h2v-2h1v6h-1v-2h-2v3h-3l-2 2H8l-2-2H4z"/>',
    heart: '<path d="M12 20s-8-5-8-11a4.5 4.5 0 0 1 8-2.8A4.5 4.5 0 0 1 20 9c0 6-8 11-8 11z"/>',
    shield: '<path d="M12 3 4 6v6c0 5 3.5 8 8 9 4.5-1 8-4 8-9V6z"/>',
    drop: '<path d="M12 3s6 7 6 11a6 6 0 0 1-12 0c0-4 6-11 6-11z"/>',
    mic: '<rect x="9" y="3" width="6" height="11" rx="3"/><path d="M5 11a7 7 0 0 0 14 0M12 18v3"/>',
    signal: '<path d="M4 20v-3M9 20v-6M14 20v-9M19 20V5"/>',
    cash: '<rect x="2.5" y="6" width="19" height="12" rx="2"/><circle cx="12" cy="12" r="2.5"/><path d="M6 9.5v5M18 9.5v5"/>',
    card: '<rect x="2.5" y="5" width="19" height="14" rx="2"/><path d="M2.5 10h19M6 15h4"/>',
    search: '<circle cx="11" cy="11" r="6.5"/><path d="M16 16l5 5"/>',
    star: '<path d="M12 3l2.7 5.6 6.1.9-4.4 4.3 1 6.1L12 17l-5.4 2.9 1-6.1L3.2 9.5l6.1-.9z"/>',
    flag: '<path d="M5 21V4M5 4h11l-2 4 2 4H5"/>',
    trophy: '<path d="M8 4h8v5a4 4 0 0 1-8 0zM8 6H4a3 3 0 0 0 4 4M16 6h4a3 3 0 0 1-4 4M12 13v4M8 21h8M9 17h6v4H9z"/>',
    sound: '<path d="M4 10v4h4l5 4V6L8 10z"/><path d="M16 9a4 4 0 0 1 0 6M18.5 6.5a8 8 0 0 1 0 11"/>',
    monitor: '<rect x="3" y="4" width="18" height="12" rx="2"/><path d="M8 20h8M12 16v4"/>',
    gamepad: '<path d="M7 8h10a4 4 0 0 1 4 4v3a2.5 2.5 0 0 1-4.5 1.5L15 15H9l-1.5 1.5A2.5 2.5 0 0 1 3 15v-3a4 4 0 0 1 4-4z"/><path d="M7.5 11v3M6 12.5h3M15.5 12h.01M17.5 13.5h.01"/>',
    exit: '<path d="M14 4h5a1 1 0 0 1 1 1v14a1 1 0 0 1-1 1h-5"/><path d="M10 8l-4 4 4 4M6 12h10"/>',
    pin: '<path d="M12 21s7-6.5 7-12a7 7 0 0 0-14 0c0 5.5 7 12 7 12z"/><circle cx="12" cy="9" r="2.5"/>',
    sort: '<path d="M7 4v16M4 7l3-3 3 3M17 20V4M14 17l3 3 3-3"/>',
    plus: '<path d="M12 5v14M5 12h14"/>',
    minus: '<path d="M5 12h14"/>',
    chevron: '<path d="M9 6l6 6-6 6"/>',
    trash: '<path d="M4 7h16M9 7V4h6v3M6 7l1 14h10l1-14"/>',
    leaf: '<path d="M5 19C5 9 11 4 20 4c0 9-5 15-15 15z"/><path d="M5 19 13 11"/>',
    dumbbell: '<path d="M6 7v10M3 9v6M18 7v10M21 9v6M6 12h12"/>',
    pill: '<rect x="3" y="8.5" width="18" height="7" rx="3.5" transform="rotate(-45 12 12)"/><path d="M9.5 9.5l5 5"/>'
  };
  window.ICON = function (name, cls) {
    return '<svg class="ico ' + (cls || '') + '" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">' + (P[name] || P.x) + '</svg>';
  };
  // Remplit tous les <i data-ico="nom"></i> de la page.
  window.fillIcons = function (root) {
    (root || document).querySelectorAll('[data-ico]').forEach(function (el) {
      el.innerHTML = window.ICON(el.getAttribute('data-ico'));
    });
  };
})();
