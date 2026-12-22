-- atrapa silnika BeamNG, tyle API, ile uzywa mod
local mock = { logs = {}, files = {}, objects = {}, vehicles = {}, nextId = 100, collisionReloads = 0, collisionPositions = {}, spawnCount = 0, toasts = {} }

local vectorMethods = {}
local vectorMeta = { __index = vectorMethods }
function vec3(x, y, z)
  return setmetatable({ x = x, y = y, z = z }, vectorMeta)
end
vectorMeta.__add = function(a, b) return vec3(a.x + b.x, a.y + b.y, a.z + b.z) end
vectorMeta.__sub = function(a, b) return vec3(a.x - b.x, a.y - b.y, a.z - b.z) end
vectorMeta.__mul = function(a, b)
  assert(type(b) == "number", "vector times non number")
  return vec3(a.x * b, a.y * b, a.z * b)
end
function vectorMethods:dot(b) return self.x * b.x + self.y * b.y + self.z * b.z end
function vectorMethods:cross(b)
  return vec3(self.y * b.z - self.z * b.y, self.z * b.x - self.x * b.z, self.x * b.y - self.y * b.x)
end
function vectorMethods:length() return math.sqrt(self:dot(self)) end
function vectorMethods:normalized() return self * (1 / self:length()) end
function vectorMethods:distance(b) return (self - b):length() end
Point3F = vec3

function quat(x, y, z, w) return { x = x, y = y, z = z, w = w } end

local function rotate(q, v)
  local axis = vec3(q.x, q.y, q.z)
  local t = axis:cross(v) * 2
  return v + t * q.w + axis:cross(t)
end

function quatFromDir(axisY, axisZ)
  local y = axisY:normalized()
  local x = y:cross(axisZ):normalized()
  local z = x:cross(y)
  local trace = x.x + y.y + z.z
  if trace > 0 then
    local s = math.sqrt(trace + 1) * 2
    return quat((y.z - z.y) / s, (z.x - x.z) / s, (x.y - y.x) / s, s / 4)
  elseif x.x > y.y and x.x > z.z then
    local s = math.sqrt(1 + x.x - y.y - z.z) * 2
    return quat(s / 4, (y.x + x.y) / s, (z.x + x.z) / s, (y.z - z.y) / s)
  elseif y.y > z.z then
    local s = math.sqrt(1 + y.y - x.x - z.z) * 2
    return quat((y.x + x.y) / s, s / 4, (z.y + y.z) / s, (z.x - x.z) / s)
  end
  local s = math.sqrt(1 + z.z - x.x - y.y) * 2
  return quat((z.x + x.z) / s, (z.y + y.z) / s, s / 4, (x.y - y.x) / s)
end

local function conjugate(q) return quat(-q.x, -q.y, -q.z, q.w) end

local function makeMatrix(rotation, position)
  local matrix = { rotation = rotation, position = position }
  function matrix:getColumn(index)
    local axes = { [0] = vec3(1, 0, 0), vec3(0, 1, 0), vec3(0, 0, 1) }
    return rotate(self.rotation, axes[index])
  end
  function matrix:setPosition(value) self.position = value end
  return matrix
end

local function takeId()
  mock.nextId = mock.nextId + 1
  return mock.nextId
end

local objectMethods = {}
local objectMeta = { __index = objectMethods }
function objectMethods:getID() return self.id end
function objectMethods:getClassName() return self.class end
function objectMethods:getField(name) return self.fields[name] or "" end
function objectMethods:setField(name, _, value)
  assert(type(value) == "string", "setField expects a string")
  self.fields[name] = value
end
function objectMethods:isHidden() return self.hidden end
function objectMethods:setHidden(value) self.hidden = value end
function objectMethods:getPosition() return self.position end
function objectMethods:setPosition(value) self.position = value end
function objectMethods:getScale() return self.scale end
function objectMethods:setScale(value) self.scale = value end
function objectMethods:getTransform() return makeMatrix(self.rotation, self.position) end
function objectMethods:setPosRot(x, y, z, qx, qy, qz, qw)
  self.position = vec3(x, y, z)
  self.rotation = quat(qx, qy, qz, qw)
  if mock.invertStatic then self.rotation = conjugate(self.rotation) end
end
function objectMethods:getWorldBox()
  local size = mock.shapeSizes[self.fields.shapeName]
  return {
    minExtents = self.position + vec3(size[1] * self.scale.x, size[2] * self.scale.y, size[3] * self.scale.z),
    maxExtents = self.position + vec3(size[4] * self.scale.x, size[5] * self.scale.y, size[6] * self.scale.z)
  }
end
function objectMethods:registerObject()
  self.id = takeId()
  mock.objects[self.id] = self
end
function objectMethods:delete() mock.objects[self.id] = nil end

function createObject(className)
  return setmetatable({ class = className, fields = {}, hidden = false, scale = vec3(1, 1, 1), rotation = quat(0, 0, 0, 1), position = vec3(0, 0, 0) }, objectMeta)
end

function mock.addStatic(shape, position, rotation, scale)
  local object = createObject("TSStatic")
  object.fields.shapeName = shape
  object.position = position
  object.rotation = rotation or quat(0, 0, 0, 1)
  object.scale = scale or vec3(1, 1, 1)
  object:registerObject()
  return object
end

