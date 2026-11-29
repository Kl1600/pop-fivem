-- pop_doorlock: item for pop_inventory (already declared in pop_inventory/config/items_1.lua on POP servers).
-- Same format as pop_inventory/config/items_1.lua. Image: install/images/cle.webp -> pop_inventory/html/img/.
Config.Items = Config.Items or {}

local items = {
  -- One single item for every door: the door group is stored in meta.doorgroup.
  cle = {
    label = 'Clé',
    weight = 0.1,
    maxStack = 1,
    icon = 'img/cle.webp',
    tags = { 'misc', 'doorlock' },
    gradientColor = 'rgba(200, 180, 50, 0.4)',
  },
}

for name, def in pairs(items) do
  if Config.Items[name] == nil then Config.Items[name] = def end
end
