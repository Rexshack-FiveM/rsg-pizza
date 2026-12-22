-- The pizza delivery job: the restaurants, the route, the pizza box and the handover. The server decides everything.
local player = GetResourceState('rsg-core') == 'started' and exports['rsg-core']:GetPlayerData() or nil
local state          -- the shift as the server sees it, or nil
local hotEnd = 0     -- game timer at which the pizzas go cold
local run = 0        -- goes up whenever the stage or the load changes; old threads see it and stop
local blips, zones = {}, {}
local box, panelOn, handing = nil, false, false
local sceneStuff = {} -- entities and camera of a handover, so they are always cleaned up

local CARRY_DICT, HAND_DICT = 'anim@heists@box_carry@', 'anim@scripted@freemode@ig9_pizza@male@'
local BOX = `prop_pizza_box_01`

AddEventHandler('rsg-core:client:dataChanged', function(data) player = data end)

local function notify(key, kind) exports['rsg-core']:Notify({ description = L(key), type = kind, icon = 'car' }) end

local function help(key)
    BeginTextCommandDisplayHelp('STRING')
    AddTextComponentSubstringPlayerName(L(key))
    EndTextCommandDisplayHelp(0, false, true, -1)
end

local function hired() return player ~= nil and type(player.jobs) == 'table' and player.jobs[Config.Job] ~= nil end
local function working() return player ~= nil and player.job ~= nil and player.job.name == Config.Job end
local function flat(a, b) return #(vector2(a.x, a.y) - vector2(b.x, b.y)) end

local function call(name)
    local res = Callback.await(name)
    if not res or not res.ok then notify(res and res.err or 'err_generic', 'error') return false end
    return true
end

---------------------------------------------------------------- panel
local function panel()
    if not state or IsPauseMenuActive() then
        if panelOn then SendNUIMessage({ action = 'hide' }) panelOn = false end
        return
    end
    panelOn = true
    local left = state.stage == 'deliver' and math.max(0, math.ceil((hotEnd - GetGameTimer()) / 1000)) or state.hotLeft
    SendNUIMessage({ action = 'panel', position = Config.PanelPosition, stage = state.stage, hot = state.hot and left > 0, hotLeft = left, hotTotal = state.hotTotal,
        delivered = state.count - state.left, count = state.count, tips = state.tips, done = state.done, total = state.total,
        text = { title = L('panel_title'), status = L('stage_' .. state.stage), heat = L('panel_heat'), cold = L('panel_cold'), delivered = L('panel_delivered'),
            tips = L('panel_tips'), done = L('panel_done'), total = L('panel_total') } })
end

---------------------------------------------------------------- helpers
local function bike()
    if state and NetworkDoesNetworkIdExist(state.bike) then
        local veh = NetworkGetEntityFromNetworkId(state.bike)
        if veh ~= 0 and DoesEntityExist(veh) then return veh end
    end
end

local function onBike(veh) return veh ~= nil and GetPedInVehicleSeat(veh, -1) == PlayerPedId() end

local function loadModel(model)
    if not IsModelInCdimage(model) then return false end
    RequestModel(model)
    local limit = GetGameTimer() + 5000
    while not HasModelLoaded(model) and GetGameTimer() < limit do Wait(0) end
    return HasModelLoaded(model)
end

local function loadDict(dict)
    if not DoesAnimDictExist(dict) then return false end
    RequestAnimDict(dict)
    local limit = GetGameTimer() + 5000
    while not HasAnimDictLoaded(dict) and GetGameTimer() < limit do Wait(0) end
    return HasAnimDictLoaded(dict)
end

local function clearBlips()
    for _, b in ipairs(blips) do if DoesBlipExist(b) then RemoveBlip(b) end end
    blips = {}
end

