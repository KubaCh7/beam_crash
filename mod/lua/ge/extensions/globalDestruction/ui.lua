-- rysuje okno moda, podpis trybu i etykiete HUD
local M = {}

M.dependencies = { "globalDestruction_config", "globalDestruction_engine" }

local entryId = "globalDestruction"
local captionSeconds = 4
local captionText = nil
local captionTimeLeft = 0
local isOpen = false
local drawFailed = false

local function showToast(title, message)
  globalDestruction_engine.try("toast", function()
    guihooks.trigger("toastrMsg", { type = "info", title = title, msg = message, config = { timeOut = 3000 } })
  end)
end

local function showCaption(text)
  captionText = text
  captionTimeLeft = captionSeconds
end

local function toggleWindow()
  isOpen = not isOpen
end

-- dodaje przycisk do gornego paska menu ESC
local function addMenuEntry()
  if not ui_topBar or not ui_topBar.addEntry then
    globalDestruction_engine.report("W", "ui_topBar is not available, use the key binding")
    return
  end
  globalDestruction_engine.try("menu entry", function()
    ui_topBar.addEntry(entryId, {
      id = entryId,
      label = "Destruction",
      icon = "wrench",
      order = 12,
      onlyIngame = true,
      action = function() isOpen = true end
    })
  end)
end

local function removeMenuEntry()
  if ui_topBar and ui_topBar.removeEntry then
    globalDestruction_engine.try("menu entry removal", function() ui_topBar.removeEntry(entryId) end)
  end
end

local function drawButton(label, width, highlighted)
  local im = ui_imgui
  local orange = im.ImVec4(1.0, 0.4, 0.0, 1.0)
  local grey = im.ImVec4(0.25, 0.25, 0.25, 1.0)
  im.PushStyleColor2(im.Col_Button, highlighted and orange or grey)
  local clicked = im.Button(label, im.ImVec2(width, 36))
  im.PopStyleColor(1)
  return clicked
end

local function drawModeButtons(state, actions)
  local im = ui_imgui
  im.Text("Physics mode")
  for index, modeName in ipairs(globalDestruction_config.modeOrder) do
    if index > 1 then
      im.SameLine()
    end
    local mode = globalDestruction_config.modes[modeName]
    if drawButton(mode.label, 150, state.modeName == modeName) then
      actions.setMode(modeName)
    end
  end
end

local function drawStatus(state)
  local im = ui_imgui
  im.Separator()
  if state.phase == "scanning" then
    im.Text("Scanning the map...")
  elseif state.phase == "preparing" then
    im.Text(state.paused and "Unpause the game to continue" or state.progressText)
  elseif state.phase == "running" then
    im.Text("Destructible objects: " .. state.matchedCount)
    im.Text("Physical right now: " .. state.activeCount .. " / " .. globalDestruction_config.poolSize)
    if state.collisionText then
      im.Text("Collision check: " .. state.collisionText)
    end
    if state.impactText then
      im.Text("Last hit: " .. state.impactText)
    end
  end
end

local function drawWindow(state, actions)
  local im = ui_imgui
  local openPointer = im.BoolPtr(true)
  im.SetNextWindowSize(im.ImVec2(340, 380), im.Cond_FirstUseEver)
  im.Begin("Destruction", openPointer)
  if state.enabled then
    if drawButton("Disable destruction", 308, false) then
      actions.disable()
    end
  elseif drawButton("Enable destruction", 308, true) then
    actions.enable()
  end
  im.Spacing()
  drawModeButtons(state, actions)
  im.Spacing()
  local labelPointer = im.BoolPtr(state.showLabel)
  if im.Checkbox("Show HUD label", labelPointer) then
    actions.setShowLabel(labelPointer[0])
  end
  drawStatus(state)
  if im.Button("Save shape report") then
    actions.saveShapeReport()
  end
  im.End()
  isOpen = openPointer[0]
end

local function getPillFlags()
  local im = ui_imgui
  return im.WindowFlags_NoTitleBar + im.WindowFlags_NoResize + im.WindowFlags_NoMove
    + im.WindowFlags_NoInputs + im.WindowFlags_AlwaysAutoResize
end

local function drawPill(windowId, text, position, background, foreground)
  local im = ui_imgui
  im.SetNextWindowPos(position)
  im.PushStyleColor2(im.Col_WindowBg, background)
  im.PushStyleColor2(im.Col_Text, foreground)
  im.Begin(windowId, nil, getPillFlags())
  im.Text(text)
  im.End()
  im.PopStyleColor(2)
end

local function getScreenSize()
  local success, size = pcall(function()
    local viewport = ui_imgui.GetMainViewport()
    return { x = viewport.Size.x, y = viewport.Size.y }
  end)
  if success then
    return size
  end
  return { x = 1920, y = 1080 }
end

local function drawAll(deltaTime, state, actions)
  local im = ui_imgui
  local white = im.ImVec4(1, 1, 1, 1)
  local dark = im.ImVec4(0.08, 0.08, 0.08, 0.85)
  if isOpen then
    drawWindow(state, actions)
  end
  if state.showLabel then
    local label = "Mod off"
    if state.enabled then
      label = globalDestruction_config.modes[state.modeName].label
    end
    drawPill("##globalDestructionLabel", label, im.ImVec2(20, 20), dark, white)
  end
  if captionTimeLeft > 0 then
    captionTimeLeft = captionTimeLeft - deltaTime
    local screen = getScreenSize()
    local position = im.ImVec2(screen.x / 2 - 110, screen.y - 140)
    drawPill("##globalDestructionCaption", captionText, position, white, dark)
  end
end

local function draw(deltaTime, state, actions)
  if drawFailed then
    return
  end
  local success = globalDestruction_engine.try("draw window", drawAll, deltaTime, state, actions)
  if not success then
    -- niedomkniete okno ImGui psuje kolejne klatki, wiec wylacza rysowanie
    drawFailed = true
    globalDestruction_engine.report("E", "window disabled, use console commands instead")
  end
end

M.showToast = showToast
M.showCaption = showCaption
M.toggleWindow = toggleWindow
M.addMenuEntry = addMenuEntry
M.removeMenuEntry = removeMenuEntry
M.draw = draw

return M
