-- wypisuje jako JSON prawdziwe parametry cial dla obu trybow
local folder = "mod/lua/ge/extensions/globalDestruction/"
package.path = "tests/?.lua;" .. package.path
require("mock_game")
for _, name in ipairs({ "config", "engine", "bodies" }) do
  _G["globalDestruction_" .. name] = dofile(folder .. name .. ".lua")
end

local samples = {
  sign = { 0.4, 0.05, 2.4 }, light = { 0.2, 0.2, 9 }, signal = { 0.2, 0.2, 6 },
  pole = { 0.2, 0.2, 7 }, guardrail = { 2, 0.15, 0.8 }
}
local frame = globalDestruction_engine.makeFrame(vec3(0, 0, 0), vec3(0, 1, 0), vec3(0, 0, 1))
local rows = {}
for _, modeName in ipairs(globalDestruction_config.modeOrder) do
  for _, category in ipairs(globalDestruction_config.categories) do
    local size = samples[category.name]
    local record = {
      category = category, meshFrame = frame,
      bounds = { min = vec3(-size[1], -size[2], 0), max = vec3(size[1], size[2], size[3]) }
    }
    local description = assert(globalDestruction_bodies.describe(record, modeName))
    local variables = {}
    for name, value in pairs(description.variables) do
      table.insert(variables, string.format("%q: %s", name, value))
    end
    table.insert(rows, string.format('{"label": "%s %s", "model": "%s", "variables": {%s}}',
      modeName, category.name, description.model, table.concat(variables, ", ")))
  end
end
print("[" .. table.concat(rows, ",\n") .. "]")
