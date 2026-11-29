-- pop_doorlock: item for ESX. Weight in kg.
-- Note: the ESX default inventory has no metadata, so Doorbuilder keys need an inventory
-- that supports metadata (pop_inventory, ox_inventory, qb-inventory...). Job doors work everywhere.
INSERT IGNORE INTO `items` (`name`, `label`, `weight`, `rare`, `can_remove`) VALUES
    ('cle', 'Key', 0.1, 0, 1);
