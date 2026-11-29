fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'pop_mechanic'
author 'KL'
description 'Mechanic job: diagnostic tablet, repairs, parts, invoices'

-- Aucune dépendance obligatoire : framework, inventaire et target sont détectés dans bridge/.
-- OneSync requis (natives serveur de santé du véhicule). Pas d'oxmysql : rien n'est stocké.

shared_scripts { 'config.lua', 'shared/*.lua', 'locales/*.lua' }

client_scripts {
    'bridge/client.lua',
    'client/main.lua',
    'client/gestures.lua',
    'client/nui.lua',
    'client/repair.lua',
    'client/vehicle.lua',
}

server_scripts {
    'bridge/server.lua',
    'server/common.lua',
    'server/duty.lua',
    'server/parts.lua',
    'server/diagnostic.lua',
    'server/repair.lua',
    'server/billing.lua',
}

ui_page 'web/index.html'

files {
    'web/index.html',
    'web/**',
}

-- Fichiers laissés lisibles si la ressource est protégée par l'escrow Cfx.
escrow_ignore {
    'config.lua',
    'locales/*.lua',
    'bridge/*.lua',
}

version '1.0.0'
