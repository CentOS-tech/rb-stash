local QBCore = exports['qb-core']:GetCoreObject()

local spawnedStashes = {} -- [stashId] = entity
local placing = false
local npcPed = nil

-- NUI pending state for NEW stash placement
local pendingPlacement = nil -- { coords={x,y,z}, heading=number, slot=number }

-- =========================
-- Utilities
-- =========================
local function dbg(msg)
    if Config.Debug then
        print(('[m23-stash][client] %s'):format(msg))
    end
end

local function HelpText(msg)
    BeginTextCommandDisplayHelp('STRING')
    AddTextComponentSubstringPlayerName(msg)
    EndTextCommandDisplayHelp(0, false, true, -1)
end

local function RotationToDirection(rot)
    local z = math.rad(rot.z)
    local x = math.rad(rot.x)
    local num = math.abs(math.cos(x))
    return vector3(-math.sin(z) * num, math.cos(z) * num, math.sin(x))
end

-- Raycast only world/map so ghost doesn't get "stuck"
local function RaycastFromCamera(dist, ignoreEntity)
    local camRot = GetGameplayCamRot(2)
    local camCoord = GetGameplayCamCoord()
    local direction = RotationToDirection(camRot)
    local dest = camCoord + direction * dist

    local flags = 1 -- world/map only
    local ignore = ignoreEntity or PlayerPedId()

    local ray = StartShapeTestRay(
        camCoord.x, camCoord.y, camCoord.z,
        dest.x, dest.y, dest.z,
        flags, ignore, 0
    )

    local _, hit, endCoords = GetShapeTestResult(ray)
    if hit == 1 and endCoords then
        return true, endCoords, dest
    end
    return false, nil, dest
end

local function GetGroundZ(x, y, zHint)
    local heights = { zHint + 80.0, zHint + 40.0, zHint + 15.0, zHint + 2.0 }
    for _, z in ipairs(heights) do
        local found, groundZ = GetGroundZFor_3dCoord(x, y, z, false)
        if found then
            return true, groundZ
        end
    end
    return false, zHint
end

local function LoadModel(model)
    local hash = type(model) == 'number' and model or joaat(model)
    if not HasModelLoaded(hash) then
        RequestModel(hash)
        while not HasModelLoaded(hash) do
            Wait(0)
        end
    end
    return hash
end

-- =========================
-- NUI helpers
-- =========================
local function OpenPasswordUI(mode, stashId)
    SetNuiFocus(true, true)
    SendNUIMessage({
        action = "open",
        mode = mode,       -- "create" | "open"
        stashId = stashId  -- number|nil
    })
end

local function ClosePasswordUI()
    SetNuiFocus(false, false)
    SendNUIMessage({ action = "close" })
end

RegisterNUICallback('uiCancel', function(_, cb)
    pendingPlacement = nil
    ClosePasswordUI()
    if cb then cb({ ok = true }) end
end)

RegisterNUICallback('uiSubmit', function(data, cb)
    ClosePasswordUI()

    local mode = data and data.mode
    local password = data and data.password
    local stashId = data and data.stashId

    if mode == 'create' then
        if not pendingPlacement then
            if cb then cb({ ok = false }) end
            return
        end

        TriggerServerEvent('m23-stash:server:place',
            pendingPlacement.coords,
            pendingPlacement.heading,
            password,
            pendingPlacement.slot
        )
        pendingPlacement = nil

        if cb then cb({ ok = true }) end
        return
    end

    if mode == 'open' then
        if not stashId then
            if cb then cb({ ok = false }) end
            return
        end
        TriggerServerEvent('m23-stash:server:tryOpen', stashId, password)
        if cb then cb({ ok = true }) end
        return
    end

    if cb then cb({ ok = false }) end
end)

-- =========================
-- Police helpers
-- =========================
local CurrentJobName = nil

local function RefreshJob()
    local pd = QBCore.Functions.GetPlayerData()
    CurrentJobName = pd and pd.job and pd.job.name or nil
