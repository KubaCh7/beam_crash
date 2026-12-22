-- zamienia obiekty statyczne na fizyczne wokol gracza i odwrotnie
local M = {}

M.dependencies = {
  "globalDestruction_config", "globalDestruction_engine", "globalDestruction_scanner",
  "globalDestruction_worldObjects", "globalDestruction_bodies"
}

local framesBeforeAlignmentCheck = 3
local knockedDistance = 0.25
local knockedUpDot = 0.97
local lostDistance = 400

-- rekordy zamienione na obiekty fizyczne
local activeRecords = {}
-- rekordy przygotowywane do wspolnej zamiany
local batch = nil
local time = 0
local nextSearchTime = 0
local nextBatchTime = 0
local collisionReloadNeeded = false

local function reloadCollision()
  local success, milliseconds = globalDestruction_engine.reloadCollision()
  if success then
    globalDestruction_engine.reportLimited("I", "collision reload time", string.format("%.0f ms", milliseconds))
  end
  collisionReloadNeeded = false
end

local function removeFromActive(record)
  for index, activeRecord in ipairs(activeRecords) do
    if activeRecord == record then
      table.remove(activeRecords, index)
      return
    end
  end
end

local function dropPhysics(record)
  if record.body then
    globalDestruction_bodies.release(record.body)
    record.body = nil
  end
  globalDestruction_worldObjects.deleteVisual(record)
end

local function skipRecord(record, reason)
  dropPhysics(record)
  if record.originalHidden then
    globalDestruction_worldObjects.restoreOriginal(record)
    collisionReloadNeeded = true
  end
  record.state = "skipped"
  removeFromActive(record)
  globalDestruction_engine.reportLimited("W", "object skipped", reason .. " (" .. record.shape .. ")")
end

local function returnToStatic(record)
  dropPhysics(record)
  if globalDestruction_worldObjects.restoreOriginal(record) then
    record.state = "static"
  else
    record.state = "skipped"
  end
  collisionReloadNeeded = true
  removeFromActive(record)
end

-- sprzata przewrocony obiekt, oryginal wraca dopiero po wylaczeniu moda
local function clearKnocked(record)
  dropPhysics(record)
  record.state = "cleared"
  removeFromActive(record)
end

-- zwraca true, gdy powstalo nowe cialo, wtedy klatka jest juz droga
local function prepareRecord(record, center)
  local success = globalDestruction_engine.try("prepare visual", globalDestruction_worldObjects.prepareVisual, record)
  if not success then
    skipRecord(record, "visual failed")
    return false
  end
  local description, reason = globalDestruction_bodies.describe(record, M.modeName)
  if not description then
    skipRecord(record, reason)
    return false
  end
  local body, created = globalDestruction_bodies.acquire(description, center)
  if not body then
    skipRecord(record, "body failed")
    return created
  end
  record.body = body
  record.bodyFrame = description.frame
  record.meshOffset = globalDestruction_engine.toRelativeFrame(description.frame, record.meshFrame)
  record.state = "prepared"
  return created
end

local function placeBody(record)
  globalDestruction_bodies.place(record.body, record.bodyFrame)
  record.rotationVariant = globalDestruction_bodies.getRotationVariant()
  record.framesSincePlaced = 0
end

local function placeRecord(record)
  globalDestruction_worldObjects.showVisual(record)
  placeBody(record)
  record.state = "placed"
end

local function isBatchWarm()
  for _, record in ipairs(batch.prepared) do
    if record.body and not globalDestruction_bodies.isWarm(record.body) then
      return false
    end
  end
  return true
end

-- kolejnosc jest wazna: najpierw znika stara kolizja, potem wchodzi cialo
local function commitBatch()
  local hiddenRecords = {}
  for _, record in ipairs(batch.prepared) do
    if record.state == "prepared" then
      if globalDestruction_worldObjects.hideOriginal(record) then
        table.insert(hiddenRecords, record)
      else
        skipRecord(record, "original cannot be hidden")
      end
    end
  end
  batch = nil
  if #hiddenRecords == 0 then
    return
  end
  reloadCollision()
  for _, record in ipairs(hiddenRecords) do
    table.insert(activeRecords, record)
    if not globalDestruction_engine.try("place body", placeRecord, record) then
      skipRecord(record, "body cannot be placed")
    end
  end
  nextBatchTime = time + globalDestruction_config.batchInterval
end

