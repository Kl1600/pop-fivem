-- pop_phone : schéma (créé aussi automatiquement au démarrage par server/db.lua).
-- Installation manuelle : importer ce fichier dans la base du serveur.

-- Annuaire commun à tous les appareils POP (téléphone, tablette). Un numéro n'existe qu'une fois.
CREATE TABLE IF NOT EXISTS pop_numbers (
  number      VARCHAR(16)  NOT NULL PRIMARY KEY,
  kind        ENUM('phone','tablet') NOT NULL,
  owner       VARCHAR(64)  NOT NULL,              -- identifier du personnage (phone) ou serial (tablet)
  created_at  BIGINT       NOT NULL,
  UNIQUE KEY uq_owner (kind, owner)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS pop_phone_users (
  identifier  VARCHAR(64)  NOT NULL PRIMARY KEY,  -- Bridge.GetIdentifier
  number      VARCHAR(16)  NOT NULL UNIQUE,
  settings    TEXT         NULL,                  -- JSON { wall, ring, vol, silent, dark }
  blocked     TEXT         NULL,                  -- JSON [ numéros ], 50 max
  seen_calls  BIGINT       NOT NULL DEFAULT 0,
  created_at  BIGINT       NOT NULL,
  last_seen   BIGINT       NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS pop_phone_messages (
  id          BIGINT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
  from_number VARCHAR(20)  NOT NULL,              -- numéro, ou nom court d'un script (ref = 'sys')
  to_number   VARCHAR(16)  NOT NULL,
  body        TEXT         NOT NULL,              -- <= 500 car.
  kind        ENUM('text','photo','location') NOT NULL DEFAULT 'text',
  ref         VARCHAR(64)  NULL,                  -- id photo, 'x,y', 'vm', 'sys'
  sent_at     BIGINT       NOT NULL,
  read_at     BIGINT       NULL,
  KEY idx_to_read (to_number, read_at),
  KEY idx_pair (from_number, to_number, id),
  KEY idx_sent (sent_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS pop_phone_calls (
  id          BIGINT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
  from_number VARCHAR(16)  NOT NULL,
  to_number   VARCHAR(16)  NOT NULL,
  started_at  BIGINT       NOT NULL,
  answered_at BIGINT       NULL,
  ended_at    BIGINT       NULL,
  status      ENUM('missed','answered','declined','busy') NOT NULL DEFAULT 'missed',
  KEY idx_from (from_number, id),
  KEY idx_to (to_number, status, started_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS pop_phone_contacts (
  id          BIGINT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
  identifier  VARCHAR(64)  NOT NULL,
  name        VARCHAR(60)  NOT NULL,
  number      VARCHAR(16)  NOT NULL DEFAULT '',
  note        VARCHAR(200) NOT NULL DEFAULT '',
  favorite    TINYINT(1)   NOT NULL DEFAULT 0,
  KEY idx_owner (identifier, name),
  KEY idx_owner_number (identifier, number)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS pop_phone_photos (
  id          BIGINT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
  identifier  VARCHAR(64)  NOT NULL,
  data        MEDIUMTEXT   NOT NULL,              -- data URI <= 200 Ko
  thumb       TEXT         NULL,                  -- data URI <= 24 Ko
  taken_at    BIGINT       NOT NULL,
  favorite    TINYINT(1)   NOT NULL DEFAULT 0,
  KEY idx_owner (identifier, id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS pop_phone_transfers (
  id          BIGINT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
  from_number VARCHAR(16)  NOT NULL,
  to_number   VARCHAR(16)  NOT NULL,
  amount      INT UNSIGNED NOT NULL,
  at          BIGINT       NOT NULL,
  KEY idx_from (from_number, id),
  KEY idx_to (to_number, id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
