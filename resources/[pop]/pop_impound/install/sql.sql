-- pop_impound : table créée automatiquement au démarrage (server/database.lua).
-- Ce fichier sert seulement à une installation manuelle. Même schéma que server/database.lua.
-- Base créée avec une version plus ancienne : la colonne officer_id est ajoutée au démarrage, ou à la main :
--   ALTER TABLE `pop_impound` ADD COLUMN IF NOT EXISTS `officer_id` VARCHAR(250) NULL AFTER `officer`;

CREATE TABLE IF NOT EXISTS `pop_impound` (
  `id`           INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `plate`        VARCHAR(16)  NOT NULL,              -- plaque normalisée (majuscules, sans espaces)
  `owner_id`     VARCHAR(250) NOT NULL,              -- format de la source (license, identifier ESX, citizenid)
  `origin`       VARCHAR(16)  NOT NULL,              -- 'persistence' | 'esx' | 'qbcore'
  `model`        BIGINT       NOT NULL,              -- hash non signé (modèle % 2^32)
  `props`        LONGTEXT     NULL,                  -- JSON des propriétés (format pop_vehiclepersistence / ESX / QB)
  `reason`       VARCHAR(32)  NOT NULL,              -- id de Config.Reasons
  `officer`      VARCHAR(100) NULL,                  -- Bridge.GetName de l'agent
  `officer_id`   VARCHAR(250) NULL,                  -- identifiant de l'agent (format de origin) : prime versée à la sortie
  `impounded_at` BIGINT       NOT NULL,              -- os.time()
  PRIMARY KEY (`id`),
  UNIQUE KEY `uq_plate` (`plate`),
  KEY `idx_owner` (`owner_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