end

AddEventHandler('QBCore:Client:OnPlayerLoaded', function()
    RefreshJob()
end)

RegisterNetEvent('QBCore:Client:OnJobUpdate', function(job)
    CurrentJobName = job and job.name or CurrentJobName
end)

CreateThread(function()
    Wait(1000)
    RefreshJob()
end)

local function IsPolice()
    if not CurrentJobName then RefreshJob() end
    if not CurrentJobName then return false end
    local jobs = (Config.Breach and Config.Breach.Jobs) or { 'police' }
    for _, j in ipairs(jobs) do
        if CurrentJobName == j then
            return true
        end
    end
    return false
end

local function IsCrowbarEquipped()
    if not Config.Breach or not Config.Breach.RequireEquipped then return true end
    local ped = PlayerPedId()
    local wep = GetSelectedPedWeapon(ped)
    return wep == joaat('WEAPON_CROWBAR')
end

RegisterNetEvent('m23-stash:client:breachStash', function(data)
    if not (Config.Breach and Config.Breach.Enabled) then return end
    if not IsPolice() then return end

    local stashId = data and data.stashId
    if not stashId then return end

    if not IsCrowbarEquipped() then
        return QBCore.Functions.Notify('Du måste hålla i en crowbar.', 'error')
    end

    QBCore.Functions.TriggerCallback('m23-stash:server:canBreach', function(ok, msg)
        if not ok then
            return QBCore.Functions.Notify(msg or 'Kan inte bryta upp.', 'error')
        end

        local pbId = ('m23_breach_%s_%s'):format(tostring(stashId), tostring(GetGameTimer()))
        QBCore.Functions.Progressbar(
            pbId,
            (Config.Breach.Label or 'Bryter upp...'),
            (Config.Breach.Duration or 9000),
            false,
            true,
            {
                disableMovement = true,
                disableCarMovement = true,
                disableMouse = false,
                disableCombat = true,
            },
            {
                animDict = 'mini@repair',
                anim = 'fixing_a_ped',
                flags = 49,
            },
            {}, {},
            function()
                TriggerServerEvent('m23-stash:server:breachOpen', stashId)
            end,
            function()
                QBCore.Functions.Notify('Avbrutet.', 'error')
            end
        )
    end, stashId)
end)

RegisterNetEvent('m23-stash:client:pickupStash', function(data)
    local stashId = data and data.stashId
    if not stashId then return end
    TriggerServerEvent('m23-stash:server:pickup', stashId)
end)

-- =========================
-- NPC shop
-- =========================
local function SpawnNPC()
    if npcPed and DoesEntityExist(npcPed) then return end

    local hash = LoadModel(Config.NPC.model)
    local c = Config.NPC.coords

    npcPed = CreatePed(0, hash, c.x, c.y, c.z - 1.0, c.w, false, false)
    SetEntityAsMissionEntity(npcPed, true, true)
    SetBlockingOfNonTemporaryEvents(npcPed, true)
    SetEntityInvincible(npcPed, true)
    FreezeEntityPosition(npcPed, true)

    if Config.NPC.scenario and Config.NPC.scenario ~= '' then
        TaskStartScenarioInPlace(npcPed, Config.NPC.scenario, 0, true)
    end

    exports['qb-target']:AddTargetEntity(npcPed, {
        options = {
            {
                type = "client",
                event = "m23-stash:client:openShop",
                icon = "fas fa-box",
                label = "Prata (köp stash)"
            }
        },
        distance = Config.TargetDistance or 2.5
    })
end

RegisterNetEvent('m23-stash:client:openShop', function()
    local menu = {
        { header = "Container-säljare", isMenuHeader = true },
        {
            header = ("Köp container-stash ($%s)"):format(Config.Price),
            txt = "Du får ett item som du kan placera ut var som helst.",
            params = { event = "m23-stash:client:buyStash" }
        },
        { header = "Stäng", params = { event = "qb-menu:closeMenu" } }
    }
    exports['qb-menu']:openMenu(menu)
end)

