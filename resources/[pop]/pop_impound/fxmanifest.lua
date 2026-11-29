fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'pop_impound'
author 'KL'
description 'Impound lot: on-the-spot impound, tow truck, counter and paper tickets (fourrière)'

-- Seule dépendance obligatoire : oxmysql. Framework, inventaire, target et pop_vehiclepersistence
-- sont détectés à l'exécution (bridge/ et GetResourceState).
dependency 'oxmysql'

shared_scripts { 'config.lua', 'shared/*.lua', 'locales/*.lua' }

client_scripts { 'bridge/client.lua', 'client/vehicle.lua', 'client/gesture.lua', 'client/menu.lua',
                 'client/tow.lua', 'client/job.lua', 'client/main.lua' }

server_scripts { '@oxmysql/lib/MySQL.lua', 'bridge/server.lua', 'server/common.lua', 'server/database.lua',
                 'server/sources.lua', 'server/impound.lua', 'server/release.lua' }

ui_page 'web/index.html'

files { 'web/index.html', 'web/**' }

-- Fichiers laissés lisibles si la ressource est protégée par l'escrow Cfx.
escrow_ignore { 'config.lua', 'locales/*.lua', 'bridge/*.lua' }

version '1.0.0'
