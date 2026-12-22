-- chowa oryginaly pod ziemie, przywraca je i tworzy ruchome kopie wizualne
local M = {}

M.dependencies = { "globalDestruction_config", "globalDestruction_engine", "globalDestruction_scanner" }

local hiddenDepth = 2000
local visualCounter = 0
-- wymiary modelu nie zmieniaja sie, wiec mierzy kazdy ksztalt i skale raz
local boundsByShape = {}

local function getHiddenPosition(position)
  return vec3(position.x, position.y, position.z - hiddenDepth)
end

local function updateForestItem(record, matrix)
  local forestData = globalDestruction_scanner.getForestData()
  local item = record.item
  local currentPosition = item:getPosition()
  local updated = forestData:updateItem(item:getKey(), currentPosition, item:getData(), matrix, item:getScale())
  -- silnik moze zwrocic nowy element zamiast zmienic stary
  if type(updated) == "userdata" or type(updated) == "table" then
    record.item = updated
  end
end

local function moveOriginal(record, position)
  if record.kind == "static" then
    local object = scenetree.findObjectById(record.objectId)
    if not object then
      error("static object is gone: " .. record.shape)
    end
    object:setPosition(globalDestruction_engine.toPoint(position))
    return
  end
  local matrix = record.item:getTransform()
  matrix:setPosition(globalDestruction_engine.toPoint(position))
  updateForestItem(record, matrix)
end

local function hideOriginal(record)
  local success = globalDestruction_engine.try("hide original", moveOriginal, record, getHiddenPosition(record.position))
  if success then
    record.originalHidden = true
  end
  return success
end

local function restoreOriginal(record)
  if not record.originalHidden then
    return true
  end
  local success = globalDestruction_engine.try("restore original", moveOriginal, record, record.position)
  if success then
    record.originalHidden = false
  end
  return success
end

local function readOriginalFrame(record)
  if record.kind == "static" then
    local object = scenetree.findObjectById(record.objectId)
    return globalDestruction_engine.getObjectFrame(object)
  end
  return globalDestruction_engine.readFrameFromMatrix(record.item:getTransform(), record.position)
end

local function readOriginalScale(record)
  if record.kind == "static" then
    local object = scenetree.findObjectById(record.objectId)
    return globalDestruction_engine.toVec3(object:getScale())
  end
  local scale = record.item:getScale()
  if type(scale) == "number" then
    return vec3(scale, scale, scale)
  end
  return globalDestruction_engine.toVec3(scale)
end

local function copyLook(record, visual)
  if record.kind ~= "static" then
    return
  end
  local original = scenetree.findObjectById(record.objectId)
  for _, fieldName in ipairs({ "skin", "useInstanceRenderData", "instanceColor", "instanceColor1", "instanceColor2" }) do
    local value = original:getField(fieldName, 0)
    if value and value ~= "" then
      visual:setField(fieldName, 0, value)
    end
  end
end

local function createVisual(record)
  local visual = createObject("TSStatic")
  if not visual then
    error("cannot create TSStatic for " .. record.shape)
  end
  visualCounter = visualCounter + 1
  visual:setField("shapeName", 0, record.shape)
  visual:setField("collisionType", 0, "None")
  visual:setField("decalType", 0, "None")
  visual:setField("dynamic", 0, "1")
  copyLook(record, visual)
  visual.canSave = false
  visual:registerObject("globalDestructionVisual" .. visualCounter)
  visual:setScale(globalDestruction_engine.toPoint(readOriginalScale(record)))
  return visual
end

-- mierzy model bez obrotu, wiec swiatowy box ma osie modelu
local function measureVisual(record, visual)
  local scale = readOriginalScale(record)
  local cacheKey = string.format("%s|%.2f|%.2f|%.2f", record.shape, scale.x, scale.y, scale.z)
  if boundsByShape[cacheKey] then
    return boundsByShape[cacheKey]
  end
  local position = getHiddenPosition(record.position)
  visual:setPosRot(position.x, position.y, position.z, 0, 0, 0, 1)
  local box = visual:getWorldBox()
  local bounds = {
    min = globalDestruction_engine.toVec3(box.minExtents) - position,
    max = globalDestruction_engine.toVec3(box.maxExtents) - position
  }
  boundsByShape[cacheKey] = bounds
  return bounds
end

-- tworzy ukryta kopie i zapisuje w rekordzie jej wymiary i polozenie
local function prepareVisual(record)
  record.meshFrame = readOriginalFrame(record)
  local visual = createVisual(record)
  record.visualId = visual:getID()
  record.bounds = measureVisual(record, visual)
  visual:setHidden(true)
end

local function showVisual(record)
  local visual = scenetree.findObjectById(record.visualId)
  globalDestruction_engine.setObjectFrame(visual, record.meshFrame)
  visual:setHidden(false)
end

local function moveVisual(record, frame)
  local visual = scenetree.findObjectById(record.visualId)
  if visual then
    globalDestruction_engine.setObjectFrame(visual, frame)
  end
end

local function deleteVisual(record)
  if not record.visualId then
    return
  end
  globalDestruction_engine.try("delete visual", function()
    local visual = scenetree.findObjectById(record.visualId)
    if visual then
      visual:delete()
    end
  end)
  record.visualId = nil
end

M.hideOriginal = hideOriginal
M.restoreOriginal = restoreOriginal
M.prepareVisual = prepareVisual
M.showVisual = showVisual
M.moveVisual = moveVisual
M.deleteVisual = deleteVisual

return M
