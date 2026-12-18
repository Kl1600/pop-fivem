fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'pop_showcase'
author 'KL'
description 'Vitrine des interfaces POP : menu F6 (admins) qui affiche chaque NUI avec des données de démo'

shared_script 'config.lua'
client_script 'client/main.lua'
server_script 'server/main.lua'

ui_page 'web/index.html'

files {
    'web/index.html',
    'web/style.css',
    'web/fonts.css',
    'web/app.js',
    'web/demo.js',
    'web/thumbs/*.jpg',
    'web/fonts/*.woff2',
    'web/concepts/_shared/*.js',
    'web/concepts/_shared/*.css',
    'web/concepts/*/index.html',
    'web/concepts/*/style.css',
    'web/concepts/*/app.js',
}

version '1.0.0'
