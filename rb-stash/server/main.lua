local QBCore = exports['qb-core']:GetCoreObject()

local ITEM_NAME = (Config and Config.ItemName) or 'stash'
local Stashes = {} -- [id] = stashData

local function dbg(msg)
    if Config.Debug then
        print(('[m23-stash][server] %s'):format(msg))
    end
end

local function Notify(src, msg, typ)
    TriggerClientEvent('QBCore:Notify', src, msg, typ or 'primary')
end

-- ========= inventory wrappers (compat) =========
local function CreateStashInventory(stashName)
    local ok = pcall(function()
        exports['qb-inventory']:CreateInventory(stashName, {
            label = Config.Stash.label,
            maxweight = Config.Stash.maxweight,
            slots = Config.Stash.slots
        })
    end)
    return ok
end

local function OpenStashInventory(src, stashName)
    local data = {
        label = Config.Stash.label,
        maxweight = Config.Stash.maxweight,
        slots = Config.Stash.slots
    }

    local ok = pcall(function()
        exports['qb-inventory']:OpenInventory(src, stashName, data)
    end)
    if ok then return true end

    -- fallback events (qb-inventory variations)
    TriggerClientEvent('inventory:client:SetCurrentStash', src, stashName)
    TriggerEvent('inventory:server:OpenInventory', src, 'stash', stashName, data)
    return true
end

-- ========= item sanity =========
local function WarnIfItemNotUseable()
    local it = QBCore.Shared and QBCore.Shared.Items and QBCore.Shared.Items[ITEM_NAME] or nil
    if not it then
        print(('[m23-stash] WARNING: Item "%s" finns inte i qb-core/shared/items.lua.'):format(ITEM_NAME))
        return
    end
    -- olika qbcore versions: useable / usable
    local useable = it.useable
    if useable == nil then useable = it.usable end
    if useable == false then
        print(('[m23-stash] WARNING: Item "%s" är inte useable. Sätt useable=true i qb-core/shared/items.lua.'):format(ITEM_NAME))
    end
end

-- ========= stash empty check (detect table) =========
local EmptyCheckMode = 'inventories' -- or 'stashitems' or 'none'

local function DetectEmptyCheckMode()
    local rows = MySQL.query.await([[
        SELECT table_name
        FROM information_schema.tables
        WHERE table_schema = DATABASE()
          AND table_name IN ('inventories','stashitems')
    ]], {})
    local found = {}
    for _, r in ipairs(rows or {}) do
        found[r.table_name] = true
    end

    if found['inventories'] then
        EmptyCheckMode = 'inventories'
    elseif found['stashitems'] then
        EmptyCheckMode = 'stashitems'
    else
        EmptyCheckMode = 'none'
        print('[m23-stash] WARNING: Kunde inte hitta inventories eller stashitems tabell för tom-check. Pickup kräver tomt stash kan bli osäker.')
    end
end

local function IsStashEmpty(stashName)
    if EmptyCheckMode == 'none' then
        return false -- safer: block pickup if we can't verify
    end

    if EmptyCheckMode == 'inventories' then
        local itemsJson = MySQL.scalar.await('SELECT items FROM inventories WHERE identifier = ?', { stashName })
        if not itemsJson or itemsJson == '' then return true end
        local ok, items = pcall(json.decode, itemsJson)
        if not ok or type(items) ~= 'table' then return true end
        for _, v in pairs(items) do
            if v and v.name and (v.amount or 0) > 0 then
                return false
            end
        end
        return true
    end

    -- stashitems legacy
    local rows = MySQL.query.await('SELECT amount FROM stashitems WHERE stash = ?', { stashName })
    if not rows or #rows == 0 then return true end
    for _, r in ipairs(rows) do
        if (r.amount or 0) > 0 then
            return false
        end
    end
    return true
end

