-- English (default and fallback)
Locales['en'] = {
    -- Kit commun (ne pas supprimer)
    cancel             = 'Cancel',
    confirm            = 'Confirm',
    close              = 'Close',
    interact           = 'Interact',
    progress_cancelled = 'Action cancelled',
    no_permission      = "You don't have permission",
    wrong_job          = "You don't have the required job",
    too_far            = 'You are too far away',
    not_enough_money   = 'Not enough money',
    missing_item       = 'You need: %s',
    inventory_full     = 'Your inventory is full',
    cooldown           = 'Please wait %ss',
    busy               = 'You are already busy',
    error              = 'Something went wrong',

    -- Textes propres au script :
    -- Selling mode
    selling_stopped      = 'Selling stopped.',
    selling_no_drug      = 'You have no drugs to sell.',
    selling_started      = 'Selling on: spot the customers on the map and go see them.',
    selling_out_of_stock = 'Out of drugs: selling mode off.',
    selling_last_sold    = 'Last bag sold: selling over.',

    -- Deal
    customer_busy        = 'This customer is already talking to someone.',
    not_enough_drug      = 'Not enough %s (%d/%d).',
    deal_inventory_full  = 'Inventory full, deal cancelled.',
    deal_done_title      = 'Deal done',
    deal_done_message    = 'Sold: <b>%d %s</b> for <b>$%d</b>',
    bust_title           = 'SETUP!',
    bust_message         = 'This customer was an undercover cop...',
    bust_badge           = 'BUST',
    alert_title          = 'Report',
    alert_badge          = 'POLICE',
    alert_label          = 'Suspicious drug deal (%s)',
    unknown_place        = '?',

    -- Customer (NPC)
    prompt_key           = 'DRAG',
    prompt_default       = 'Goods',
    blip_default         = 'Customer (deal)',

    -- Admin commands
    admin_ingame_only    = '[pop_dealing] use this in game',
    admin_spawned        = 'Customer spawned #%d: %s x%d (hint $%d/u, max $%d/u)',
    admin_list_line      = '[pop_dealing] #%d zone=%d drug=%s x%d max=$%d/u claimed=%s coords=%.1f,%.1f,%.1f',
    admin_list_empty     = '[pop_dealing] no active customer',
    admin_cleared        = 'All customers removed.',

    -- Offer menu (NUI)
    ui_eyebrow           = 'Interested customer',
    ui_badge             = 'DEAL',
    ui_quantity          = 'Quantity',
    ui_market            = 'Market',
    ui_total             = 'Total',
    ui_your_offer        = 'Your offer',
    ui_per_unit          = ' / unit',
    ui_market_price      = 'Market price',
    ui_leave             = 'Leave',
    ui_propose           = 'Offer',
    ui_drug_default      = 'Drug',
    ui_thinking          = "He's thinking...",
    ui_accepted          = 'Deal done.',
    ui_too_high          = 'Too expensive for him.',
    ui_walkaway          = 'He walked off.',
}
