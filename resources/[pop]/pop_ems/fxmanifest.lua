fx_version 'cerulean'
game 'gta5'
lua54 'yes'
name 'pop_ems'
author 'KL'
description 'POP EMS - ambulance job: duty, calls, care, transport, equipment, radio, pharmacy, morgue'
ui_page 'web/index.html'
files {
    'web/glass.css', 'web/index.html', 'web/style.css', 'web/script.js', 'web/kit/*.css', 'web/kit/*.js',
    'web/fonts/*.woff2' }
shared_scripts { 'config.lua', 'shared/*.lua', 'locales/*.lua' }
client_scripts {
    'bridge/client.lua', 'client/main.lua', 'client/injuries.lua', 'client/calls.lua',
    'client/care.lua', 'client/transport.lua', 'client/equipment.lua', 'client/medbag.lua',
    'client/bodybag.lua', 'client/radio.lua', 'client/pharmacy.lua',
}
server_scripts {
    'bridge/server.lua', 'server/common.lua', 'server/duty.lua', 'server/calls.lua',
    'server/care.lua', 'server/transport.lua', 'server/equipment.lua', 'server/medbag.lua',
    'server/bodybag.lua', 'server/radio.lua', 'server/pharmacy.lua',
}
escrow_ignore { 'config.lua', 'locales/*.lua', 'bridge/*.lua' }
version '2.0.0'
