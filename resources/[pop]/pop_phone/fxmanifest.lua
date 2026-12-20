fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'pop_phone'
author 'KL'
description 'POP Phone : personal phone (calls, messages, contacts, camera, photos, bank, services)'

-- Interface construite dans ui/pop-os (pnpm build:phone), versionnée, jamais construite sur le serveur.
ui_page 'web/dist/index.html'

files {
    'web/dist/**',
    'web/wallpapers/*',
    'web/sounds/*',
}

shared_scripts {
    'config.lua',
    'shared/callback.lua',
    'shared/locale.lua',
    'shared/phone.lua',
    'locales/*.lua',
}

client_scripts {
    'bridge/client.lua',
    'client/anim.lua',
    'client/camera.lua',
    'client/alerts.lua',
    'client/nui.lua',
    'client/main.lua',
    'client/api.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'bridge/server.lua',
    'server/db.lua',
    'server/numbers.lua',
    'server/guard.lua',
    'server/settings.lua',
    'server/messages.lua',
    'server/calls.lua',
    'server/contacts.lua',
    'server/photos.lua',
    'server/bank.lua',
    'server/services.lua',
    'server/api.lua',
    'server/main.lua',
}

-- Seule dépendance obligatoire : oxmysql (les données sont stockées).
dependency 'oxmysql'

-- Fichiers laissés lisibles si la ressource est protégée par l'escrow Cfx.
escrow_ignore {
    'config.lua',
    'locales/*.lua',
    'bridge/*.lua',
}

version '1.0.0'
