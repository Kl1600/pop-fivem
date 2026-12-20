Config = {}

------------------------------------------------------------------------
-- Common POP settings (do not remove). (Réglages communs POP.)
------------------------------------------------------------------------
Config.Locale = 'fr'          -- 'fr' | 'en' | 'es' | 'de' | 'ar'
Config.Debug = false
Config.Framework = 'auto'     -- 'auto' | 'esx' | 'qbcore' | 'qbox' | 'standalone'
Config.Inventory = 'auto'     -- 'auto' | 'pop_inventory' | 'ox_inventory' | 'qb-inventory' | ...
Config.Target    = 'auto'     -- 'auto' | 'ox_target' | 'qb-target' | 'prompt' (E key)
Config.Notify    = 'auto'     -- pop_notify if running (s'il est lancé)
Config.AccentColor = '#ffffff'
Config.CashItem = 'cash'
Config.Keys = {
    Interact = { control = 38, label = 'E' },
    Cancel   = { control = 73, label = 'X' },
}
Config.CallbackRateLimit = 10

------------------------------------------------------------------------
-- pop_doorlock (doors + Doorbuilder). Texts: locales/*.lua
------------------------------------------------------------------------

-- Doorbuilder (admins) is opened from pop_admin ("Doors" tab) or by the event
-- pop_doorlock:builder:request. No command. (Ouvert depuis pop_admin, onglet « Portes ».)

-- ONE key item for every door; the opened group is stored in metadata.doorgroup.
-- Doorbuilder keys need an inventory with metadata (pop_inventory, ox_inventory, qb-inventory...).
-- (Un seul objet clé pour toutes les portes ; le groupe est dans la métadonnée doorgroup.)
Config.KeyItem = 'cle'

-- Admin rights (same logic as pop_admin): pop_admin if running, otherwise these lists,
-- otherwise the framework admin group or ACE pop.admin (bridge).
-- (Droits admin : pop_admin s'il tourne, sinon ces listes, sinon groupe admin du framework / ACE pop.admin.)
Config.AcePermissions = { 'group.admin' }               -- allowed ACEs (ACE autorisées)
Config.AdminIdentifiers = { }                           -- e.g. { 'license:xxxxx' } forced access

-- Builder mode keys (FiveM control indexes). (Touches du mode builder.)
Config.Builder = {
	SelectKey  = 38,									-- E    : select / unselect the aimed door
	ValidateKey = 191,									-- ENTER: confirm and open the key form
	CancelKey  = 73,									-- X    : cancel builder mode
	RayDistance = 12.0,									-- raycast range (meters)
	MarkerColor = { r = 235, g = 235, b = 235 },		-- aimed door marker
	SelectedColor = { r = 120, g = 200, b = 160 },		-- selected door marker
}

-- Static doors. Access priority: Key (metadata key, filled by the Doorbuilder) > Item (simple item) > Jobs.
-- Jobs: false = everyone | true = nobody | 'police' or { 'police', 'ambulance' }
-- (Portes statiques. Priorité d'accès : Key > Item > Jobs.)
Config.Doors = {
	--[[
	{
		Doors = {										-- Doors section | if you have more than one door to lock add it here
			{
				Model = 'v_ilev_ph_gendoor004',			-- Door model can be the model name or model hash = 'v_ilev_ph_gendoor004' or 1557126584
				Coords = vector3(449.6, -986.4, 30.6)	-- Door Coords | you can use the script pun_idgun to check door model and coords see https://github.com/Puntherline/pun_idgun
			}
		},
		Locked = true,									-- The door should be locked when script starts?
		Distance = 2,									-- Distance between player and doors to open them should be more than 0

		Jobs = 'police',

		-- Key  = 'grp_xxx'  -- (Doorbuilder) id stable du groupe : la porte exige l'item
		--                       'cle' avec meta.doorgroup == cette valeur. Rempli AUTOMATIQUEMENT
		--                       par le Doorbuilder, ne pas remplir à la main.
		-- Item = false        -- (legacy) item simple vérifié via getItemCount (sans métadonnée).
		-- Lockpick = true     -- (pop_lockpick) the door can be lockpicked with the lockpick item.
		--                       (la porte peut être crochetée avec pop_lockpick)

		--------------------------------
		-- Priorité d'accès : Key (clé à métadonnée) > Item (legacy) > Jobs
		-- Jobs : false = tout le monde | true = personne | 'police' ou { 'police', 'ambulance' }
		-- Les portes créées via le Doorbuilder utilisent toujours Key (un seul item 'cle').
		--------------------------------
	},
	]]--
    --[[
        Police
    ]]--
    -- Entrance

    -- Armory
    {
        Doors = {
            {
                Model = -73517283,
                Coords = vector3(734.7291, -1291.0088, 26.2889)
            }
        },
        Locked = true,
        Distance = 4,

        Jobs = false
    },

        {
        Doors = {
            {
                Model = -73517283,
                Coords = vector3(859.1122, -2367.1028, 32.8112)
            }
        },
        Locked = true,
        Distance = 4,

        Jobs = false -- Tout le monde peut l'utiliser avec le code
    },



    -- Nouveau Keypad Warehous
}
