-- pop_computer : tables (aussi créées automatiquement au démarrage par server/db.lua).
-- Dates = epoch secondes serveur. owner = identifiant du personnage (identifier ESX, citizenid QBCore/Qbox, license standalone).

CREATE TABLE IF NOT EXISTS `pop_computer_profiles` (
  `owner`      VARCHAR(64)  NOT NULL,
  `address`    VARCHAR(64)  NOT NULL,
  `name`       VARCHAR(64)  NOT NULL,
  `wallpaper`  VARCHAR(32)  NOT NULL DEFAULT '',
  `created_at` INT UNSIGNED NOT NULL,
  PRIMARY KEY (`owner`),
  UNIQUE KEY `uq_address` (`address`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `pop_computer_documents` (
  `id`         INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `owner`      VARCHAR(64)  NOT NULL,
  `kind`       ENUM('doc','note') NOT NULL DEFAULT 'doc',
  `title`      VARCHAR(60)  NOT NULL,
  `body`       MEDIUMTEXT   NOT NULL,
  `pinned`     TINYINT(1)   NOT NULL DEFAULT 0,
  `created_at` INT UNSIGNED NOT NULL,
  `updated_at` INT UNSIGNED NOT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_owner_kind` (`owner`, `kind`, `updated_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `pop_computer_mails` (
  `id`                INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `sender`            VARCHAR(64)  NOT NULL,
  `sender_label`      VARCHAR(40)  NULL,
  `recipient`         VARCHAR(64)  NOT NULL,
  `subject`           VARCHAR(80)  NOT NULL,
  `body`              TEXT         NOT NULL,
  `sent_at`           INT UNSIGNED NOT NULL,
  `read_at`           INT UNSIGNED NULL,
  `sender_deleted`    TINYINT(1)   NOT NULL DEFAULT 0,
  `recipient_deleted` TINYINT(1)   NOT NULL DEFAULT 0,
  PRIMARY KEY (`id`),
  KEY `idx_inbox` (`recipient`, `recipient_deleted`, `id`),
  KEY `idx_sent`  (`sender`, `sender_deleted`, `id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `pop_computer_ads` (
  `id`         INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `owner`      VARCHAR(64)  NOT NULL,
  `author`     VARCHAR(64)  NOT NULL,
  `category`   VARCHAR(16)  NOT NULL,
  `title`      VARCHAR(60)  NOT NULL,
  `body`       VARCHAR(500) NOT NULL,
  `price`      INT UNSIGNED NULL,
  `created_at` INT UNSIGNED NOT NULL,
  `expires_at` INT UNSIGNED NOT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_expires` (`expires_at`),
  KEY `idx_owner` (`owner`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `pop_computer_placed` (
  `id`         INT UNSIGNED  NOT NULL AUTO_INCREMENT,
  `owner`      VARCHAR(64)   NOT NULL,
  `x`          DECIMAL(10,3) NOT NULL,
  `y`          DECIMAL(10,3) NOT NULL,
  `z`          DECIMAL(10,3) NOT NULL,
  `h`          DECIMAL(6,2)  NOT NULL,
  `created_at` INT UNSIGNED  NOT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_owner` (`owner`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
