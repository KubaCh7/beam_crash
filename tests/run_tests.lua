-- uruchamia mod na atrapie silnika
package.path = "tests/?.lua;" .. package.path
local folder = "mod/lua/ge/extensions/globalDestruction/"
local moduleNames = { 
  "config", "engine", "shapes", "scanner", "worldObjects", "bodies", "planner", "collisionCheck", "preparation", "swapper", "impactReport", "ui", "main"
 }
local mock

local function loadMod()
  package.loaded.mock_game = nil
  mock = require("mock_game")
  mock.shapeSizes = {
    ["/levels/test/streetlight_01.dae"] = { -0.2, -0.2, -0.5, 2, 0.2, 8 },
    ["/levels/test/stop_sign.dae"] = { -0.4, -0.05, 0, 0.4, 0.05, 2.4 },
    ["/levels/test/guardrail_4m.dae"] = { -0.1, 0, -0.3, 0.1, 4, 0.8 },
    ["/levels/test/guardrail_long.dae"] = { 0, 0, 0, 0.1, 80, 0.8 },
    ["/levels/test/pole_city1.dae"] = { -0.2, -0.2, 0, 0.2, 0.2, 6 },
    ["/levels/test/eca_wooden_a.dae"] = { -1.2, -0.15, -1, 1.2, 0.15, 9 },
    ["/levels/test/farm_thing.dae"] = { 0, -0.05, 0, 3.5, 0.05, 1.3 },
    ["/levels/test/oil_can.dae"] = { -0.3, -0.3, 0, 0.3, 0.3, 0.9 },
    ["/levels/test/bld_wall_part.dae"] = { 0, -0.1, 0, 4, 0.1, 2.4 },
    ["/levels/test/hanging_thing.dae"] = { -0.5, -0.1, 4, 0.5, 0.1, 5 },
    ["/levels/test/big_hall.dae"] = { -10, -10, 0, 10, 10, 8 }
  }
  for _, name in ipairs(moduleNames) do
    _G["globalDestruction_" .. name] = dofile(folder .. name .. ".lua")
  end
  mock.player = mock.addVehicle("pickup", vec3(0, 0, 0))
  globalDestruction_main.onExtensionLoaded()
end

local function run(frames)
  for _ = 1, frames do
    globalDestruction_main.onUpdate(0.05, 0.05, 0.05)
    globalDestruction_main.onPreRender(0.05, 0.05, 0.05)
    assert((mock.windowDepth or 0) == 0, "unbalanced ImGui window")
  end
end

local function assertNoErrors()
  for _, line in ipairs(mock.logs) do
    assert(string.sub(line, 1, 1) ~= "E", line)
  end
end

local function assertNear(first, second, message)
  assert(first:distance(second) < 0.01, message)
end

local function findVisual(shape)
  for _, object in pairs(mock.objects) do
    if object.fields.shapeName == shape and object.fields.collisionType == "None" then
      return object
    end
  end
end

local function findBody(model)
  for _, vehicle in pairs(mock.vehicles) do
    if vehicle.model == model and vehicle.position.z > -100 then
      return vehicle
    end
  end
end

local function countVehicles()
  local count = 0
  for _ in pairs(mock.vehicles) do count = count + 1 end
  return count
end

local function yaw(degrees)
  local half = math.rad(degrees) / 2
  return quat(0, 0, math.sin(half), math.cos(half))
end

local tests = {}

local function hasCollision(target)
  -- przed pierwszym przeladowaniem kolizja jest tam, gdzie stanela mapa
  local position = mock.collisionPositions[target]
  return position == nil or position.z > -100
end

