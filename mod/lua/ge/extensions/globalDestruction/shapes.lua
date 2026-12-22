-- dobiera kategorie obiektu do jego nazwy i wymiarow
local M = {}

M.dependencies = { "globalDestruction_config" }

local maxThinPole = 0.35
-- slup z poprzeczka albo transformatorem jest grubszy niz sam drag
local maxThickPole = 1.0
local maxPoleWidthRatio = 0.3
local maxRailThickness = 0.7
local maxBottomHeight = 0.5

local function measure(bounds)
  local spreadX = bounds.max.x - bounds.min.x
  local spreadY = bounds.max.y - bounds.min.y
  return {
    height = bounds.max.z,
    bottom = bounds.min.z,
    wide = math.max(spreadX, spreadY),
    thin = math.min(spreadX, spreadY)
  }
end

local function fitsBody(size, bodyName)
  local limits = globalDestruction_config.limits[bodyName]
  local heightFits = size.height >= limits.minHeight and size.height <= limits.maxHeight
  local widthFits = size.wide >= limits.minWide and size.wide <= limits.maxWide
  return heightFits and widthFits
end

local function findCategory(name)
  for _, category in ipairs(globalDestruction_config.categories) do
    if category.name == name then
      return category
    end
  end
end

local function isPole(size)
  local isThin = size.thin <= maxThinPole and size.wide <= size.height
  local isThick = size.thin <= maxThickPole and size.wide <= size.height * maxPoleWidthRatio
  return fitsBody(size, "post") and (isThin or isThick)
end

-- rozpoznaje slupek, plot albo maly przedmiot po samych wymiarach
local function guessCategory(size)
  if size.bottom > maxBottomHeight then
    return nil
  end
  if isPole(size) then
    return findCategory("pole")
  end
  if size.thin <= maxRailThickness and fitsBody(size, "rail") then
    return findCategory("fence")
  end
  if fitsBody(size, "box") then
    return findCategory("prop")
  end
  return nil
end

-- zwraca kategorie albo nil, nazwa ma pierwszenstwo przed wymiarami
local function resolveCategory(namedCategory, bounds, canGuess)
  local size = measure(bounds)
  if namedCategory and fitsBody(size, namedCategory.body) then
    return namedCategory
  end
  if canGuess then
    return guessCategory(size)
  end
  return nil
end

local function describeSize(bounds)
  local size = measure(bounds)
  return string.format("%.1f x %.1f x %.1f m", size.wide, size.thin, size.height)
end

M.measure = measure
M.resolveCategory = resolveCategory
M.describeSize = describeSize

return M
