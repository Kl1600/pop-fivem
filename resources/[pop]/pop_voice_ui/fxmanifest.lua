fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'pop_voice_ui'
author 'KL'
description 'On-screen voice activity bar (microphone), 5 languages, any server'

-- Display-only script without framework: no bridge (no notification, money or job).
-- (Script d'affichage sans framework : pas de bridge.)

ui_page 'ui/index.html'

files {
    'ui/index.html',
    'ui/style.css',
    'ui/script.js'
}

shared_scripts {
    'config.lua',
    'shared/locale.lua',
    'locales/*.lua'
}

client_scripts {
    'client/main.lua'
}

escrow_ignore {
    'config.lua',
    'locales/*.lua'
}

version '1.0.0'
