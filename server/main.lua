-- The pizza delivery job. The server owns all of it: it picks the addresses, runs the clock, checks where the rider and the
-- bike are and pays. The client only shows the route and the handover, and says which address was served.
local core = exports['rsg-core']
local shifts = {}              -- [src] = the shift
local busy, startedAt = {}, {} -- cleared on logout: Enhanced reuses server IDs

local function fail(err) return { ok = false, err = err } end
local function notify(src, key, kind, icon, ...) core:Notify(src, { description = L(key, ...), type = kind, icon = icon or 'car' }) end
local function flat(a, b) return #(vector2(a.x, a.y) - vector2(b.x, b.y)) end

local function pedOf(src)
    local ped = GetPlayerPed(src)
    if ped and ped ~= 0 then return ped end
end

-- The restaurant the player stands at, or nil.
local function atCounter(src)
    local ped = pedOf(src)
    if not ped then return end
    local pos = GetEntityCoords(ped)
    for i, r in ipairs(Config.Restaurants) do
        if #(pos - r.door) <= Config.CounterDistance + 3.0 then return i end
    end
end

local function working(src)
    local job = core:GetJob(src)
    return type(job) == 'table' and job.name == Config.Job
end

-- True when the player sits at the handlebars of their company bike.
local function riding(src, s)
    local ped = pedOf(src)
    return ped ~= nil and DoesEntityExist(s.bike) and GetPedInVehicleSeat(s.bike, -1) == ped
end

local function send(src, s)
    TriggerClientEvent('rsg-pizza:client:shift', src, {
        stage = s.stage, load = s.load, bike = s.net, stops = s.stops, left = s.left, count = #s.stops,
        hot = s.hot, hotLeft = s.hotUntil and math.max(0, s.hotUntil - os.time()) or Config.HotSeconds, hotTotal = Config.HotSeconds,
        tips = s.tips, done = s.done, total = s.total,
    })
end

-- Honest work: reputation through rsg-reputation when it runs. In its own thread, so the job never waits for it.
local function addReputation(src, points)
    Employment.Work(src, Config.Job, points) -- counts for the weekly job report of rsg-jobcentre
    local track = Config.Reputation and Config.Reputation.track
    if not track or (points or 0) <= 0 or GetResourceState('rsg-reputation') ~= 'started' then return end
    CreateThread(function()
        local ok, err = pcall(function() exports['rsg-reputation']:Add(src, track, points, 'job_pizza') end)
        if not ok then print(('^1[rsg-pizza] reputation failed: %s^0'):format(err)) end
    end)
end

