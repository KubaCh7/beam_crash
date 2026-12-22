-- mowi, w co uderzyl gracz i dlaczego obiekt nie pekl
local M = {}

M.dependencies = {
  "globalDestruction_engine", "globalDestruction_scanner", "globalDestruction_collisionCheck"
}

local sampleSeconds = 0.15
-- taka zmiana predkosci w metrach na sekunde oznacza uderzenie
local impactSpeedChange = 5
-- cialo potrzebuje chwili, zeby peknac
local reportDelay = 0.4
local searchRadius = 7
local maxLoggedObjects = 4

local previousVelocity = nil
local timeSinceSample = 0
local timeToReport = nil
local impactPosition = nil
local lastText = nil

local function getShortName(shapePath)
  return string.match(shapePath, "([^/\\]+)$") or shapePath
end

local function describeRecord(record)
  if record.state == "knocked" or record.state == "settled" or record.state == "cleared" then
    return "destroyed"
  end
  local success, hitDistance = globalDestruction_engine.try("collision ray", globalDestruction_collisionCheck.castAtRecord, record)
  if success and hitDistance then
    return "map collision is still there, state " .. record.state
  end
  if record.state == "active" or record.state == "placed" then
    return "physics body did not break"
  end
  return "no physics body, state " .. record.state
end

local function collectNearby()
  local nearby = {}
  for _, found in ipairs(globalDestruction_scanner.findAll(impactPosition, searchRadius)) do
    table.insert(nearby, { distance = found.distance, shape = found.record.shape, reason = describeRecord(found.record) })
  end
  for _, found in ipairs(globalDestruction_scanner.findLeftStatic(impactPosition, searchRadius)) do
    table.insert(nearby, { distance = found.distance, shape = found.record.shape, reason = found.record.reason })
  end
  table.sort(nearby, function(first, second) return first.distance < second.distance end)
  return nearby
end

local function writeReport()
  local nearby = collectNearby()
  if #nearby == 0 then
    lastText = "nothing known nearby"
    globalDestruction_engine.report("I", "impact: no scanned object within " .. searchRadius .. " m")
    return
  end
  lastText = getShortName(nearby[1].shape) .. "\n" .. nearby[1].reason
  for index = 1, math.min(#nearby, maxLoggedObjects) do
    local entry = nearby[index]
    globalDestruction_engine.report("I", string.format("impact: %.1f m, %s, %s", entry.distance, entry.shape, entry.reason))
  end
end

local function isImpact(velocity)
  return previousVelocity ~= nil and (velocity - previousVelocity):length() > impactSpeedChange
end

local function update(deltaTime, position, velocity, forward)
  if timeToReport then
    timeToReport = timeToReport - deltaTime
    if timeToReport <= 0 then
      timeToReport = nil
      previousVelocity = nil
      writeReport()
    end
    return
  end
  timeSinceSample = timeSinceSample + deltaTime
  if timeSinceSample < sampleSeconds then
    return
  end
  timeSinceSample = 0
  if isImpact(velocity) then
    timeToReport = reportDelay
    -- auto uderza przodem albo tylem, zaleznie od kierunku jazdy
    local travelsForward = previousVelocity:dot(forward) >= 0
    impactPosition = position + forward * (travelsForward and 2 or -2)
  end
  previousVelocity = velocity
end

local function clear()
  previousVelocity = nil
  timeSinceSample = 0
  timeToReport = nil
  lastText = nil
end

M.update = update
M.clear = clear
M.getLastText = function() return lastText end

return M
