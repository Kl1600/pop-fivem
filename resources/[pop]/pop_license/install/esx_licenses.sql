-- pop_license : ESX seulement, facultatif. Libellés des permis pour esx_license (mêmes types que esx_dmvschool).
INSERT IGNORE INTO `licenses` (`type`, `label`) VALUES
  ('dmv', 'Code de la route'), ('drive', 'Permis de conduire'),
  ('drive_bike', 'Permis moto'), ('drive_truck', 'Permis poids lourd');
