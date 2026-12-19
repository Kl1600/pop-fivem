/* Catalogue de la vitrine : chaque entrée = un écran à présenter.
 * group 'prod'    : la vraie NUI d'un script POP, chargée telle quelle et pilotée avec des données de démo.
 * group 'concept' : un écran de démonstration propre à la vitrine, avec sa propre direction artistique.
 * Les messages reprennent exactement les formats des SPEC.md de chaque script.
 */
window.SHOWCASE = (function () {
  'use strict';

  var emsPager = { action: 'pager', data: { acceptKey: 'Y', sound: true, volume: 0.25, calls: [
    { id: 14, status: 'pending', street: 'Vespucci Blvd', distance: 420 },
    { id: 13, status: 'pending', street: 'Alta St', distance: 900 },
    { id: 12, status: 'pending', street: 'Strawberry Ave', distance: 1300 }
  ] } };
  var emsDiag = { action: 'diagnosis', data: { health: 35, unconscious: true, pulse: 48, bleeding: true, duration: 600000,
    zones: { head: 100, torso: 40, larm: 100, rarm: 70, lleg: 60, rleg: 100 } } };

  var mechQuote = { quoteId: 12, plate: 'AB123CD', model: 'Sultan', electric: false, inWorkshop: true,
    mileage: 15234.5, fuel: 42, wheels: 4, done: [],
    systems: { engine: { status: 'worn' }, body: { status: 'critical' }, tank: { status: 'ok' }, tyres: { burst: [0] } },
    lines: [ { id: 1, type: 'diagnostic', amount: 50 }, { id: 2, type: 'engine', amount: 300 },
             { id: 3, type: 'body', amount: 250 }, { id: 4, type: 'tyre', wheel: 0, amount: 80 } ],
    players: [ { id: 3, name: 'Ana Ruiz', hasKey: true }, { id: 7, name: 'Marcus D.', hasKey: false } ] };
  var mechInvoice = { id: 7, mechanic: 'John Doe', garage: 'LS Customs Burton', plate: 'AB123CD',
    lines: [ { id: 2, type: 'engine', amount: 300 }, { id: 4, type: 'tyre', wheel: 0, amount: 80 } ],
    total: 380, timeout: 600, accounts: ['cash', 'bank'] };

  var impRegistry = { action: 'registry', show: true, lot: 'Fourrière de Davis', currency: '$', selected: 'ABC123',
    money: { cash: 1200, bank: 5400 },
    vehicles: [ { plate: 'ABC123', label: 'Sultan', status: 'impounded', reason: 'parking', days: 2, price: 700 },
                { plate: 'XYZ987', label: 'Blista', status: 'destroyed', reason: null, days: null, price: 1000 } ] };
  var impNotice = { action: 'ticket', kind: 'notice', duration: 600000, currency: '$', sound: 0.25,
    plate: 'ABC123', label: 'Sultan', reason: 'parking', location: 'Vespucci Blvd, Little Seoul', price: 500, perDay: 100 };
  var impReceipt = { action: 'ticket', kind: 'receipt', duration: 600000, currency: '$', sound: 0.25,
    plate: 'ABC123', label: 'Sultan', price: 700, method: 'bank', spot: 2, time: 1797000000 };

  var shopOpen = { action: 'open', locale: 'fr', currency: 'USD', speedUnit: 'kmh',
    shop: { id: 'pdm', label: 'Premium Deluxe Motorsport' }, balance: { cash: 12500, bank: 80000 },
    categories: [ { id: 'compacts', label: 'Compactes' }, { id: 'sports', label: 'Sportives' }, { id: 'suv', label: 'SUV' } ],
    vehicles: [ { model: 'blista', label: 'Blista', category: 'compacts', price: 15000 },
                { model: 'issi2', label: 'Issi', category: 'compacts', price: 18000 },
                { model: 'panto', label: 'Panto', category: 'compacts', price: 9000 },
                { model: 'sultan', label: 'Sultan', category: 'sports', price: 42000 },
                { model: 'baller', label: 'Baller', category: 'suv', price: 65000 } ],
    colors: [ { index: 1, id: 'black', hex: '#0d1116' }, { index: 112, id: 'white', hex: '#e8e8e8' },
              { index: 27, id: 'red', hex: '#c00e1a' }, { index: 64, id: 'blue', hex: '#2354a1' } ] };

  function concept(id, path, title, da, desc, tags, interactive) {
    return { id: id, group: 'concept', path: path, title: title, job: 'Concept', da: da, desc: desc, tags: tags, interactive: !!interactive };
  }
  var SIGNAL = 'Signal · couleurs pleines', ACIDE = 'Acide · vert citron';

  return {
    pedcam: { charcreator: true },
    entries: [
      { id: 'ems-pager', group: 'prod', resource: 'pop_ems', path: 'web/index.html',
        title: 'POP EMS · Bipeur', job: 'pop_ems', da: 'POP · verre sombre',
        desc: 'Un bipeur au lieu d’une liste d’appels : un appel à la fois, bip et vibration, compteur « +2 », mode réduit après 8 s.',
        tags: ['Sans focus souris', 'Son Web Audio', 'RTL'], messages: [emsPager] },
      { id: 'ems-diag', group: 'prod', resource: 'pop_ems', path: 'web/index.html',
        title: 'POP EMS · Diagnostic', job: 'pop_ems', da: 'POP · verre sombre',
        desc: 'Une silhouette du corps au lieu de pourcentages : blanc sain, bleu léger, rouge grave. Trois lignes : conscience, pouls, saignement.',
        tags: ['SVG', 'Lecture « comme en vrai »', 'RTL'], messages: [emsDiag] },
      { id: 'mech-tablet', group: 'prod', resource: 'pop_mechanic', path: 'web/index.html',
        title: 'POP Mechanic · Tablette', job: 'pop_mechanic', da: 'POP · verre sombre',
        desc: 'Tenue en main sur le côté : silhouette du véhicule vue de dessus, états au lieu de chiffres, devis calculé par le serveur.',
        tags: ['Zones cliquables', 'Aucun montant envoyé par la NUI'], interactive: true,
        messages: [ { action: 'tablet:open', data: mechQuote } ] },
      { id: 'mech-ticket', group: 'prod', resource: 'pop_mechanic', path: 'web/index.html',
        title: 'POP Mechanic · Ticket', job: 'pop_mechanic', da: 'POP · papier',
        desc: 'La facture arrive comme un vrai ticket : papier, bord dentelé, compte à rebours, tampon à la fermeture.',
        tags: ['Interface diégétique'], messages: [ { action: 'ticket:open', data: mechInvoice } ] },
      { id: 'imp-registry', group: 'prod', resource: 'pop_impound', path: 'web/index.html',
        title: 'POP Impound · Registre', job: 'pop_impound', da: 'POP · verre sombre',
        desc: 'Affichage seul : aucun focus, les choix passent par le menu d’interaction du serveur. Plaques en chiffres à chasse fixe.',
        tags: ['Zéro SetNuiFocus'], messages: [impRegistry] },
      { id: 'imp-notice', group: 'prod', resource: 'pop_impound', path: 'web/index.html',
        title: 'POP Impound · Avis', job: 'pop_impound', da: 'POP · papier',
        desc: 'L’avis de fourrière arrive comme un papier : plaque, motif, lieu, frais et frais par jour.',
        tags: ['Interface diégétique'], messages: [impNotice] },
      { id: 'imp-receipt', group: 'prod', resource: 'pop_impound', path: 'web/index.html',
        title: 'POP Impound · Reçu', job: 'pop_impound', da: 'POP · papier',
        desc: 'Le reçu de paiement : montant, moyen de paiement, place de sortie, date dans la langue du serveur.',
        tags: ['Interface diégétique'], messages: [impReceipt] },
      { id: 'shop', group: 'prod', resource: 'pop_vehicleshop', path: 'html/index.html',
        title: 'POP Vehicleshop · Catalogue', job: 'pop_vehicleshop', da: 'POP · verre sombre',
        desc: 'Seul écran plein focus : panneau à gauche, centre libre pour le véhicule, achat en deux clics, échelle adaptée à la résolution.',
        tags: ['Focus souris', 'Intl.NumberFormat', 'RTL', 'Stats et véhicule 3D : à la vraie concession'], interactive: true, localeMode: 'shop',
        messages: [shopOpen] },

      { id: 'inventory', group: 'prod', resource: 'pop_inventory', launch: 'inventory',
        title: 'POP Inventory', job: 'pop_inventory', da: 'Base serveur',
        desc: 'Le vrai inventaire du serveur, avec tes vrais objets. Ferme-le (Échap ou I) pour revenir à la liste.',
        tags: ['Inventaire réel', 'Tes objets'], nolang: true },

      { id: 'charcreator', group: 'prod', resource: 'pop_charcreator', path: 'html/index.html',
        title: 'POP Charcreator · Création', job: 'pop_charcreator', da: 'Base serveur',
        desc: 'Le vrai créateur de personnage du serveur : identité, genre, visage, cheveux, taille. Ton personnage est filmé au centre pendant la démo.',
        tags: ['Catégories cliquables', 'Rien n’est enregistré en démo', 'Français uniquement'], nolang: true,
        messages: [ { action: 'openCreator', mode80s: false, enableHeight: true } ] },

      concept('pause', 'concepts/pause/index.html', 'POP Pause', 'Horizon · encre et orange',
        'Menu pause : la vraie carte du jeu en grand, une colonne d’onglets à gauche, la fiche de destination posée sur la carte. Un seul orange pour l’action.', ['Vraie carte', 'Point GPS réel', 'Q / E'], true),
      concept('barber', 'concepts/barber/index.html', 'POP Barber', 'Noir et rouge',
        'Le jeu passe en noir et blanc pour laisser le personnage au centre, un seul rouge pour l’action. Variantes, couleurs, panier.', ['Barlow Condensed', 'Panier'], true),
      concept('hud-notifs', 'concepts/hud/index.html?only=notifs', 'POP Notify', SIGNAL,
        'Une couleur pleine par type : info, alerte, erreur, succès. Elles arrivent en boucle pour la démo.', ['Animation en boucle', 'Manrope']),
      concept('hud-status', 'concepts/hud/index.html?only=status', 'POP Status', SIGNAL,
        'Barre d’état en haut à droite : micro, réseau, espèces, banque, identifiant et heure.', ['Manrope']),
      concept('hud-radial', 'concepts/hud/index.html?only=radial', 'POP Radial', SIGNAL,
        'Menu radial hexagonal : l’action principale au centre, six raccourcis autour.', ['Hexagones en clip-path'], true),
      concept('hud-controls', 'concepts/hud/index.html?only=controls', 'POP Controls', SIGNAL,
        'Invites de touches pendant une action : l’étape en cours mise en avant, les autres en retrait.', ['Touches affichées']),
      concept('hud-progress', 'concepts/hud/index.html?only=progress', 'POP Progress', SIGNAL,
        'Barre de progression d’une action, avec la touche pour annuler.', ['Animation en boucle']),
      concept('hud-vehicle', 'concepts/hud/index.html?only=vehicle', 'POP Vehicle', SIGNAL,
        'État du véhicule en mots : moteur, essence, portes. L’alerte prend la couleur du type.', ['Lecture en mots']),
      concept('hud-speedo', 'concepts/hud/index.html?only=speedo', 'POP Speedometer', SIGNAL,
        'Grand chiffre de vitesse, rapport engagé, régime et essence en barres fines.', ['Chiffres à chasse fixe']),
      concept('acid-harvest', 'concepts/prism/index.html?only=harvest', 'POP Harvest', ACIDE,
        'Récolte en cours : pourcentage, temps écoulé, touche pour annuler.', ['Chakra Petch']),
      concept('acid-prompts', 'concepts/prism/index.html?only=prompts', 'POP Interact', ACIDE,
        'Invites d’interaction biseautées : l’action disponible en vert, les autres en retrait.', ['Coins biseautés']),
      concept('acid-qte', 'concepts/prism/index.html?only=qte', 'POP QTE', ACIDE,
        'Anneau de temps autour de la touche à presser, pour un mini-jeu de quelques secondes.', ['Anneau SVG animé']),
      concept('acid-form', 'concepts/prism/index.html?only=form', 'POP Character', ACIDE,
        'Profil du personnage : champs, couleur en direct, erreur de saisie, bascule, curseur, confirmation.', ['États de formulaire'], true),
      concept('acid-skills', 'concepts/prism/index.html?only=skills', 'POP Skills', ACIDE,
        'Niveaux de compétence avec barre d’expérience, la ligne active mise en avant.', ['Chakra Petch']),
      concept('acid-dialog', 'concepts/prism/index.html?only=dialog', 'POP Confirm', ACIDE,
        'Fenêtre de confirmation pour une action définitive, avec le rouge réservé au danger.', ['Action irréversible'], true),
      concept('loading', 'concepts/loading/index.html', 'POP Loading', 'Cadre rouge · Oswald',
        'Écran de chargement du serveur : règles, nouveautés, équipe, lecteur de musique, progression et astuces qui défilent.', ['Plein écran', 'Animation en boucle']),
      concept('garage', 'concepts/garage/index.html', 'POP Garage', 'Verre fumé · Manrope',
        'Grand panneau en verre, le véhicule du jeu reste visible au centre. Fiche, caractéristiques et carrousel de véhicules.', ['Flèches gauche / droite', 'Silhouettes SVG'], true),
      concept('kit-hex', 'concepts/kit/index.html?only=radial', 'POP Hexmenu', 'Menthe · anthracite',
        'Menu radial en nid d’abeille avec libellés, l’option survolée passe en menthe.', ['Nid d’abeille'], true),
      concept('kit-dialog', 'concepts/kit/index.html?only=dialog', 'POP Dialog', 'Menthe · anthracite',
        'Dialogue avec un PNJ : la question, puis les réponses numérotées (touches 1 à 4).', ['Touches 1 à 4'], true),
      concept('kit-menu', 'concepts/kit/index.html?only=menu', 'POP Menu', 'Menthe · anthracite',
        'Menu liste du citoyen : icône, titre, sous-titre, flèche pour les sous-menus.', ['Sous-menus'], true),
      concept('kit-skill', 'concepts/kit/index.html?only=skillcheck', 'POP Skillcheck', 'Menthe · anthracite',
        'Mini-jeu d’adresse : appuyer quand l’aiguille passe dans la zone orange.', ['Aiguille animée']),
      concept('kit-input', 'concepts/kit/index.html?only=input', 'POP Input', 'Menthe · anthracite',
        'Formulaire de saisie : champ actif, liste, case à cocher, curseur, validation.', ['États de champ'], true)
    ]
  };
})();
