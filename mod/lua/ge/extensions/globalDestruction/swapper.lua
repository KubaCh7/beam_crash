-- daje ciala obiektom wokol gracza i zabiera je dalekim, bez ruszania kolizji mapy
local M = {}

M.dependencies = {
  "globalDestruction_config", "globalDestruction_engine", "globalDestruction_scanner",
  "globalDestruction_worldObjects", "globalDestruction_bodies"
}

local framesBeforeAlignmentCheck = 3
local knockedDistance = 0.08
local knockedUpDot = 0.995
local lostDistance = 400

-- rekordy, ktore maja teraz cialo
local activeRecords = {}
-- wraki bez ciala, od najstarszego
local settledRecords = {}
-- najblizsze obiekty czekajace na cialo
local waitingRecords = {}
local time = 0
local nextSearchTime = 0

local function removeFromList(list, record)
  for index, listedRecord in ipairs(list) do
    if listedRecord == record then
      table.remove(list, index)
      return
    end
  end
end

local function dropBody(record)
  if record.body then
    globalDestruction_bodies.release(record.body)
    record.body = nil
  end
  removeFromList(activeRecords, record)
end

local function returnToStatic(record)
  dropBody(record)
  record.state = "static"
end

local function skipRecord(record, reason)
  dropBody(record)
  globalDestruction_worldObjects.deleteVisual(record)
  globalDestruction_worldObjects.restoreOriginal(record)
  record.state = "skipped"
  globalDestruction_engine.reportLimited("W", "object skipped", reason .. " (" .. record.shape .. ")")
end

-- usuwa przewrocony obiekt, oryginal wraca dopiero po wylaczeniu moda
local function clearRecord(record)
  dropBody(record)
  removeFromList(settledRecords, record)
  globalDestruction_worldObjects.deleteVisual(record)
  record.state = "cleared"
end

-- zostawia wrak na miejscu, ale oddaje jego cialo
local function settleRecord(record)
  dropBody(record)
  record.state = "settled"
  table.insert(settledRecords, record)
  if #settledRecords > globalDestruction_config.maxSettledObjects then
    clearRecord(settledRecords[1])
  end
end

local function placeBody(record)
  globalDestruction_bodies.place(record.body, record.description.frame)
  record.rotationVariant = globalDestruction_bodies.getRotationVariant()
  record.framesSincePlaced = 0
end

-- wybiera najdalszy nietkniety obiekt, a gdy go nie ma, najstarszy przewrocony
local function findBodyOwner(description, center, distance)
  local farthestRecord = nil
  local farthestDistance = distance + globalDestruction_config.takeOverDistance
  local oldestRecord = nil
  local oldestTime = time - globalDestruction_config.settleSeconds
  for _, record in ipairs(activeRecords) do
    if globalDestruction_bodies.fits(record.body, description) then
      local recordDistance = record.center:distance(center)
      if record.state == "knocked" then
        if record.knockedTime < oldestTime then
          oldestTime = record.knockedTime
          oldestRecord = record
        end
      elseif recordDistance > farthestDistance then
        farthestDistance = recordDistance
        farthestRecord = record
      end
    end
  end
  return farthestRecord or oldestRecord
end

local function acquireBody(description, center, distance)
  local body = globalDestruction_bodies.acquire(description)
  if body then
    return body
  end
  local owner = findBodyOwner(description, center, distance)
  if not owner then
    return nil
  end
  if owner.state == "knocked" then
    settleRecord(owner)
  else
    returnToStatic(owner)
  end
  return globalDestruction_bodies.acquire(description)
end

local function activateRecord(record, center)
  local body = acquireBody(record.description, center, record.center:distance(center))
  if not body then
    return
  end
  record.body = body
  record.meshOffset = globalDestruction_engine.toRelativeFrame(record.description.frame, record.meshFrame)
  record.state = "placed"
  table.insert(activeRecords, record)
  if not globalDestruction_engine.try("place body", placeBody, record) then
    skipRecord(record, "body cannot be placed")
  end
end

local function activateWaiting(center)
  local placedCount = 0
  while #waitingRecords > 0 and placedCount < globalDestruction_config.placementsPerFrame do
    local record = table.remove(waitingRecords, 1)
    if record.state == "static" then
      activateRecord(record, center)
      placedCount = placedCount + 1
    end
  end
end

