# POP Notepad

**EN** · Notepad, printer and printed documents. Write a page and tear it off, print up to 5 copies (1 sheet of paper each), read any document you carry. Works with ESX, QBCore, Qbox and standalone, in 5 languages (fr, en, es, de, ar).

**FR** · Carnet, imprimante et documents. Écris une page et arrache-la, imprime jusqu'à 5 copies (1 feuille par copie), lis n'importe quel document que tu portes.

## Installation
1. Put `pop_notepad` in your resources and `ensure pop_notepad`.
2. Items (`notepad`, `printer`, `paper`, `print_document`) : already declared in pop_inventory. Other inventories: declare them and make them usable (the bridge registers them).
3. Set `Config.Locale` and the item names in `config.lua`.

## Server API
- `exports.pop_notepad:Use(source, itemName, itemData)` : opens the notepad / printer, or reads a document (`itemData.metadata`).
- Server event (local only) `pop_notepad:server:use` (source, itemName, itemData) : same, used by pop_inventory.

Document metadata: `{ title, text, author, date, kind }`. The server checks the item, text length, paper and cooldown.
