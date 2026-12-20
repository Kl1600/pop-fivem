-- POP Police : toutes les tables pop_police_* (existantes + MDT v2).
-- Facultatif : la ressource crée aussi ces tables au démarrage (CREATE TABLE IF NOT EXISTS).
-- Les tables du F10 (tab_police_*, tab_wanted_*) sont créées par server.lua au démarrage.

-- Prison et amendes (actions de terrain)
CREATE TABLE IF NOT EXISTS pop_police_jail (
  identifier VARCHAR(64) NOT NULL PRIMARY KEY,
  seconds INT NOT NULL,
  reason VARCHAR(200) NULL,
  officer VARCHAR(100) NULL,
  updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS pop_police_fines (
  id INT AUTO_INCREMENT PRIMARY KEY,
  identifier VARCHAR(64) NOT NULL,
  name VARCHAR(100) NULL,
  officer VARCHAR(100) NULL,
  offenses TEXT NULL,
  amount INT NOT NULL,
  paid TINYINT(1) NOT NULL DEFAULT 0,
  note VARCHAR(200) NULL,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  INDEX (identifier)
);

-- MDT : casier, notes, annonces, mandats
CREATE TABLE IF NOT EXISTS pop_police_records (
  id INT AUTO_INCREMENT PRIMARY KEY,
  identifier VARCHAR(64) NOT NULL,
  name VARCHAR(100) NULL,
  officer VARCHAR(100) NULL,
  offenses TEXT NULL,
  sentence INT NOT NULL DEFAULT 0,
  note VARCHAR(500) NULL,
  archived TINYINT(1) NOT NULL DEFAULT 0,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  INDEX (identifier)
);

CREATE TABLE IF NOT EXISTS pop_police_notes (
  id INT AUTO_INCREMENT PRIMARY KEY,
  identifier VARCHAR(64) NOT NULL,
  officer VARCHAR(100) NULL,
  text VARCHAR(500) NOT NULL,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  INDEX (identifier)
);

CREATE TABLE IF NOT EXISTS pop_police_bulletin (
  id INT AUTO_INCREMENT PRIMARY KEY,
  author_id VARCHAR(64) NOT NULL,
  author VARCHAR(100) NULL,
  title VARCHAR(80) NOT NULL,
  body VARCHAR(600) NULL,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS pop_police_warrants (
  id INT AUTO_INCREMENT PRIMARY KEY,
  identifier VARCHAR(64) NOT NULL,
  name VARCHAR(100) NULL,
  officer VARCHAR(100) NULL,
  reason VARCHAR(300) NOT NULL,
  active TINYINT(1) NOT NULL DEFAULT 1,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  INDEX (identifier), INDEX (active)
);

-- MDT v2 : dispatch
CREATE TABLE IF NOT EXISTS pop_police_calls (
  id INT AUTO_INCREMENT PRIMARY KEY,
  f10_id INT NULL,
  source ENUM('911','gunshot','backup','alert','agent') NOT NULL,
  code VARCHAR(12) NOT NULL,
  title VARCHAR(64) NULL,
  title_key VARCHAR(40) NULL,
  description VARCHAR(300) NULL,
  street VARCHAR(80) NULL,
  x FLOAT NOT NULL, y FLOAT NOT NULL, z FLOAT NOT NULL,
  level TINYINT NOT NULL DEFAULT 2,
  hits INT NOT NULL DEFAULT 1,
  caller_id VARCHAR(64) NULL,
  caller_name VARCHAR(100) NULL,
  status ENUM('new','taken','closed') NOT NULL DEFAULT 'new',
  takers TEXT NULL,
  closed_reason ENUM('handled','false_alarm','no_follow','transferred','expired','f10') NULL,
  closed_note VARCHAR(300) NULL,
  closed_by VARCHAR(100) NULL,
  closed_by_id VARCHAR(64) NULL,
  closed_at DATETIME NULL,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  INDEX (status, closed_at), INDEX (f10_id)
);

-- MDT v2 : rapports
CREATE TABLE IF NOT EXISTS pop_police_reports (
  id INT AUTO_INCREMENT PRIMARY KEY,
  type VARCHAR(20) NOT NULL,
  title VARCHAR(80) NOT NULL,
  body TEXT NULL,
  place VARCHAR(100) NULL,
  facts_at DATETIME NOT NULL,
  status ENUM('draft','published') NOT NULL DEFAULT 'draft',
  call_id INT NULL,
  author_id VARCHAR(64) NOT NULL,
  author VARCHAR(100) NULL,
  history LONGTEXT NULL,
  published_at DATETIME NULL,
  archived TINYINT(1) NOT NULL DEFAULT 0,
  archived_by VARCHAR(100) NULL,
  archived_at DATETIME NULL,
  archived_reason VARCHAR(200) NULL,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  INDEX (archived, status, facts_at), INDEX (author_id)
);

CREATE TABLE IF NOT EXISTS pop_police_report_links (
  id INT AUTO_INCREMENT PRIMARY KEY,
  report_id INT NOT NULL,
  kind ENUM('agent','civilian','suspect','evidence') NOT NULL,
  target VARCHAR(64) NOT NULL,
  label VARCHAR(100) NULL,
  INDEX (report_id), INDEX (kind, target)
);

-- MDT v2 : preuves et chaîne de garde (journal en écriture seule)
CREATE TABLE IF NOT EXISTS pop_police_evidence (
  id INT AUTO_INCREMENT PRIMARY KEY,
  type ENUM('photo','object','document','other') NOT NULL,
  title VARCHAR(80) NOT NULL,
  description VARCHAR(1000) NULL,
  images TEXT NULL,
  place VARCHAR(100) NULL,
  citizen_id VARCHAR(64) NULL,
  citizen_name VARCHAR(100) NULL,
  status ENUM('stored','released','destroyed') NOT NULL DEFAULT 'stored',
  holder_id VARCHAR(64) NOT NULL,
  holder VARCHAR(100) NULL,
  created_by_id VARCHAR(64) NOT NULL,
  created_by VARCHAR(100) NULL,
  archived TINYINT(1) NOT NULL DEFAULT 0,
  archived_by VARCHAR(100) NULL,
  archived_at DATETIME NULL,
  archived_reason VARCHAR(200) NULL,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  INDEX (archived, created_at), INDEX (citizen_id)
);

CREATE TABLE IF NOT EXISTS pop_police_evidence_log (
  id INT AUTO_INCREMENT PRIMARY KEY,
  evidence_id INT NOT NULL,
  action ENUM('created','linked','transferred','released','destroyed','archived') NOT NULL,
  actor_id VARCHAR(64) NULL,
  actor VARCHAR(100) NULL,
  detail VARCHAR(200) NULL,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  INDEX (evidence_id)
);
