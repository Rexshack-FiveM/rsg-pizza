Config = {}

Config.Job = 'pizza'       -- job name in rsg-core Config.Jobs
Config.Grade = 0           -- grade a new rider gets
Config.OpenHiring = true   -- anyone may sign up at a restaurant; false: only staff or a boss can give the job

Config.CounterDistance = 3.0 -- metres from the restaurant door to sign up and start or end a shift
Config.UseTarget = true      -- rsg-target at the door; without it a marker and the E key are used
Config.Command = 'pizzashift' -- starts a shift at a restaurant, ends it anywhere (false for none)
Config.Blip = { sprite = 889, colour = 1, scale = 0.8 } -- restaurant blips (false for none)

Config.Bike = { model = 'pizzaboy', plate = 'PIZZ', fuel = 100 } -- plate: up to 4 letters, a number is added. Refuelled with every new load

-- A run is one load of pizzas. The addresses are straight-line distances from the restaurant.
Config.Stops = 5             -- pizzas in a load
Config.Distance = { min = 500.0, max = 3000.0 } -- the nearest addresses are added when too few are in range
Config.HotSeconds = 600      -- the pizzas are hot for this long after the rider gets on the bike

-- Pay in dollars. rsg-economy's fare multiplier is applied on top of all of it.
Config.Pay = {
    delivery = 15,           -- every pizza, hot or cold
    tip = { min = 5, max = 12 }, -- a random tip for every hot pizza
    bonus = 25,              -- when the whole load was delivered hot
}
Config.PayTo = 'cash'        -- 'cash' or 'bank'

-- Reputation for honest work (needs rsg-reputation; its daily limits apply). false for none; 0 switches one part off.
Config.Reputation = {
    track = 'citizen',
    delivery = 1,            -- every pizza, hot or cold
    allHot = 2,              -- extra when the whole load was delivered hot
}

Config.HandoverCamera = true -- the game's own camera while the pizza is handed over; false keeps the normal view
Config.CarryDistance = 40.0  -- on foot this close to a customer, the rider carries the pizza box
Config.BikeDistance = 120.0  -- the bike must be this close to the customer
Config.ReturnRadius = 25.0   -- stop the bike this close to a restaurant to load the next pizzas

Config.RunTimeout = 2400     -- seconds for one load before the shift ends
Config.IdleSeconds = 300     -- off the bike this long: the shift ends
Config.StartCooldown = 60    -- seconds between the start of two shifts
Config.MaxSpeed = 60.0       -- m/s; a pizza delivered faster than this allows is refused and reported to rsg-anticheat

-- The customers the game uses.
Config.Customers = { 'a_f_y_vinewood_01', 'a_f_y_soucent_03', 'a_m_m_fatlatin_01', 'g_m_y_strpunk_01', 'a_m_y_hipster_01' }

Config.PanelPosition = 'right' -- the on-screen panel: 'right', 'left', 'top-left' or 'top'

-- Discord log (rsg-core webhook channel "pizza").
Config.LogHire = true
Config.LogShift = true   -- one entry when a shift ends: pizzas and earnings
Config.LogRuns = false   -- one entry for every finished load
