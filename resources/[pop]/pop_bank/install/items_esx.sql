-- ESX (default inventory, items table). Without metadata, cheques stay disabled; the bank card works.
-- (Inventaire ESX de base : sans métadonnées, les chèques restent désactivés ; la carte fonctionne.)
INSERT IGNORE INTO `items` (`name`, `label`, `weight`, `rare`, `can_remove`) VALUES
    ('checkbook', 'Checkbook', 1, 0, 1),
    ('checkbook_company', 'Company checkbook', 1, 0, 1),
    ('check', 'Cheque', 1, 0, 1),
    ('creditcard', 'Bank card', 1, 0, 1);
