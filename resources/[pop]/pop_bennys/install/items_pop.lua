-- pop_inventory : déjà déclarés dans pop_inventory/config (items_1, items_3, items_4).
-- Repris ici pour un serveur qui installerait pop_bennys avec une autre version de pop_inventory.
return {
  pneu = { label = 'Pneu', weight = 8.0, maxStack = 4, icon = 'img/wheel.webp' },
  pieces_carrosserie = { label = 'Pièces Carrosserie', weight = 5.0, maxStack = 5, icon = 'img/carpart.webp' },
  pieces_moteur = { label = 'Pièces Moteur', weight = 4.0, maxStack = 5, icon = 'img/motorpart.webp' },
  pieces_transmission = { label = 'Pièces Transmission', weight = 3.5, maxStack = 5, icon = 'img/transmissionpart.webp' },
  freins = { label = 'Freins', weight = 3.0, maxStack = 4, icon = 'img/brake.webp' },
  pcb = { label = 'Module pirate', weight = 0.2, maxStack = 2, icon = 'img/pcb.webp' },
  batterie = { label = 'Batterie', weight = 5.0, maxStack = 2, icon = 'img/carbattery.webp' },
  bouteille = { label = 'Bouteille', weight = 0.6, maxStack = 5, icon = 'img/bouteille.webp' },
  plaque = { label = 'Plaque en métal', weight = 0.5, maxStack = 50, icon = 'img/plaque.webp' },
}