tests["classifies shapes by name"] = function()
  local classify = globalDestruction_scanner.classifyShape
  local isExcluded = globalDestruction_scanner.isExcluded
  assert(classify("/a/traffic_signal_02.dae").name == "signal")
  assert(classify("/a/sign_stop.cdae").name == "sign")
  assert(classify("/a/GuardRail_a.dae").name == "guardrail")
  assert(classify("/a/pole_city1.dae").name == "pole")
  assert(classify("/a/streetlight_01.dae").name == "light")
  assert(classify("/a/jersey_barrier.dae").name == "barrier")
  assert(classify("/a/farm_gate.dae").name == "fence")
  assert(classify("/a/trashcan.dae").name == "prop")
  assert(classify("/a/crate.dae").name == "prop")
  assert(isExcluded("/signs/house_big.dae"))
  assert(isExcluded("/a/tree_pole_pine.dae"))
  assert(not isExcluded("/a/streetlight_01.dae"))
end

tests["recognizes unknown names by size"] = function()
  local expected = { eca_wooden_a = "pole", farm_thing = "fence", oil_can = "prop" }
  local objects = {}
  for name in pairs(expected) do
    objects[name] = mock.addStatic("/levels/test/" .. name .. ".dae", vec3(10, #name * 3, 0))
  end
  local ignored = {}
  for _, name in ipairs({ "bld_wall_part", "hanging_thing", "big_hall" }) do
    table.insert(ignored, mock.addStatic("/levels/test/" .. name .. ".dae", vec3(20, 0, 0)))
  end
  local decoration = mock.addStatic("/levels/test/picture_frame.dae", vec3(12, 0, 0))
  decoration.fields.collisionType = "None"
  globalDestruction_main.enable()
  run(200)
  assertNoErrors()
  assert(#globalDestruction_scanner.getRecords() == 3)
  for name, object in pairs(objects) do
    assert(not hasCollision(object), name .. " still has static collision")
    assertNear(findVisual(object.fields.shapeName).position, vec3(10, #name * 3, 0), name .. " moved without impact")
  end
  for _, object in ipairs(ignored) do
    assert(hasCollision(object), object.fields.shapeName .. " lost its collision")
  end
  globalDestruction_main.saveShapeReport()
  for _, entry in ipairs(mock.files["settings/globalDestruction/shapes.json"]) do
    for name, category in pairs(expected) do
      if string.find(entry.shape, name, 1, true) then
        assert(entry.category == category, name .. " is " .. entry.category)
      end
    end
  end
end

local function checkSwap(invertStatic, invertVehicle)
  mock.invertStatic, mock.invertVehicle = invertStatic, invertVehicle
  local light = mock.addStatic("/levels/test/streetlight_01.dae", vec3(20, 5, 3), yaw(35))
  local rail = mock.addStatic("/levels/test/guardrail_4m.dae", vec3(-15, 0, 1), yaw(70))
  local pole = mock.addForest("/levels/test/pole_city1.dae", vec3(0, 25, 2), 1.5)
  globalDestruction_main.enable()
  run(200)
  assertNoErrors()
  local lightCopy = findVisual("/levels/test/streetlight_01.dae")
  assertNear(lightCopy.position, vec3(20, 5, 3), "light moved before impact")
  assertNear(lightCopy:getTransform():getColumn(1), light:getTransform():getColumn(1), "copy rotation differs")
  local poleCopy = findVisual("/levels/test/pole_city1.dae")
  assertNear(poleCopy.position, vec3(0, 25, 2), "forest pole moved before impact")
  assert(poleCopy.scale.z == 1.5, "copy scale differs")
  assert(not hasCollision(light) and not hasCollision(rail) and not hasCollision(pole), "static collision is still there")
  assert(globalDestruction_swapper.getActiveCount() == 3)
  assert(mock.collisionReloads == 1)

  local railBody = findBody("gd_rail")
  local railCenter = vec3(-15, 0, 1) + rail:getTransform():getColumn(1) * 2
  assertNear(railBody.position, railCenter, "rail body is not centered")
  assert(railBody.config.vars["$gd_length"] == 2)

  -- podnosi cialo o metr
  railBody.position = railCenter + vec3(0, 0, 1)
  run(2)
  local visual = findVisual("/levels/test/guardrail_4m.dae")
  assertNear(visual.position, vec3(-15, 0, 2), "visual does not follow the body")
  assertNear(visual:getTransform():getColumn(1), rail:getTransform():getColumn(1), "visual rotation differs")
  assert(rail.position.z < -100, "original is still visible")
  assert(mock.collisionReloads == 1, "impact reloaded the collision")

  globalDestruction_main.disable()
  assert(mock.collisionReloads == 2)
  assertNear(rail.position, vec3(-15, 0, 1), "rail not restored")
  assert(hasCollision(light) and hasCollision(rail) and hasCollision(pole), "collision not restored")
  assert(pole.scale == 1.5)
  assert(countVehicles() == 1, "bodies left behind")
  assert(not findVisual("/levels/test/guardrail_4m.dae"), "visual left behind")
  assertNoErrors()
end

tests["swaps, follows and restores"] = function() checkSwap(false, false) end
tests["handles inverted static rotation"] = function() checkSwap(true, false) end
tests["handles inverted vehicle rotation"] = function() checkSwap(false, true) end

local function findBodyNear(position)
  for _, vehicle in pairs(mock.vehicles) do
    if vehicle ~= mock.player and vehicle.position:distance(position) < 3 then
      return vehicle
    end
  end
end

tests["driving never reloads collision or spawns bodies"] = function()
  for index = 1, 400 do
    mock.addStatic("/levels/test/stop_sign.dae", vec3(index * 10, 6, 0))
    mock.addStatic("/levels/test/guardrail_4m.dae", vec3(index * 10, -6, 0), yaw(90))
  end
  globalDestruction_main.enable()
  run(300)
  local reloads, spawns = mock.collisionReloads, mock.spawnCount
  assert(reloads == 1 and spawns <= globalDestruction_config.poolSize)
  mock.player.velocity = vec3(40, 0, 0)
  for step = 1, 1500 do
    local x = step * 2
    mock.player.position = vec3(x, 0, 0)
    run(1)
    -- przeszkoda przed autem musi miec cialo, zanim auto dojedzie
    if step > 30 and x % 10 == 0 then
      assert(findBodyNear(vec3(x + 10, 6, 0)), "sign ahead has no body at " .. x)
    end
  end
  assert(mock.collisionReloads == reloads, "collision was reloaded while driving")
  assert(mock.spawnCount == spawns, "body was spawned while driving")
  assertNoErrors()
end

tests["wrecks give their bodies back but stay visible"] = function()
  for index = 1, 60 do
    mock.addStatic("/levels/test/stop_sign.dae", vec3(index * 0.6, 10, 0))
  end
  globalDestruction_main.enable()
  run(300)
  assert(globalDestruction_swapper.getActiveCount() == globalDestruction_config.poolSize)
  for _, vehicle in pairs(mock.vehicles) do
    if vehicle ~= mock.player then vehicle.position = vehicle.position + vec3(0, 1, 0) end
  end
  run(400)
  local wreckCount = 0
  for _, object in pairs(mock.objects) do
    if object.fields.collisionType == "None" and object.position.y > 10.5 then wreckCount = wreckCount + 1 end
  end
  assert(wreckCount == globalDestruction_config.poolSize, "wrecks: " .. wreckCount)
  assert(mock.collisionReloads == 1)
  assertNoErrors()
end

tests["respects the object limit"] = function()
  for index = 1, 80 do
    mock.addStatic("/levels/test/stop_sign.dae", vec3(index * 0.5, 10, 0))
  end
  globalDestruction_main.enable()
  run(500)
  assert(globalDestruction_swapper.getActiveCount() == globalDestruction_config.poolSize)
  assertNoErrors()
end

tests["cleans knocked objects and restores them on disable"] = function()
  local sign = mock.addStatic("/levels/test/stop_sign.dae", vec3(10, 0, 0))
  globalDestruction_main.enable()
  run(100)
  findBody("gd_post").position = vec3(12, 0, 0)
  run(10)
  mock.player.position = vec3(50, 0, 0)
  run(1500)
  assert(globalDestruction_swapper.getActiveCount() == 0, "debris was not cleaned")
  assert(sign.position.z < -100, "knocked sign respawned")
  globalDestruction_main.disable()
  assertNear(sign.position, vec3(10, 0, 0), "sign not restored")
  assertNoErrors()
end

tests["skips oversized rails"] = function()
  local rail = mock.addStatic("/levels/test/guardrail_long.dae", vec3(5, 0, 0))
  globalDestruction_main.enable()
  run(100)
  assert(rail.position.z == 0 and hasCollision(rail))
  assert(not findVisual("/levels/test/guardrail_long.dae"), "measuring copy left behind")
end

tests["one broken object does not stop the others"] = function()
  local broken = mock.addStatic("/levels/test/missing_sign.dae", vec3(5, 0, 0))
  local good = mock.addStatic("/levels/test/stop_sign.dae", vec3(8, 0, 0))
  globalDestruction_main.enable()
  run(100)
  assert(hasCollision(broken) and not hasCollision(good))
  assert(not findVisual("/levels/test/missing_sign.dae"), "measuring copy left behind")
end

tests["failed spawn leaves the world untouched"] = function()
  mock.failSpawn = true
  local sign = mock.addStatic("/levels/test/stop_sign.dae", vec3(5, 0, 0))
  globalDestruction_main.enable()
  run(100)
  assertNear(sign.position, vec3(5, 0, 0), "sign moved")
  assert(hasCollision(sign), "sign lost its collision")
end

tests["destroyed body does not crash the mod"] = function()
  mock.addStatic("/levels/test/stop_sign.dae", vec3(5, 0, 0))
  globalDestruction_main.enable()
  run(100)
  local body = findBody("gd_post")
  body:delete()
  globalDestruction_main.onVehicleDestroyed(body.id)
  run(10)
  globalDestruction_main.disable()
  assertNoErrors()
end

tests["mode change rebuilds bodies and is saved"] = function()
  mock.addStatic("/levels/test/stop_sign.dae", vec3(5, 0, 0))
  globalDestruction_main.enable()
  run(100)
  local arcadeStrength = findBody("gd_post").config.vars["$gd_strength"]
  globalDestruction_main.setMode("realistic")
  run(100)
  assert(findBody("gd_post").config.vars["$gd_strength"] > arcadeStrength)
  assert(mock.files[globalDestruction_config.settingsFile].modeName == "realistic")
  assert(mock.collisionReloads == 1, "mode change reloaded the collision")
  assertNoErrors()
end

tests["disabling at any moment restores the world"] = function()
  for frames = 1, 60 do
    loadMod()
    local sign = mock.addStatic("/levels/test/stop_sign.dae", vec3(5, 0, 0))
    local pole = mock.addForest("/levels/test/pole_city1.dae", vec3(9, 0, 0))
    globalDestruction_main.enable()
    run(frames)
    globalDestruction_main.disable()
    assertNear(sign.position, vec3(5, 0, 0), "sign displaced after " .. frames)
    assertNear(pole.position, vec3(9, 0, 0), "pole displaced after " .. frames)
    assert(hasCollision(sign) and hasCollision(pole), "no collision after " .. frames)
    assert(countVehicles() == 1)
    assertNoErrors()
  end
end

tests["finds every object when names repeat"] = function()
  for index = 1, 12 do
    mock.addStatic("/levels/test/stop_sign.dae", vec3(index * 4, 0, 0)).name = "sign"
  end
  globalDestruction_main.enable()
  run(300)
  assert(#globalDestruction_scanner.getRecords() == 12)
  assertNoErrors()
end

tests["finds objects without the scene tree"] = function()
  mock.noSceneTree = true
  mock.addStatic("/levels/test/stop_sign.dae", vec3(5, 0, 0))
  globalDestruction_main.enable()
  run(200)
  assert(#globalDestruction_scanner.getRecords() == 1)
end

tests["power line poles are destructible, cables are not"] = function()
  mock.shapeSizes["/levels/test/powerline_a.dae"] = { -1.2, -0.45, -1, 1.2, 0.45, 11 }
  mock.shapeSizes["/levels/test/powerline_cable.dae"] = { -15, -0.6, -1.5, 15, 0.6, 0.1 }
  local pole = mock.addStatic("/levels/test/powerline_a.dae", vec3(5, 0, 0))
  local cable = mock.addStatic("/levels/test/powerline_cable.dae", vec3(5, 0, 11))
  globalDestruction_main.enable()
  run(200)
  assert(not hasCollision(pole) and hasCollision(cable))
  assert(globalDestruction_scanner.getRecords()[1].category.name == "pole")
  assertNoErrors()
end

local function findLog(text)
  for _, line in ipairs(mock.logs) do
    if string.find(line, text, 1, true) then return line end
  end
end

tests["collision check reports the result"] = function()
  local sign = mock.addStatic("/levels/test/stop_sign.dae", vec3(5, 0, 0))
  be.reloadCollision()
  globalDestruction_main.enable()
  run(300)
  assert(findLog("0 of 1 still solid"))
  globalDestruction_main.disable()
  assert(hasCollision(sign))
  mock.stuckCollision = true
  globalDestruction_main.enable()
  run(400)
  assert(findLog("1 of 1 still solid"))
end

local function crash(position)
  mock.player.position = position
  mock.player.velocity = vec3(0, -15, 0)
  run(10)
  mock.player.velocity = vec3(0, 0, 0)
  run(20)
end

tests["impact report names the obstacle and the reason"] = function()
  mock.addStatic("/levels/test/big_hall.dae", vec3(100, 0, 0))
  mock.addStatic("/levels/test/house_big.dae", vec3(200, 0, 0))
  mock.addStatic("/levels/test/stop_sign.dae", vec3(300, 0, 0))
  globalDestruction_main.enable()
  run(300)
  crash(vec3(100, 3, 0))
  assert(string.find(globalDestruction_impactReport.getLastText(), "big_hall.dae\nunknown size", 1, true))
  crash(vec3(200, 3, 0))
  assert(globalDestruction_impactReport.getLastText() == "house_big.dae\nexcluded name")
  crash(vec3(300, 3, 0))
  assert(globalDestruction_impactReport.getLastText() == "stop_sign.dae\nphysics body did not break")
  assertNoErrors()
end

tests["mode change keeps wrecks and copies in place"] = function()
  mock.addStatic("/levels/test/stop_sign.dae", vec3(5, 0, 0))
  globalDestruction_main.enable()
  run(100)
  findBody("gd_post").position = vec3(7, 0, 0)
  run(5)
  globalDestruction_main.setMode("realistic")
  run(100)
  assertNear(findVisual("/levels/test/stop_sign.dae").position, vec3(7, 0, 0), "wreck moved")
  assertNoErrors()
end

tests["mode change during preparation restores collision first"] = function()
  local sign = mock.addStatic("/levels/test/stop_sign.dae", vec3(5, 0, 0))
  for frames = 1, 40 do
    globalDestruction_main.enable()
    run(frames)
    globalDestruction_main.setMode("realistic")
    run(100)
    assert(not hasCollision(sign), "sign is solid after " .. frames)
    globalDestruction_main.disable()
    assertNear(sign.position, vec3(5, 0, 0), "sign displaced after " .. frames)
    assert(hasCollision(sign), "no collision after " .. frames)
  end
  assertNoErrors()
end

tests["window buttons work"] = function()
  mock.menuEntry.action()
  mock.clicks["Enable destruction"] = true
  run(3)
  assert(globalDestruction_main.isEnabled())
  assert(mock.toasts[1] == "Destruction is enabled.")
  mock.clicks["Save shape report"] = true
  run(1)
  assert(mock.files["settings/globalDestruction/shapes.json"])
  mock.clicks["Disable destruction"] = true
  run(1)
  assert(not globalDestruction_main.isEnabled())
  assertNoErrors()
end

local failed = 0
for name, test in pairs(tests) do
  loadMod()
  local success, message = xpcall(test, debug.traceback)
  print((success and "ok   " or "FAIL ") .. name)
  if not success then
    failed = failed + 1
    print(message)
    for index = math.max(1, #mock.logs - 8), #mock.logs do print("   " .. mock.logs[index]) end
  end
end
os.exit(failed == 0 and 0 or 1)
