-- pop_mechanic : objets pour ESX (inventaire de base). Poids en kg.
INSERT IGNORE INTO `items` (`name`, `label`, `weight`, `rare`, `can_remove`) VALUES
    ('mechanic_repairkit', 'Repair kit', 2, 0, 1),
    ('mechanic_bodyparts', 'Body parts', 3, 0, 1),
    ('mechanic_tyre', 'Tyre', 5, 0, 1),
    ('mechanic_tank', 'Fuel tank', 3, 0, 1),
    ('mechanic_battery', 'Battery', 4, 0, 1);
