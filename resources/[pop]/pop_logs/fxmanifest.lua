fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'pop_logs'
author 'KL'
description 'POP Discord logs: one export, webhooks per category (server convars), rate-limited queue'

-- Aucune dépendance : framework détecté par bridge/server.lua, webhooks lus dans les convars serveur.

shared_scripts {
    'config.lua',
    'shared/locale.lua',
    'locales/*.lua',
}

client_scripts {
    'client/death.lua',
}

server_scripts {
    'bridge/server.lua',
    'server/queue.lua',
    'server/api.lua',
    'server/auto.lua',
}

-- Fichiers laissés lisibles si la ressource est protégée par l'escrow Cfx.
escrow_ignore {
    'config.lua',
    'locales/*.lua',
    'bridge/*.lua',
}

version '1.0.0'
