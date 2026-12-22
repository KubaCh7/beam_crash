-- tabela slow kluczowych, tryby i limity moda
local M = {}

M.version = "0.1.0"
M.logTag = "[GlobalDestruction]"
M.settingsFile = "settings/globalDestruction/settings.json"
M.shapeReportFolder = "settings/globalDestruction/"

-- promien aktywacji w metrach
M.activationRadius = 60
-- obiekt wraca do wersji statycznej dopiero za tym promieniem
M.releaseRadius = 85
-- limit obiektow fizycznych naraz
M.maxActiveObjects = 30
-- tyle obiektow zamienia za jednym przeladowaniem kolizji
M.batchSize = 8
-- minimalny odstep miedzy zamianami, w sekundach
M.batchInterval = 1.0
-- co ile sekund szuka obiektow w poblizu
M.searchInterval = 0.25
-- przesuwa srodek szukania do przodu o tyle sekund jazdy
M.lookAheadSeconds = 1.0
M.lookAheadMaxDistance = 35
-- przewrocony obiekt znika po tylu sekundach
M.cleanupSeconds = 45
-- blizej niz tyle metrow od gracza przewrocony obiekt nie znika
M.cleanupMinDistance = 20
-- tyle obiektow mapy sprawdza w jednej klatce
M.scanItemsPerFrame = 1500

-- nazwa pliku z takim slowem jest pomijana
M.excludedKeywords = {
  "tree", "bush", "grass", "plant", "rock", "building", "house",
  "bridge", "tunnel", "lighthouse", "skylight", "fishing", "polesaw",
  "wire", "cable", "decal", "design", "signature", "gantry", "railway",
  "railroad", "train", "handrail", "power_line", "powerline"
}

-- pierwsza pasujaca kategoria wygrywa, kolejnosc ma znaczenie
M.categories = {
  {
    name = "guardrail",
    body = "rail",
    keywords = { "guardrail", "guard_rail", "crashbarrier", "crash_barrier", "roadbarrier" }
  },
  {
    name = "signal",
    body = "post",
    keywords = { "trafficlight", "traffic_light", "trafficsignal", "traffic_signal", "stoplight", "signal" }
  },
  {
    name = "light",
    body = "post",
    keywords = { "streetlight", "street_light", "streetlamp", "street_lamp", "lamppost", "lamp_post", "lightpole", "light_pole" }
  },
  {
    name = "sign",
    body = "post",
    keywords = { "sign", "chevron", "delineator" }
  },
  {
    name = "pole",
    body = "post",
    keywords = { "pole", "bollard" }
  }
}

-- wieksze ksztalty zostaja statyczne, wymiary w metrach
M.maxPostHeight = 16
M.maxPostSpread = 14
M.maxRailLength = 16
M.maxRailHeight = 2.5

M.modeOrder = { "arcade", "realistic" }

-- mass w kilogramach (guardrail: na metr), strength w niutonach na belke kotwiczaca
M.modes = {
  arcade = {
    label = "Arcade",
    caption = "Light objects. Low resistance.",
    objects = {
      guardrail = { mass = 12, strength = 9000 },
      signal = { mass = 90, strength = 9000 },
      light = { mass = 80, strength = 8000 },
      sign = { mass = 15, strength = 2500 },
      pole = { mass = 70, strength = 7000 }
    }
  },
  realistic = {
    label = "Realistic",
    caption = "More mass. More resistance.",
    objects = {
      guardrail = { mass = 30, strength = 28000 },
      signal = { mass = 260, strength = 38000 },
      light = { mass = 220, strength = 32000 },
      sign = { mass = 40, strength = 8000 },
      pole = { mass = 200, strength = 30000 }
    }
  }
}

return M
