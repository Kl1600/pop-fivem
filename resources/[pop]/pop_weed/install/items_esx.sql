-- pop_weed : items for ESX (table `items`). INSERT IGNORE: no effect if the item already exists.
INSERT IGNORE INTO `items` (`name`, `label`, `weight`, `rare`, `can_remove`) VALUES
    ('pot', 'Flower pot', 1, 0, 1),
    ('grainecana', 'Cannabis seed', 1, 0, 1),
    ('weed', 'Weed', 1, 0, 1),
    ('bouteille', 'Water bottle', 1, 0, 1);
