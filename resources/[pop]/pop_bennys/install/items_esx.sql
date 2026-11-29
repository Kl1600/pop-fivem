-- ESX (sans ox_inventory) : objets utilisés par pop_bennys (items used by pop_bennys)
INSERT IGNORE INTO `items` (`name`, `label`, `weight`, `rare`, `can_remove`) VALUES
    ('pneu', 'Tyre', 8, 0, 1),
    ('pieces_carrosserie', 'Body parts', 5, 0, 1),
    ('pieces_moteur', 'Engine parts', 4, 0, 1),
    ('pieces_transmission', 'Transmission parts', 4, 0, 1),
    ('freins', 'Brakes', 3, 0, 1),
    ('pcb', 'Circuit board', 1, 0, 1),
    ('batterie', 'Car battery', 5, 0, 1),
    ('bouteille', 'Bottle', 1, 0, 1),
    ('plaque', 'Metal plate', 1, 0, 1);
