-- pop_vehicleshop : table des ventes (aussi créée automatiquement au démarrage).
CREATE TABLE IF NOT EXISTS `pop_vehicleshop_sales` (
  `id`         INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `identifier` VARCHAR(64)  NOT NULL,
  `plate`      VARCHAR(8)   NOT NULL,
  `model`      VARCHAR(32)  NOT NULL,
  `price`      INT UNSIGNED NOT NULL,
  `payment`    VARCHAR(8)   NOT NULL,
  `shop`       VARCHAR(32)  NOT NULL,
  `created_at` TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  UNIQUE KEY `plate` (`plate`),
  KEY `identifier` (`identifier`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
