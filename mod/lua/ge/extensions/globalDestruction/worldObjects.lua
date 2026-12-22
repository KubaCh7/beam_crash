-- chowa oryginaly pod ziemie, przywraca je i tworzy ruchome kopie wizualne
local M = {}

M.dependencies = { "globalDestruction_config", "globalDestruction_engine", "globalDestruction_scanner" }

local hiddenDepth = 2000
local visualCounter = 0
-- wymiary modelu nie zmieniaja sie, wiec mierzy kazdy ksztalt raz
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

-- mierzy model bez obrotu i w skali 1, wiec swiatowy box ma osie modelu
local function measureShape(record)
  local visual = createVisual(record)
  local position = getHiddenPosition(record.position)
  visual:setScale(globalDestruction_engine.toPoint(vec3(1, 1, 1)))
  visual:setPosRot(position.x, position.y, position.z, 0, 0, 0, 1)
  local success, result = pcall(function()
    local box = visual:getWorldBox()
    return {
      min = globalDestruction_engine.toVec3(box.minExtents) - position,
      max = globalDestruction_engine.toVec3(box.maxExtents) - position
    }
  end)
  visual:delete()
  if not success then
    error(result)
  end
  return result
end

local function scaleVector(vector, scale)
  return vec3(vector.x * scale.x, vector.y * scale.y, vector.z * scale.z)
end

-- zapisuje w rekordzie uklad, wymiary i srodek, zwraca true po zmierzeniu nowego modelu
local function measureRecord(record)
  local isNewShape = boundsByShape[record.shape] == nil
  if isNewShape then
    boundsByShape[record.shape] = false
    boundsByShape[record.shape] = measureShape(record)
  end
  local shapeBounds = boundsByShape[record.shape]
  if not shapeBounds then
    error("shape cannot be measured: " .. record.shape)
  end
  local scale = readOriginalScale(record)
  record.meshFrame = readOriginalFrame(record)
  record.bounds = { min = scaleVector(shapeBounds.min, scale), max = scaleVector(shapeBounds.max, scale) }
  local middle = vec3((record.bounds.min.x + record.bounds.max.x) / 2, (record.bounds.min.y + record.bounds.max.y) / 2, 0)
  record.center = record.meshFrame.pos + globalDestruction_engine.localToWorldVector(record.meshFrame, middle)
  return isNewShape
end

-- stawia ruchoma kopie w miejscu oryginalu
local function showVisual(record)
  local visual = createVisual(record)
  record.visualId = visual:getID()
  globalDestruction_engine.setObjectFrame(visual, record.meshFrame)
end

-- gdy cos sie nie uda, oryginal zostaje na miejscu z kolizja
local function replaceWithCopy(record)
  local success = globalDestruction_engine.try("create copy", showVisual, record)
  if success and hideOriginal(record) then
    return true
  end
  M.deleteVisual(record)
  return false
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

M.restoreOriginal = restoreOriginal
M.measureRecord = measureRecord
M.replaceWithCopy = replaceWithCopy
M.moveVisual = moveVisual
M.deleteVisual = deleteVisual

return M
