-- Deutsch
Locales['de'] = {
    -- Kit commun (ne pas supprimer)
    cancel             = 'Abbrechen',
    confirm            = 'Bestätigen',
    close              = 'Schließen',
    interact           = 'Interagieren',
    progress_cancelled = 'Aktion abgebrochen',
    no_permission      = 'Dazu hast du keine Berechtigung',
    wrong_job          = 'Du hast nicht den erforderlichen Job',
    too_far            = 'Du bist zu weit entfernt',
    not_enough_money   = 'Nicht genug Geld',
    missing_item       = 'Du brauchst: %s',
    inventory_full     = 'Dein Inventar ist voll',
    cooldown           = 'Bitte warte noch %s s',
    busy               = 'Du bist bereits beschäftigt',
    error              = 'Etwas ist schiefgelaufen',

    -- Textes propres au script :
    -- Verkaufsmodus
    selling_stopped      = 'Verkauf beendet.',
    selling_no_drug      = 'Du hast keine Drogen zum Verkaufen.',
    selling_started      = 'Verkauf aktiv: Finde die Kunden auf der Karte und geh zu ihnen.',
    selling_out_of_stock = 'Keine Drogen mehr: Verkaufsmodus aus.',
    selling_last_sold    = 'Letztes Tütchen verkauft: Verkauf beendet.',

    -- Deal
    customer_busy        = 'Dieser Kunde redet schon mit jemandem.',
    not_enough_drug      = 'Nicht genug %s (%d/%d).',
    deal_inventory_full  = 'Inventar voll, Deal abgebrochen.',
    deal_done_title      = 'Deal abgeschlossen',
    deal_done_message    = 'Verkauft: <b>%d %s</b> für <b>$%d</b>',
    bust_title           = 'FALLE!',
    bust_message         = 'Dieser Kunde war ein verdeckter Polizist...',
    bust_badge           = 'BUST',
    alert_title          = 'Meldung',
    alert_badge          = 'POLIZEI',
    alert_label          = 'Verdächtiger Drogendeal (%s)',
    unknown_place        = '?',

    -- Kunde (NPC)
    prompt_key           = 'ZIEHEN',
    prompt_default       = 'Ware',
    blip_default         = 'Kunde (Deal)',

    -- Admin-Befehle
    admin_ingame_only    = '[pop_dealing] nur im Spiel nutzbar',
    admin_spawned        = 'Kunde erstellt #%d: %s x%d (Richtwert $%d/St., max $%d/St.)',
    admin_list_line      = '[pop_dealing] #%d zone=%d droge=%s x%d max=$%d/St. reserviert=%s coords=%.1f,%.1f,%.1f',
    admin_list_empty     = '[pop_dealing] kein aktiver Kunde',
    admin_cleared        = 'Alle Kunden entfernt.',

    -- Angebotsmenü (NUI)
    ui_eyebrow           = 'Interessierter Kunde',
    ui_badge             = 'DEAL',
    ui_quantity          = 'Menge',
    ui_market            = 'Markt',
    ui_total             = 'Gesamt',
    ui_your_offer        = 'Dein Angebot',
    ui_per_unit          = ' / Stück',
    ui_market_price      = 'Marktpreis',
    ui_leave             = 'Gehen',
    ui_propose           = 'Anbieten',
    ui_drug_default      = 'Droge',
    ui_thinking          = 'Er überlegt...',
    ui_accepted          = 'Deal steht.',
    ui_too_high          = 'Zu teuer für ihn.',
    ui_walkaway          = 'Er ist abgehauen.',
}
