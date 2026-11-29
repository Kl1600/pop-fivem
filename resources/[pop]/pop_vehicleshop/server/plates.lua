-- pop_vehicleshop : serveur, table Plates (génération et unicité des plaques).
-- Format Config.PlateFormat : # = chiffre, @ = lettre A-Z, autre caractère gardé tel quel (majuscules).

Plates = {}

local MAX_TRIES = 50
local LETTERS = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ'

local FORMAT = tostring(Config.PlateFormat or 'POP ####'):upper()
if #FORMAT > 8 then
    VS.Warn('Config.PlateFormat "%s" is longer than 8 characters, truncated', FORMAT)
    FORMAT = FORMAT:sub(1, 8)
end

local inProgress = {} -- [plaque normalisée] = true (achats en cours)

--- Majuscules, espaces retirés.
function Plates.Normalize(p)
    return (tostring(p or ''):upper():gsub('%s', ''))
end

-- Une plaque tirée au hasard selon le format.
local function randomPlate()
    return (FORMAT:gsub('[#@]', function(c)
        if c == '#' then return tostring(math.random(0, 9)) end
        local i = math.random(1, #LETTERS)
        return LETTERS:sub(i, i)
    end))
end

local function inWorld(norm)
    for _, veh in ipairs(GetAllVehicles()) do
        if DoesEntityExist(veh) and Plates.Normalize(GetVehicleNumberPlateText(veh)) == norm then
            return true
        end
    end
    return false
end

local function tracked(plate)
    if GetResourceState('pop_vehiclepersistence') ~= 'started' then return false end
    local ok, res = pcall(function() return exports.pop_vehiclepersistence:IsTracked(plate) end)
    return ok and res == true
end

-- Vrai si la plaque est déjà utilisée (monde, ventes, table du framework, persistance).
local function taken(plate, norm)
    if inWorld(norm) then return true end
    local ok, found = pcall(MySQL.scalar.await,
        'SELECT 1 FROM pop_vehicleshop_sales WHERE plate = ? OR plate = ? LIMIT 1', { plate, norm })
    -- NOTE: erreur SQL = plaque considérée comme prise (option la plus sûre).
    if not ok or found then return true end
    if Owned.PlateExists(plate, norm) then return true end
    return tracked(plate)
end

--- Vrai si la plaque n'est utilisée nulle part (ventes, table du framework, monde, persistance, achats en cours).
function Plates.IsFree(plate)
    local norm = Plates.Normalize(plate)
    if norm == '' or inProgress[norm] then return false end
    return not taken(plate, norm)
end

--- Plaque libre réservée en mémoire, ou nil après 50 essais.
--- La réservation est posée AVANT les requêtes SQL (deux achats simultanés ne tirent pas la même plaque).
function Plates.Generate()
    for _ = 1, MAX_TRIES do
        local plate = randomPlate()
        local norm = Plates.Normalize(plate)
        if norm ~= '' and not inProgress[norm] then
            inProgress[norm] = true
            if not taken(plate, norm) then return plate end
            inProgress[norm] = nil
        end
    end
    VS.Warn('no free plate found after %d tries (Config.PlateFormat too short?)', MAX_TRIES)
    return nil
end

--- Retire la réservation mémoire (fin d'achat, succès ou échec).
function Plates.Release(plate)
    if plate then inProgress[Plates.Normalize(plate)] = nil end
end
