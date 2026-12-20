-- pop_inventory : l'objet `phone` est déjà déclaré dans pop_inventory/config/items_1.lua (rien à copier).
-- Son `onUse` ouvre pop_phone quand la ressource est lancée (branche placée après lb-phone et avant pop_tablet) :
--
--   elseif GetResourceState('pop_phone') == 'started' then
--     pcall(function() exports.pop_phone:Open(source) end)
--
-- L'objet n'est jamais consommé (`return false`). Le conteneur « carte SIM » de l'objet est ignoré par pop_phone.
return {}
