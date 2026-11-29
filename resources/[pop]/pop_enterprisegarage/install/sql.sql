-- pop_enterprisegarage : the table is also created automatically on start.
-- (La table est aussi créée automatiquement au démarrage.)
CREATE TABLE IF NOT EXISTS enterprise_garage_vehicles (
    id     INT AUTO_INCREMENT PRIMARY KEY,
    garage VARCHAR(64)  NOT NULL,
    job    VARCHAR(64)  NOT NULL,
    model  VARCHAR(64)  NOT NULL,
    label  VARCHAR(64),
    plate  VARCHAR(12)  NOT NULL UNIQUE,
    state  VARCHAR(12)  NOT NULL DEFAULT 'in',
    props  LONGTEXT,
    INDEX idx_garage (garage),
    INDEX idx_job (job)
);
