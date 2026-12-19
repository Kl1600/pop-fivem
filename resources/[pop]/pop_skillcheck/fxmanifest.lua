fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'pop_skillcheck'
author 'KL'
version '1.0.0'
description 'POP Skillcheck: timing mini-game (lockpicking, car theft...) exported for other scripts'

-- Aucune dépendance obligatoire : framework, inventaire et target sont détectés dans bridge/.

shared_scripts {
    'config.lua',
    'shared/*.lua',
    'locales/*.lua',
}

client_scripts {
    'bridge/client.lua',
    'client/*.lua',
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
