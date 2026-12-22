-- zarzadza pula niewidocznych cial JBeam, ktore licza fizyke
local M = {}

M.dependencies = { "globalDestruction_config", "globalDestruction_engine" }

local parkDepth = 1500
local framesToWarmUp = 5
local bodyCounter = 0
local bodies = {}
-- warianty obrotu pojazdu, przelacza sie na kolejny, gdy cialo stoi krzywo
local rotationVariants = { "direct", "inverted", "turned", "turnedInverted" }
local rotationVariantIndex = 1

local function clampValue(value, lowest, highest)
  return math.max(lowest, math.min(highest, value))
end

local function roundTo(value, step)
  return math.floor(value / step + 0.5) * step
end

local function getSettings(record, modeName)
  return globalDestruction_config.modes[modeName].objects[record.category.name]
end

-- sprezystosc i tlumienie zaleza od masy wezla, inaczej cialo drga i wybucha
local function addStiffness(variables, nodeMass)
  variables["$gd_nodemass"] = nodeMass
  variables["$gd_spring"] = math.min(nodeMass * 300000, 4000000)
  variables["$gd_damp"] = nodeMass * 25
end

local function describePost(record, settings)
  local bounds = record.bounds
  local height = bounds.max.z
  local spreadX = bounds.max.x - bounds.min.x
  local spreadY = bounds.max.y - bounds.min.y
  if height < 0.5 or height > globalDestruction_config.maxPostHeight then
    return nil, "post height " .. string.format("%.1f", height)
  end
  if math.max(spreadX, spreadY) > globalDestruction_config.maxPostSpread then
    return nil, "post spread " .. string.format("%.1f", math.max(spreadX, spreadY))
  end
  local halfWidth = clampValue(math.min(spreadX, spreadY) / 2, 0.12, 0.2)
  local postNodeCount = 20
  local variables = {
    ["$gd_thick"] = roundTo(halfWidth, 0.04),
    ["$gd_height"] = math.max(roundTo(height, 0.5), 1),
    ["$gd_strength"] = settings.strength
  }
  addStiffness(variables, settings.mass / postNodeCount)
  local frame = record.meshFrame
  return {
    model = "gd_post",
    variables = variables,
    frame = globalDestruction_engine.makeFrame(frame.pos, frame.y, frame.z)
  }
end

local function describeRail(record, settings)
  local bounds = record.bounds
  local spreadX = bounds.max.x - bounds.min.x
  local spreadY = bounds.max.y - bounds.min.y
  local length = math.max(spreadX, spreadY)
  local height = bounds.max.z
  if length > globalDestruction_config.maxRailLength or length < 0.8 then
    return nil, "rail length " .. string.format("%.1f", length)
  end
  if height < 0.4 or height > globalDestruction_config.maxRailHeight then
    return nil, "rail height " .. string.format("%.1f", height)
  end
  local halfThickness = clampValue(math.min(spreadX, spreadY) / 2, 0.12, 0.25)
  local railNodeCount = 16
  local variables = {
    ["$gd_length"] = roundTo(length / 2, 0.25),
    ["$gd_thick"] = roundTo(halfThickness, 0.04),
    ["$gd_height"] = roundTo(height, 0.1),
    ["$gd_strength"] = settings.strength
  }
  addStiffness(variables, settings.mass * length / railNodeCount)
  local frame = record.meshFrame
  local center = vec3((bounds.min.x + bounds.max.x) / 2, (bounds.min.y + bounds.max.y) / 2, 0)
  local position = frame.pos + globalDestruction_engine.localToWorldVector(frame, center)
  -- cialo ma dlugosc wzdluz osi X, model moze miec ja wzdluz osi Y
  local axisY = frame.y
  if spreadY > spreadX then
    axisY = frame.x * -1
  end
  return {
    model = "gd_rail",
    variables = variables,
    frame = globalDestruction_engine.makeFrame(position, axisY, frame.z)
  }
end

-- opisuje cialo dla obiektu, przy zlych wymiarach zwraca nil i powod
local function describe(record, modeName)
  local settings = getSettings(record, modeName)
  if record.category.body == "rail" then
    return describeRail(record, settings)
  end
  return describePost(record, settings)
end

local function getPoolKey(description)
  local names = {}
  for name in pairs(description.variables) do
    table.insert(names, name)
  end
  table.sort(names)
  local parts = { description.model }
  for _, name in ipairs(names) do
    table.insert(parts, string.format("%s=%.3f", name, description.variables[name]))
  end
  return table.concat(parts, "|")
end

local function getVehicle(body)
  return be:getObjectByID(body.vehicleId)
end

local function setActive(vehicle, active)
  -- starsze wersje przyjmuja liczbe, nowsze wartosc logiczna
  local success = pcall(function() vehicle:setActive(active and 1 or 0) end)
  if not success then
    globalDestruction_engine.try("setActive", function() vehicle:setActive(active) end)
  end
end

