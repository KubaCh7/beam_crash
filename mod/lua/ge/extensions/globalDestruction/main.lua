-- laczy moduly, trzyma ustawienia i reaguje na zdarzenia gry
local M = {}

M.dependencies = {
  "globalDestruction_config", "globalDestruction_engine", "globalDestruction_scanner",
  "globalDestruction_worldObjects", "globalDestruction_bodies", "globalDestruction_swapper",
  "globalDestruction_ui"
}

local enabled = false
local scanning = false
local settings = { modeName = "arcade", showLabel = true }

local function saveSettings()
  globalDestruction_engine.try("save settings", jsonWriteFile, globalDestruction_config.settingsFile, settings, true)
end

local function loadSettings()
  local success, saved = pcall(jsonReadFile, globalDestruction_config.settingsFile)
  if not success or type(saved) ~= "table" then
    return
  end
  if globalDestruction_config.modes[saved.modeName] then
    settings.modeName = saved.modeName
  end
  if type(saved.showLabel) == "boolean" then
    settings.showLabel = saved.showLabel
  end
end

local function isLevelReady()
  return worldReadyState == 2
end

local function enable()
  if enabled then
    return
  end
  if not isLevelReady() then
    globalDestruction_ui.showToast("Destruction", "Load a map first.")
    return
  end
  enabled = true
  scanning = true
  globalDestruction_swapper.modeName = settings.modeName
  globalDestruction_scanner.start()
  globalDestruction_ui.showToast("Destruction", "Destruction is enabled.")
  globalDestruction_engine.report("I", "enabled, mode: " .. settings.modeName .. ", game: " .. tostring(beamng_versionb))
end

local function disable()
  if not enabled then
    return
  end
  enabled = false
  scanning = false
  globalDestruction_swapper.restoreAll()
  globalDestruction_scanner.clear()
  globalDestruction_ui.showToast("Destruction", "Destruction is disabled.")
end

local function setMode(modeName)
  local mode = globalDestruction_config.modes[modeName]
  if not mode then
    globalDestruction_engine.report("W", "unknown mode: " .. tostring(modeName))
    return
  end
  settings.modeName = modeName
  saveSettings()
  globalDestruction_ui.showCaption(mode.caption)
  if enabled then
    -- masa i wytrzymalosc sa wpisane w ciala, wiec tworzy je od nowa
    globalDestruction_swapper.restoreAll()
    globalDestruction_swapper.modeName = modeName
  end
end

local function setShowLabel(showLabel)
  settings.showLabel = showLabel
  saveSettings()
end

local function saveShapeReport()
  local filePath = globalDestruction_config.shapeReportFolder .. "shapes.json"
  local success, count = globalDestruction_engine.try("shape report", globalDestruction_scanner.writeShapeReport, filePath)
  if success then
    globalDestruction_ui.showToast("Destruction", "Saved " .. count .. " shapes to " .. filePath)
  end
end

local actions = {
  enable = enable,
  disable = disable,
  setMode = setMode,
  setShowLabel = setShowLabel,
  saveShapeReport = saveShapeReport
}

local function getPlayerVehicleSafe()
  local vehicle = be:getPlayerVehicle(0)
  if not vehicle or globalDestruction_bodies.isBody(vehicle:getID()) then
    return nil
  end
  return vehicle
end

local function updateWorld(simulationDelta)
  if scanning then
    scanning = not globalDestruction_scanner.update()
    return
  end
  -- podczas pauzy nic nie zamienia
  if simulationDelta <= 0 then
    return
  end
  local vehicle = getPlayerVehicleSafe()
  if not vehicle then
    return
  end
  local position = globalDestruction_engine.toVec3(vehicle:getPosition())
  local velocity = globalDestruction_engine.toVec3(vehicle:getVelocity())
  globalDestruction_swapper.updateSearch(simulationDelta, position, velocity)
end

local function onUpdate(realDelta, simulationDelta)
  if not isLevelReady() then
    return
  end
  if enabled then
    globalDestruction_engine.try("update world", updateWorld, simulationDelta)
  end
  globalDestruction_ui.draw(realDelta, {
    enabled = enabled,
    scanning = scanning,
    modeName = settings.modeName,
    showLabel = settings.showLabel,
    matchedCount = #globalDestruction_scanner.getRecords(),
    activeCount = globalDestruction_swapper.getActiveCount()
  }, actions)
end

local function onPreRender(realDelta, simulationDelta)
  if not enabled or scanning or not isLevelReady() or simulationDelta <= 0 then
    return
  end
  globalDestruction_engine.try("update objects", function()
    local vehicle = getPlayerVehicleSafe()
    if vehicle then
      globalDestruction_swapper.updateObjects(globalDestruction_engine.toVec3(vehicle:getPosition()))
    end
  end)
end

local function onExtensionLoaded()
  loadSettings()
  globalDestruction_ui.addMenuEntry()
  globalDestruction_engine.report("I", "loaded, version " .. globalDestruction_config.version)
end

local function onExtensionUnloaded()
  disable()
  globalDestruction_ui.removeMenuEntry()
end

local function onClientPostStartMission()
  globalDestruction_ui.addMenuEntry()
end

-- kopie wizualne nie naleza do mapy, wiec usuwa je sam, reszta znika z mapa
local function onClientEndMission()
  enabled = false
  scanning = false
  for _, record in ipairs(globalDestruction_scanner.getRecords()) do
    globalDestruction_worldObjects.deleteVisual(record)
  end
  globalDestruction_swapper.forgetAll()
  globalDestruction_scanner.clear()
end

local function onVehicleDestroyed(vehicleId)
  globalDestruction_swapper.onBodyDestroyed(vehicleId)
end

-- edytor moglby zapisac mape z ukrytymi obiektami, wiec przywraca swiat
local function onEditorActivated()
  if enabled then
    globalDestruction_engine.report("W", "world editor opened, destruction is disabled")
    disable()
  end
end

-- przeladowanie Lua gubi pamiec moda, wiec najpierw przywraca swiat
local function onSerialize()
  disable()
  return {}
end

M.enable = enable
M.disable = disable
M.toggle = function()
  if enabled then
    disable()
  else
    enable()
  end
end
M.setMode = setMode
M.setShowLabel = setShowLabel
M.saveShapeReport = saveShapeReport
M.toggleWindow = function() globalDestruction_ui.toggleWindow() end
M.isEnabled = function() return enabled end

M.onUpdate = onUpdate
M.onPreRender = onPreRender
M.onExtensionLoaded = onExtensionLoaded
M.onExtensionUnloaded = onExtensionUnloaded
M.onClientPostStartMission = onClientPostStartMission
M.onClientEndMission = onClientEndMission
M.onVehicleDestroyed = onVehicleDestroyed
M.onEditorActivated = onEditorActivated
M.onSerialize = onSerialize

return M
