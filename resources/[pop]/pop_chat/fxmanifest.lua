fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'pop_chat'
author 'KL'
description 'Roleplay chat (/me) and staff chat (/staff), 5 languages, any framework'

shared_scripts {
    'config.lua',
    'shared/*.lua',
    'locales/*.lua',
}

client_scripts {
    'bridge/client.lua',
    'client/main.lua',
}

server_scripts {
    'bridge/server.lua',
    'server/main.lua',
}

-- FiveM chat theme ("chat" resource) in the POP style: glass cards, TT Firs Neue font.
file 'html/chat_theme.css'

chat_theme 'pop' {
    styleSheet = 'html/chat_theme.css',
    msgTemplates = {
        default = '<b>{0}</b><span>{1}</span>',
    },
}

escrow_ignore {
    'config.lua',
    'locales/*.lua',
    'bridge/*.lua',
}

version '1.0.0'