local function spawnBody(description, center)
  bodyCounter = bodyCounter + 1
  local parkPosition = vec3(center.x + (bodyCounter % 10) * 40, center.y, center.z - parkDepth)
  local partConfig = serialize({ parts = {}, vars = description.variables })
  local startTime = os.clock()
  local vehicle = spawn.spawnVehicle(description.model, partConfig, parkPosition, quat(0, 0, 0, 1), {
    autoEnterVehicle = false,
    safeSpawn = false,
    cling = false,
    removeTraffic = false,
    vehicleName = "globalDestructionBody" .. bodyCounter
  })
  if not vehicle then
    error("cannot spawn " .. description.model)
  end
  globalDestruction_engine.reportLimited("I", "body spawn time", string.format("%.0f ms", (os.clock() - startTime) * 1000))
  -- wylacza przelaczanie na cialo klawiszem Tab
  pcall(function() vehicle.playerUsable = false end)
  pcall(function() vehicle.excludeFromMap = true end)
  local body = {
    vehicleId = vehicle:getID(),
    poolKey = getPoolKey(description),
    inUse = false,
    warmUpFrames = framesToWarmUp
  }
  bodies[body.vehicleId] = body
  return body
end

local function findIdleBody(poolKey)
  for _, body in pairs(bodies) do
    if not body.inUse and body.poolKey == poolKey then
      return body
    end
  end
  return nil
end

-- bierze cialo z puli albo tworzy nowe, drugi wynik mowi, czy powstalo nowe
local function acquire(description, center)
  local body = findIdleBody(getPoolKey(description))
  local created = false
  if not body then
    local success, spawned = globalDestruction_engine.try("spawn body", spawnBody, description, center)
    if not success then
      return nil, true
    end
    body = spawned
    created = true
  end
  body.inUse = true
  return body, created
end

local function isWarm(body)
  return body.warmUpFrames <= 0
end

local function update()
  for _, body in pairs(bodies) do
    if body.warmUpFrames > 0 then
      body.warmUpFrames = body.warmUpFrames - 1
      if body.warmUpFrames == 0 then
        local vehicle = getVehicle(body)
        if vehicle then
          setActive(vehicle, false)
        end
      end
    end
  end
end

local function getVehicleRotation(frame)
  local variant = rotationVariants[rotationVariantIndex]
  local axisY = frame.y
  if variant == "turned" or variant == "turnedInverted" then
    axisY = frame.y * -1
  end
  local rotation = quatFromDir(axisY, frame.z)
  if variant == "inverted" or variant == "turnedInverted" then
    return -rotation.x, -rotation.y, -rotation.z, rotation.w
  end
  return rotation.x, rotation.y, rotation.z, rotation.w
end

local function place(body, frame)
  local vehicle = getVehicle(body)
  if not vehicle then
    error("body vehicle is gone")
  end
  setActive(vehicle, true)
  local x, y, z, w = getVehicleRotation(frame)
  vehicle:setPositionRotation(frame.pos.x, frame.pos.y, frame.pos.z, x, y, z, w)
end

-- przod pojazdu to minus Y ukladu JBeam
local function readFrame(body)
  local vehicle = getVehicle(body)
  if not vehicle then
    return nil
  end
  local position = globalDestruction_engine.toVec3(vehicle:getPosition())
  local forward = globalDestruction_engine.toVec3(vehicle:getDirectionVector())
  local up = globalDestruction_engine.toVec3(vehicle:getDirectionVectorUp())
  return globalDestruction_engine.makeFrame(position, forward * -1, up)
end

-- zwraca false, gdy skonczyly sie warianty obrotu
local function useNextRotationVariant()
  if rotationVariantIndex >= #rotationVariants then
    return false
  end
  rotationVariantIndex = rotationVariantIndex + 1
  globalDestruction_engine.report("I", "body rotation variant: " .. rotationVariants[rotationVariantIndex])
  return true
end

local function release(body)
  local vehicle = getVehicle(body)
  if not vehicle then
    bodies[body.vehicleId] = nil
    return
  end
  globalDestruction_engine.try("park body", function()
    local position = vehicle:getPosition()
    vehicle:setPositionRotation(position.x, position.y, position.z - parkDepth, 0, 0, 0, 1)
    setActive(vehicle, false)
  end)
  body.inUse = false
end

local function deleteAll()
  for vehicleId, body in pairs(bodies) do
    globalDestruction_engine.try("delete body", function()
      local vehicle = getVehicle(body)
      if vehicle then
        vehicle:delete()
      end
    end)
    bodies[vehicleId] = nil
  end
end

-- usuwa z pamieci bez dotykania silnika, mapa jest juz zamykana
local function forgetAll()
  bodies = {}
end

local function forget(vehicleId)
  bodies[vehicleId] = nil
end

M.describe = describe
M.acquire = acquire
M.isWarm = isWarm
M.update = update
M.place = place
M.readFrame = readFrame
M.useNextRotationVariant = useNextRotationVariant
M.getRotationVariant = function() return rotationVariantIndex end
M.release = release
M.deleteAll = deleteAll
M.forgetAll = forgetAll
M.forget = forget
M.isBody = function(vehicleId) return bodies[vehicleId] ~= nil end
M.getCount = function()
  local count = 0
  for _ in pairs(bodies) do
    count = count + 1
  end
  return count
end

return M