local function updateBatch(center)
  while #batch.waiting > 0 do
    local record = table.remove(batch.waiting, 1)
    local created = prepareRecord(record, center)
    if record.state == "prepared" then
      table.insert(batch.prepared, record)
    end
    if created then
      return
    end
  end
  if isBatchWarm() then
    commitBatch()
  end
end

local function startBatch(center)
  local freeSlots = globalDestruction_config.maxActiveObjects - #activeRecords
  local limit = math.min(freeSlots, globalDestruction_config.batchSize)
  if limit <= 0 then
    return
  end
  local candidates = globalDestruction_scanner.findNearby(center, globalDestruction_config.activationRadius)
  if #candidates == 0 then
    return
  end
  batch = { waiting = {}, prepared = {} }
  for index = 1, math.min(limit, #candidates) do
    table.insert(batch.waiting, candidates[index].record)
  end
end

local function checkAlignment(record)
  local frame = globalDestruction_bodies.readFrame(record.body)
  if not frame then
    skipRecord(record, "body vanished")
    return
  end
  if globalDestruction_engine.framesAligned(frame, record.bodyFrame, 0.98) then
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
  local moved = frame.pos:distance(record.bodyFrame.pos) > knockedDistance
  local tilted = frame.z:dot(record.bodyFrame.z) < knockedUpDot
  return moved or tilted
end

local function updateActiveRecord(record, playerPosition)
  local frame = globalDestruction_bodies.readFrame(record.body)
  if not frame then
    clearKnocked(record)
    return
  end
  local distanceToPlayer = frame.pos:distance(playerPosition)
  if record.state == "active" and isKnocked(record, frame) then
    record.state = "knocked"
    record.knockedTime = time
  end
  if record.state == "knocked" then
    globalDestruction_worldObjects.moveVisual(record, globalDestruction_engine.fromRelativeFrame(frame, record.meshOffset))
    local isOld = time - record.knockedTime > globalDestruction_config.cleanupSeconds
    local isFar = distanceToPlayer > globalDestruction_config.cleanupMinDistance
    local isLost = frame.pos:distance(record.bodyFrame.pos) > lostDistance
    if (isOld and isFar) or isLost then
      clearKnocked(record)
    end
    return
  end
  if distanceToPlayer > globalDestruction_config.releaseRadius then
    returnToStatic(record)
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
    if record.state == "placed" then
      success = globalDestruction_engine.try("check placed body", updatePlacedRecord, record)
    else
      success = globalDestruction_engine.try("update object", updateActiveRecord, record, playerPosition)
    end
    if not success then
      skipRecord(record, "update failed")
    end
  end
end

local function updateSearch(deltaTime, playerPosition, playerVelocity)
  time = time + deltaTime
  globalDestruction_bodies.update()
  local center = getSearchCenter(playerPosition, playerVelocity)
  if batch then
    updateBatch(center)
    return
  end
  if time < nextBatchTime or time < nextSearchTime then
    return
  end
  nextSearchTime = time + globalDestruction_config.searchInterval
  startBatch(center)
  if not batch and collisionReloadNeeded then
    reloadCollision()
    nextBatchTime = time + globalDestruction_config.batchInterval
  end
end

local function forgetAll()
  activeRecords = {}
  batch = nil
  time = 0
  nextSearchTime = 0
  nextBatchTime = 0
  collisionReloadNeeded = false
  globalDestruction_bodies.forgetAll()
end

-- przywraca caly swiat do wersji statycznej
local function restoreAll()
  local restoredCount = 0
  local failedCount = 0
  for _, record in ipairs(globalDestruction_scanner.getRecords()) do
    record.body = nil
    globalDestruction_worldObjects.deleteVisual(record)
    if record.originalHidden then
      if globalDestruction_worldObjects.restoreOriginal(record) then
        restoredCount = restoredCount + 1
      else
        failedCount = failedCount + 1
      end
    end
    record.state = "static"
  end
  globalDestruction_bodies.deleteAll()
  if restoredCount > 0 or collisionReloadNeeded then
    reloadCollision()
  end
  forgetAll()
  globalDestruction_engine.report("I", "world restored, objects: " .. restoredCount .. ", failed: " .. failedCount)
end

local function onBodyDestroyed(vehicleId)
  globalDestruction_bodies.forget(vehicleId)
end

M.modeName = "arcade"
M.updateObjects = updateObjects
M.updateSearch = updateSearch
M.restoreAll = restoreAll
M.forgetAll = forgetAll
M.onBodyDestroyed = onBodyDestroyed
M.getActiveCount = function() return #activeRecords end

return M
