-- znajduje na mapie obiekty pasujace do slow kluczowych
local M = {}

M.dependencies = { "globalDestruction_config", "globalDestruction_engine" }

local cellSize = 50

local records = {}
local cells = {}
local infoByShape = {}
local scanRoutine = nil

local function getFileName(path)
  local fileName = string.match(path, "([^/\\]+)$") or path
  return string.lower(fileName)
end

local function containsAny(text, keywords)
  for _, keyword in ipairs(keywords) do
    if string.find(text, keyword, 1, true) then
      return true
    end
  end
  return false
end

-- zwraca kategorie dla sciezki modelu albo nil
local function classifyShape(shapePath)
  local fileName = getFileName(shapePath)
  for _, category in ipairs(globalDestruction_config.categories) do
    if containsAny(fileName, category.keywords) then
      return category
    end
  end
  return nil
end

local function isExcluded(shapePath)
  -- "street" zawiera "tree", wiec znika przed sprawdzeniem wykluczen
  local nameWithoutStreet = string.gsub(getFileName(shapePath), "street", "")
  return containsAny(nameWithoutStreet, globalDestruction_config.excludedKeywords)
end

-- mowi, co wiadomo o modelu z samej nazwy
local function getShapeInfo(shapePath)
  local info = infoByShape[shapePath]
  if not info then
    info = {
      excluded = isExcluded(shapePath),
      category = classifyShape(shapePath),
      canGuess = not containsAny(getFileName(shapePath), globalDestruction_config.excludedWhenGuessing),
      count = 0
    }
    infoByShape[shapePath] = info
  end
  return info
end

-- true, gdy model warto zmierzyc
local function isCandidate(info)
  return not info.excluded and (info.category ~= nil or info.canGuess)
end

local function getCellKey(cellX, cellY)
  return cellX .. ":" .. cellY
end

local function addToGrid(record)
  local cellX = math.floor(record.center.x / cellSize)
  local cellY = math.floor(record.center.y / cellSize)
  local key = getCellKey(cellX, cellY)
  if not cells[key] then
    cells[key] = {}
  end
  table.insert(cells[key], record)
end

local function checkStaticObject(reference)
  local object = globalDestruction_engine.findSceneObject(reference)
  if not object then
    return
  end
  local shapePath = tostring(object:getField("shapeName", 0) or "")
  if shapePath == "" then
    return
  end
  local info = getShapeInfo(shapePath)
  info.count = info.count + 1
  if not isCandidate(info) or object:isHidden() then
    return
  end
  -- ozdoba bez kolizji nie jest przeszkoda, chyba ze wskazuje na nia nazwa
  if not info.category and object:getField("collisionType", 0) == "None" then
    return
  end
  table.insert(records, {
    kind = "static",
    state = "found",
    objectId = object:getID(),
    shape = shapePath,
    position = globalDestruction_engine.toVec3(object:getPosition())
  })
end

local function isForestItemSolid(itemData)
  local success, value = pcall(function() return itemData:getField("collidable", 0) end)
  return not success or (value ~= "0" and value ~= "false")
end

local function checkForestItem(item)
  local itemData = item:getData()
  local shapePath = tostring(itemData:getShapeFile() or "")
  if shapePath == "" then
    return
  end
  local info = getShapeInfo(shapePath)
  info.count = info.count + 1
  if not isCandidate(info) then
    return
  end
  if info.solid == nil then
    info.solid = isForestItemSolid(itemData)
  end
  if not info.category and not info.solid then
    return
  end
  table.insert(records, {
    kind = "forest",
    state = "found",
    item = item,
    shape = shapePath,
    position = globalDestruction_engine.toVec3(item:getPosition())
  })
end

local function getForestData()
  local forest = nil
  if core_forest and core_forest.getForestObject then
    forest = core_forest.getForestObject()
  end
  if not forest then
    forest = scenetree.findObject("theForest")
  end
  if not forest then
    return nil
  end
  return forest:getData()
