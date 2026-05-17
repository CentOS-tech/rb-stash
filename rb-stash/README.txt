m23-containerstash (QBCore)
================================

Funktioner:
- NPC via qb-target som säljer ett stash-item.
- Itemet används för att placera ut prop: m23_1_prop_m31_metalcontainer_02a
- NUI (stilrent) för att skapa lösenord vid placering och ange lösenord vid öppning.
- qb-target på containern: Öppna stash + Plocka upp (kräver att stashet är tomt).
- Persistens via DB: containern spawns igen efter restart.
- Flytt utan schema-ändringar: när man plockar upp containern sätts z till Config.HiddenZ och den filtreras bort vid spawn.

Krav:
- qb-core, qb-inventory, qb-target, qb-menu, oxmysql

Install:
1) Importera sql/m23_containerstash.sql
2) Lägg till itemet i qb-core/shared/items.lua:
   ['m23_container_stash'] = { ... useable = true, unique = true ... }
3) ensure-resursen efter dina dependencies.

Notis:
Tom-check bygger på qb-inventorys tabell `inventories` (identifier, items).
Om din server använder en annan tabell för stashes behöver IsStashEmpty-queryn justeras.


Police breach kräver resursen 'progressbar' (qbcore-framework/progressbar).
