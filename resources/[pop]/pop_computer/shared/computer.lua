-- Constantes partagées client / serveur / NUI (valeurs fixes, pas en config).
-- luacheck: globals Computer

Computer = Computer or {}

Computer.Version    = '1.0.0'
Computer.NativeApps = { 'files', 'editor', 'notes', 'browser', 'mail', 'management', 'calculator', 'settings' }
Computer.AdCategories = { 'vehicles', 'realestate', 'jobs', 'services', 'other' }
Computer.Limits = {
    title = 60, docBody = 20000, noteBody = 5000, docsMax = 100, notesMax = 100,
    mailSubject = 80, mailBody = 2000, mailCooldown = 10, -- secondes entre deux envois
    adTitle = 60, adBody = 500, adPriceMax = 99999999,
    appData = 4096, appResult = 16384, openData = 2048, eventData = 1024,
}
