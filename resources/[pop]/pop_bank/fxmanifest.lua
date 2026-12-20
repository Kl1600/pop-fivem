fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'pop_bank'
author 'KL'
description 'Bank: branches, ATMs, transfers, history, company account, cheques, bank card, safes'

-- Seule dépendance obligatoire : oxmysql. Framework, inventaire, target, pop_inventory,
-- pop_logs et systèmes de société sont détectés au démarrage (bridge/, GetResourceState).
dependency 'oxmysql'

shared_scripts {
    'config.lua',
    'shared/*.lua',
    'locales/*.lua',
}

client_scripts {
    'bridge/client.lua',
    'client/main.lua',
    'client/nui.lua',
    'client/cheques.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'bridge/server.lua',
    'server/common.lua',
    'server/database.lua',
    'server/accounts.lua',
    'server/company.lua',
    'server/items.lua',
    'server/bank.lua',
    'server/cheques.lua',
    'server/exports.lua',
}

ui_page 'web/index.html'

files {
    'web/index.html',
    'web/**',
}

escrow_ignore {
    'config.lua',
    'locales/*.lua',
    'bridge/*.lua',
}

version '2.0.0'
