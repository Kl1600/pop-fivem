fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'pop_computer'
author 'KL'
description 'POP OS desktop computer'

dependency 'oxmysql'

-- Prop 'computer' streamé (stream/computer.ydr + stream/computer.ytyp), aussi utilisé par pop_management.
data_file 'DLC_ITYP_REQUEST' 'stream/computer.ytyp'

shared_scripts { 'config.lua', 'shared/*.lua', 'locales/*.lua' }
client_scripts { 'bridge/client.lua', 'client/props.lua', 'client/main.lua', 'client/placement.lua', 'client/nui.lua' }
server_scripts {
    '@oxmysql/lib/MySQL.lua', 'bridge/server.lua',
    'server/common.lua', 'server/db.lua', 'server/main.lua',
    'server/docs.lua', 'server/mail.lua', 'server/web.lua', 'server/apps.lua',
}

ui_page 'web/index.html'
files { 'web/index.html', 'web/**' }

escrow_ignore { 'config.lua', 'locales/*.lua', 'bridge/*.lua' }

version '1.0.0'