end

-- zostawia tylko rekordy gotowe do uzycia i uklada je w siatke
local function keepReadyRecords()
  local readyRecords = {}
  local countByCategory = {}
  cells = {}
  for _, record in ipairs(records) do
    if record.state == "static" then
      table.insert(readyRecords, record)
      addToGrid(record)
      local label = record.category.name .. "/" .. record.kind
      countByCategory[label] = (countByCategory[label] or 0) + 1
    end
  end
  records = readyRecords
  globalDestruction_engine.report("I", "destructible objects: " .. #records)
  for label, count in pairs(countByCategory) do
    globalDestruction_engine.report("I", "  " .. label .. ": " .. count)
  end
end

local function checkList(label, list, checkEntry)
  for index, entry in ipairs(list) do
    globalDestruction_engine.try(label, checkEntry, entry)
    if index % globalDestruction_config.scanItemsPerFrame == 0 then
      coroutine.yield()
    end
  end
end

local function runScan()
  local _, staticObjects = globalDestruction_engine.try("list TSStatic", function()
    return scenetree.findClassObjects("TSStatic")
  end)
  checkList("check TSStatic", staticObjects or {}, checkStaticObject)
  local _, forestItems = globalDestruction_engine.try("list forest items", function()
    local forestData = getForestData()
    if not forestData then
      return {}
    end
    return forestData:getItems()
  end)
  checkList("check forest item", forestItems or {}, checkForestItem)
  globalDestruction_engine.report("I", "scan finished, objects to measure: " .. #records)
end

local function clear()
  records = {}
  cells = {}
  infoByShape = {}
  scanRoutine = nil
end

local function start()
  clear()
  scanRoutine = coroutine.create(runScan)
end

-- zwraca true, gdy skan jest skonczony
local function update()
  if not scanRoutine then
    return true
  end
  local success, message = coroutine.resume(scanRoutine)
  if not success then
    globalDestruction_engine.report("E", "scan failed: " .. tostring(message))
    scanRoutine = nil
    return true
  end
  if coroutine.status(scanRoutine) == "dead" then
    scanRoutine = nil
    return true
  end
  return false
end

-- zwraca stojace obiekty bez ciala w promieniu, od najblizszego
local function findNearby(center, radius)
  local found = {}
  local minCellX = math.floor((center.x - radius) / cellSize)
  local maxCellX = math.floor((center.x + radius) / cellSize)
  local minCellY = math.floor((center.y - radius) / cellSize)
  local maxCellY = math.floor((center.y + radius) / cellSize)
  for cellX = minCellX, maxCellX do
    for cellY = minCellY, maxCellY do
      local cell = cells[getCellKey(cellX, cellY)] or {}
      for _, record in ipairs(cell) do
        local distance = record.center:distance(center)
        if record.state == "static" and distance <= radius then
          table.insert(found, { record = record, distance = distance })
        end
      end
    end
  end
  table.sort(found, function(first, second) return first.distance < second.distance end)
  return found
end

-- zapisuje liste modeli z mapy, pomaga dobrac slowa kluczowe
local function writeShapeReport(filePath)
  local report = {}
  for shapePath, info in pairs(infoByShape) do
    table.insert(report, {
      shape = shapePath,
      count = info.count,
      category = info.resolvedName or "none",
      size = info.size
    })
  end
  table.sort(report, function(first, second) return first.shape < second.shape end)
  jsonWriteFile(filePath, report, true)
  return #report
end

M.classifyShape = classifyShape
M.isExcluded = isExcluded
M.getShapeInfo = getShapeInfo
M.keepReadyRecords = keepReadyRecords
M.getForestData = getForestData
M.start = start
M.update = update
M.clear = clear
M.findNearby = findNearby
M.getRecords = function() return records end
M.writeShapeReport = writeShapeReport

return M
