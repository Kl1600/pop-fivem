-- Base de données : création des tables, purge au démarrage, toutes les requêtes oxmysql.
-- Requêtes toujours paramétrées (?), jamais de valeur concaténée dans le SQL.
-- luacheck: globals Computer

local DB = {}
Computer.DB = DB

local RES = GetCurrentResourceName()

-- Exécute une requête oxmysql (kind = query | single | scalar | insert | update) dans un pcall.
-- Renvoie le résultat, ou nil en cas d'erreur SQL (journalisée).
local function run(kind, sql, params)
    local ok, res = pcall(MySQL[kind].await, sql, params or {})
    if not ok then
        print(('[%s] SQL error: %s'):format(RES, tostring(res)))
        return nil
    end
    return res
end

local SCHEMA = {
    [[CREATE TABLE IF NOT EXISTS `pop_computer_profiles` (
  `owner`      VARCHAR(64)  NOT NULL,
  `address`    VARCHAR(64)  NOT NULL,
  `name`       VARCHAR(64)  NOT NULL,
  `wallpaper`  VARCHAR(32)  NOT NULL DEFAULT '',
  `created_at` INT UNSIGNED NOT NULL,
  PRIMARY KEY (`owner`),
  UNIQUE KEY `uq_address` (`address`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]],
    [[CREATE TABLE IF NOT EXISTS `pop_computer_documents` (
  `id`         INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `owner`      VARCHAR(64)  NOT NULL,
  `kind`       ENUM('doc','note') NOT NULL DEFAULT 'doc',
  `title`      VARCHAR(60)  NOT NULL,
  `body`       MEDIUMTEXT   NOT NULL,
  `pinned`     TINYINT(1)   NOT NULL DEFAULT 0,
  `created_at` INT UNSIGNED NOT NULL,
  `updated_at` INT UNSIGNED NOT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_owner_kind` (`owner`, `kind`, `updated_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]],
    [[CREATE TABLE IF NOT EXISTS `pop_computer_mails` (
  `id`                INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `sender`            VARCHAR(64)  NOT NULL,
  `sender_label`      VARCHAR(40)  NULL,
  `recipient`         VARCHAR(64)  NOT NULL,
  `subject`           VARCHAR(80)  NOT NULL,
  `body`              TEXT         NOT NULL,
  `sent_at`           INT UNSIGNED NOT NULL,
  `read_at`           INT UNSIGNED NULL,
  `sender_deleted`    TINYINT(1)   NOT NULL DEFAULT 0,
  `recipient_deleted` TINYINT(1)   NOT NULL DEFAULT 0,
  PRIMARY KEY (`id`),
  KEY `idx_inbox` (`recipient`, `recipient_deleted`, `id`),
  KEY `idx_sent`  (`sender`, `sender_deleted`, `id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]],
    [[CREATE TABLE IF NOT EXISTS `pop_computer_ads` (
  `id`         INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `owner`      VARCHAR(64)  NOT NULL,
  `author`     VARCHAR(64)  NOT NULL,
  `category`   VARCHAR(16)  NOT NULL,
  `title`      VARCHAR(60)  NOT NULL,
  `body`       VARCHAR(500) NOT NULL,
  `price`      INT UNSIGNED NULL,
  `created_at` INT UNSIGNED NOT NULL,
  `expires_at` INT UNSIGNED NOT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_expires` (`expires_at`),
  KEY `idx_owner` (`owner`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]],
    [[CREATE TABLE IF NOT EXISTS `pop_computer_placed` (
  `id`         INT UNSIGNED  NOT NULL AUTO_INCREMENT,
  `owner`      VARCHAR(64)   NOT NULL,
  `x`          DECIMAL(10,3) NOT NULL,
  `y`          DECIMAL(10,3) NOT NULL,
  `z`          DECIMAL(10,3) NOT NULL,
  `h`          DECIMAL(6,2)  NOT NULL,
  `created_at` INT UNSIGNED  NOT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_owner` (`owner`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]],
}

--- Crée les tables et purge les données périmées. Renvoie true si tout est prêt.
function DB.Init()
    for _, sql in ipairs(SCHEMA) do
        if run('query', sql) == nil then return false end
    end
    local now = os.time()
    local mailLimit = now - math.max(1, tonumber(Config.Mail.RetentionDays) or 30) * 86400
    local mails = run('update', 'DELETE FROM `pop_computer_mails` WHERE `sent_at` < ?', { mailLimit }) or 0
    local ads = run('update', 'DELETE FROM `pop_computer_ads` WHERE `expires_at` <= ?', { now }) or 0
    Computer.Log('purge: %d mail(s), %d ad(s)', mails, ads)
    return true
end

------------------------------------------------------------------------
-- Profils
------------------------------------------------------------------------

function DB.GetProfile(owner)
    return run('single', 'SELECT `owner`, `address`, `name`, `wallpaper` FROM `pop_computer_profiles` WHERE `owner` = ?', { owner })
end

--- Profil par adresse (owner inclus, jamais envoyé au client).
function DB.GetProfileByAddress(address)
    return run('single', 'SELECT `owner`, `address`, `name` FROM `pop_computer_profiles` WHERE `address` = ?', { address })
end

function DB.AddressExists(address)
    return run('scalar', 'SELECT 1 FROM `pop_computer_profiles` WHERE `address` = ? LIMIT 1', { address }) ~= nil
end

--- Insère un profil ; renvoie true si inséré (false si l'adresse ou l'owner existe déjà).
function DB.InsertProfile(owner, address, name, wallpaper)
    local n = run('update', 'INSERT IGNORE INTO `pop_computer_profiles` (`owner`, `address`, `name`, `wallpaper`, `created_at`) VALUES (?, ?, ?, ?, ?)',
        { owner, address, name, wallpaper, os.time() })
    return (n or 0) > 0
end

function DB.SetProfileName(owner, name)
    return run('update', 'UPDATE `pop_computer_profiles` SET `name` = ? WHERE `owner` = ?', { name, owner })
end

function DB.SetWallpaper(owner, wallpaper)
    return run('update', 'UPDATE `pop_computer_profiles` SET `wallpaper` = ? WHERE `owner` = ?', { wallpaper, owner }) ~= nil
end

--- Adresses commençant par `prefix` (déjà échappé pour LIKE avec '!'), sauf `exclude`.
function DB.SearchAddresses(prefix, exclude, limit)
    return run('query', "SELECT `address` FROM `pop_computer_profiles` WHERE `address` LIKE ? ESCAPE '!' AND `address` <> ? ORDER BY `address` LIMIT ?",
        { prefix .. '%', exclude, limit }) or {}
end

------------------------------------------------------------------------
-- Documents et notes
------------------------------------------------------------------------

--- Liste triée : épinglées puis updated_at desc. pattern = motif LIKE échappé ('!') ou nil.
function DB.ListDocs(owner, kind, pattern, limit)
    if pattern then
        return run('query', [[SELECT `id`, `title`, `pinned`, `updated_at`, LEFT(`body`, 80) AS `preview`
            FROM `pop_computer_documents`
            WHERE `owner` = ? AND `kind` = ? AND (`title` LIKE ? ESCAPE '!' OR `body` LIKE ? ESCAPE '!')
            ORDER BY `pinned` DESC, `updated_at` DESC, `id` DESC LIMIT ?]], { owner, kind, pattern, pattern, limit })
    end
    return run('query', [[SELECT `id`, `title`, `pinned`, `updated_at`, LEFT(`body`, 80) AS `preview`
        FROM `pop_computer_documents`
        WHERE `owner` = ? AND `kind` = ?
        ORDER BY `pinned` DESC, `updated_at` DESC, `id` DESC LIMIT ?]], { owner, kind, limit })
end

function DB.GetDoc(owner, id)
    return run('single', 'SELECT `id`, `kind`, `title`, `body`, `pinned`, `updated_at` FROM `pop_computer_documents` WHERE `id` = ? AND `owner` = ?', { id, owner })
end

function DB.CountDocs(owner, kind)
    return tonumber(run('scalar', 'SELECT COUNT(*) FROM `pop_computer_documents` WHERE `owner` = ? AND `kind` = ?', { owner, kind })) or 0
end

function DB.InsertDoc(owner, kind, title, body, pinned, now)
    return run('insert', 'INSERT INTO `pop_computer_documents` (`owner`, `kind`, `title`, `body`, `pinned`, `created_at`, `updated_at`) VALUES (?, ?, ?, ?, ?, ?, ?)',
        { owner, kind, title, body, pinned and 1 or 0, now, now })
end

--- Met à jour un document du propriétaire. pinned = nil : inchangé. Renvoie le nombre de lignes trouvées.
function DB.UpdateDoc(owner, id, kind, title, body, pinned, now)
    if pinned == nil then
        return run('update', 'UPDATE `pop_computer_documents` SET `title` = ?, `body` = ?, `updated_at` = ? WHERE `id` = ? AND `owner` = ? AND `kind` = ?',
            { title, body, now, id, owner, kind }) or 0
    end
    return run('update', 'UPDATE `pop_computer_documents` SET `title` = ?, `body` = ?, `pinned` = ?, `updated_at` = ? WHERE `id` = ? AND `owner` = ? AND `kind` = ?',
        { title, body, pinned and 1 or 0, now, id, owner, kind }) or 0
end

function DB.DeleteDoc(owner, id)
    return run('update', 'DELETE FROM `pop_computer_documents` WHERE `id` = ? AND `owner` = ?', { id, owner }) or 0
end

------------------------------------------------------------------------
-- Mails (sender / recipient = adresses)
------------------------------------------------------------------------

function DB.ListInbox(address, before, limit)
    return run('query', [[SELECT `id`, `sender`, `sender_label`, `recipient`, `subject`, `sent_at`, `read_at`
        FROM `pop_computer_mails` WHERE `recipient` = ? AND `recipient_deleted` = 0 AND `id` < ?
        ORDER BY `id` DESC LIMIT ?]], { address, before, limit }) or {}
end

function DB.ListSent(address, before, limit)
    return run('query', [[SELECT `id`, `sender`, `sender_label`, `recipient`, `subject`, `sent_at`, `read_at`
        FROM `pop_computer_mails` WHERE `sender` = ? AND `sender_deleted` = 0 AND `id` < ?
        ORDER BY `id` DESC LIMIT ?]], { address, before, limit }) or {}
end

function DB.CountUnread(address)
    return tonumber(run('scalar', 'SELECT COUNT(*) FROM `pop_computer_mails` WHERE `recipient` = ? AND `recipient_deleted` = 0 AND `read_at` IS NULL', { address })) or 0
end

--- Mail visible par `address` (expéditeur ou destinataire, côté non supprimé).
function DB.GetMail(address, id)
    return run('single', [[SELECT `id`, `sender`, `sender_label`, `recipient`, `subject`, `body`, `sent_at`, `read_at`
        FROM `pop_computer_mails`
        WHERE `id` = ? AND ((`recipient` = ? AND `recipient_deleted` = 0) OR (`sender` = ? AND `sender_deleted` = 0))]],
        { id, address, address })
end

function DB.MarkRead(address, id, now)
    return run('update', 'UPDATE `pop_computer_mails` SET `read_at` = ? WHERE `id` = ? AND `recipient` = ? AND `read_at` IS NULL', { now, id, address })
end

--- senderDeleted = true pour les mails système (aucune boîte d'envoi).
function DB.InsertMail(sender, label, recipient, subject, body, now, senderDeleted)
    return run('insert', [[INSERT INTO `pop_computer_mails`
        (`sender`, `sender_label`, `recipient`, `subject`, `body`, `sent_at`, `sender_deleted`)
        VALUES (?, ?, ?, ?, ?, ?, ?)]], { sender, label, recipient, subject, body, now, senderDeleted and 1 or 0 })
end

--- Supprime le mail du côté de `address` ; DELETE si supprimé des deux côtés. Renvoie true si trouvé.
function DB.DeleteMail(address, id)
    local a = run('update', 'UPDATE `pop_computer_mails` SET `recipient_deleted` = 1 WHERE `id` = ? AND `recipient` = ?', { id, address }) or 0
    local b = run('update', 'UPDATE `pop_computer_mails` SET `sender_deleted` = 1 WHERE `id` = ? AND `sender` = ?', { id, address }) or 0
    if a + b == 0 then return false end
    run('update', 'DELETE FROM `pop_computer_mails` WHERE `id` = ? AND `sender_deleted` = 1 AND `recipient_deleted` = 1', { id })
    return true
end

------------------------------------------------------------------------
-- Petites annonces
------------------------------------------------------------------------

function DB.ListAds(category, now, limit)
    if category then
        return run('query', [[SELECT `id`, `owner`, `author`, `category`, `title`, `body`, `price`, `created_at`, `expires_at`
            FROM `pop_computer_ads` WHERE `expires_at` > ? AND `category` = ? ORDER BY `id` DESC LIMIT ?]], { now, category, limit }) or {}
    end
    return run('query', [[SELECT `id`, `owner`, `author`, `category`, `title`, `body`, `price`, `created_at`, `expires_at`
        FROM `pop_computer_ads` WHERE `expires_at` > ? ORDER BY `id` DESC LIMIT ?]], { now, limit }) or {}
end

function DB.CountActiveAds(owner, now)
    return tonumber(run('scalar', 'SELECT COUNT(*) FROM `pop_computer_ads` WHERE `owner` = ? AND `expires_at` > ?', { owner, now })) or 0
end

function DB.InsertAd(owner, author, category, title, body, price, now, expires)
    return run('insert', [[INSERT INTO `pop_computer_ads` (`owner`, `author`, `category`, `title`, `body`, `price`, `created_at`, `expires_at`)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?)]], { owner, author, category, title, body, price, now, expires })
end

function DB.GetAdOwner(id)
    return run('scalar', 'SELECT `owner` FROM `pop_computer_ads` WHERE `id` = ?', { id })
end

function DB.DeleteAd(id)
    return run('update', 'DELETE FROM `pop_computer_ads` WHERE `id` = ?', { id }) or 0
end

------------------------------------------------------------------------
-- Ordinateurs posés
------------------------------------------------------------------------

function DB.LoadPlaced()
    return run('query', 'SELECT `id`, `owner`, `x`, `y`, `z`, `h` FROM `pop_computer_placed`')
end

function DB.CountPlaced(owner)
    return tonumber(run('scalar', 'SELECT COUNT(*) FROM `pop_computer_placed` WHERE `owner` = ?', { owner })) or 0
end

function DB.InsertPlaced(owner, x, y, z, h)
    return run('insert', 'INSERT INTO `pop_computer_placed` (`owner`, `x`, `y`, `z`, `h`, `created_at`) VALUES (?, ?, ?, ?, ?, ?)',
        { owner, x, y, z, h, os.time() })
end

function DB.DeletePlaced(id)
    return run('update', 'DELETE FROM `pop_computer_placed` WHERE `id` = ?', { id }) or 0
end

------------------------------------------------------------------------
-- Démarrage : tables, purge, chargement des ordinateurs posés (une seule fois).
------------------------------------------------------------------------

CreateThread(function()
    if not DB.Init() then
        print(('[%s] database init failed: computers stay disabled'):format(RES))
        return
    end
    local rows = DB.LoadPlaced()
    if rows == nil then
        print(('[%s] cannot load placed computers'):format(RES))
        return
    end
    for _, r in ipairs(rows) do
        local id = math.tointeger(tonumber(r.id))
        if id then
            Computer.Placed[id] = {
                id = id, owner = r.owner,
                x = tonumber(r.x) + 0.0, y = tonumber(r.y) + 0.0, z = tonumber(r.z) + 0.0, h = tonumber(r.h) + 0.0,
            }
        end
    end
    Computer.Ready = true
    Computer.Log('ready: %d placed computer(s)', #rows)
end)
