-- pop_mechanic : job, grades et compte société pour ESX (QBCore et Qbox ont déjà le job 'mechanic').
-- Sans doublon si le job existe déjà (esx_mechanicjob par exemple).

INSERT IGNORE INTO `jobs` (`name`, `label`) VALUES ('mechanic', 'Mechanic');

INSERT INTO `job_grades` (`job_name`, `grade`, `name`, `label`, `salary`, `skin_male`, `skin_female`)
SELECT 'mechanic', 0, 'recrue', 'Recrue', 20, '{}', '{}' FROM DUAL
WHERE NOT EXISTS (SELECT 1 FROM `job_grades` WHERE `job_name` = 'mechanic' AND `grade` = 0);

INSERT INTO `job_grades` (`job_name`, `grade`, `name`, `label`, `salary`, `skin_male`, `skin_female`)
SELECT 'mechanic', 1, 'novice', 'Mécano', 40, '{}', '{}' FROM DUAL
WHERE NOT EXISTS (SELECT 1 FROM `job_grades` WHERE `job_name` = 'mechanic' AND `grade` = 1);

INSERT INTO `job_grades` (`job_name`, `grade`, `name`, `label`, `salary`, `skin_male`, `skin_female`)
SELECT 'mechanic', 2, 'experimente', 'Chef d''atelier', 60, '{}', '{}' FROM DUAL
WHERE NOT EXISTS (SELECT 1 FROM `job_grades` WHERE `job_name` = 'mechanic' AND `grade` = 2);

INSERT INTO `job_grades` (`job_name`, `grade`, `name`, `label`, `salary`, `skin_male`, `skin_female`)
SELECT 'mechanic', 3, 'boss', 'Patron', 80, '{}', '{}' FROM DUAL
WHERE NOT EXISTS (SELECT 1 FROM `job_grades` WHERE `job_name` = 'mechanic' AND `grade` = 3);

-- Compte société partagé (esx_addonaccount).
INSERT IGNORE INTO `addon_account` (`name`, `label`, `shared`) VALUES ('society_mechanic', 'Mechanic', 1);

INSERT INTO `addon_account_data` (`account_name`, `money`, `owner`)
SELECT 'society_mechanic', 0, NULL FROM DUAL
WHERE NOT EXISTS (SELECT 1 FROM `addon_account_data` WHERE `account_name` = 'society_mechanic');
