-- wypisuje jako JSON prawdziwe parametry cial dla obu trybow
local folder = "mod/lua/ge/extensions/globalDestruction/"
package.path = "tests/?.lua;" .. package.path
require("mock_game")
for _, name in ipairs({ "config", "engine", "shapes", "bodies" }) do
  _G["globalDestruction_" .. name] = dofile(folder .. name .. ".lua")
end

-- polowy szerokosci i grubosci oraz wysokosc
local samples = {
  sign = { { 0.4, 0.05, 2.4 } }, light = { { 0.2, 0.2, 9 } }, signal = { { 0.2, 0.2, 6 } },
  pole = { { 0.2, 0.2, 7 }, { 0.06, 0.06, 1 }, { 1.2, 0.2, 13 } }, guardrail = { { 2, 0.15, 0.8 }, { 6.5, 0.15, 0.8 } },
  fence = { { 1.5, 0.05, 1.2 }, { 0.5, 0.05, 1.1 }, { 9, 0.1, 2.2 } }, barrier = { { 1.5, 0.3, 0.9 } },
  prop = { { 0.3, 0.3, 0.9 }, { 0.15, 0.15, 0.45 }, { 1.2, 0.8, 1.6 } }
}
local frame = globalDestruction_engine.makeFrame(vec3(0, 0, 0), vec3(0, 1, 0), vec3(0, 0, 1))
local rows = {}
for _, modeName in ipairs(globalDestruction_config.modeOrder) do
  for _, category in ipairs(globalDestruction_config.categories) do
    for index, size in ipairs(samples[category.name]) do
      local record = {
        category = category, meshFrame = frame, center = frame.pos,
        bounds = { min = vec3(-size[1], -size[2], 0), max = vec3(size[1], size[2], size[3]) }
      }
      local description = globalDestruction_bodies.describe(record, modeName)
      local variables = {}
      for name, value in pairs(description.variables) do
        table.insert(variables, string.format("%q: %s", name, value))
      end
      table.insert(rows, string.format('{"label": "%s %s %d", "model": "%s", "variables": {%s}}',
        modeName, category.name, index, description.model, table.concat(variables, ", ")))
    end
  end
end
print("[" .. table.concat(rows, ",\n") .. "]")
