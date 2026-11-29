fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'pop_speedometer'
author 'KL'
description 'Speedometer: speed, fuel and mileage'

-- Display-only script: no framework, no bridge. pop_kilometrage is optional (mileage line hidden without it).

shared_scripts {
    'config.lua',
    'shared/locale.lua',
    'locales/*.lua',
}

client_scripts {
    'client/main.lua',
}

ui_page 'ui/index.html'

files {
    'ui/index.html',
    'ui/assets/fuel.svg',
    'ui/script.js',
    'ui/style.css',
}

-- Files left readable if the resource is protected by the Cfx escrow.
escrow_ignore {
    'config.lua',
    'locales/*.lua',
}

version '1.0.0'
