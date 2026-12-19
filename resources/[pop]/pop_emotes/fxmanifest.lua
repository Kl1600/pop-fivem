fx_version 'cerulean'
game 'gta5'

name 'pop_emotes'
author 'KL'
description 'Discreet animation menu (RPEmotes assets): emotes, dances, props, walk styles, shared emotes. 5 languages, any framework.'
lua54 'yes'

ui_page 'html/index.html'

files {
    'html/glass.css',
    'html/index.html',
    'html/css/style.css',
    'html/js/app.js',
}

-- Load order matters: the custom list extends the main list. (Ordre imposé.)
shared_scripts {
    'config.lua',
    'shared/callback.lua',
    'shared/locale.lua',
    'locales/*.lua',
    'shared/emotes.lua',
    'shared/emotes_custom.lua',
}

client_scripts {
    'bridge/client.lua',
    'client/emote.lua',
    'client/favorites.lua',
    'client/events.lua',
    'client/crouch.lua',
    'client/menu.lua',
    'client/radio_anim.lua',
}

server_scripts {
    'bridge/server.lua',
    'server/main.lua',
}

exports {
    'GetCurrentEmoteName',
    'CopyEmoteFromPlayer',
}

escrow_ignore {
    'config.lua',
    'locales/*.lua',
    'bridge/*.lua',
}

-- Props : .ytyp de stream/[Props]/ (référencés par leur nom de fichier, comme RPEmotes)
data_file 'DLC_ITYP_REQUEST' 'brum_heart.ytyp'
data_file 'DLC_ITYP_REQUEST' 'brummie_props.ytyp'
data_file 'DLC_ITYP_REQUEST' 'bzzz_food_dessert_a.ytyp'
data_file 'DLC_ITYP_REQUEST' 'bzzz_food_icecream_pack.ytyp'
data_file 'DLC_ITYP_REQUEST' 'bzzz_food_xmas22.ytyp'
data_file 'DLC_ITYP_REQUEST' 'bzzz_foodpack.ytyp'
data_file 'DLC_ITYP_REQUEST' 'bzzz_prop_cake_baby_001.ytyp'
data_file 'DLC_ITYP_REQUEST' 'bzzz_prop_cake_birthday_001.ytyp'
data_file 'DLC_ITYP_REQUEST' 'bzzz_prop_cake_casino001.ytyp'
data_file 'DLC_ITYP_REQUEST' 'bzzz_prop_cake_love_001.ytyp'
data_file 'DLC_ITYP_REQUEST' 'bzzz_prop_give_gift.ytyp'
data_file 'DLC_ITYP_REQUEST' 'bzzz_prop_torch_fire001.ytyp'
data_file 'DLC_ITYP_REQUEST' 'bzzz_props.ytyp'
data_file 'DLC_ITYP_REQUEST' 'apple_1.ytyp'
data_file 'DLC_ITYP_REQUEST' 'ems_props.ytyp'
data_file 'DLC_ITYP_REQUEST' 'kaykaymods_props.ytyp'
data_file 'DLC_ITYP_REQUEST' 'knjgh_pizzas.ytyp'
data_file 'DLC_ITYP_REQUEST' 'natty_props_lollipops.ytyp'
data_file 'DLC_ITYP_REQUEST' 'pata_christmasfood.ytyp'
data_file 'DLC_ITYP_REQUEST' 'pata_props.ytyp'
data_file 'DLC_ITYP_REQUEST' 'taymckenzienz_rpemotes.ytyp'
data_file 'DLC_ITYP_REQUEST' 'ultra_ringcase.ytyp'
data_file 'DLC_ITYP_REQUEST' 'badge1.ytyp'
data_file 'DLC_ITYP_REQUEST' 'copbadge.ytyp'

version '1.0.0'