local function findWaiting(center)
  waitingRecords = {}
  local candidates = globalDestruction_scanner.findNearby(center, globalDestruction_config.activationRadius)
  local limit = math.min(#candidates, globalDestruction_config.poolSize)
  for index = 1, limit do
    table.insert(waitingRecords, candidates[index].record)
  end
end

local function checkAlignment(record)
  local frame = globalDestruction_bodies.readFrame(record.body)
  if not frame then
    skipRecord(record, "body vanished")
    return
  end
  if globalDestruction_engine.framesAligned(frame, record.description.frame, 0.98) then
    record.state = "active"
    return
  end
  -- inne cialo moglo juz zmienic wariant, wtedy tylko stawia to cialo ponownie
  local variantIsCurrent = record.rotationVariant == globalDestruction_bodies.getRotationVariant()
  if variantIsCurrent and not globalDestruction_bodies.useNextRotationVariant() then
    skipRecord(record, "body rotation does not match")
    return
  end
  placeBody(record)
end

local function updatePlacedRecord(record)
  record.framesSincePlaced = record.framesSincePlaced + 1
  if record.framesSincePlaced >= framesBeforeAlignmentCheck then
    checkAlignment(record)
  end
end

local function isKnocked(record, frame)
  local startFrame = record.description.frame
  local moved = frame.pos:distance(startFrame.pos) > knockedDistance
  local tilted = frame.z:dot(startFrame.z) < knockedUpDot
  return moved or tilted
end

-- od teraz kopia chodzi za cialem
local function knockRecord(record)
  record.state = "knocked"
  record.knockedTime = time
end

local function isExpired(record, position, playerPosition)
  local isOld = time - record.knockedTime > globalDestruction_config.cleanupSeconds
  return isOld and position:distance(playerPosition) > globalDestruction_config.cleanupMinDistance
end

local function updateActiveRecord(record, playerPosition)
  local frame = globalDestruction_bodies.readFrame(record.body)
  if not frame then
    clearRecord(record)
    return
  end
  if record.state == "active" and isKnocked(record, frame) then
    knockRecord(record)
  end
  if record.state == "knocked" then
    globalDestruction_worldObjects.moveVisual(record, globalDestruction_engine.fromRelativeFrame(frame, record.meshOffset))
    record.lastPosition = frame.pos
    local isLost = frame.pos:distance(record.center) > lostDistance
    if isLost or isExpired(record, frame.pos, playerPosition) then
      clearRecord(record)
    end
    return
  end
  if record.center:distance(playerPosition) > globalDestruction_config.releaseRadius then
    returnToStatic(record)
  end
end

local function clearExpiredSettled(playerPosition)
  -- idzie od konca, bo rekordy znikaja z listy
  for index = #settledRecords, 1, -1 do
    local record = settledRecords[index]
    if isExpired(record, record.lastPosition, playerPosition) then
      clearRecord(record)
    end
  end
end

local function getSearchCenter(playerPosition, playerVelocity)
  local offset = playerVelocity * globalDestruction_config.lookAheadSeconds
  local distance = offset:length()
  if distance > globalDestruction_config.lookAheadMaxDistance then
    offset = offset * (globalDestruction_config.lookAheadMaxDistance / distance)
  end
  return playerPosition + offset
end

-- wola sie po fizyce, zeby model nie zostawal klatke za cialem
local function updateObjects(playerPosition)
  -- idzie od konca, bo rekordy moga znikac z listy
  for index = #activeRecords, 1, -1 do
    local record = activeRecords[index]
    local success = true
    if record and record.state == "placed" then
      success = globalDestruction_engine.try("check placed body", updatePlacedRecord, record)
    elseif record then
      success = globalDestruction_engine.try("update object", updateActiveRecord, record, playerPosition)
    end
    if not success then
      skipRecord(record, "update failed")
    end
  end
end

local function updateSearch(deltaTime, playerPosition, playerVelocity)
  time = time + deltaTime
  local center = getSearchCenter(playerPosition, playerVelocity)
  if time >= nextSearchTime then
    nextSearchTime = time + globalDestruction_config.searchInterval
    findWaiting(center)
    clearExpiredSettled(playerPosition)
  end
  activateWaiting(center)
end

local function forgetAll()
  activeRecords = {}
  settledRecords = {}
  waitingRecords = {}
  time = 0
  nextSearchTime = 0
  globalDestruction_bodies.forgetAll()
end

-- oddaje wszystkie ciala bez ruszania kopii, wraki zostaja tam, gdzie leza
local function releaseBodies()
  for index = #activeRecords, 1, -1 do
    local record = activeRecords[index]
    if record.state == "knocked" then
      record.lastPosition = record.lastPosition or record.center
      settleRecord(record)
    else
      returnToStatic(record)
    end
  end
  waitingRecords = {}
  globalDestruction_bodies.deleteAll()
end

-- stawia wszystkie obiekty na miejsce i usuwa ciala
local function restoreAll()
  local failedCount = 0
  for _, record in ipairs(globalDestruction_scanner.getRecords()) do
    record.body = nil
    globalDestruction_worldObjects.deleteVisual(record)
    if not globalDestruction_worldObjects.restoreOriginal(record) then
      failedCount = failedCount + 1
    end
    if record.state ~= "skipped" then
      record.state = "static"
    end
  end
  globalDestruction_bodies.deleteAll()
  forgetAll()
  globalDestruction_engine.report("I", "world restored, failed objects: " .. failedCount)
end

M.updateObjects = updateObjects
M.updateSearch = updateSearch
M.releaseBodies = releaseBodies
M.restoreAll = restoreAll
M.forgetAll = forgetAll
M.getActiveCount = function() return #activeRecords end

return M
