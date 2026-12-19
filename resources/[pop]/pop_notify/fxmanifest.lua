fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'pop_notify'
author 'KL'
description 'POP notifications (export ShowNotify) and mission checklist'

-- Display-only resource, no framework: no bridge (the bridge of the other scripts calls it).

ui_page 'html/index.html'

files {
    'html/glass.css',
    'html/index.html',
    'html/style.css',
    'html/script.js',
}

shared_scripts {
    'config.lua',
    'shared/locale.lua',
    'locales/*.lua',
}

client_scripts {
    'client/main.lua',
}

exports {
    'ShowNotify',
}

escrow_ignore {
    'config.lua',
    'locales/*.lua',
}

version '1.0.0'
