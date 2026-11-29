-- pop_vehiclepersistence : the table is also created automatically at startup.
-- (La table est aussi créée automatiquement au démarrage.)
CREATE TABLE IF NOT EXISTS persistent_vehicles (
    plate        VARCHAR(64)  NOT NULL,
    owner_id     VARCHAR(250),
    vehicle_data LONGTEXT,
    last_seen    BIGINT       NOT NULL DEFAULT 0,
    PRIMARY KEY (plate),
    INDEX idx_owner (owner_id)
);
