-- robi cala ciezka prace raz, zeby jazda byla plynna
local M = {}

M.dependencies = {
  "globalDestruction_config", "globalDestruction_engine", "globalDestruction_scanner",
  "globalDestruction_shapes", "globalDestruction_worldObjects", "globalDestruction_bodies",
  "globalDestruction_planner", "globalDestruction_collisionCheck"
}

-- silnik przebudowuje kolizje w tle, wiec czeka na wynik
local minFramesAfterReload = 3
local maxFramesAfterReload = 180

local routine = nil
local progressText = ""
-- true, gdy kolizja mapy nie zawiera obiektow moda
local collisionRemoved = false
local collisionText = nil

local function resolveRecord(record)
  local info = globalDestruction_scanner.getShapeInfo(record.shape)
  local category = globalDestruction_shapes.resolveCategory(info.category, record.bounds, info.canGuess)
  info.size = globalDestruction_shapes.describeSize(record.bounds)
  if not category then
    record.state = "skipped"
    record.reason = "unknown size " .. info.size
    return
  end
  info.resolvedName = category.name
  record.category = category
  record.state = "static"
end

local function measureRecords(records)
  local measuredShapes = 0
  for index, record in ipairs(records) do
    local success, isNewShape = globalDestruction_engine.try("measure object", globalDestruction_worldObjects.measureRecord, record)
    if success then
      resolveRecord(record)
    else
      record.state = "skipped"
      record.reason = "model cannot be measured"
    end
    if isNewShape then
      measuredShapes = measuredShapes + 1
    end
    local shapesDone = isNewShape and measuredShapes % globalDestruction_config.measuredShapesPerFrame == 0
    if shapesDone or index % globalDestruction_config.prepareItemsPerFrame == 0 then
      progressText = string.format("Measuring objects: %d%%", index / #records * 100)
      coroutine.yield()
    end
  end
end

local function describeRecords(records, modeName)
  for index, record in ipairs(records) do
    if record.state == "static" then
      record.description = globalDestruction_bodies.describe(record, modeName)
    end
    if index % globalDestruction_config.prepareItemsPerFrame == 0 then
      coroutine.yield()
    end
  end
end

local function spawnPool(records, center)
  local plan = globalDestruction_planner.planPool(records)
  for index, description in ipairs(plan) do
    progressText = string.format("Creating physics bodies: %d / %d", index, #plan)
    globalDestruction_engine.try("spawn body", globalDestruction_bodies.spawnBody, description, center)
    coroutine.yield()
  end
  while not globalDestruction_bodies.isAllWarm() do
    coroutine.yield()
  end
  globalDestruction_engine.report("I", "physics bodies: " .. globalDestruction_bodies.getCount() .. " of " .. #plan)
end

-- obiekt bez pasujacego ciala zachowuje zwykla kolizje
local function dropUnsuitable(records)
  local droppedCount = 0
  local suitableByKey = {}
  for _, record in ipairs(records) do
    if record.state == "static" then
      local key = record.description.poolKey
      if suitableByKey[key] == nil then
        suitableByKey[key] = globalDestruction_bodies.hasSuitableBody(record.description)
      end
      if not suitableByKey[key] then
        record.state = "skipped"
        record.reason = "no suitable body"
        droppedCount = droppedCount + 1
      end
    end
  end
  if droppedCount > 0 then
    globalDestruction_engine.report("I", "objects left static, no suitable body: " .. droppedCount)
  end
end

-- stawia kopie bez kolizji i chowa oryginal pod ziemia
local function replaceWithCopies(records)
  for index, record in ipairs(records) do
    if not globalDestruction_worldObjects.replaceWithCopy(record) then
      record.state = "skipped"
    end
    if index % globalDestruction_config.copiesPerFrame == 0 then
      progressText = string.format("Preparing objects: %d%%", index / #records * 100)
      coroutine.yield()
    end
  end
end

-- czeka, az promien przestanie trafiac w schowane obiekty
local function waitForCollision()
  local solidCount = 0
  for frame = 1, maxFramesAfterReload do
    coroutine.yield()
    if frame >= minFramesAfterReload then
      solidCount = globalDestruction_collisionCheck.countSolid()
      if solidCount == 0 then
        break
      end
    end
  end
  return solidCount
end

-- kolizja oryginalu schodzi pod ziemie razem z nim, a kopia nigdy jej nie ma
local function removeCollision(records)
  globalDestruction_collisionCheck.remember(records)
  replaceWithCopies(records)
  progressText = "Reloading collision"
  coroutine.yield()
  collisionRemoved = true
  local success, milliseconds = globalDestruction_engine.reloadCollision()
  if success then
    globalDestruction_engine.report("I", string.format("collision reloaded once: %.0f ms", milliseconds))
  end
  local solidCount = waitForCollision()
  local level = solidCount == 0 and "I" or "W"
  local sampleCount = globalDestruction_collisionCheck.getSampleCount()
  collisionText = string.format("%d of %d still solid", solidCount, sampleCount)
  if sampleCount == 0 then
    collisionText = "not measured"
  end
  globalDestruction_engine.report(level, "collision check: " .. collisionText)
end

local function runFull(modeName, center)
  local records = globalDestruction_scanner.getRecords()
  measureRecords(records)
  describeRecords(records, modeName)
  spawnPool(records, center)
  dropUnsuitable(records)
  globalDestruction_scanner.keepReadyRecords()
  local readyRecords = globalDestruction_scanner.getRecords()
  if #readyRecords > 0 then
    removeCollision(readyRecords)
  end
end

local function runModeChange(modeName, center)
  local records = globalDestruction_scanner.getRecords()
  describeRecords(records, modeName)
  spawnPool(records, center)
end

local function start(modeName, center)
  progressText = "Preparing"
  routine = coroutine.create(function() runFull(modeName, center) end)
end

-- kolizja jest juz usunieta, wiec wymienia tylko ciala
local function startModeChange(modeName, center)
  progressText = "Preparing"
  routine = coroutine.create(function() runModeChange(modeName, center) end)
end

-- zwraca true, gdy przygotowanie jest skonczone, drugi wynik mowi, czy sie udalo
local function update()
  if not routine then
    return true, true
  end
  globalDestruction_bodies.update()
  local success, message = coroutine.resume(routine)
  if not success then
    routine = nil
    globalDestruction_engine.report("E", "preparation failed: " .. tostring(message))
    return true, false
  end
  if coroutine.status(routine) == "dead" then
    routine = nil
    return true, true
  end
  return false, true
end

local function cancel()
  routine = nil
  collisionRemoved = false
  collisionText = nil
  globalDestruction_collisionCheck.clear()
end

M.start = start
M.startModeChange = startModeChange
M.update = update
M.cancel = cancel
M.isCollisionRemoved = function() return collisionRemoved end
M.getCollisionText = function() return collisionText end
M.getProgressText = function() return progressText end

return M
