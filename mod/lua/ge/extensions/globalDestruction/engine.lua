-- opakowuje wywolania silnika, kazde idzie przez pcall
local M = {}

M.dependencies = { "globalDestruction_config" }

local maxLogsPerLabel = 5
local logCounts = {}
-- nil: jeszcze nieznane, true: obrot trzeba odwrocic
local staticRotationInverted = nil

local function report(level, message)
  log(level, globalDestruction_config.logTag, message)
end

local function reportLimited(level, label, message)
  local count = (logCounts[label] or 0) + 1
  logCounts[label] = count
  if count <= maxLogsPerLabel then
    report(level, label .. ": " .. message)
  end
  if count == maxLogsPerLabel then
    report(level, label .. ": further messages are muted")
  end
end

-- zwraca true i wynik albo false, blad trafia do logu
local function try(label, action, ...)
  local success, result = pcall(action, ...)
  if not success then
    reportLimited("E", label, tostring(result))
    return false, nil
  end
  return true, result
end

local function toVec3(source)
  return vec3(source.x, source.y, source.z)
end

local function toPoint(vector)
  if Point3F then
    return Point3F(vector.x, vector.y, vector.z)
  end
  return vector
end

-- buduje uklad wspolrzednych z osi Y i Z, prostuje osie
local function makeFrame(position, axisY, axisZ)
  local cleanY = axisY:normalized()
  local axisX = cleanY:cross(axisZ):normalized()
  local cleanZ = axisX:cross(cleanY):normalized()
  return { pos = position, x = axisX, y = cleanY, z = cleanZ }
end

local function localToWorldVector(frame, vector)
  return frame.x * vector.x + frame.y * vector.y + frame.z * vector.z
end

local function worldToLocalVector(frame, vector)
  return vec3(vector:dot(frame.x), vector:dot(frame.y), vector:dot(frame.z))
end

-- zapisuje uklad child wzgledem ukladu parent
local function toRelativeFrame(parent, child)
  return {
    pos = worldToLocalVector(parent, child.pos - parent.pos),
    y = worldToLocalVector(parent, child.y),
    z = worldToLocalVector(parent, child.z)
  }
end

local function fromRelativeFrame(parent, relative)
  local position = parent.pos + localToWorldVector(parent, relative.pos)
  local axisY = localToWorldVector(parent, relative.y)
  local axisZ = localToWorldVector(parent, relative.z)
  return makeFrame(position, axisY, axisZ)
end

local function framesAligned(first, second, minimumDot)
  return first.y:dot(second.y) > minimumDot and first.z:dot(second.z) > minimumDot
end

local function readFrameFromMatrix(matrix, position)
  local axisY = toVec3(matrix:getColumn(1))
  local axisZ = toVec3(matrix:getColumn(2))
  return makeFrame(position, axisY, axisZ)
end

local function getObjectFrame(object)
  return readFrameFromMatrix(object:getTransform(), toVec3(object:getPosition()))
end

local function applyStaticRotation(object, frame, inverted)
  local rotation = quatFromDir(frame.y, frame.z)
  local x, y, z = rotation.x, rotation.y, rotation.z
  if inverted then
    x, y, z = -x, -y, -z
  end
  object:setPosRot(frame.pos.x, frame.pos.y, frame.pos.z, x, y, z, rotation.w)
end

-- sprawdza raz, w ktora strone silnik liczy obrot obiektow statycznych
local function detectStaticRotation(object, frame)
  applyStaticRotation(object, frame, false)
  local normalWorks = framesAligned(getObjectFrame(object), frame, 0.999)
  applyStaticRotation(object, frame, true)
  local invertedWorks = framesAligned(getObjectFrame(object), frame, 0.999)
  if normalWorks and not invertedWorks then
    staticRotationInverted = false
  elseif invertedWorks and not normalWorks then
    staticRotationInverted = true
  end
  if staticRotationInverted ~= nil then
    report("I", "static rotation inverted: " .. tostring(staticRotationInverted))
  end
  if not normalWorks and not invertedWorks then
    reportLimited("W", "static rotation", "no rotation variant matches the original object")
  end
  return invertedWorks and not normalWorks
end

local function setObjectFrame(object, frame)
  local inverted = staticRotationInverted
  if inverted == nil then
    inverted = detectStaticRotation(object, frame)
  end
  applyStaticRotation(object, frame, inverted)
end

-- przeladowuje kolizje mapy i zwraca czas w milisekundach
local function reloadCollision()
  local startTime = os.clock()
  local success = pcall(function() be:reloadCollision(false, true) end)
  if not success then
    success = pcall(function() be:reloadCollision() end)
  end
  if not success then
    success = try("reloadStaticCollision", function() be:reloadStaticCollision(false) end)
  end
  return success, (os.clock() - startTime) * 1000
end

-- findClassObjects zwraca nazwy albo id, obsluguje oba warianty
local function findSceneObject(reference)
  local numericId = tonumber(reference)
  if numericId then
    local object = scenetree.findObjectById(numericId)
    if object then
      return object
    end
  end
  return scenetree.findObject(reference)
end

M.report = report
M.reportLimited = reportLimited
M.try = try
M.toVec3 = toVec3
M.toPoint = toPoint
M.makeFrame = makeFrame
M.localToWorldVector = localToWorldVector
M.toRelativeFrame = toRelativeFrame
M.fromRelativeFrame = fromRelativeFrame
M.framesAligned = framesAligned
M.readFrameFromMatrix = readFrameFromMatrix
M.getObjectFrame = getObjectFrame
M.setObjectFrame = setObjectFrame
M.reloadCollision = reloadCollision
M.findSceneObject = findSceneObject

return M