---------------------------------------------------------------- a load of pizzas
local function pickStops(restaurant, last)
    local from, near, rest = Config.Restaurants[restaurant].door, {}, {}
    for i, a in ipairs(Config.Addresses) do
        local d = flat(from, a.spot)
        local item = { id = i, d = d, roll = math.random() + (last[i] and 1 or 0) } -- addresses of the last load come last
        if d >= Config.Distance.min then
            local list = d <= Config.Distance.max and near or rest
            list[#list + 1] = item
        end
    end
    table.sort(near, function(a, b) return a.roll < b.roll end)
    table.sort(rest, function(a, b) return a.d < b.d end)
    for _, item in ipairs(rest) do near[#near + 1] = item end
    local stops = {}
    for i = 1, math.min(Config.Stops, #near) do stops[i] = { id = near[i].id, done = false } end
    return stops
end

local function setFuel(bike)
    if GetResourceState('rsg-fuel') == 'started' then exports['rsg-fuel']:SetFuel(bike, Config.Bike.fuel)
    else Entity(bike).state:set('fuel', Config.Bike.fuel, true) end
end

local function loadPizzas(src, s, restaurant)
    local last = {}
    for _, stop in ipairs(s.stops or {}) do last[stop.id] = true end
    s.stops = pickStops(restaurant, last)
    s.load, s.left, s.hotDone, s.tips, s.earned = s.load + 1, #s.stops, 0, 0, 0
    s.hot, s.hotUntil, s.stage, s.loadedAt = true, nil, 'mount', os.time()
    setFuel(s.bike)
    send(src, s)
end

---------------------------------------------------------------- shifts
local function removeBike(bike) if bike and DoesEntityExist(bike) then DeleteEntity(bike) end end

-- now: the player is gone or the script stops, so nobody has to get off the bike first.
local function endShift(src, reason, now)
    local s = shifts[src]
    if not s then return false end
    shifts[src] = nil
    TriggerClientEvent('rsg-pizza:client:shiftEnded', src) -- also at the character screen, where the player stays connected
    if now then
        removeBike(s.bike)
    else
        notify(src, reason, reason == 'shift_ended' and 'success' or 'warn')
        if s.done > 0 then notify(src, 'shift_summary', 'info', 'money', s.done, s.total) end
        SetTimeout(6000, function() removeBike(s.bike) end)
    end
    if Config.LogShift then
        core:Log('pizza', 'shift', { src = src, title = 'Pizza shift ended', level = 'info', fields = {
            { name = 'Pizzas', value = tostring(s.done) }, { name = 'Earned', value = '$' .. s.total },
            { name = 'Minutes', value = tostring((os.time() - s.started) // 60) }, { name = 'End', value = reason } } })
    end
    return true
end

local function freeBay(restaurant)
    local vehicles = GetAllVehicles()
    for _, bay in ipairs(Config.Restaurants[restaurant].bays) do
        local clear = true
        for _, v in ipairs(vehicles) do
            if #(GetEntityCoords(v) - vector3(bay.x, bay.y, bay.z)) < 2.5 then clear = false break end
        end
        if clear then return bay end
    end
end

Callback.register('hire', function(src)
    if not core:GetPlayerData(src) then return fail('err_generic') end
    if not Config.OpenHiring then return fail('err_closed') end
    if core:IsDead(src) or not atCounter(src) then return fail('err_counter') end
    if core:HasJob(src, Config.Job) then return fail('err_switch') end
    if Employment.Apply(src, Config.Job) then return { ok = true } end -- rsg-jobcentre decides who gets the job
    if core:JobLimitReached(src, Config.Job) then return fail('err_limit') end
    if not core:SetJob(src, Config.Job, Config.Grade) then return fail('err_generic') end
    if Config.LogHire then core:Log('pizza', 'hire', { src = src, title = 'Hired as a pizza rider', level = 'info' }) end
    notify(src, 'hired', 'success', 'briefcase')
    return { ok = true }
end)

local function start(src)
    if shifts[src] then return fail('err_on_shift') end
    if not core:GetPlayerData(src) or core:IsDead(src) then return fail('err_generic') end
    if not working(src) then return fail(core:HasJob(src, Config.Job) and 'err_switch' or 'err_job') end
    local restaurant = atCounter(src)
    if not restaurant then return fail('err_counter') end
    if startedAt[src] and os.time() - startedAt[src] < Config.StartCooldown then return fail('err_shift_cooldown') end
    local bay = freeBay(restaurant)
    if not bay then return fail('err_bays') end
    local bike = CreateVehicleServerSetter(joaat(Config.Bike.model), 'bike', bay.x, bay.y, bay.z + 0.3, bay.w)
    local tries = 0
    while (not bike or bike == 0 or not DoesEntityExist(bike)) and tries < 40 do Wait(50) tries = tries + 1 end
    if not bike or bike == 0 or not DoesEntityExist(bike) then return fail('err_generic') end
    -- The player may have left or changed job while the bike was being made.
    if not working(src) or not atCounter(src) then removeBike(bike) return fail('err_generic') end
    SetVehicleNumberPlateText(bike, ('%s%04d'):format(Config.Bike.plate:sub(1, 4), math.random(0, 9999)))
    SetVehicleDoorsLocked(bike, 1)
    local now = os.time()
    startedAt[src] = now
    local s = { bike = bike, net = NetworkGetNetworkIdFromEntity(bike), started = now, seen = now, load = 0, done = 0, total = 0 }
    shifts[src] = s
    loadPizzas(src, s, restaurant)
    notify(src, 'shift_started', 'success')
    return { ok = true }
end

Callback.register('start', function(src)
    if busy[src] then return fail('err_generic') end
    busy[src] = true
    local ok, res = pcall(start, src)
    busy[src] = nil
    if not ok then print(('^1[rsg-pizza] start failed: %s^0'):format(res)) return fail('err_generic') end
    return res
end)

Callback.register('stop', function(src)
    if not endShift(src, 'shift_ended') then return fail('err_no_shift') end
    return { ok = true }
end)

---------------------------------------------------------------- a delivery
-- n: which of the stops of this load the rider stands at.
Callback.register('deliver', function(src, n)
    local s = shifts[src]
    if not s or s.stage ~= 'deliver' or math.type(n) ~= 'integer' then return fail('err_generic') end
    local stop = s.stops[n]
    local ped = pedOf(src)
    if not stop or stop.done or not ped or core:IsDead(src) or not working(src) then return fail('err_generic') end
    local spot = Config.Addresses[stop.id].spot
    if GetVehiclePedIsIn(ped, false) ~= 0 or #(GetEntityCoords(ped) - spot) > 8.0 then return fail('err_generic') end
    if not DoesEntityExist(s.bike) or flat(GetEntityCoords(s.bike), spot) > Config.BikeDistance then return fail('err_bike_far') end
    local now = os.time()
    local dist, took = flat(s.lastPos, spot), now - s.lastAt
    if took + 1 < dist / Config.MaxSpeed then
        if GetResourceState('rsg-anticheat') == 'started' then
            exports['rsg-anticheat']:Flag(src, 'pizza_delivery', ('%dm in %ds'):format(math.floor(dist), took), 4)
        end
        return fail('err_generic')
    end

    local hot = now < s.hotUntil
    local P = Config.Pay
    local tip = hot and math.floor(Economy.Price('fare', math.random(P.tip.min, P.tip.max))) or 0
    local pay = math.floor(Economy.Price('fare', P.delivery))
    local last = s.left == 1
    local allHot = last and hot and s.hotDone == #s.stops - 1
    local bonus = allHot and P.bonus > 0 and math.floor(Economy.Price('fare', P.bonus)) or 0
    stop.done = true -- before paying, so one pizza can never be paid twice
    s.left, s.lastPos, s.lastAt = s.left - 1, spot, now
    local sum = pay + tip + bonus
    if sum > 0 and not core:AddMoney(src, Config.PayTo, sum, 'job:pizza') then
        sum, tip = 0, 0
        notify(src, 'err_generic', 'error')
    else
        notify(src, tip > 0 and 'paid_tip' or 'paid_cold', 'success', 'money', pay, tip)
        if bonus > 0 then notify(src, 'paid_bonus', 'success', 'money', bonus) end
        local rep = Config.Reputation
        addReputation(src, rep and rep.delivery + (allHot and rep.allHot or 0) or 1)
    end
    if hot then s.hotDone = s.hotDone + 1 end
    s.tips, s.earned = s.tips + tip, s.earned + sum
    s.done, s.total = s.done + 1, s.total + sum
    if last then
        s.stage, s.loadedAt = 'return', now
        if Config.LogRuns then
            core:Log('pizza', 'run', { src = src, title = 'Pizza load delivered', level = 'success', fields = {
                { name = 'Hot', value = ('%d/%d'):format(s.hotDone, #s.stops) }, { name = 'Tips', value = '$' .. s.tips }, { name = 'Earned', value = '$' .. s.earned } } })
        end
    end
    send(src, s)
    return { ok = true }
end)

---------------------------------------------------------------- once a second
local function tick(src, s, now)
    if not working(src) then return endShift(src, 'end_job') end
    if core:IsDead(src) then return endShift(src, 'end_dead') end
    if not DoesEntityExist(s.bike) then return endShift(src, 'end_bike') end
    local onBike = riding(src, s)
    if onBike then s.seen, s.driven = now, true end
    -- Engine health is only trusted once somebody's game has reported it, so not before the first ride.
    if s.driven and GetVehicleEngineHealth(s.bike) <= 0 then return endShift(src, 'end_bike') end
    if now - s.seen > Config.IdleSeconds then return endShift(src, 'end_idle') end
    if now - s.loadedAt > Config.RunTimeout then return endShift(src, 'end_timeout') end

    if s.stage == 'mount' then
        if onBike then
            s.stage, s.hotUntil, s.lastPos, s.lastAt = 'deliver', now + Config.HotSeconds, GetEntityCoords(s.bike), now
            send(src, s)
        end
    elseif s.stage == 'deliver' then
        if s.hot and now >= s.hotUntil then
            s.hot = false
            notify(src, 'gone_cold', 'warn')
            send(src, s)
        end
    elseif s.stage == 'return' and onBike and GetEntitySpeed(s.bike) < 1.0 then
        local pos = GetEntityCoords(s.bike)
        for i, r in ipairs(Config.Restaurants) do
            if #(pos - r.door) <= Config.ReturnRadius then
                loadPizzas(src, s, i)
                notify(src, 'loaded', 'success')
                break
            end
        end
    end
end

CreateThread(function()
    while true do
        Wait(1000)
        local now, list = os.time(), {}
        for src in pairs(shifts) do list[#list + 1] = src end -- a shift can end inside tick
        for _, src in ipairs(list) do
            if shifts[src] then
                local ok, err = pcall(tick, src, shifts[src], now)
                if not ok then print(('^1[rsg-pizza] %s^0'):format(err)) end
            end
        end
    end
end)

AddEventHandler('rsg-core:server:jobChanged', function(src, job)
    if shifts[src] and (not job or job.name ~= Config.Job) then endShift(src, 'end_job') end
end)

local function gone(src)
    endShift(src, 'logout', true)
    busy[src], startedAt[src] = nil, nil
end
AddEventHandler('rsg-core:server:playerUnloaded', gone)
AddEventHandler('playerDropped', function() gone(source) end)
AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for _, s in pairs(shifts) do removeBike(s.bike) end
end)

exports('IsOnShift', function(src) return shifts[tonumber(src)] ~= nil end)
exports('GetRiders', function()
    local out = {}
    for src in pairs(shifts) do out[#out + 1] = src end
    return out
end)
