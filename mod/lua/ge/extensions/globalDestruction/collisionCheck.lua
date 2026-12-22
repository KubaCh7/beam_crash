-- sprawdza promieniem, czy obiekt nadal ma kolizje mapy
local M = {}

M.dependencies = { "globalDestruction_engine", "globalDestruction_shapes" }

local maxSamples = 60
local rayMargin = 1.5
local sameHitTolerance = 0.1
-- blizsze trafienie to inny obiekt stojacy przed tym
local nearestHit = rayMargin - 0.15

local samples = {}

-- promien biegnie poziomo w cienszy bok obiektu
local function castAtRecord(record)
  local size = globalDestruction_shapes.measure(record.bounds)
  local frame = record.meshFrame
  local target = record.center
  if record.category.body == "post" then
    target = frame.pos
  end
  target = target + frame.z * math.min(size.height / 2, 0.8)
  local direction = frame.y
  if record.bounds.max.y - record.bounds.min.y > record.bounds.max.x - record.bounds.min.x then
    direction = frame.x
  end
  local halfThickness = size.thin / 2
  local origin = target - direction * (halfThickness + rayMargin)
  local rayLength = size.thin + rayMargin
  local hitDistance = castRayStatic(origin, direction, rayLength)
  if hitDistance and hitDistance > nearestHit and hitDistance < rayLength - 0.001 then
    return hitDistance
  end
  return nil
end

-- zapamietuje obiekty, ktore promien trafia przed usunieciem kolizji
local function remember(records)
  samples = {}
  local step = math.max(math.floor(#records / maxSamples), 1)
  for index = 1, #records, step do
    local record = records[index]
    local success, hitDistance = globalDestruction_engine.try("collision ray", castAtRecord, record)
    if success and hitDistance then
      table.insert(samples, { record = record, hitDistance = hitDistance })
    end
  end
  globalDestruction_engine.report("I", "collision check: " .. #samples .. " objects are solid before the reload")
end

-- liczy zapamietane obiekty, ktore promien nadal trafia w tym samym miejscu
local function countSolid()
  local solidCount = 0
  for _, sample in ipairs(samples) do
    local success, hitDistance = globalDestruction_engine.try("collision ray", castAtRecord, sample.record)
    if success and hitDistance and math.abs(hitDistance - sample.hitDistance) < sameHitTolerance then
      solidCount = solidCount + 1
    end
  end
  return solidCount
end

local function clear()
  samples = {}
end

M.castAtRecord = castAtRecord
M.remember = remember
M.countSolid = countSolid
M.getSampleCount = function() return #samples end
M.clear = clear

return M
