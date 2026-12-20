-- Toutes les requêtes oxmysql de pop_phone, et la création des tables au démarrage (copie : install/sql.sql).
-- Aucune requête `SELECT *` ; chaque filtre a son index.

Phone = Phone or {}
Phone.DB = {}
local DB = Phone.DB

local TABLES = {
    [[CREATE TABLE IF NOT EXISTS pop_numbers (
  number      VARCHAR(16)  NOT NULL PRIMARY KEY,
  kind        ENUM('phone','tablet') NOT NULL,
  owner       VARCHAR(64)  NOT NULL,
  created_at  BIGINT       NOT NULL,
  UNIQUE KEY uq_owner (kind, owner)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],
    [[CREATE TABLE IF NOT EXISTS pop_phone_users (
  identifier  VARCHAR(64)  NOT NULL PRIMARY KEY,
  number      VARCHAR(16)  NOT NULL UNIQUE,
  settings    TEXT         NULL,
  blocked     TEXT         NULL,
  seen_calls  BIGINT       NOT NULL DEFAULT 0,
  created_at  BIGINT       NOT NULL,
  last_seen   BIGINT       NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],
    [[CREATE TABLE IF NOT EXISTS pop_phone_messages (
  id          BIGINT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
  from_number VARCHAR(20)  NOT NULL,
  to_number   VARCHAR(16)  NOT NULL,
  body        TEXT         NOT NULL,
  kind        ENUM('text','photo','location') NOT NULL DEFAULT 'text',
  ref         VARCHAR(64)  NULL,
  sent_at     BIGINT       NOT NULL,
  read_at     BIGINT       NULL,
  KEY idx_to_read (to_number, read_at),
  KEY idx_pair (from_number, to_number, id),
  KEY idx_sent (sent_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],
    [[CREATE TABLE IF NOT EXISTS pop_phone_calls (
  id          BIGINT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
  from_number VARCHAR(16)  NOT NULL,
  to_number   VARCHAR(16)  NOT NULL,
  started_at  BIGINT       NOT NULL,
  answered_at BIGINT       NULL,
  ended_at    BIGINT       NULL,
  status      ENUM('missed','answered','declined','busy') NOT NULL DEFAULT 'missed',
  KEY idx_from (from_number, id),
  KEY idx_to (to_number, status, started_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],
    [[CREATE TABLE IF NOT EXISTS pop_phone_contacts (
  id          BIGINT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
  identifier  VARCHAR(64)  NOT NULL,
  name        VARCHAR(60)  NOT NULL,
  number      VARCHAR(16)  NOT NULL DEFAULT '',
  note        VARCHAR(200) NOT NULL DEFAULT '',
  favorite    TINYINT(1)   NOT NULL DEFAULT 0,
  KEY idx_owner (identifier, name),
  KEY idx_owner_number (identifier, number)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],
    [[CREATE TABLE IF NOT EXISTS pop_phone_photos (
  id          BIGINT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
  identifier  VARCHAR(64)  NOT NULL,
  data        MEDIUMTEXT   NOT NULL,
  thumb       TEXT         NULL,
  taken_at    BIGINT       NOT NULL,
  favorite    TINYINT(1)   NOT NULL DEFAULT 0,
  KEY idx_owner (identifier, id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],
    [[CREATE TABLE IF NOT EXISTS pop_phone_transfers (
  id          BIGINT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
  from_number VARCHAR(16)  NOT NULL,
  to_number   VARCHAR(16)  NOT NULL,
  amount      INT UNSIGNED NOT NULL,
  at          BIGINT       NOT NULL,
  KEY idx_from (from_number, id),
  KEY idx_to (to_number, id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],
}

local NOT_VM = "(ref IS NULL OR ref <> 'vm')"

function DB.Install()
    for _, sql in ipairs(TABLES) do MySQL.query.await(sql) end
    -- Tablettes créées avant le lot « Réseau POP » : lecture seule de leur table, vérifiée une fois.
    DB.hasTablets = MySQL.scalar.await("SHOW TABLES LIKE 'pop_tablet_devices'") ~= nil
end

--- Nettoyage de rétention (démarrage seulement). Renvoie le nombre de lignes supprimées.
function DB.Purge(days, now)
    local cutoff = now - days * 86400
    local a = MySQL.update.await('DELETE FROM pop_phone_messages WHERE sent_at < ?', { cutoff }) or 0
    local b = MySQL.update.await('DELETE FROM pop_phone_calls WHERE started_at < ?', { cutoff }) or 0
    local c = MySQL.update.await('DELETE FROM pop_phone_transfers WHERE at < ?', { cutoff }) or 0
    return a + b + c
end

------------------------------------------------------------------------
-- Utilisateurs et annuaire
------------------------------------------------------------------------

function DB.GetUser(identifier)
    return MySQL.single.await('SELECT identifier, number, settings, blocked, seen_calls FROM pop_phone_users WHERE identifier = ?', { identifier })
end

--- true si le numéro est déjà pris par une tablette créée avant l'annuaire commun.
function DB.TabletHas(number)
    if not DB.hasTablets then return false end
    return MySQL.scalar.await('SELECT 1 FROM pop_tablet_devices WHERE phone = ? LIMIT 1', { number }) ~= nil
end

--- Réserve le numéro dans l'annuaire commun. true si la ligne a été insérée (numéro libre).
function DB.ClaimNumber(number, identifier, now)
    return (MySQL.update.await("INSERT IGNORE INTO pop_numbers (number, kind, owner, created_at) VALUES (?, 'phone', ?, ?)",
        { number, identifier, now }) or 0) > 0
end

--- Numéro de téléphone déjà attribué à ce personnage dans l'annuaire (reprise après une base partielle).
function DB.NumberOfOwner(identifier)
    return MySQL.scalar.await("SELECT number FROM pop_numbers WHERE kind = 'phone' AND owner = ?", { identifier })
end

function DB.CreateUser(identifier, number, settings, now)
    return (MySQL.update.await('INSERT IGNORE INTO pop_phone_users (identifier, number, settings, blocked, seen_calls, created_at, last_seen) VALUES (?, ?, ?, ?, 0, ?, ?)',
        { identifier, number, json.encode(settings), '[]', now, now }) or 0) > 0
end

function DB.TouchUser(identifier, now)
    MySQL.update('UPDATE pop_phone_users SET last_seen = ? WHERE identifier = ?', { now, identifier })
end

function DB.SetSettings(identifier, settings)
    MySQL.update.await('UPDATE pop_phone_users SET settings = ? WHERE identifier = ?', { json.encode(settings), identifier })
end

function DB.SetBlocked(identifier, blocked)
    MySQL.update.await('UPDATE pop_phone_users SET blocked = ? WHERE identifier = ?', { json.encode(blocked), identifier })
end

function DB.SetSeenCalls(identifier, at)
    MySQL.update('UPDATE pop_phone_users SET seen_calls = ? WHERE identifier = ?', { at, identifier })
end

--- Destinataire d'un numéro : { kind, identifier?, blocked? } ou nil (une requête).
function DB.Lookup(number)
    return MySQL.single.await([[SELECT n.kind, u.identifier, u.blocked FROM pop_numbers n
        LEFT JOIN pop_phone_users u ON u.number = n.number WHERE n.number = ?]], { number })
end

function DB.NumberExists(number)
    return MySQL.scalar.await('SELECT 1 FROM pop_numbers WHERE number = ? LIMIT 1', { number }) ~= nil
end

------------------------------------------------------------------------
-- Ouverture : non-lus, appels manqués, notifications récentes
------------------------------------------------------------------------

function DB.UnreadCount(number)
    return tonumber(MySQL.scalar.await('SELECT COUNT(*) FROM pop_phone_messages WHERE to_number = ? AND read_at IS NULL AND ' .. NOT_VM, { number })) or 0
end

function DB.MissedCount(number, since)
    return tonumber(MySQL.scalar.await("SELECT COUNT(*) FROM pop_phone_calls WHERE to_number = ? AND status = 'missed' AND started_at > ?", { number, since })) or 0
end

--- 5 derniers SMS non lus et 5 derniers appels manqués (avec le nom du contact s'il existe), une requête.
function DB.Recent(identifier, number, since)
    return MySQL.query.await([[
        (SELECT 'messages' AS app, m.from_number AS peer, m.kind, m.body, m.sent_at AS at,
            (SELECT c.name FROM pop_phone_contacts c WHERE c.identifier = ? AND c.number = m.from_number LIMIT 1) AS name
         FROM pop_phone_messages m WHERE m.to_number = ? AND m.read_at IS NULL AND (m.ref IS NULL OR m.ref <> 'vm')
         ORDER BY m.id DESC LIMIT 5)
        UNION ALL
        (SELECT 'telephone' AS app, k.from_number AS peer, 'call' AS kind, '' AS body, k.started_at AS at,
            (SELECT c.name FROM pop_phone_contacts c WHERE c.identifier = ? AND c.number = k.from_number LIMIT 1) AS name
         FROM pop_phone_calls k WHERE k.to_number = ? AND k.status = 'missed' AND k.started_at > ?
         ORDER BY k.id DESC LIMIT 5)]], { identifier, number, identifier, number, since }) or {}
end

------------------------------------------------------------------------
-- Messages
------------------------------------------------------------------------

--- Dernier message de chaque conversation (hors messages vocaux), avec le nombre de non-lus.
function DB.Threads(number)
    return MySQL.query.await([[SELECT m.id, m.from_number, m.to_number, m.kind, m.body, m.ref, m.sent_at, m.read_at,
        (SELECT COUNT(*) FROM pop_phone_messages u WHERE u.to_number = ? AND u.read_at IS NULL
            AND u.from_number = IF(m.from_number = ?, m.to_number, m.from_number) AND (u.ref IS NULL OR u.ref <> 'vm')) AS unread
        FROM pop_phone_messages m
        JOIN (SELECT MAX(id) AS id FROM pop_phone_messages WHERE (from_number = ? OR to_number = ?) AND ]] .. NOT_VM .. [[
              GROUP BY IF(from_number = ?, to_number, from_number)) l ON l.id = m.id
        ORDER BY m.id DESC LIMIT 100]], { number, number, number, number, number }) or {}
end

--- 30 messages d'une conversation avant `before` (du plus récent au plus ancien).
function DB.Thread(me, peer, before)
    return MySQL.query.await([[SELECT id, from_number, to_number, kind, body, ref, sent_at, read_at FROM pop_phone_messages
        WHERE ((from_number = ? AND to_number = ?) OR (from_number = ? AND to_number = ?)) AND id < ? AND ]] .. NOT_VM .. [[
        ORDER BY id DESC LIMIT 30]], { me, peer, peer, me, before }) or {}
end

function DB.InsertMessage(from, to, body, kind, ref, now)
    return MySQL.insert.await('INSERT INTO pop_phone_messages (from_number, to_number, body, kind, ref, sent_at) VALUES (?, ?, ?, ?, ?, ?)',
        { from, to, body, kind, ref, now })
end

function DB.MarkRead(me, peer, now)
    return MySQL.update.await('UPDATE pop_phone_messages SET read_at = ? WHERE to_number = ? AND from_number = ? AND read_at IS NULL AND ' .. NOT_VM,
        { now, me, peer }) or 0
end

--- Image d'un message photo, lue dans la galerie de l'expéditeur (une requête). nil si absente ou non autorisée.
function DB.MessagePhoto(id, me)
    return MySQL.scalar.await([[SELECT p.data FROM pop_phone_messages m
        JOIN pop_phone_users u ON u.number = m.from_number
        JOIN pop_phone_photos p ON p.id = CAST(m.ref AS UNSIGNED) AND p.identifier = u.identifier
        WHERE m.id = ? AND m.kind = 'photo' AND (m.from_number = ? OR m.to_number = ?)]], { id, me, me })
end

--- Nom du contact `number` dans le répertoire de `identifier`, ou nil.
function DB.ContactName(identifier, number)
    return MySQL.scalar.await('SELECT name FROM pop_phone_contacts WHERE identifier = ? AND number = ? LIMIT 1', { identifier, number })
end

function DB.Voicemails(number)
    return MySQL.query.await("SELECT id, from_number, body, sent_at FROM pop_phone_messages WHERE to_number = ? AND ref = 'vm' ORDER BY id DESC LIMIT 30",
        { number }) or {}
end

------------------------------------------------------------------------
-- Appels
------------------------------------------------------------------------

function DB.InsertCall(from, to, now)
    return MySQL.insert.await("INSERT INTO pop_phone_calls (from_number, to_number, started_at, status) VALUES (?, ?, ?, 'missed')", { from, to, now })
end

function DB.UpdateCall(id, status, answeredAt, endedAt)
    MySQL.update('UPDATE pop_phone_calls SET status = ?, answered_at = ?, ended_at = ? WHERE id = ?', { status, answeredAt, endedAt, id })
end

function DB.CallHistory(number)
    return MySQL.query.await([[SELECT id, from_number, to_number, started_at, answered_at, ended_at, status FROM pop_phone_calls
        WHERE from_number = ? OR to_number = ? ORDER BY id DESC LIMIT 50]], { number, number }) or {}
end

------------------------------------------------------------------------
-- Contacts
------------------------------------------------------------------------

function DB.Contacts(identifier)
    return MySQL.query.await('SELECT id, name, number, note, favorite FROM pop_phone_contacts WHERE identifier = ? ORDER BY name LIMIT 200',
        { identifier }) or {}
end

function DB.CountContacts(identifier)
    return tonumber(MySQL.scalar.await('SELECT COUNT(*) FROM pop_phone_contacts WHERE identifier = ?', { identifier })) or 0
end

function DB.InsertContact(identifier, c)
    return MySQL.insert.await('INSERT INTO pop_phone_contacts (identifier, name, number, note, favorite) VALUES (?, ?, ?, ?, ?)',
        { identifier, c.name, c.number, c.note, c.fav and 1 or 0 })
end

function DB.UpdateContact(identifier, id, c)
    return (MySQL.update.await('UPDATE pop_phone_contacts SET name = ?, number = ?, note = ?, favorite = ? WHERE id = ? AND identifier = ?',
        { c.name, c.number, c.note, c.fav and 1 or 0, id, identifier }) or 0) > 0
end

function DB.DeleteContact(identifier, id)
    return (MySQL.update.await('DELETE FROM pop_phone_contacts WHERE id = ? AND identifier = ?', { id, identifier }) or 0) > 0
end

function DB.ContactExists(identifier, id)
    return MySQL.scalar.await('SELECT 1 FROM pop_phone_contacts WHERE id = ? AND identifier = ?', { id, identifier }) ~= nil
end

------------------------------------------------------------------------
-- Photos
------------------------------------------------------------------------

function DB.CountPhotos(identifier)
    return tonumber(MySQL.scalar.await('SELECT COUNT(*) FROM pop_phone_photos WHERE identifier = ?', { identifier })) or 0
end

function DB.InsertPhoto(identifier, data, now)
    return MySQL.insert.await('INSERT INTO pop_phone_photos (identifier, data, taken_at) VALUES (?, ?, ?)', { identifier, data, now })
end

function DB.PhotoOwned(identifier, id)
    return MySQL.scalar.await('SELECT 1 FROM pop_phone_photos WHERE id = ? AND identifier = ?', { id, identifier }) ~= nil
end

--- Une page de vignettes (jamais la colonne `data`), et les compteurs sur la première page.
function DB.ListPhotos(identifier, favOnly, offset, withCounts)
    local where = favOnly and 'identifier = ? AND favorite = 1' or 'identifier = ?'
    local rows = MySQL.query.await('SELECT id, favorite, taken_at, thumb FROM pop_phone_photos WHERE ' .. where .. ' ORDER BY id DESC LIMIT 31 OFFSET ?',
        { identifier, offset }) or {}
    local counts
    if withCounts then
        local r = MySQL.single.await('SELECT COUNT(*) AS a, COALESCE(SUM(favorite), 0) AS f FROM pop_phone_photos WHERE identifier = ?', { identifier })
        counts = { all = tonumber(r and r.a) or 0, fav = tonumber(r and r.f) or 0 }
    end
    return rows, counts
end

function DB.GetPhoto(identifier, id)
    return MySQL.single.await('SELECT id, data, favorite, taken_at FROM pop_phone_photos WHERE id = ? AND identifier = ?', { id, identifier })
end

function DB.DeletePhoto(identifier, id)
    return (MySQL.update.await('DELETE FROM pop_phone_photos WHERE id = ? AND identifier = ?', { id, identifier }) or 0) > 0
end

--- Inverse (ou pose) le favori. Renvoie la nouvelle valeur, ou nil si la photo n'existe pas.
function DB.SetFavorite(identifier, id, on)
    local sql = on == nil and 'UPDATE pop_phone_photos SET favorite = 1 - favorite WHERE id = ? AND identifier = ?'
        or 'UPDATE pop_phone_photos SET favorite = ? WHERE id = ? AND identifier = ?'
    local args = on == nil and { id, identifier } or { on and 1 or 0, id, identifier }
    if (MySQL.update.await(sql, args) or 0) == 0 and not DB.PhotoOwned(identifier, id) then return nil end
    return tonumber(MySQL.scalar.await('SELECT favorite FROM pop_phone_photos WHERE id = ? AND identifier = ?', { id, identifier })) == 1
end

function DB.SetThumb(identifier, id, data)
    return (MySQL.update.await('UPDATE pop_phone_photos SET thumb = ? WHERE id = ? AND identifier = ?', { data, id, identifier }) or 0) > 0
end

------------------------------------------------------------------------
-- Virements (historique seulement : le solde reste au framework)
------------------------------------------------------------------------

function DB.InsertTransfer(from, to, amount, now)
    return MySQL.insert.await('INSERT INTO pop_phone_transfers (from_number, to_number, amount, at) VALUES (?, ?, ?, ?)', { from, to, amount, now })
end

function DB.Transfers(number)
    return MySQL.query.await([[SELECT id, from_number, to_number, amount, at FROM pop_phone_transfers
        WHERE from_number = ? OR to_number = ? ORDER BY id DESC LIMIT 20]], { number, number }) or {}
end