RegisterNetEvent('m23-stash:client:buyStash', function()
    TriggerServerEvent('m23-stash:server:buy')
end)

-- =========================
-- Target options on placed stash
-- =========================
local function AddTargetToStashEntity(entity, stashId)
    exports['qb-target']:AddTargetEntity(entity, {
        options = {
            -- CIVIL only
            {
                type = "client",
                event = "m23-stash:client:openStash",
                icon = "fas fa-box-open",
                label = "Öppna stash",
                stashId = stashId,
                canInteract = function()
                    return not IsPolice()
                end
            },
            {
                type = "client",
                event = "m23-stash:client:pickupStash",
                icon = "fas fa-hand",
                label = "Plocka upp (måste vara tomt)",
                stashId = stashId,
                canInteract = function()
                    return not IsPolice()
                end
            },
            -- POLICE only
            {
                type = "client",
                event = "m23-stash:client:breachStash",
                icon = "fas fa-hammer",
                label = "Bryt upp (Polis)",
                stashId = stashId,
                canInteract = function()
                    return Config.Breach and Config.Breach.Enabled and IsPolice()
                end
            }
        },
        distance = Config.TargetDistance or 2.5
    })
end

-- =========================
-- Spawn/Synchronize stashes
-- =========================
local function SpawnStash(stashData)
    local id = tonumber(stashData.id)
    if not id or spawnedStashes[id] then return end

    if stashData.coords and stashData.coords.z and stashData.coords.z <= (Config.SpawnZMin or -200.0) then
        return
    end

    local model = stashData.model or Config.PropModel
    local hash = LoadModel(model)

    local c = stashData.coords
    local obj = CreateObjectNoOffset(hash, c.x, c.y, c.z, false, false, false)
    SetEntityHeading(obj, stashData.heading or 0.0)
    PlaceObjectOnGroundProperly(obj)
    FreezeEntityPosition(obj, true)
    SetEntityInvincible(obj, true)
    SetEntityAsMissionEntity(obj, true, true)

    spawnedStashes[id] = obj
    AddTargetToStashEntity(obj, id)
end

local function SyncAllStashes()
    QBCore.Functions.TriggerCallback('m23-stash:server:getStashes', function(list)
        if not list then return end
        for _, stash in ipairs(list) do
            SpawnStash(stash)
        end
    end)
end

RegisterNetEvent('m23-stash:client:addStash', function(stashData)
    local id = tonumber(stashData.id)
    if id and spawnedStashes[id] then
        local ent = spawnedStashes[id]
        if ent and DoesEntityExist(ent) then
            DeleteEntity(ent)
        end
        spawnedStashes[id] = nil
    end
    SpawnStash(stashData)
end)

RegisterNetEvent('m23-stash:client:removeStash', function(stashId)
    stashId = tonumber(stashId)
    local ent = spawnedStashes[stashId]
    if ent and DoesEntityExist(ent) then
        DeleteEntity(ent)
    end
    spawnedStashes[stashId] = nil
end)

-- =========================
-- Open stash (password UI)
-- =========================
RegisterNetEvent('m23-stash:client:openStash', function(data)
    local stashId = data and data.stashId
    if not stashId then return end

    -- Kräv lösenord varje gång när man öppnar
    OpenPasswordUI('open', stashId)
end)


