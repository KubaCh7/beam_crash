-- wybiera, jakie ciala ma miec pula na danej mapie
local M = {}

M.dependencies = { "globalDestruction_config" }

local cellSize = 50

local function getDemand(demands, description)
  local demand = demands[description.poolKey]
  if not demand then
    demand = { description = description, total = 0, countByCell = {}, highestInCell = 0, bodyCount = 0 }
    demands[description.poolKey] = demand
  end
  return demand
end

-- liczy, ile takich samych cial mapa potrzebuje w sumie i w jednym miejscu
local function countDemands(records)
  local demands = {}
  for _, record in ipairs(records) do
    if record.description then
      local demand = getDemand(demands, record.description)
      local cellX = math.floor(record.center.x / cellSize)
      local cellY = math.floor(record.center.y / cellSize)
      local key = cellX .. ":" .. cellY
      demand.total = demand.total + 1
      demand.countByCell[key] = (demand.countByCell[key] or 0) + 1
      demand.highestInCell = math.max(demand.highestInCell, demand.countByCell[key])
    end
  end
  return demands
end

local function splitByModel(demands)
  local groups = {}
  for _, demand in pairs(demands) do
    local model = demand.description.model
    if not groups[model] then
      groups[model] = { demands = {}, total = 0 }
    end
    table.insert(groups[model].demands, demand)
    groups[model].total = groups[model].total + demand.total
  end
  return groups
end

-- czestszy rozmiar dostaje wiecej cial, ale kazde kolejne jest mniej warte
local function findNextDemand(demands)
  local bestDemand = nil
  local bestScore = 0
  for _, demand in ipairs(demands) do
    local score = math.sqrt(demand.total) / (demand.bodyCount + 1)
    if demand.bodyCount < demand.highestInCell and score > bestScore then
      bestScore = score
      bestDemand = demand
    end
  end
  return bestDemand
end

local function getSlots(group, allObjects, modelCount)
  local config = globalDestruction_config
  if modelCount == 1 then
    return config.poolSize
  end
  local share = math.floor(config.poolSize * group.total / allObjects + 0.5)
  return math.max(config.minBodiesPerModel, math.min(share, config.poolSize - config.minBodiesPerModel))
end

-- zwraca liste opisow cial do utworzenia
local function planPool(records)
  local groups = splitByModel(countDemands(records))
  local allObjects = 0
  local modelCount = 0
  for _, group in pairs(groups) do
    allObjects = allObjects + group.total
    modelCount = modelCount + 1
  end
  local plan = {}
  for _, group in pairs(groups) do
    for _ = 1, getSlots(group, allObjects, modelCount) do
      local demand = findNextDemand(group.demands)
      if not demand then
        break
      end
      demand.bodyCount = demand.bodyCount + 1
      table.insert(plan, demand.description)
    end
  end
  return plan
end

M.planPool = planPool

return M