mock.forestItems = {}
function mock.addForest(shape, position, scale)
  local item = { key = #mock.forestItems + 1, position = position, rotation = quat(0, 0, 0, 1), scale = scale or 1, shape = shape }
  local methods = {}
  function methods:getKey() return item.key end
  function methods:getPosition() return item.position end
  function methods:getScale() return item.scale end
  function methods:getTransform() return makeMatrix(item.rotation, item.position) end
  function methods:getData()
    return { getShapeFile = function() return item.shape end, getField = function() return item.collidable or "1" end }
  end
  item.handle = methods
  table.insert(mock.forestItems, item)
  return item
end
core_forest = { getForestObject = function()
  return { getData = function()
    return {
      getItems = function()
        local list = {}
        for _, item in ipairs(mock.forestItems) do table.insert(list, item.handle) end
        return list
      end,
      updateItem = function(_, key, keyPosition, _, matrix, scale)
        local item = mock.forestItems[key]
        assert(keyPosition:distance(item.position) < 0.001, "wrong forest key position")
        item.position, item.rotation, item.scale = matrix.position, matrix.rotation, scale
        return item.handle
      end
    }
  end }
end }

local function makeGroup(children)
  return {
    getClassName = function() return "SimGroup" end,
    getCount = function() return #children end,
    getObject = function(_, index) return children[index + 1] end
  }
end

local function listObjects()
  local list = {}
  for _, object in pairs(mock.objects) do table.insert(list, object) end
  return list
end

scenetree = {
  -- jak w grze zwraca nazwy, a nazwy moga sie powtarzac
  findClassObjects = function()
    local names = {}
    for _, object in ipairs(listObjects()) do table.insert(names, object.name or tostring(object.id)) end
    return names
  end,
  findObjectById = function(id) return mock.objects[id] end,
  findObject = function(name)
    if name == "MissionGroup" then
      return mock.noSceneTree and nil or makeGroup({ makeGroup(listObjects()) })
    end
    for _, object in ipairs(listObjects()) do
      if object.name == name then return object end
    end
  end
}

-- trafia w srodek obiektu, ktory ma kolizje w chwili przeladowania
function castRayStatic(origin, direction, length)
  for target, position in pairs(mock.collisionPositions) do
    local offset = position - origin
    local along = offset:dot(direction)
    local side = offset - direction * along
    side.z = 0
    if along > 0 and along - 0.05 <= length and side:length() < 0.3 and math.abs(offset.z) < 3 then
      return along - 0.05
    end
  end
  return length
end

local vehicleMethods = {}
local vehicleMeta = { __index = vehicleMethods }
function vehicleMethods:getID() return self.id end
function vehicleMethods:getPosition() return self.position end
function vehicleMethods:getVelocity() return self.velocity end
function vehicleMethods:getDirectionVector() return rotate(self.rotation, vec3(0, -1, 0)) end
function vehicleMethods:getDirectionVectorUp() return rotate(self.rotation, vec3(0, 0, 1)) end
function vehicleMethods:setActive(value) self.active = value end
function vehicleMethods:setPositionRotation(x, y, z, qx, qy, qz, qw)
  self.position = vec3(x, y, z)
  self.rotation = quat(qx, qy, qz, qw)
  if mock.invertVehicle then self.rotation = conjugate(self.rotation) end
end
function vehicleMethods:delete() mock.vehicles[self.id] = nil end

function mock.addVehicle(model, position)
  local vehicle = setmetatable({ id = takeId(), model = model, position = position, velocity = vec3(0, 0, 0), rotation = quat(0, 0, 0, 1), active = 1 }, vehicleMeta)
  mock.vehicles[vehicle.id] = vehicle
  return vehicle
end

spawn = { spawnVehicle = function(model, config, position, _, options)
  assert(options.autoEnterVehicle == false)
  if mock.failSpawn then error("spawn refused") end
  local vehicle = mock.addVehicle(model, position)
  vehicle.config = config
  mock.spawnCount = mock.spawnCount + 1
  return vehicle
end }

be = {
  getPlayerVehicle = function() return mock.player end,
  getObjectByID = function(_, id) return mock.vehicles[id] end,
  -- kolizja zapamietuje polozenie z chwili przeladowania, tak jak w grze
  reloadCollision = function()
    if mock.stuckCollision then return end
    mock.collisionReloads = mock.collisionReloads + 1
    mock.collisionPositions = {}
    for _, object in pairs(mock.objects) do
      if object.fields.collisionType ~= "None" then mock.collisionPositions[object] = object.position end
    end
    for _, item in ipairs(mock.forestItems) do mock.collisionPositions[item] = item.position end
  end
}

function serialize(value) return value end
function log(level, tag, message) table.insert(mock.logs, level .. " " .. tag .. " " .. message) end
function jsonWriteFile(path, data) mock.files[path] = data end
function jsonReadFile(path) return mock.files[path] end
guihooks = { trigger = function(_, data) table.insert(mock.toasts, data.msg) end }
ui_topBar = { addEntry = function(id, entry) mock.menuEntry = entry end, removeEntry = function() mock.menuEntry = nil end }
worldReadyState = 2
beamng_versionb = "0.41 mock"

mock.clicks = {}
ui_imgui = setmetatable({
  ImVec2 = function(x, y) return { x = x, y = y } end,
  ImVec4 = function(x, y, z, w) return { x = x, y = y, z = z, w = w } end,
  BoolPtr = function(value) return { [0] = value } end,
  GetMainViewport = function() return { Size = { x = 1920, y = 1080 } } end,
  Begin = function() mock.windowDepth = (mock.windowDepth or 0) + 1 end,
  End = function() mock.windowDepth = mock.windowDepth - 1 end,
  Checkbox = function() return false end,
  Button = function(label)
    local clicked = mock.clicks[label]
    mock.clicks[label] = nil
    return clicked or false
  end
}, { __index = function(_, name)
  if string.find(name, "^WindowFlags_") or string.find(name, "^Col_") or string.find(name, "^Cond_") then return 0 end
  return function() end
end })

return mock
