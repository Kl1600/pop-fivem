fx_version 'cerulean'
game 'gta5'
lua54 'yes'

author 'KL'
description 'POP Gestion'
version '1.0.0'

-- Refresh cache

-- Framework, inventaire et target détectés par bridge/ (ESX, QBCore, Qbox, standalone).
-- oxmysql (base de données) et ox_lib (zones, menu, propriétés véhicule) restent nécessaires.
dependencies {
  'oxmysql',
  'ox_lib',
}

shared_scripts {
    'config.lua',
    'shared/*.lua',
    'locales/*.lua',
}

client_scripts {
    '@ox_lib/init.lua',
    'bridge/client.lua',
    'client.lua'
}

server_scripts {
  'bridge/server.lua',
  'server.lua'
}

-- Keep the UI page as the invisible input bridge (it does not need to be visible).
ui_page 'html/input.html'

-- IMPORTANT: DUI pages MUST be listed here or FiveM will 404 them (black texture).
files {
    'html/glass.css',
  'html/*.html',
  'html/*.js',
  'html/kit/pop.css',
  'html/kit/pop.js',
  'html/*.png',
  'html/*.webp',
  'html/themes/*.css',
  'html/adder.jpg',
  'html/baller.jpg',
  'html/comet2.jpg',
  'html/elegy.jpg',
  'html/sentinel_gts.jpg',
  'html/t20.jpg',
  'html/zentorno.jpg',
  'html/pdm.png',
  'html/ambulance.jpg',
  'html/poldorado.jpg',
  'html/polbuffalostx.jpg',
  'html/polgauntlet.jpg',
  'html/entrepot.png',
  'html/b8f1f98587_sparrow.jpg',

}

-- Fichiers laissés lisibles si la ressource est protégée par l'escrow Cfx.
escrow_ignore {
    'config.lua',
    'locales/*.lua',
    'bridge/*.lua',
}
