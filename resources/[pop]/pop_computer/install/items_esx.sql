-- pop_computer : objet pour ESX (table `items`). INSERT IGNORE : sans effet si l'objet existe déjà.
-- pop_computer: item for ESX (`items` table). INSERT IGNORE: does nothing if the item already exists.
-- Le nom doit rester égal à Config.Placeable.Item (config.lua). Le label peut être traduit.
INSERT IGNORE INTO `items` (`name`, `label`, `weight`, `rare`, `can_remove`) VALUES
    ('pop_computer', 'Computer', 2, 0, 1);
