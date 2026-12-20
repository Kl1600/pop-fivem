-- pop_bank 2.0.0 : tables (also created automatically at start / aussi créées au démarrage).
-- Nothing here deletes or changes existing data (aucune donnée existante supprimée ou modifiée).

CREATE TABLE IF NOT EXISTS `pop_bank_accounts` (
    `identifier`     VARCHAR(64) NOT NULL,
    `account_number` VARCHAR(20) NOT NULL,
    `balance`        BIGINT      NOT NULL DEFAULT 0,
    `created_at`     TIMESTAMP   NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (`identifier`),
    UNIQUE KEY `uniq_account_number` (`account_number`)
);

CREATE TABLE IF NOT EXISTS `pop_bank_transactions` (
    `id`         INT UNSIGNED NOT NULL AUTO_INCREMENT,
    `identifier` VARCHAR(64)  NOT NULL,
    `type`       VARCHAR(16)  NOT NULL,
    `amount`     INT UNSIGNED NOT NULL,
    `balance`    BIGINT       NOT NULL DEFAULT 0,
    `other`      VARCHAR(64)  NULL DEFAULT NULL,
    `note`       VARCHAR(64)  NULL DEFAULT NULL,
    `created_at` INT UNSIGNED NOT NULL,
    PRIMARY KEY (`id`),
    KEY `idx_identifier_time` (`identifier`, `created_at`)
);

-- checksystem table, kept as is (table de checksystem, gardée telle quelle).
CREATE TABLE IF NOT EXISTS `banking_checks` (
    `id` INT AUTO_INCREMENT PRIMARY KEY,
    `unique_check_id` VARCHAR(50) NOT NULL UNIQUE,
    `issuer_identifier` VARCHAR(50) NOT NULL,
    `account_number` VARCHAR(20) NOT NULL,
    `receiver_name` VARCHAR(100) NOT NULL,
    `issuer_company` VARCHAR(50) DEFAULT NULL,
    `amount` INT NOT NULL,
    `status` VARCHAR(20) DEFAULT 'active',
    `created_at` TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    `deposited_at` TIMESTAMP NULL DEFAULT NULL
);

CREATE TABLE IF NOT EXISTS `pop_bank_migrations` (
    `name`    VARCHAR(64) NOT NULL,
    `done_at` TIMESTAMP   NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (`name`)
);
