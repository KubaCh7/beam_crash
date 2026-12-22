-- uruchamia mod na atrapie silnika
package.path = "tests/?.lua;" .. package.path
local folder = "mod/lua/ge/extensions/globalDestruction/"
local moduleNames = { "config", "engine", "scanner", "worldObjects", "bodies", "swapper", "ui", "main" }
local mock

local function loadMod()
  package.loaded.mock_game = nil
  mock = require("mock_game")
  mock.shapeSizes = {
    ["/levels/test/streetlight_01.dae"] = { -0.2, -0.2, -0.5, 2, 0.2, 8 },
    ["/levels/test/stop_sign.dae"] = { -0.4, -0.05, 0, 0.4, 0.05, 2.4 },
    ["/levels/test/guardrail_4m.dae"] = { -0.1, 0, -0.3, 0.1, 4, 0.8 },
    ["/levels/test/guardrail_long.dae"] = { 0, 0, 0, 0.1, 80, 0.8 },
    ["/levels/test/pole_city1.dae"] = { -0.2, -0.2, 0, 0.2, 0.2, 6 }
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

tests["classifies shapes"] = function()
  local classify = globalDestruction_scanner.classifyShape
  assert(classify("/a/traffic_signal_02.dae").name == "signal")
  assert(classify("/a/sign_stop.cdae").name == "sign")
  assert(classify("/a/GuardRail_a.dae").name == "guardrail")
  assert(classify("/a/pole_city1.dae").name == "pole")
  assert(classify("/a/streetlight_01.dae").name == "light")
  assert(classify("/signs/house_big.dae") == nil)
  assert(classify("/a/tree_pole_pine.dae") == nil)
  assert(classify("/a/crate.dae") == nil)
end

local function checkSwap(invertStatic, invertVehicle)
  mock.invertStatic, mock.invertVehicle = invertStatic, invertVehicle
  local light = mock.addStatic("/levels/test/streetlight_01.dae", vec3(20, 5, 3), yaw(35))
  local rail = mock.addStatic("/levels/test/guardrail_4m.dae", vec3(-15, 0, 1), yaw(70))
  local pole = mock.addForest("/levels/test/pole_city1.dae", vec3(0, 25, 2), 1.5)
  globalDestruction_main.enable()
  run(200)
  assertNoErrors()
  assert(light.position.z < -100, "light is still in place")
  assert(rail.position.z < -100, "rail is still in place")
  assert(pole.position.z < -100, "forest pole is still in place")
  assert(globalDestruction_swapper.getActiveCount() == 3)

  local visual = findVisual("/levels/test/streetlight_01.dae")
  assert(visual and not visual.hidden)
  assertNear(visual.position, vec3(20, 5, 3), "visual moved before impact")
  assertNear(visual:getTransform():getColumn(1), light:getTransform():getColumn(1), "visual rotation differs")

  local railBody = findBody("gd_rail")
  local railCenter = vec3(-15, 0, 1) + rail:getTransform():getColumn(1) * 2
  assertNear(railBody.position, railCenter, "rail body is not centered")
  assert(railBody.config.vars["$gd_length"] == 2)

  -- podnosi cialo o metr
  railBody.position = railCenter + vec3(0, 0, 1)
  run(2)
  assertNear(findVisual("/levels/test/guardrail_4m.dae").position, vec3(-15, 0, 2), "visual does not follow the body")

  globalDestruction_main.disable()
  assertNear(light.position, vec3(20, 5, 3), "light not restored")
  assertNear(rail.position, vec3(-15, 0, 1), "rail not restored")
  assertNear(pole.position, vec3(0, 25, 2), "pole not restored")
  assert(pole.scale == 1.5)
  assert(countVehicles() == 1, "bodies left behind")
  assert(not findVisual("/levels/test/streetlight_01.dae"), "visual left behind")
  assertNoErrors()
end

tests["swaps, follows and restores"] = function() checkSwap(false, false) end
tests["handles inverted static rotation"] = function() checkSwap(true, false) end
tests["handles inverted vehicle rotation"] = function() checkSwap(false, true) end

tests["far objects stay static and return after leaving"] = function()
  local near = mock.addStatic("/levels/test/stop_sign.dae", vec3(30, 0, 0))
  local far = mock.addStatic("/levels/test/stop_sign.dae", vec3(300, 0, 0))
  globalDestruction_main.enable()
  run(100)
  assert(near.position.z < -100 and far.position.z == 0)
  mock.player.position = vec3(300, 0, 0)
  run(100)
  assertNear(near.position, vec3(30, 0, 0), "near sign did not return")
  assert(far.position.z < -100)
  assert(countVehicles() == 2, "body was not reused")
  assertNoErrors()
end

tests["respects the object limit"] = function()
  for index = 1, 80 do
    mock.addStatic("/levels/test/stop_sign.dae", vec3(index * 0.5, 10, 0))
  end
  globalDestruction_main.enable()
  run(1500)
  assert(globalDestruction_swapper.getActiveCount() == globalDestruction_config.maxActiveObjects)
  assertNoErrors()
end

tests["cleans knocked objects and restores them on disable"] = function()
  local sign = mock.addStatic("/levels/test/stop_sign.dae", vec3(10, 0, 0))
  globalDestruction_main.enable()
  run(100)
  findBody("gd_post").position = vec3(12, 0, 0)
  run(10)
  mock.player.position = vec3(50, 0, 0)
  run(1200)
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
  assert(rail.position.z == 0)
  assert(not findVisual("/levels/test/guardrail_long.dae"), "hidden visual left behind")
end

tests["one broken object does not stop the others"] = function()
  local broken = mock.addStatic("/levels/test/missing_sign.dae", vec3(5, 0, 0))
  local good = mock.addStatic("/levels/test/stop_sign.dae", vec3(8, 0, 0))
  globalDestruction_main.enable()
  run(100)
  assert(broken.position.z == 0 and good.position.z < -100)
end

tests["failed spawn leaves the world untouched"] = function()
  mock.failSpawn = true
  local sign = mock.addStatic("/levels/test/stop_sign.dae", vec3(5, 0, 0))
  globalDestruction_main.enable()
  run(100)
  assert(sign.position.z == 0)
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
