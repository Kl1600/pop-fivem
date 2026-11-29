-- Objets pop_mechanic pour pop_inventory (à transmettre au Chef 2, propriétaire de pop_inventory).
-- Même format que pop_inventory/config/items_1.lua : à ajouter dans un fichier config/items_N.lua.
-- Images : install/images/*.webp -> pop_inventory/html/img/.
Config.Items = Config.Items or {}

local items = {
  mechanic_repairkit = {
    label    = 'Kit de réparation',
    weight   = 2.0,
    maxStack = 10,
    icon     = 'img/mechanic_repairkit.webp',
    tags     = { 'misc', 'mechanic' },
  },
  mechanic_bodyparts = {
    label    = 'Pièces de carrosserie',
    weight   = 3.0,
    maxStack = 10,
    icon     = 'img/mechanic_bodyparts.webp',
    tags     = { 'misc', 'mechanic' },
  },
  mechanic_tyre = {
    label    = 'Pneu',
    weight   = 5.0,
    maxStack = 4,
    icon     = 'img/mechanic_tyre.webp',
    tags     = { 'misc', 'mechanic' },
  },
  mechanic_tank = {
    label    = 'Réservoir',
    weight   = 3.0,
    maxStack = 4,
    icon     = 'img/mechanic_tank.webp',
    tags     = { 'misc', 'mechanic' },
  },
  mechanic_battery = {
    label    = 'Batterie',
    weight   = 4.0,
    maxStack = 4,
    icon     = 'img/mechanic_battery.webp',
    tags     = { 'misc', 'mechanic' },
  },
}

for id, def in pairs(items) do
  Config.Items[id] = def
end
