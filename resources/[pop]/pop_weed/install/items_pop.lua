-- pop_weed : objets pour pop_inventory. Ils existent déjà dans pop_inventory/config/items_1.lua :
-- rien à ajouter si vous utilisez pop_inventory fourni avec POP. Sinon, copiez ces entrées.
-- (pop_weed : items for pop_inventory. Already present in pop_inventory/config/items_1.lua.)
-- Images : install/images/*.webp → pop_inventory/html/img/

return {
    pot        = { label = 'Pot de fleur', weight = 1.0, maxStack = 10, icon = 'img/pot.webp', tags = { 'misc' }, usable = true,
                   onUse = function() return false end, clientEvent = 'pop_weed:usePot' },
    grainecana = { label = 'Graine de cannabis', weight = 0.1, maxStack = 50, icon = 'img/grainecana.webp', tags = { 'misc' } },
    weed       = { label = 'Weed', weight = 0.3, maxStack = 50, icon = 'img/weed.webp', tags = { 'misc', 'drug' } },
    bouteille  = { label = 'Bouteille', weight = 0.6, maxStack = 5, icon = 'img/bouteille.webp', usable = true,
                   onUse = function(source) TriggerClientEvent('pop_weed:useWaterBottle', source) return true end },
}
