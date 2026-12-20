-- pop_management : SQL for QBCore / Qbox only (also created automatically on start).
-- (SQL pour QBCore / Qbox uniquement, aussi créé automatiquement au démarrage.)
-- ESX keeps the original columns `matricule` and `code_casier` on `users` (added on start).
-- The other tables of the script (youtool_orders, dealership_orders, society_transactions, tab_settings, d8_chests) are created on start.

-- Lockers (casiers, pop_inventory): locker number and 4-digit code of an employee for a job.
CREATE TABLE IF NOT EXISTS `pop_management_lockers` (
    `identifier` VARCHAR(60) NOT NULL,
    `job` VARCHAR(50) NOT NULL,
    `matricule` INT DEFAULT NULL,
    `code_casier` VARCHAR(4) DEFAULT NULL,
    PRIMARY KEY (`identifier`),
    KEY `idx_job_matricule` (`job`, `matricule`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
