-- pop_impound, serveur : création de la table et chargement des plaques en fourrière.
-- Même schéma que install/sql.sql.

local Impound = Impound

local SCHEMA = [[
CREATE TABLE IF NOT EXISTS `pop_impound` (
  `id`           INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `plate`        VARCHAR(16)  NOT NULL,
  `owner_id`     VARCHAR(250) NOT NULL,
  `origin`       VARCHAR(16)  NOT NULL,
  `model`        BIGINT       NOT NULL,
  `props`        LONGTEXT     NULL,
  `reason`       VARCHAR(32)  NOT NULL,
  `officer`      VARCHAR(100) NULL,
  `officer_id`   VARCHAR(250) NULL,
  `impounded_at` BIGINT       NOT NULL,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uq_plate` (`plate`),
  KEY `idx_owner` (`owner_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
]]

CreateThread(function()
    while GetResourceState('oxmysql') ~= 'started' do Wait(500) end

    local ok, err = pcall(MySQL.query.await, SCHEMA, {})
    if not ok then
        print(('[%s] cannot create table pop_impound: %s'):format(GetCurrentResourceName(), tostring(err)))
        return
    end

    -- Bases créées avant la colonne officer_id (prime versée à la sortie).
    pcall(MySQL.query.await, 'ALTER TABLE `pop_impound` ADD COLUMN IF NOT EXISTS `officer_id` VARCHAR(250) NULL AFTER `officer`', {})

    local okRows, rows = pcall(MySQL.query.await, 'SELECT plate FROM pop_impound', {})
    local count = 0
    if okRows and type(rows) == 'table' then
        for _, row in ipairs(rows) do
            local plate = Impound.NormPlate(row.plate)
            if plate ~= '' then
                Impound.plates[plate] = true
                count = count + 1
            end
        end
    end
    Impound.ready = true
    Impound.Log('%d impounded plate(s) loaded, source=%s', count, Impound.Source())
end)
