fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'pop_showcase'
author 'KL'
description 'Vitrine des interfaces POP : menu F1 (admins) qui affiche chaque NUI avec des données de démo'

shared_script 'config.lua'
client_script 'client/main.lua'
server_script 'server/main.lua'

ui_page 'web/index.html'

files {
    'web/index.html','web/prod/*.html',
    'web/*.css',
    'web/*.js',
    'web/thumbs/*.jpg',
    'web/fonts/*.woff2',
    'web/concepts/**/*.html',
    'web/concepts/**/*.css',
    'web/concepts/**/*.js',
}

version '1.0.0'