-- ========= in-memory load =========
local function LoadAllStashes()
    local rows = MySQL.query.await('SELECT * FROM m23_container_stashes', {})
    Stashes = {}
    for _, r in ipairs(rows or {}) do
        Stashes[r.id] = {
            id = r.id,
            stash = r.stash,
            owner = r.owner_personnummer,
            model = r.model,
            coords = { x = r.x, y = r.y, z = r.z },
            heading = r.heading
        }
        CreateStashInventory(r.stash)
    end
    dbg(('Loaded %s stashes'):format(tostring(rows and #rows or 0)))
end

-- ========= helpers =========
local function GenerateStashName(ownerPn)
    -- unique but readable
    return ('m23_%s_%s'):format(tostring(ownerPn), tostring(math.random(100000, 999999)))
end

local function IsPoliceJob(Player)
    if not Config.Breach or not Config.Breach.Enabled then return false end
    local job = Player and Player.PlayerData and Player.PlayerData.job and Player.PlayerData.job.name or nil
    if not job then return false end
    for _, j in ipairs(Config.Breach.Jobs or { 'police' }) do
        if job == j then return true end
    end
    return false
end

local function HasAnyItem(Player, names)
    if not names or #names == 0 then return true end
    for _, name in ipairs(names) do
        local item = Player.Functions.GetItemByName(name)
        if item and (item.amount or 0) > 0 then
            return true
        end
    end
    return false
end

-- ========= start =========
AddEventHandler('onResourceStart', function(res)
    if res ~= GetCurrentResourceName() then return end
    ITEM_NAME = (Config and Config.ItemName) or ITEM_NAME
    print(('[m23-stash] start. ITEM_NAME=%s'):format(ITEM_NAME))
    WarnIfItemNotUseable()
    DetectEmptyCheckMode()
    CreateThread(function()
        Wait(500)
        LoadAllStashes()
    end)
end)

-- ========= callbacks =========
QBCore.Functions.CreateCallback('m23-stash:server:getStashes', function(_, cb)
    local list = {}
    local zmin = Config.SpawnZMin or -200.0
    for _, v in pairs(Stashes) do
        if v.coords and v.coords.z and v.coords.z > zmin then
            list[#list + 1] = v
        end
    end
    cb(list)
end)

QBCore.Functions.CreateCallback('m23-stash:server:canBreach', function(source, cb, stashId)
    local Player = QBCore.Functions.GetPlayer(source)
    if not Player then return cb(false, 'Ingen spelare.') end

    stashId = tonumber(stashId)
    if not stashId or not Stashes[stashId] then
        return cb(false, 'Stash hittades inte.')
    end

    if not IsPoliceJob(Player) then
        return cb(false, 'Du har inte behörighet.')
    end

    local req = (Config.Breach and Config.Breach.RequiredItems) or {}
    if not HasAnyItem(Player, req) then
        return cb(false, 'Du saknar verktyg.')
    end

    cb(true)
end)

-- ========= buy =========
RegisterNetEvent('m23-stash:server:buy', function()
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return end

    local ok = Player.Functions.RemoveMoney(Config.MoneyType, Config.Price, 'm23-containerstash-buy')
    if not ok then
        return Notify(src, 'Du har inte tillräckligt med pengar.', 'error')
    end

    local added = Player.Functions.AddItem(ITEM_NAME, 1, false, {}, 'm23-containerstash-buy')
    if not added then
        Player.Functions.AddMoney(Config.MoneyType, Config.Price, 'm23-containerstash-refund')
        return Notify(src, 'Du har inte plats i inventory.', 'error')
    end

    Notify(src, ('Du köpte en %s.'):format(ITEM_NAME), 'success')
end)

-- ========= use item (placement start) =========
QBCore.Functions.CreateUseableItem(ITEM_NAME, function(source, item)
    local slot = item and item.slot or nil
    local stashId = item and item.info and item.info.stashId or nil
    TriggerClientEvent('m23-stash:client:startPlacement', source, slot, stashId)
end)

-- ========= place NEW =========
RegisterNetEvent('m23-stash:server:place', function(coords, heading, password, slot)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return end

    slot = tonumber(slot)

    if type(password) ~= 'string' or #password < 4 then
        return Notify(src, 'Lösenordet måste vara minst 4 tecken.', 'error')
    end

    if type(coords) ~= 'table' or coords.x == nil or coords.y == nil or coords.z == nil then
        return Notify(src, 'Ogiltig placering.', 'error')
    end

    local invItem = slot and exports['qb-inventory']:GetItemBySlot(src, slot) or nil
    if not invItem then
        invItem = Player.Functions.GetItemByName(ITEM_NAME)
        slot = invItem and invItem.slot or slot
    end

    if not invItem or invItem.name ~= ITEM_NAME then
        return Notify(src, ('Du har inte "%s" i inventory.'):format(ITEM_NAME), 'error')
    end

    if invItem.info and invItem.info.stashId then
        return Notify(src, 'Detta item är redan kopplat till en stash.', 'error')
    end

    -- remove item
    local removed = Player.Functions.RemoveItem(ITEM_NAME, 1, slot, 'm23-containerstash-place')
    if not removed then
        return Notify(src, 'Kunde inte ta bort itemet. (slot mismatch)', 'error')
    end

    local ownerPn = Config.GetPersonnummer(Player)
    local stashName = GenerateStashName(ownerPn)
    local plain = Config.StorePlainPassword and password or nil
    local model = Config.PropModel

    local insertId = MySQL.insert.await([[
        INSERT INTO m23_container_stashes
            (stash, owner_personnummer, password_plain, password_hash, model, x, y, z, heading)
        VALUES
            (?, ?, ?, SHA2(?, 256), ?, ?, ?, ?, ?)
    ]], { stashName, ownerPn, plain, password, model, coords.x, coords.y, coords.z, heading })

    if not insertId then
        Player.Functions.AddItem(ITEM_NAME, 1, false, {}, 'm23-containerstash-dbfail')
        return Notify(src, 'Databasfel. Försök igen.', 'error')
    end

    CreateStashInventory(stashName)

    local stashData = {
        id = insertId,
        stash = stashName,
        owner = ownerPn,
        model = model,
        coords = { x = coords.x, y = coords.y, z = coords.z },
        heading = heading
    }
    Stashes[insertId] = stashData

    TriggerClientEvent('m23-stash:client:addStash', -1, stashData)
    OpenStashInventory(src, stashName)
    Notify(src, 'Container placerad och stash skapad.', 'success')
end)

-- ========= open stash (password checked from DB so DB edits work immediately) =========
RegisterNetEvent('m23-stash:server:tryOpen', function(stashId, password)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return end

    stashId = tonumber(stashId)
    local stash = stashId and Stashes[stashId] or nil
    if not stash then
        return Notify(src, 'Stash hittades inte.', 'error')
    end

    -- owner check
    if Config.OwnerOnly then
        local pn = Config.GetPersonnummer(Player)
        if pn ~= stash.owner then
            return Notify(src, 'Du är inte ägare av denna container.', 'error')
        end
    end

    -- Kräv lösenord varje gång man öppnar
    if type(password) ~= 'string' or password == '' then
        return Notify(src, 'Du måste ange lösenord.', 'error')
    end

    local ok = MySQL.scalar.await([[
        SELECT COUNT(1)
        FROM m23_container_stashes
        WHERE id = ? AND password_hash = SHA2(?, 256)
    ]], { stashId, password })

    if not ok or ok < 1 then
        return Notify(src, 'Fel lösenord.', 'error')
    end

    CreateStashInventory(stash.stash)
    OpenStashInventory(src, stash.stash)
end)


-- ========= police breach open (no password) =========
RegisterNetEvent('m23-stash:server:breachOpen', function(stashId)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return end

    stashId = tonumber(stashId)
    local stash = stashId and Stashes[stashId] or nil
    if not stash then
        return Notify(src, 'Stash hittades inte.', 'error')
    end

    if not IsPoliceJob(Player) then
        return Notify(src, 'Du har inte behörighet.', 'error')
    end

    local req = (Config.Breach and Config.Breach.RequiredItems) or {}
    if not HasAnyItem(Player, req) then
        return Notify(src, 'Du saknar verktyg.', 'error')
    end

    CreateStashInventory(stash.stash)
    OpenStashInventory(src, stash.stash)
end)

-- ========= pickup (stash must be empty) =========
RegisterNetEvent('m23-stash:server:pickup', function(stashId)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return end

    stashId = tonumber(stashId)
    local stash = stashId and Stashes[stashId] or nil
    if not stash then
        return Notify(src, 'Stash hittades inte.', 'error')
    end

    if Config.OwnerOnly then
        local pn = Config.GetPersonnummer(Player)
        if pn ~= stash.owner then
            return Notify(src, 'Du är inte ägare av denna container.', 'error')
        end
    end

    local zmin = Config.SpawnZMin or -200.0
    if not stash.coords or not stash.coords.z or stash.coords.z <= zmin then
        return Notify(src, 'Denna container är inte placerad.', 'error')
    end

    if not IsStashEmpty(stash.stash) then
        return Notify(src, 'Stashet måste vara tomt för att kunna plockas upp.', 'error')
    end

    local info = { stashId = stashId }
    local added = Player.Functions.AddItem(ITEM_NAME, 1, false, info, 'm23-containerstash-pickup')
    if not added then
        return Notify(src, 'Du har inte plats i inventory.', 'error')
    end

    -- hide in DB
    local hiddenZ = Config.HiddenZ or -1000.0
    MySQL.update.await('UPDATE m23_container_stashes SET x = ?, y = ?, z = ?, heading = ? WHERE id = ?', {
        0.0, 0.0, hiddenZ, 0.0, stashId
    })

    stash.coords = { x = 0.0, y = 0.0, z = hiddenZ }
    stash.heading = 0.0

    TriggerClientEvent('m23-stash:client:removeStash', -1, stashId)
    Notify(src, 'Du plockade upp containern.', 'success')
end)

-- ========= re-place existing stash (using item with stashId) =========
RegisterNetEvent('m23-stash:server:rePlace', function(stashId, coords, heading, slot)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return end

    stashId = tonumber(stashId)
    slot = tonumber(slot)

    local stash = stashId and Stashes[stashId] or nil
    if not stash then
        return Notify(src, 'Stash hittades inte.', 'error')
    end

    if Config.OwnerOnly then
        local pn = Config.GetPersonnummer(Player)
        if pn ~= stash.owner then
            return Notify(src, 'Du är inte ägare av denna stashet.', 'error')
        end
    end

    if type(coords) ~= 'table' or coords.x == nil or coords.y == nil or coords.z == nil then
        return Notify(src, 'Ogiltiga coords.', 'error')
    end

    local invItem = slot and exports['qb-inventory']:GetItemBySlot(src, slot) or nil
    if (not invItem) or invItem.name ~= ITEM_NAME or not invItem.info or tonumber(invItem.info.stashId) ~= stashId then
        -- fallback scan by name + stashId
        local items = Player.PlayerData.items or {}
        for s, it in pairs(items) do
            if it and it.name == ITEM_NAME and it.info and tonumber(it.info.stashId) == stashId then
                slot = tonumber(s)
                invItem = it
                break
            end
        end
    end

    if not invItem or invItem.name ~= ITEM_NAME or not invItem.info or tonumber(invItem.info.stashId) ~= stashId then
        return Notify(src, 'Du saknar rätt stash item i inventory.', 'error')
    end

    local removed = Player.Functions.RemoveItem(ITEM_NAME, 1, slot, 'm23-containerstash-replace')
    if not removed then
        return Notify(src, 'Kunde inte ta bort itemet.', 'error')
    end

    MySQL.update.await('UPDATE m23_container_stashes SET x = ?, y = ?, z = ?, heading = ? WHERE id = ?', {
        coords.x, coords.y, coords.z, heading, stashId
    })

    stash.coords = { x = coords.x, y = coords.y, z = coords.z }
    stash.heading = heading

    TriggerClientEvent('m23-stash:client:addStash', -1, stash)
    Notify(src, 'Containern är omplacerad.', 'success')
end)
