-- pop_kilometrage : this table is also created automatically at start (créée automatiquement au démarrage).
CREATE TABLE IF NOT EXISTS vehicle_mileage (
    plate   VARCHAR(12) NOT NULL PRIMARY KEY,
    mileage FLOAT NOT NULL DEFAULT 0
);