local function addBlip(pos, key, routed)
    local b = AddBlipForCoord(pos.x, pos.y, pos.z)
    SetBlipSprite(b, 1)
    SetBlipColour(b, 5)
    SetBlipScale(b, 0.9)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(L(key))
    EndTextCommandSetBlipName(b)
    if routed then
        SetBlipRoute(b, true)
        SetBlipRouteColour(b, 5)
    end
    blips[#blips + 1] = b
end

-- Number and distance of the nearest entry: the open stops, or the restaurants.
local function nearestStop(pos)
    local best, gap
    for n, stop in ipairs(state.stops) do
        local d = not stop.done and flat(pos, Config.Addresses[stop.id].spot)
        if d and (not gap or d < gap) then best, gap = n, d end
    end
    return best, gap
end

local function nearestRestaurant(pos)
    local best, gap
    for i, r in ipairs(Config.Restaurants) do
        local d = flat(pos, r.door)
        if not gap or d < gap then best, gap = i, d end
    end
    return best, gap
end

-- Every open address gets a blip, the nearest one the route. With an empty box: the nearest restaurant.
local function drawRoute()
    clearBlips()
    if not state then return end
    local pos = GetEntityCoords(PlayerPedId())
    if state.stage == 'return' then
        addBlip(Config.Restaurants[nearestRestaurant(pos)].bays[1], 'blip_reload', true)
        return
    end
    local near = nearestStop(pos)
    for n, stop in ipairs(state.stops) do
        if not stop.done then addBlip(Config.Addresses[stop.id].spot, 'blip_customer', n == near) end
    end
end

---------------------------------------------------------------- the pizza box in the rider's hands
local function dropBox()
    if not box then return end
    if DoesEntityExist(box) then DeleteEntity(box) end
    box = nil
    StopAnimTask(PlayerPedId(), CARRY_DICT, 'idle', 2.0)
end

local function carryBox()
    local ped = PlayerPedId()
    if box and not DoesEntityExist(box) then box = nil end
    if not box then
        if not loadModel(BOX) or not loadDict(CARRY_DICT) then return end
        local pos = GetEntityCoords(ped)
        if not state or state.stage ~= 'deliver' or IsPedInAnyVehicle(ped, true) then return end -- things may have changed while loading
        box = CreateObject(BOX, pos.x, pos.y, pos.z - 5.0, true, true, false)
        SetModelAsNoLongerNeeded(BOX)
        if not box or box == 0 then box = nil return end
        SetEntityCollision(box, false, false)
        AttachEntityToEntity(box, ped, GetPedBoneIndex(ped, 28422), 0.01, -0.1, -0.159, 20.0, 0.0, 0.0, true, true, false, true, 0, true)
    end
    if not IsEntityPlayingAnim(ped, CARRY_DICT, 'idle', 3) then
        TaskPlayAnim(ped, CARRY_DICT, 'idle', 4.0, -4.0, -1, 49, 0.0, false, false, false)
    end
end

---------------------------------------------------------------- the handover
local function clearScene()
    local st = sceneStuff
    sceneStuff = {}
    if st.cam then
        RenderScriptCams(false, false, 0, true, false)
        DestroyCam(st.cam, false)
    end
    if st.ped and DoesEntityExist(st.ped) then DeleteEntity(st.ped) end
    if st.box and DoesEntityExist(st.box) then DeleteEntity(st.box) end
end

-- One of the game's three handover animations: the rider, the customer, the box and the camera play in one local scene.
-- Returns when it is over. When something cannot be loaded there is no animation, but the pizza is still delivered.
local function playHandover(id, address)
    local ped, take = PlayerPedId(), math.random(3)
    local model = joaat(Config.Customers[math.random(#Config.Customers)])
    if not loadDict(HAND_DICT) or not loadModel(model) or not loadModel(BOX) then return end
    if run ~= id or IsEntityDead(ped) then return end
    local at, prefix = address.scene, ('action_0%d_'):format(take)
    local camAnim = prefix .. (address.altCam and 'cam_alt' or 'cam')

    local st = sceneStuff
    st.ped = CreatePed(26, model, at.x, at.y, at.z, at.w, false, false)
    st.box = CreateObject(BOX, at.x, at.y, at.z, false, false, false)
    SetModelAsNoLongerNeeded(model)
    SetModelAsNoLongerNeeded(BOX)
    if st.ped == 0 or st.box == 0 then return end
    SetEntityInvincible(st.ped, true)
    SetBlockingOfNonTemporaryEvents(st.ped, true)
    SetEntityCollision(st.box, false, false)

    local scene = CreateSynchronizedScene(at.x, at.y, at.z, 0.0, 0.0, at.w, 2)
    SetSynchronizedSceneLooped(scene, false)
    SetSynchronizedSceneHoldLastFrame(scene, true)
    SetCurrentPedWeapon(ped, `WEAPON_UNARMED`, true)
    TaskSynchronizedScene(ped, scene, HAND_DICT, prefix .. 'player', 1000.0, -1000.0, 0, 0, 1000.0, 0)
    TaskSynchronizedScene(st.ped, scene, HAND_DICT, prefix .. 'npc', 1000.0, -1000.0, 0, 0, 1000.0, 0)
    PlaySynchronizedEntityAnim(st.box, scene, prefix .. 'pizza', HAND_DICT, 1000.0, -1000.0, 0, 1000.0)
    ForceEntityAiAndAnimationUpdate(st.box)
    if Config.HandoverCamera then
        st.cam = CreateCam('DEFAULT_ANIMATED_CAMERA', false)
        if PlaySynchronizedCamAnim(st.cam, scene, camAnim, HAND_DICT) then
            SetCamActive(st.cam, true)
            RenderScriptCams(true, false, 0, true, false)
        end
    end

    local limit = GetGameTimer() + math.min(15000, math.floor(GetAnimDuration(HAND_DICT, camAnim) * 1000) + 500)
    while run == id and GetGameTimer() < limit and not IsEntityDead(ped) do
        if IsSynchronizedSceneRunning(scene) and GetSynchronizedScenePhase(scene) >= 0.98 then break end
        DisableAllControlActions(0)
        EnableControlAction(0, 249, true) -- push to talk
        Wait(0)
    end
    if not IsEntityDead(ped) then ClearPedTasks(ped) end
end

local function handover(id, n)
    handing = true
    dropBox()
    local ok, err = pcall(playHandover, id, Config.Addresses[state.stops[n].id])
    clearScene()
    RemoveAnimDict(HAND_DICT)
    if not ok then print('[rsg-pizza] handover: ' .. tostring(err)) end
    local res
    for _ = 1, 3 do -- the server may still see the rider a moment behind
        if run ~= id then break end
        res = Callback.await('deliver', n)
        if res and res.ok then break end
        Wait(500)
    end
    if run == id and not (res and res.ok) then notify(res and res.err or 'err_generic', 'error') end
    handing = false
end

---------------------------------------------------------------- on the road
local function deliverLoop(id)
    while run == id and state do
        local wait, ped = 500, PlayerPedId()
        local pos = GetEntityCoords(ped)
        local n, gap = nearestStop(pos)
        if not n then return end
        local spot = Config.Addresses[state.stops[n].id].spot
        local onFoot = not IsPedInAnyVehicle(ped, true)
        if onFoot and gap < Config.CarryDistance and not IsEntityDead(ped) and not IsPedRagdoll(ped) then carryBox()
        elseif box and (not onFoot or gap > Config.CarryDistance + 5.0 or IsEntityDead(ped)) then dropBox() end
        if gap < Config.CarryDistance then
            wait = 0
            DrawMarker(1, spot.x, spot.y, spot.z - 0.2, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.9, 0.9, 1.0, 245, 158, 11, 150, false, false, 2, false, nil, nil, false)
            if gap < 1.3 and onFoot and math.abs(pos.z - spot.z) < 2.5 then
                help('help_deliver')
                if IsControlJustPressed(0, 38) then handover(id, n) end
            elseif gap < 12.0 and not onFoot then
                help('help_onfoot')
            end
        end
        Wait(wait)
    end
end

local function returnLoop(id)
    while run == id and state do
        local wait, veh = 500, bike()
        if onBike(veh) then
            local pos = GetEntityCoords(veh)
            local r, gap = nearestRestaurant(pos)
            if gap < 80.0 then
                wait = 0
                local b = Config.Restaurants[r].bays[1]
                DrawMarker(1, b.x, b.y, b.z - 0.5, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 4.0, 4.0, 1.2, 245, 158, 11, 120, false, false, 2, false, nil, nil, false)
                if gap < Config.ReturnRadius and GetEntitySpeed(veh) >= 1.0 then help('help_reload') end
            end
        end
        Wait(wait)
    end
end

---------------------------------------------------------------- server messages
RegisterNetEvent('rsg-pizza:client:shift', function(new)
    local old = state
    state = new
    hotEnd = GetGameTimer() + new.hotLeft * 1000
    panel()
    if old and old.stage == new.stage and old.load == new.load then
        if old.left ~= new.left then drawRoute() end
        return
    end
    run = run + 1
    local id = run
    drawRoute()
    if new.stage == 'deliver' then
        notify('go_deliver', 'info')
        CreateThread(function() deliverLoop(id) end)
    elseif new.stage == 'return' then
        dropBox()
        notify('all_done', 'info')
        CreateThread(function() returnLoop(id) end)
    end
end)

RegisterNetEvent('rsg-pizza:client:shiftEnded', function()
    local veh, ped = bike(), PlayerPedId()
    run, state = run + 1, nil
    clearBlips()
    dropBox()
    panel()
    if veh and IsPedInVehicle(ped, veh, false) then TaskLeaveVehicle(ped, veh, 0) end
end)

CreateThread(function() -- the countdown, and hiding the panel behind the pause menu
    while true do
        Wait(500)
        if state then panel() end
    end
end)

---------------------------------------------------------------- engine
-- The bike is made by the server and the game does not always start its engine by itself, so it is started here: when the
-- rider sits down, and when they accelerate with the engine off. An empty or wrecked bike stays off.
local function startEngine(veh)
    local fuel = tonumber(Entity(veh).state.fuel)
    if (fuel and fuel <= 0) or GetVehicleEngineHealth(veh) <= 0 then return end
    SetVehicleNeedsToBeHotwired(veh, false)
    SetVehicleUndriveable(veh, false)
    SetVehicleEngineOn(veh, true, false, false)
end

CreateThread(function()
    local tries = 0
    while true do
        local wait, veh = 500, bike()
        if onBike(veh) then
            wait = 200
            if GetIsVehicleEngineRunning(veh) then
                tries = 15 -- started; from now on the rider may switch it off
            elseif tries < 15 or IsControlPressed(0, 71) then -- 71: accelerate
                tries = tries + 1
                startEngine(veh)
            end
        else
            tries = 0
        end
        Wait(wait)
    end
end)

---------------------------------------------------------------- restaurants
local function hire() call('hire') end
local function startShift() call('start') end
local function endShift() if not handing then call('stop') end end

local function action() -- what the E key does at the door
    if state then endShift() elseif hired() then startShift() else hire() end
end

local function useTarget() return Config.UseTarget and GetResourceState('rsg-target') == 'started' end

local function removeZones()
    if GetResourceState('rsg-target') == 'started' then
        for _, z in ipairs(zones) do exports['rsg-target']:removeZone(z) end
    end
    zones = {}
end

local function registerTarget()
    if not useTarget() then return end
    removeZones()
    local dist = Config.CounterDistance
    for i, r in ipairs(Config.Restaurants) do
        zones[#zones + 1] = exports['rsg-target']:addSphereZone({ coords = r.door, radius = 1.5, name = 'rsg-pizza:door' .. i, options = {
            { name = 'pizza_hire', label = L('target_hire'), icon = 'fa-solid fa-briefcase', distance = dist, canInteract = function() return Config.OpenHiring and not hired() end, onSelect = hire },
            { name = 'pizza_start', label = L('target_start'), icon = 'fa-solid fa-box-open', distance = dist, canInteract = function() return hired() and not state end, onSelect = startShift },
            { name = 'pizza_stop', label = L('target_stop'), icon = 'fa-solid fa-flag-checkered', distance = dist, canInteract = function() return state ~= nil end, onSelect = endShift },
        } })
    end
end
AddEventHandler('onClientResourceStart', function(res) if res == 'rsg-target' then zones = {} registerTarget() end end)

CreateThread(function()
    if Config.Blip then
        for _, r in ipairs(Config.Restaurants) do
            local b = AddBlipForCoord(r.door.x, r.door.y, r.door.z)
            SetBlipSprite(b, Config.Blip.sprite)
            SetBlipColour(b, Config.Blip.colour)
            SetBlipScale(b, Config.Blip.scale)
            SetBlipAsShortRange(b, true)
            BeginTextCommandSetBlipName('STRING')
            AddTextComponentSubstringPlayerName(L('blip_restaurant'))
            EndTextCommandSetBlipName(b)
        end
    end
    local tries = 0
    while Config.UseTarget and GetResourceState('rsg-target') ~= 'started' and tries < 100 do Wait(100) tries = tries + 1 end
    if #zones == 0 then registerTarget() end
    while true do
        local wait, ped = 1000, PlayerPedId()
        if not useTarget() then
            local pos = GetEntityCoords(ped)
            local d = Config.Restaurants[nearestRestaurant(pos)].door
            local gap = #(pos - d)
            if gap < 20.0 then
                wait = 0
                DrawMarker(1, d.x, d.y, d.z - 1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.2, 1.2, 0.6, 245, 158, 11, 140, false, false, 2, false, nil, nil, false)
                if gap < Config.CounterDistance and not IsPedInAnyVehicle(ped, false) then
                    help(state and 'prompt_stop' or working() and 'prompt_start' or hired() and 'err_switch' or 'prompt_hire')
                    if IsControlJustPressed(0, 38) then action() end
                end
            end
        end
        Wait(wait)
    end
end)

if Config.Command then
    RegisterCommand(Config.Command, function() if state then endShift() else startShift() end end, false)
end

exports('IsOnShift', function() return state ~= nil end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    clearScene()
    dropBox()
    clearBlips()
    removeZones()
end)
