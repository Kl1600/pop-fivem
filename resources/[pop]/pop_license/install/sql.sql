-- pop_license : table créée aussi automatiquement au démarrage (server/database.lua).
CREATE TABLE IF NOT EXISTS `pop_license_licenses` (
    `id`         INT UNSIGNED NOT NULL AUTO_INCREMENT,
    `identifier` VARCHAR(64)  NOT NULL,
    `type`       VARCHAR(16)  NOT NULL,
    `status`     VARCHAR(8)   NOT NULL DEFAULT 'valid',
    `issued_at`  INT UNSIGNED NOT NULL,
    `revoked_at` INT UNSIGNED NULL DEFAULT NULL,
    `revoked_by` VARCHAR(64)  NULL DEFAULT NULL,
    PRIMARY KEY (`id`),
    UNIQUE KEY `uniq_identifier_type` (`identifier`, `type`)
);
