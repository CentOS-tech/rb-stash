Config = {}

-- Itemet du köper och använder
Config.ItemName = 'stash'

-- Propen som ska placeras
Config.PropModel = 'm23_1_prop_m31_metalcontainer_02a'

-- NPC (säljare)
Config.NPC = {
    model = 'a_m_m_business_01',
    coords = vector4(593.0, -3269.08, 25.57, 24.37),
    scenario = 'WORLD_HUMAN_CLIPBOARD'
}

-- Pris
Config.Price = 15000
Config.MoneyType = 'bank' -- 'cash' eller 'bank'

-- Stash-inställningar
Config.Stash = {
    label = 'Metallcontainer',
    slots = 25,
    maxweight = 200000
}

-- Access-regler
Config.OwnerOnly = true              -- endast ägaren kan öppna
Config.RequirePasswordOnOpen = true  -- fråga alltid efter lösenord vid öppning

-- Du bad tidigare om personnummer + lösenord i DB.
-- Rekommendation: stäng av plain-text och använd endast hash.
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
    RotateStep = 5.0
}

-- Flyttlogik utan DB-schemaändringar:
-- Stash “göms” genom att z sätts till HiddenZ. Vid sync spawnar vi bara om z > SpawnZMin.
Config.SpawnZMin = -200.0
Config.HiddenZ = -1000.0


-- Police breach (crowbar) - öppna stash utan lösenord efter progressbar
Config.Breach = {
    Enabled = true,
    Jobs = { 'police' },          -- lägg till 'sheriff', 'sasp' osv vid behov
    RequiredItems = { 'police_stormram', 'police_stormram' },
    RequireEquipped = true,       -- kräver att spelaren håller crowbar i handen
    Duration = 9000,              -- ms
    Label = 'Bryter upp container...'
}
