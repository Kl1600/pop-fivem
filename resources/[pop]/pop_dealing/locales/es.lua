-- Español
Locales['es'] = {
    -- Kit commun (ne pas supprimer)
    cancel             = 'Cancelar',
    confirm            = 'Confirmar',
    close              = 'Cerrar',
    interact           = 'Interactuar',
    progress_cancelled = 'Acción cancelada',
    no_permission      = 'No tienes permiso',
    wrong_job          = 'No tienes el trabajo necesario',
    too_far            = 'Estás demasiado lejos',
    not_enough_money   = 'No tienes suficiente dinero',
    missing_item       = 'Necesitas: %s',
    inventory_full     = 'Tu inventario está lleno',
    cooldown           = 'Espera %s s',
    busy               = 'Ya estás ocupado',
    error              = 'Algo salió mal',

    -- Textes propres au script :
    -- Modo venta
    selling_stopped      = 'Venta detenida.',
    selling_no_drug      = 'No tienes droga para vender.',
    selling_started      = 'Venta activada: busca a los clientes en el mapa y ve a verlos.',
    selling_out_of_stock = 'Sin droga: modo venta desactivado.',
    selling_last_sold    = 'Última bolsa vendida: venta terminada.',

    -- Trato
    customer_busy        = 'Este cliente ya está hablando con alguien.',
    not_enough_drug      = 'No tienes suficiente %s (%d/%d).',
    deal_inventory_full  = 'Inventario lleno, trato cancelado.',
    deal_done_title      = 'Trato cerrado',
    deal_done_message    = 'Vendido: <b>%d %s</b> por <b>$%d</b>',
    bust_title           = '¡TRAMPA!',
    bust_message         = 'Este cliente era un policía encubierto...',
    bust_badge           = 'BUST',
    alert_title          = 'Aviso',
    alert_badge          = 'POLICÍA',
    alert_label          = 'Venta de droga sospechosa (%s)',
    unknown_place        = '?',

    -- Cliente (PNJ)
    prompt_key           = 'ARRASTRA',
    prompt_default       = 'Mercancía',
    blip_default         = 'Cliente (trato)',

    -- Comandos admin
    admin_ingame_only    = '[pop_dealing] úsalo en el juego',
    admin_spawned        = 'Cliente creado #%d: %s x%d (indicativo $%d/u, máx $%d/u)',
    admin_list_line      = '[pop_dealing] #%d zona=%d droga=%s x%d máx=$%d/u reservado=%s coords=%.1f,%.1f,%.1f',
    admin_list_empty     = '[pop_dealing] ningún cliente activo',
    admin_cleared        = 'Todos los clientes eliminados.',

    -- Menú de oferta (NUI)
    ui_eyebrow           = 'Cliente interesado',
    ui_badge             = 'TRATO',
    ui_quantity          = 'Cantidad',
    ui_market            = 'Mercado',
    ui_total             = 'Total',
    ui_your_offer        = 'Tu oferta',
    ui_per_unit          = ' / unidad',
    ui_market_price      = 'Precio de mercado',
    ui_leave             = 'Irse',
    ui_propose           = 'Ofrecer',
    ui_drug_default      = 'Droga',
    ui_thinking          = 'Se lo está pensando...',
    ui_accepted          = 'Trato hecho.',
    ui_too_high          = 'Demasiado caro para él.',
    ui_walkaway          = 'Se ha largado.',
}
