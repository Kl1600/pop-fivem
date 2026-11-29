-- pop_territories : this table is also created automatically when the resource starts.
-- (Cette table est aussi créée automatiquement au démarrage de la ressource.)

CREATE TABLE IF NOT EXISTS `territory_shares` (
    `zone_id`    VARCHAR(32) NOT NULL,
    `crew_id`    INT NOT NULL,
    `share`      FLOAT DEFAULT 0,
    `updated_at` TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (`zone_id`, `crew_id`)
);
