-- ox_inventory : à copier dans ox_inventory/data/items.lua (copy into ox_inventory/data/items.lua)
-- Images : install/images/<nom>.webp vers ox_inventory/web/images/
return {
    ['checkbook'] = { label = 'Checkbook', weight = 500, stack = false, close = true, description = 'Write cheques' },
    ['checkbook_company'] = { label = 'Company checkbook', weight = 500, stack = false, close = true, description = 'Write cheques on the company account' },
    ['check'] = { label = 'Cheque', weight = 100, stack = false, close = true },
    ['creditcard'] = { label = 'Bank card', weight = 10, stack = false, close = true },
}
