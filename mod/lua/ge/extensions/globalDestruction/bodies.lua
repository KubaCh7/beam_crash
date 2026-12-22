-- zarzadza pula niewidocznych cial JBeam, ktore licza fizyke
local M = {}

M.dependencies = { "globalDestruction_config", "globalDestruction_engine", "globalDestruction_shapes" }

local parkDepth = 1500
local framesToWarmUp = 5
local bodyCounter = 0
local bodies = {}
-- warianty obrotu pojazdu, przelacza sie na kolejny, gdy cialo stoi krzywo
local rotationVariants = { "direct", "inverted", "turned", "turnedInverted" }
local rotationVariantIndex = 1

-- malo rozmiarow oznacza malo roznych cial, wiec pula pasuje do wielu obiektow
local sizeSteps = {
  postHeight = { 1, 1.5, 2.5, 4, 6, 9, 13 },
  postThickness = { 0.12, 0.2 },
  railHalfLength = { 0.2, 0.35, 0.6, 1, 1.5, 2, 3, 4.5, 6.5, 9 },
  railThickness = { 0.12, 0.2, 0.4, 0.8 },
  railHeight = { 0.5, 0.8, 1.1, 1.6, 2.2, 3 }
}
-- cialo nie moze byc duzo wieksze od obiektu, bo auto uderza w powietrze
local comparedVariables = { "$gd_height", "$gd_length", "$gd_thick" }
local maxSizeRatio = 1.4
local minSizeRatio = 0.3

-- zwraca krok najblizszy wartosci, liczac stosunkiem, a nie roznica
local function pickStep(value, steps)
  local bestStep = steps[1]
  local bestRatio = math.huge
  for _, step in ipairs(steps) do
    local ratio = math.max(step / value, value / step)
    if ratio < bestRatio then
      bestRatio = ratio
      bestStep = step
    end
  end
  return bestStep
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
  local size = globalDestruction_shapes.measure(record.bounds)
  local postNodeCount = 20
  local variables = {
    ["$gd_thick"] = pickStep(math.max(size.thin / 2, 0.05), sizeSteps.postThickness),
    ["$gd_height"] = pickStep(size.height, sizeSteps.postHeight),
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

-- box liczy mase z objetosci, rail z dlugosci
local function getRailMass(record, settings, halfLength, halfThickness, height)
  if record.category.body == "box" then
    local volume = halfLength * 2 * halfThickness * 2 * height
    return math.max(volume * settings.mass, 5)
  end
  return math.max(settings.mass * halfLength * 2, 5)
end

local function describeRail(record, settings)
  local bounds = record.bounds
  local size = globalDestruction_shapes.measure(bounds)
  local railNodeCount = 16
  local halfLength = pickStep(size.wide / 2, sizeSteps.railHalfLength)
  local halfThickness = pickStep(math.max(size.thin / 2, 0.05), sizeSteps.railThickness)
  local height = pickStep(size.height, sizeSteps.railHeight)
  local variables = {
    ["$gd_length"] = halfLength,
    ["$gd_thick"] = halfThickness,
    ["$gd_height"] = height,
    ["$gd_strength"] = settings.strength
  }
  addStiffness(variables, getRailMass(record, settings, halfLength, halfThickness, height) / railNodeCount)
  local frame = record.meshFrame
  -- cialo ma dlugosc wzdluz osi X, model moze miec ja wzdluz osi Y
  local axisY = frame.y
  if bounds.max.y - bounds.min.y > bounds.max.x - bounds.min.x then
    axisY = frame.x * -1
  end
  return {
    model = "gd_rail",
    variables = variables,
    frame = globalDestruction_engine.makeFrame(record.center, axisY, frame.z)
  }
end

-- opisuje cialo dla zmierzonego obiektu
local function describe(record, modeName)
  local settings = getSettings(record, modeName)
  local description = nil
  if record.category.body == "post" then
    description = describePost(record, settings)
  else
    description = describeRail(record, settings)
  end
  description.poolKey = M.getPoolKey(description)
  return description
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

-- tworzy cialo pod mapa, robi to tylko podczas przygotowania
local function spawnBody(description, center)
  bodyCounter = bodyCounter + 1
  local parkPosition = vec3(center.x + (bodyCounter % 10) * 40, center.y + math.floor(bodyCounter / 10) * 40, center.z - parkDepth)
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
    model = description.model,
    variables = description.variables,
    poolKey = description.poolKey,
    parkPosition = parkPosition,
    inUse = false,
    warmUpFrames = framesToWarmUp
  }
  bodies[body.vehicleId] = body
  return body
end

-- zwraca kare za niedopasowanie albo nil, gdy cialo sie nie nadaje
local function compareBody(body, description)
  if body.model ~= description.model then
    return nil
  end
  if body.poolKey == description.poolKey then
    return 0
  end
  local penalty = 1
  for _, name in ipairs(comparedVariables) do
    local wanted = description.variables[name]
    if wanted then
      local ratio = body.variables[name] / wanted
      if ratio > maxSizeRatio or ratio < minSizeRatio then
        return nil
      end
      penalty = penalty + math.abs(math.log(ratio))
    end
  end
  local strengthRatio = body.variables["$gd_strength"] / description.variables["$gd_strength"]
  return penalty + math.abs(math.log(strengthRatio))
end

local function fits(body, description)
  return compareBody(body, description) ~= nil
end

local function findBestBody(description, isAllowed)
  local bestBody = nil
  local bestPenalty = math.huge
  for _, body in pairs(bodies) do
    local penalty = isAllowed(body) and compareBody(body, description)
    if penalty and penalty < bestPenalty then
      bestPenalty = penalty
      bestBody = body
    end
  end
  return bestBody
end

-- bierze z puli najlepiej pasujace wolne cialo
local function acquire(description)
  local body = findBestBody(description, function(candidate) return not candidate.inUse end)
  if body then
    body.inUse = true
  end
  return body
end

-- mowi, czy w puli istnieje cialo pasujace do opisu
local function hasSuitableBody(description)
  return findBestBody(description, function() return true end) ~= nil
end

local function isAllWarm()
  for _, body in pairs(bodies) do
    if body.warmUpFrames > 0 then
      return false
    end
  end
  return true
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
    local position = body.parkPosition
    vehicle:setPositionRotation(position.x, position.y, position.z, 0, 0, 0, 1)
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
M.getPoolKey = getPoolKey
M.spawnBody = spawnBody
M.acquire = acquire
M.fits = fits
M.hasSuitableBody = hasSuitableBody
M.isAllWarm = isAllWarm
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