-- =========================
-- Placement (ghost + smooth)
-- =========================
RegisterNetEvent('m23-stash:client:startPlacement', function(slot, stashId)
    if placing then return end
    placing = true

    local ped = PlayerPedId()
    if IsPedInAnyVehicle(ped, false) then
        QBCore.Functions.Notify('Gå ur fordonet innan du placerar.', 'error')
        placing = false
        return
    end

    local hash = LoadModel(Config.PropModel)
    local heading = GetEntityHeading(ped)

    local maxDist = (Config.Placement and Config.Placement.MaxDistance) or 7.0
    local smooth = (Config.Placement and Config.Placement.Smooth) or 0.35

    local hit, hitCoords, _ = RaycastFromCamera(maxDist, ped)
    local pos
    if hit and hitCoords then
        pos = hitCoords
    else
        local fwd = GetEntityCoords(ped) + GetEntityForwardVector(ped) * 2.0
        local okZ, groundZ = GetGroundZ(fwd.x, fwd.y, fwd.z)
        pos = vector3(fwd.x, fwd.y, okZ and groundZ or fwd.z)
    end

    local ghost = CreateObjectNoOffset(hash, pos.x, pos.y, pos.z, false, false, false)
    SetEntityAlpha(ghost, 160, false)
    SetEntityCollision(ghost, false, false)
    FreezeEntityPosition(ghost, true)
    SetEntityAsMissionEntity(ghost, true, true)
    SetEntityNoCollisionEntity(ghost, ped, true)

    local lastTarget = vector3(pos.x, pos.y, pos.z)

    while placing do
        Wait(0)

        if not DoesEntityExist(ghost) then
            placing = false
            break
        end

        local okHit, endCoords, camDest = RaycastFromCamera(maxDist, ghost)

        local target
        if okHit and endCoords then
            target = vector3(endCoords.x, endCoords.y, endCoords.z)
        else
            local okZ, groundZ = GetGroundZ(camDest.x, camDest.y, camDest.z)
            if okZ then
                target = vector3(camDest.x, camDest.y, groundZ)
            else
                target = lastTarget
            end
        end

        lastTarget = target

        local current = GetEntityCoords(ghost)
        local newPos = current + (target - current) * smooth
        SetEntityCoordsNoOffset(ghost, newPos.x, newPos.y, newPos.z, false, false, false)

        -- rotate
        local step = (Config.Placement and Config.Placement.RotateStep) or 5.0
        if IsControlJustPressed(0, 174) then
            heading = heading - step
        elseif IsControlJustPressed(0, 175) then
            heading = heading + step
        end
        SetEntityHeading(ghost, heading)

        HelpText("Placera: ~INPUT_CONTEXT~ | Avbryt: ~INPUT_CELLPHONE_CANCEL~ | Rotera: ~INPUT_CELLPHONE_LEFT~ / ~INPUT_CELLPHONE_RIGHT~")

        -- cancel (BACKSPACE)
        if IsControlJustPressed(0, 177) then
            DeleteEntity(ghost)
            placing = false
            return
        end

        -- confirm (E)
        if IsControlJustPressed(0, 38) then
            local finalCoords = GetEntityCoords(ghost)
            local finalHeading = GetEntityHeading(ghost)

            DeleteEntity(ghost)
            placing = false

            local coords = { x = finalCoords.x, y = finalCoords.y, z = finalCoords.z }

            if stashId then
                -- re-place existing (no password prompt)
                TriggerServerEvent('m23-stash:server:rePlace', stashId, coords, finalHeading, slot)
                return
            end

            pendingPlacement = {
                coords = coords,
                heading = finalHeading,
                slot = slot
            }
            OpenPasswordUI('create', nil)
            return
        end
    end
end)

-- =========================
-- Lifecycle
-- =========================
AddEventHandler('onResourceStart', function(res)
    if res ~= GetCurrentResourceName() then return end
    CreateThread(function()
        Wait(800)
        SpawnNPC()
        SyncAllStashes()
    end)
end)

AddEventHandler('QBCore:Client:OnPlayerLoaded', function()
    SpawnNPC()
    SyncAllStashes()
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end

    ClosePasswordUI()

    if npcPed and DoesEntityExist(npcPed) then
        DeleteEntity(npcPed)
    end
    for _, ent in pairs(spawnedStashes) do
        if ent and DoesEntityExist(ent) then
            DeleteEntity(ent)
        end
    end
end)
