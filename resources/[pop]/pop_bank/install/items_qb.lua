-- qb-core : à ajouter dans qb-core/shared/items.lua (add to qb-core/shared/items.lua)
-- Images : install/images/<nom>.webp vers qb-inventory/html/images/
return {
    ['checkbook'] = { name = 'checkbook', label = 'Checkbook', weight = 500, type = 'item', image = 'checkbook.webp', unique = true, useable = true, shouldClose = true, description = 'Write cheques' },
    ['checkbook_company'] = { name = 'checkbook_company', label = 'Company checkbook', weight = 500, type = 'item', image = 'checkbook.webp', unique = true, useable = true, shouldClose = true, description = 'Write cheques on the company account' },
    ['check'] = { name = 'check', label = 'Cheque', weight = 100, type = 'item', image = 'check.webp', unique = true, useable = false, shouldClose = true, description = '' },
    ['creditcard'] = { name = 'creditcard', label = 'Bank card', weight = 10, type = 'item', image = 'creditcard.webp', unique = true, useable = false, shouldClose = true, description = '' },
}
