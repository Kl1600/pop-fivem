fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'pop_license'
author 'KL'
description 'Driving school and licenses: theory test, practical exam, police checks (auto-école et permis)'

-- Seule dépendance obligatoire : oxmysql. Framework, inventaire, target et pop_logs sont détectés à l'exécution.
-- OneSync obligatoire : le serveur crée et surveille le véhicule d'examen.
dependency 'oxmysql'

shared_scripts { 'config.lua', 'shared/*.lua', 'locales/*.lua' }

client_scripts { 'bridge/client.lua', 'client/main.lua', 'client/theory.lua', 'client/exam.lua', 'client/card.lua' }

server_scripts { '@oxmysql/lib/MySQL.lua', 'bridge/server.lua', 'server/common.lua', 'server/database.lua',
                 'server/framework.lua', 'server/theory.lua', 'server/exam.lua', 'server/police.lua', 'server/exports.lua' }

ui_page 'web/index.html'

files { 'web/index.html', 'web/**' }

-- Fichiers laissés lisibles si la ressource est protégée par l'escrow Cfx.
escrow_ignore { 'config.lua', 'locales/*.lua', 'bridge/*.lua' }

version '1.0.0'
