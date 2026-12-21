fx_version 'cerulean'
games { 'gta5' }
lua54 'yes'

author 'KL'
name 'pop_admin'
version '2.0.0'
description 'Menu admin liste façon GTA (haut à gauche, clavier) : joueurs, items, jobs, véhicules, temps & météo, mode spec.'

ui_page 'html/index.html'

files {
    'html/i18n.js',
    'html/glass.css',
    'html/index.html',
    'html/style.css',
    'html/app.js',
    'html/roles.css',
    'html/big.css',
    'html/roles.js',
    'html/panels.css',
    'html/rtl.css',
    'html/panels.js',
    'html/p-dash.js',
    'html/p-reports.js',
    'html/p-sanctions.js',
    'html/p-teleports.js'
}

shared_scripts {
    'config.lua',
    'shared/locale.lua',
    'shared/callback.lua',
    'locales/*.lua'
}

client_scripts {
    'bridge/client.lua',
    'client/main.lua',
    'client/timeweather.lua',
    'client/players.lua',
    'client/characters.lua',
    'client/bridge.lua',
    'client/target.lua',
    'client/dashboard.lua',
    'client/reports.lua',
    'client/sanctions.lua',
    'client/teleports.lua',
    'client/vehspeed.lua'
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'bridge/server.lua',
    'server/fw.lua',
    'server/roles.lua',
    'server/discord.lua',
    'server/staff.lua',
    'server/sanctions.lua',
    'server/main.lua',
    'server/reports.lua',
    'server/teleports.lua',
    'server/dashboard.lua'
}

-- Seule dépendance obligatoire : oxmysql. Framework (ESX, qb-core, Qbox ou standalone), inventaire
-- et target sont détectés à l'exécution par bridge/.
dependency 'oxmysql'

-- Fichiers laissés lisibles si la ressource est protégée par l'escrow Cfx.
escrow_ignore { 'config.lua', 'locales/*.lua', 'bridge/*.lua' }
