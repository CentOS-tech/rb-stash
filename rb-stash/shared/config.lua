Config = {}

-- =========================
-- CORE SETTINGS
-- =========================

-- Itemet du köper och använder för att placera en NY container.
-- VIKTIGT: Se till att itemet i qb-core/shared/items.lua har useable = true.
Config.ItemName = 'stash'

-- Propen som ska placeras
Config.PropModel = 'm23_1_prop_m31_metalcontainer_02a'

-- Pris
Config.Price = 15000
Config.MoneyType = 'bank' -- 'cash' eller 'bank'

-- NPC (säljare)
Config.NPC = {
    model = 'a_m_m_business_01',
    coords = vector4(593.0, -3269.08, 25.57, 24.37),
    scenario = 'WORLD_HUMAN_CLIPBOARD'
}

-- =========================
-- STASH SETTINGS
-- =========================
Config.Stash = {
    label = 'Metallcontainer',
    slots = 25,
    maxweight = 500000
}

-- Access-regler
Config.OwnerOnly = false              -- endast ägaren kan öppna/plocka upp
Config.RequirePasswordOnOpen = true  -- fråga alltid efter lösenord vid öppning

-- Om du vill kunna se/ändra lösenord via DB enklare:
-- (rekommendation: false i production, men du ville kunna ändra via DB)
Config.StorePlainPassword = true

-- “Personnummer” = identifier du vill lagra.
-- Default: citizenid (vanligast i QBCore).
Config.GetPersonnummer = function(Player)
    return Player.PlayerData.citizenid
end

-- Target/placering
Config.TargetDistance = 2.5
Config.Placement = {
    MaxDistance = 7.0,
    RotateStep = 5.0,
    Smooth = 0.35
}

-- Flyttlogik:
-- Stash “göms” genom att z sätts till HiddenZ. Vid sync spawnar vi bara om z > SpawnZMin.
Config.SpawnZMin = -200.0
Config.HiddenZ = -1000.0

-- =========================
-- POLICE BREACH
-- =========================
Config.Breach = {
    Enabled = true,
    Jobs = { 'police' },      -- lägg till fler jobb vid behov
    RequireEquipped = true,   -- kräver att spelaren håller crowbar (WEAPON_CROWBAR) i handen
    RequiredItems = {},       -- extra item-krav (tomt = inget). Ex: { 'crowbar' }
    Duration = 9000,          -- ms
    Label = 'Bryter upp container...'
}

-- =========================
-- DEBUG
-- =========================
Config.Debug = false
