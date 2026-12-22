-- tabela slow kluczowych, tryby i limity moda
local M = {}

M.version = "0.1.2"
M.logTag = "[GlobalDestruction]"
M.settingsFile = "settings/globalDestruction/settings.json"
M.shapeReportFolder = "settings/globalDestruction/"

-- promien aktywacji w metrach
M.activationRadius = 45
-- za tym promieniem obiekt oddaje cialo innemu
M.releaseRadius = 90
-- tyle cial fizycznych tworzy przy wlaczaniu, w trakcie jazdy nie tworzy zadnych
M.poolSize = 32
-- tyle cial kazdego rodzaju powstaje co najmniej, gdy mapa ma takie obiekty
M.minBodiesPerModel = 8
-- tyle cial ustawia w jednej klatce
M.placementsPerFrame = 2
-- co ile sekund szuka obiektow w poblizu
M.searchInterval = 0.15
-- przesuwa srodek szukania do przodu o tyle sekund jazdy
M.lookAheadSeconds = 1.0
M.lookAheadMaxDistance = 35
-- blizszy obiekt zabiera cialo dalszemu przy takiej roznicy odleglosci
M.takeOverDistance = 8
-- przewrocony obiekt moze oddac cialo po tylu sekundach, wrak zostaje na miejscu
M.settleSeconds = 4
-- tyle wrakow bez fizyki zostaje na mapie
M.maxSettledObjects = 80
-- przewrocony obiekt znika po tylu sekundach
M.cleanupSeconds = 60
-- blizej niz tyle metrow od gracza przewrocony obiekt nie znika
M.cleanupMinDistance = 30
-- tyle obiektow mapy sprawdza w jednej klatce
M.scanItemsPerFrame = 1500
M.prepareItemsPerFrame = 150
-- tyle nowych modeli mierzy w jednej klatce
M.measuredShapesPerFrame = 4
-- tyle obiektow w jednej klatce zamienia na kopie bez kolizji
M.copiesPerFrame = 40

-- nazwa pliku z takim slowem jest pomijana
M.excludedKeywords = {
  "tree", "bush", "grass", "plant", "flower", "shrub", "hedge", "fern", "leaves",
  "pine", "birch", "maple", "spruce", "aspen", "cedar", "willow", "palm", "trunk", "stump",
  "rock", "boulder", "cliff", "building", "house", "bridge", "tunnel", "skylight",
  "fishing", "polesaw", "decal", "design", "signature", "poster", "gantry",
  "railway", "railroad", "train", "handrail"
}

-- te slowa blokuja tylko rozpoznawanie po wymiarach
M.excludedWhenGuessing = {
  "wall", "roof", "window", "door", "stair", "floor", "ceiling", "sidewalk", "curb", "kerb",
  "ramp", "garage", "shed", "barn", "tower", "silo", "factory", "warehouse", "shop", "store",
  "station", "church", "pier", "dock", "track", "water", "crane", "bld", "pipe", "column",
  "pillar", "interior", "trim", "vent", "chimney", "gutter", "balcony", "awning", "wire", "cable"
}

-- pierwsza pasujaca kategoria wygrywa, kolejnosc ma znaczenie
M.categories = {
  {
    name = "guardrail",
    body = "rail",
    keywords = { "guardrail", "guard_rail", "crashbarrier", "crash_barrier", "roadbarrier" }
  },
  {
    name = "barrier",
    body = "rail",
    keywords = { "jersey", "concretebarrier", "concrete_barrier", "barrier_concrete", "krail", "k_rail" }
  },
  {
    name = "signal",
    body = "post",
    keywords = { "trafficlight", "traffic_light", "trafficsignal", "traffic_signal", "stoplight", "signal" }
  },
  {
    name = "light",
    body = "post",
    keywords = { "light", "lamp" }
  },
  {
    name = "sign",
    body = "post",
    keywords = { "sign", "chevron", "delineator" }
  },
  {
    name = "prop",
    body = "box",
    keywords = {
      "trash", "garbage", "dumpster", "barrel", "mailbox", "postbox", "hydrant", "bench", "crate",
      "pallet", "cone", "newspaper", "vending", "phonebooth", "picnic", "haybale", "tirewall", "tire_stack"
    }
  },
  {
    name = "fence",
    body = "rail",
    keywords = { "fence", "gate", "barrier", "barricade", "railing", "goal" }
  },
  {
    name = "pole",
    body = "post",
    keywords = { "pole", "bollard", "post", "utility", "telephone", "parkingmeter", "parking_meter" }
  }
}

-- wieksze ksztalty zostaja statyczne, wymiary w metrach
M.limits = {
  post = { minHeight = 0.5, maxHeight = 22, minWide = 0, maxWide = 14 },
  rail = { minHeight = 0.4, maxHeight = 2.5, minWide = 0.8, maxWide = 20 },
  box = { minHeight = 0.4, maxHeight = 3, minWide = 0.25, maxWide = 3.5 }
}

M.modeOrder = { "arcade", "realistic" }

-- mass w kilogramach (rail: na metr, box: na metr szescienny), strength w niutonach na belke kotwiczaca
M.modes = {
  arcade = {
    label = "Arcade",
    caption = "Light objects. Low resistance.",
    objects = {
      guardrail = { mass = 6, strength = 4500 },
      signal = { mass = 90, strength = 9000 },
      light = { mass = 80, strength = 8000 },
      sign = { mass = 15, strength = 2500 },
      pole = { mass = 70, strength = 7000 },
      fence = { mass = 5, strength = 2500 },
      barrier = { mass = 60, strength = 4000 },
      prop = { mass = 30, strength = 600 }
    }
  },
  realistic = {
    label = "Realistic",
    caption = "More mass. More resistance.",
    objects = {
      guardrail = { mass = 30, strength = 28000 },
      signal = { mass = 260, strength = 38000 },
      light = { mass = 290, strength = 42000 },
      sign = { mass = 40, strength = 8000 },
      pole = { mass = 260, strength = 40000 },
      fence = { mass = 18, strength = 12000 },
      barrier = { mass = 300, strength = 15000 },
      prop = { mass = 90, strength = 2500 }
    }
  }
}

return M
