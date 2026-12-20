fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'pop_blips'
author 'KL'
description 'POP map blips: one style per category, map legend, no duplicates'

-- Aucune dépendance. Les scripts POP l'utilisent via Bridge.AddBlip s'il est lancé.

shared_scripts {
    'config.lua',
    'shared/locale.lua',
    'locales/*.lua',
}

client_scripts {
    'client/main.lua',
}

escrow_ignore {
    'config.lua',
    'locales/*.lua',
}

version '1.0.0'
