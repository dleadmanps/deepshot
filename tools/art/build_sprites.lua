-- Builds the starting .aseprite sources in art/ from pixel grids (one char per pixel).
-- Run:  aseprite -b --script-param out=art --script tools/art/build_sprites.lua
-- Only sprites that don't exist yet are created, so it never overwrites your edits; pass
-- --script-param force=1 to reset everything. The .aseprite files are the source of truth: edit
-- them in Aseprite, then run tools/art/export.sh to write the spritesheets Godot loads.

local OUT = app.params["out"] or "art"
local FORCE = app.params["force"] == "1"
local function exists(name)
  return (not FORCE) and app.fs.isFile(OUT .. "/" .. name .. ".aseprite")
end

local PAL = {
  o = "101018", -- outline
  W = "e9edf2", -- white armour
  w = "aeb6c2", -- armour shade
  s = "6e7684", -- armour deep shade
  k = "3a3f4d", -- undersuit
  K = "5d6475", -- undersuit light
  v = "3ff2ff", -- visor glow
  V = "1a7c96", -- visor dark
  g = "6b7280", -- metal
  G = "8d96a3", -- metal light
  h = "c9d1db", -- metal highlight
  t = "ff9a3c", -- thruster glow
  y = "ffe066", -- yellow (eyes, flame core)
  r = "ff4a5c", -- red light
  c = "3fe08a", -- alien green
  C = "1f8a52", -- alien green dark
  d = "0f4a2e", -- alien green deepest
  m = "c45cff", -- magenta
  M = "6a2a91", -- magenta dark
  b = "2b3a55", -- drone body
  B = "43608a", -- drone body light
  p = "ff5cf0", -- scatter pink
  l = "7dff3a", -- plasma lime
  L = "3c8f1c", -- plasma lime dark
}

local function rgba(hex)
  return app.pixelColor.rgba(tonumber(hex:sub(1, 2), 16), tonumber(hex:sub(3, 4), 16), tonumber(hex:sub(5, 6), 16), 255)
end

local function build(name, frames, tags, dur)
  if exists(name) then return end
  local h = #frames[1]
  local w = #frames[1][1]
  local spr = Sprite(w, h, ColorMode.RGB)
  -- Palette: the colours this sprite uses, so they are one click away when editing.
  local keys = {}
  for _, f in ipairs(frames) do
    for _, row in ipairs(f) do
      for ch in row:gmatch(".") do
        if PAL[ch] and not keys[ch] then keys[ch] = true end
      end
    end
  end
  local list = {}
  for ch in pairs(keys) do list[#list + 1] = ch end
  table.sort(list)
  local pal = Palette(#list + 1)
  pal:setColor(0, Color { r = 0, g = 0, b = 0, a = 0 })
  for i, ch in ipairs(list) do
    local hex = PAL[ch]
    pal:setColor(i, Color { r = tonumber(hex:sub(1, 2), 16), g = tonumber(hex:sub(3, 4), 16), b = tonumber(hex:sub(5, 6), 16), a = 255 })
  end
  spr:setPalette(pal)
  spr.layers[1].name = "art"

  for i, f in ipairs(frames) do
    assert(#f == h, name .. " frame " .. i .. " has " .. #f .. " rows, want " .. h)
    if i > 1 then spr:newEmptyFrame() end
    local img = Image(w, h, ColorMode.RGB)
    for y, row in ipairs(f) do
      assert(#row == w, name .. " frame " .. i .. " row " .. y .. " is " .. #row .. " wide, want " .. w)
      local x = 0
      for ch in row:gmatch(".") do
        if PAL[ch] then img:drawPixel(x, y - 1, rgba(PAL[ch])) end
        x = x + 1
      end
    end
    spr:newCel(spr.layers[1], i, img, Point(0, 0))
    spr.frames[i].duration = (dur and dur[i]) or 0.1
  end
  for _, t in ipairs(tags or {}) do
    local tag = spr:newTag(t[2], t[3])
    tag.name = t[1]
  end
  spr:saveAs(OUT .. "/" .. name .. ".aseprite")
  spr:close()
end

-- Compose a frame from row blocks.
local function rows(...)
  local r = {}
  for _, part in ipairs({ ... }) do
    for _, line in ipairs(part) do r[#r + 1] = line end
  end
  return r
end

---------------------------------------------------------------- the scout (12x16, faces right)
-- An original armoured recon trooper: domed white helmet with a long visor band, white chest
-- plate over a dark undersuit, a backpack thruster on the back. Feet on the bottom row.

local HEAD = {
  "....oooo....",
  "...oWWWWoo..",
  "..oWWWWWWWo.",
  "..oWWWwvvvvo",
  "..oWwsVVVVVo",
  "...owWWWwoo.",
}
local HEAD_BOB = { -- one pixel lower (for idle breathing / run bob): blank row on top
  "............",
  "....oooo....",
  "...oWWWWoo..",
  "..oWWWWWWWo.",
  "..oWWWwvvvvo",
  "..oWwsVVVVVo",
  "...owWWWwoo.",
}
local TORSO = {
  "..ooookkoo..",
  ".oGoWWWWWo..",
  ".ogowWWWwKo.",
  ".ogokwWwkKo.",
  ".ooowkkkwo..",
  "...okwwwko..",
}
local LEGS_STAND = {
  "...oko.oko..",
  "...oKo.oKo..",
  "...oWo.oWo..",
  "...oWWooWWo.",
}
local LEGS_RUN_A = { -- stride, legs apart
  "...okooko...",
  "..oKo..oKo..",
  ".oWo....oWo.",
  ".oWWo...oWWo",
}
local LEGS_RUN_B = { -- passing, back leg lifting
  "...okkko....",
  "...oKoKo....",
  "...oWoWWo...",
  "...oWWooo...",
}
local LEGS_RUN_C = { -- stride, other phase (front foot planted further)
  "...okooko...",
  "...oKo.oKo..",
  "..oWo...oWo.",
  "..oWWo...oWWo",
}
LEGS_RUN_C[4] = "..oWWo..oWWo"
local LEGS_AIR = {
  "...okkko....",
  "..oKkoKo....",
  "..oWWooWWo..",
  "...ooo.ooo..",
}
local LEGS_AIR_T1 = { -- thruster burning under the backpack
  ".tokkko.....",
  ".yoKkoKo....",
  ".toWWooWWo..",
  "..t.oo.ooo..",
}
local LEGS_AIR_T2 = {
  ".yokkko.....",
  "tyoKkoKo....",
  ".toWWooWWo..",
  ".t..oo.ooo..",
}

-- Torso drawn 1px lower for bob frames: drop the torso's last row so the frame stays 16 tall.
local function torso_bob()
  local t = {}
  for i = 1, 5 do t[i] = TORSO[i] end
  return t
end

build("hero", {
  rows(HEAD, TORSO, LEGS_STAND),               -- 1 idle
  rows(HEAD_BOB, torso_bob(), LEGS_STAND),     -- 2 idle (breath)
  rows(HEAD, TORSO, LEGS_RUN_A),               -- 3 run
  rows(HEAD_BOB, torso_bob(), LEGS_RUN_B),     -- 4 run
  rows(HEAD, TORSO, LEGS_RUN_C),               -- 5 run
  rows(HEAD_BOB, torso_bob(), LEGS_RUN_B),     -- 6 run
  rows(HEAD, TORSO, LEGS_AIR),                 -- 7 air
  rows(HEAD, TORSO, LEGS_AIR_T1),              -- 8 thrust
  rows(HEAD, TORSO, LEGS_AIR_T2),              -- 9 thrust
}, {
  { "idle", 1, 2 }, { "run", 3, 6 }, { "air", 7, 7 }, { "thrust", 8, 9 },
}, { 0.6, 0.6, 0.09, 0.09, 0.09, 0.09, 0.1, 0.06, 0.06 })

---------------------------------------------------------------- crawler (11x7, faces left)
-- A cave bug: hard green carapace, two yellow eyes up front, six skittering legs.
local CRAWLER_BODY = {
  "....oooooo.",
  "..ooCccCCCo",
  ".oCccCcccCo",
  "oyccCccCcCo",
  "oCyCcCcCCdo",
}
build("crawler", {
  rows(CRAWLER_BODY, { ".ooooooooo.", ".o..o..o.o." }),
  rows(CRAWLER_BODY, { ".ooooooooo.", "o..o..o..o." }),
  rows(CRAWLER_BODY, { ".ooooooooo.", "..o..o..o.o" }),
}, { { "walk", 1, 3 } }, { 0.08, 0.08, 0.08 })

---------------------------------------------------------------- drone (11x9)
-- A colony security drone gone rogue: blue shell, red eye, twin rotors.
local DRONE_BODY = {
  ".o.ooooo.o.",
  "..obBBBbo..",
  ".obBrrrBbo.",
  ".obrryrrbo.",
  ".obBrrrBbo.",
  "..obbbbbo..",
  "...o.o.o...",
}
build("drone", {
  rows({ "ggg.....ggg", ".G.......G." }, DRONE_BODY),
  rows({ ".h.......h.", "gGg.....gGg" }, DRONE_BODY),
}, { { "hover", 1, 2 } }, { 0.05, 0.05 })

---------------------------------------------------------------- worm head (7x7)
build("worm", {
  {
    ".ooooo.",
    "oMmmmMo",
    "omymymo",
    "oMmmmMo",
    "omMmMmo",
    ".oMoMo.",
    "..o.o..",
  },
  {
    ".ooooo.",
    "oMmmmMo",
    "omymymo",
    "oMmmmMo",
    "omMmMmo",
    "oMo.oMo",
    "o.....o",
  },
}, { { "bite", 1, 2 } }, { 0.15, 0.15 })

---------------------------------------------------------------- weapons (point right, grip at x=1,y=3)
build("gun_blaster", { {
  "..oooooo..",
  ".oGhhhhGo.",
  "oggggggvvo",
  "okkoooooo.",
  ".oko......",
  "..o.......",
} })
build("gun_scatter", { {
  ".ooooooooo",
  "oGhhhhhppo",
  "oggggggggo",
  "okkoggggpo",
  ".okooooooo",
  "..o.......",
} })
build("gun_cutter", { {
  "..oooooooo.",
  ".oGhhhhhGro",
  "oggggggggoo",
  "okkoooooo..",
  ".oko.......",
  "..o........",
} })
build("gun_plasma", { {
  ".....ooo..",
  ".ooooLlLo.",
  "oGhhGllllo",
  "okkooLlLo.",
  ".oko..ooo.",
  "..o.......",
} })
-- Ion Repeater: stubby, triple coil, blue
PAL.u = "5c8cff"
PAL.U = "2a3f8a"
PAL.a = "b98cff"
PAL.A = "5a3a9a"
PAL.e = "fff4c2"
build("gun_ion", { {
  "...ooooo..",
  ".ooUuUuUo.",
  "oGhhhhhhuo",
  "okkoUuUuo.",
  ".oko.ooo..",
  "..o.......",
} })
build("gun_rail", { { -- Rail Lance: long twin rails with a hot core
  "..ooooooooooo",
  ".oGhhhhhhhhGo",
  "oggggeeeeeeeo",
  "okkoGhhhhhhGo",
  ".oko.oooooooo",
  "..o..........",
} })
build("gun_arc", { { -- Arc Caster: prongs with a violet spark between them
  "......oo.oo",
  ".ooooooAoAo",
  "oGhhhAaaaa.",
  "okkoooAoAo.",
  ".oko..oo.oo",
  "..o........",
} })

-- Mod chip pickup (7x7, white so the game tints it per trait), two blink frames.
build("chip", {
  {
    ".o.o.o.",
    "ooooooo",
    ".oWWWo.",
    "ooWhWoo",
    ".oWWWo.",
    "ooooooo",
    ".o.o.o.",
  },
  {
    ".o.o.o.",
    "ooooooo",
    ".ohhho.",
    "oohWhoo",
    ".ohhho.",
    "ooooooo",
    ".o.o.o.",
  },
}, { { "blink", 1, 2 } }, { 0.5, 0.15 })

---------------------------------------------------------------- parallax backgrounds (tile both ways)

local function hash(x, y, seed)
  local n = (x * 374761393 + y * 668265263 + seed * 982451653) & 0xffffffff
  n = ((n ~ (n >> 13)) * 1274126177) & 0xffffffff
  return ((n ~ (n >> 16)) & 0xffff) / 65535.0
end
local function vnoise(x, y, period, size, seed) -- tileable value noise, `period` cells across `size`
  local cs = size / period
  local gx, gy = x / cs, y / cs
  local x0, y0 = math.floor(gx), math.floor(gy)
  local fx, fy = gx - x0, gy - y0
  fx = fx * fx * (3 - 2 * fx); fy = fy * fy * (3 - 2 * fy)
  local function h(i, j) return hash(i % period, j % period, seed) end
  local a = h(x0, y0) + (h(x0 + 1, y0) - h(x0, y0)) * fx
  local b = h(x0, y0 + 1) + (h(x0 + 1, y0 + 1) - h(x0, y0 + 1)) * fx
  return a + (b - a) * fy
end
local function fbm(x, y, size, seed)
  return vnoise(x, y, 4, size, seed) * 0.5 + vnoise(x, y, 8, size, seed + 1) * 0.28
    + vnoise(x, y, 16, size, seed + 2) * 0.15 + vnoise(x, y, 32, size, seed + 3) * 0.07
end
local function mix(c1, c2, k)
  return { c1[1] + (c2[1] - c1[1]) * k, c1[2] + (c2[2] - c1[2]) * k, c1[3] + (c2[3] - c1[3]) * k }
end
local function hexc(h) return { tonumber(h:sub(1, 2), 16), tonumber(h:sub(3, 4), 16), tonumber(h:sub(5, 6), 16) } end

local function build_image(name, size, fn)
  if exists(name) then return end
  local spr = Sprite(size, size, ColorMode.RGB)
  spr.layers[1].name = "art"
  local img = Image(size, size, ColorMode.RGB)
  for y = 0, size - 1 do
    for x = 0, size - 1 do
      local c = fn(x, y)
      if c then
        img:drawPixel(x, y, app.pixelColor.rgba(math.floor(c[1]), math.floor(c[2]), math.floor(c[3]), c[4] or 255))
      end
    end
  end
  spr:newCel(spr.layers[1], 1, img, Point(0, 0))
  spr:saveAs(OUT .. "/" .. name .. ".aseprite")
  spr:close()
end

-- Far layer: the colony's old superstructure deep in the dark: rock wall, steel girders with
-- lattice bracing, a catwalk, and windows where a few lights still burn.
local ROCK_D, ROCK_L = hexc("100f18"), hexc("221f2e")
local STEEL, STEEL_L = hexc("262b38"), hexc("343b4c")
build_image("bg_far", 256, function(x, y)
  local v = fbm(x, y, 256, 11)
  local c = mix(ROCK_D, ROCK_L, math.max(0, math.min(1, (v - 0.3) * 1.6)))
  -- strata
  if (y + math.floor(fbm(x, 0, 256, 5) * 30)) % 37 < 2 then c = mix(c, ROCK_D, 0.6) end
  -- two girder columns with X bracing
  for _, gx in ipairs({ 40, 168 }) do
    local lx = x - gx
    if lx == 0 or lx == 13 then c = STEEL_L
    elseif lx > 0 and lx < 13 then
      local k = y % 13
      if k == lx or k == 13 - lx then c = STEEL end
      if y % 52 == 0 then c = STEEL_L end
    end
  end
  -- catwalk with railing
  if y == 120 or y == 121 then c = STEEL_L end
  if y > 112 and y < 120 and x % 8 == 0 then c = STEEL end
  if y == 112 then c = STEEL end
  -- a module with windows hanging off the right girder
  if x >= 184 and x < 236 and y >= 60 and y < 96 then
    c = (x == 184 or x == 235 or y == 60 or y == 95) and STEEL_L or STEEL
    if y >= 70 and y < 76 and (x - 188) % 10 < 5 then
      local lit = hash(math.floor((x - 188) / 10), 1, 77) > 0.45
      c = lit and hexc("4f8f78") or hexc("161a22")
    end
  end
  -- pipes running across
  if y == 200 or y == 203 then c = STEEL end
  if y == 201 or y == 202 then c = STEEL_L end
  return c
end)

-- Near layer: hanging rock and broken pipes, closer and darker; transparent between them.
build_image("bg_mid", 256, function(x, y)
  local edge = fbm(x, 0, 256, 21)          -- stalactite lengths along x
  local len = edge * edge * 130
  local col = fbm(0, y, 256, 33)           -- rock pillars rising from below
  local wx = math.abs(((x + col * 120) % 128) - 64)
  local pillar = wx < 3 + fbm(x, y, 256, 41) * 9
  local dark, rim = hexc("0b0a12"), hexc("1c1a27")
  if y < len or pillar then
    local inner = (y < len - 2) or (pillar and wx < 1 + fbm(x, y, 256, 41) * 9)
    return inner and dark or rim
  end
  -- a cable sagging across
  local cy = 150 + math.floor(math.sin(x / 256 * math.pi * 2) * 10)
  if y == cy then return hexc("141320") end
  return nil
end)

---------------------------------------------------------------- new enemies
-- Swarmer (9x6): a small cave flier with leathery wings, flies in packs.
PAL.n = "8a2a3a"
PAL.N = "c44a5a"
build("swarmer", {
  {
    "o.......o",
    "No.....oN",
    ".NooooonN",
    "..oNyNo..",
    "...ono...",
    "....o....",
  },
  {
    ".........",
    "..ooooo..",
    "oNnNyNnNo",
    "NooNoNooN",
    "...ono...",
    "....o....",
  },
}, { { "flap", 1, 2 } }, { 0.07, 0.07 })

-- Brute (15x11, faces left): an armoured burrowing beast with a ram plate on its head.
PAL.q = "7a5a45"
PAL.Q = "a9875d"
PAL.z = "4a3528"
local BRUTE_TOP = {
  "......ooooooo..",
  "...oooQQQqqqqo.",
  "..ogGoQqqqqqqqo",
  ".ogGGoqQqqqzqqo",
  "oyGGgoqqqzqqqqo",
  "oGGgoqqqzqqqzqo",
  "ogGgoqqzqqqzqqo",
  ".ooooqzqqqzqqzo",
  "..ooooooooooooo",
}
build("brute", {
  rows(BRUTE_TOP, { "..oqo..oqo..oqo", "..ooo..ooo..ooo" }),
  rows(BRUTE_TOP, { ".oqo..oqo..oqo.", ".ooo..ooo..ooo." }),
  rows(BRUTE_TOP, { "...oqo..oqo..oq", "...ooo..ooo..oo" }),
}, { { "walk", 1, 3 } }, { 0.12, 0.12, 0.12 })

-- Spitter (9x8): clings to ceilings, hangs down and lobs acid.
build("spitter", {
  {
    "o.o.o.o.o",
    ".ooooooo.",
    "oCcCcCcCo",
    "ocCcccCco",
    ".oCyCyCo.",
    "..occco..",
    "...olo...",
    "....o....",
  },
  {
    "o.o.o.o.o",
    ".ooooooo.",
    "oCcCcCcCo",
    "ocCcccCco",
    ".oCyCyCo.",
    "..occco..",
    "..olllo..",
    "...ooo...",
  },
}, { { "spit", 1, 2 } }, { 0.5, 0.2 })

---------------------------------------------------------------- surface chip kiosk (11x16)
-- A colony supply terminal on a stand: screen on top, chip cradle glowing above it.
build("kiosk", {
  {
    ".ooooooooo.",
    "oGhhhhhhhGo",
    "ogVVVVVVVgo",
    "ogVvVvVvVgo",
    "ogVVVVVVVgo",
    "oGgggggggGo",
    ".ooogggooo.",
    "...ogGgo...",
    "...ogGgo...",
    "...ogGgo...",
    "...ogGgo...",
    "...oGrGo...",
    "...ogGgo...",
    "..ooggggo..",
    ".oGgggggGo.",
    "ooooooooooo",
  },
  {
    ".ooooooooo.",
    "oGhhhhhhhGo",
    "ogVvVVVvVgo",
    "ogVVvVvVVgo",
    "ogVvVVVvVgo",
    "oGgggggggGo",
    ".ooogggooo.",
    "...ogGgo...",
    "...ogGgo...",
    "...ogGgo...",
    "...ogGgo...",
    "...oGgGo...",
    "...ogGgo...",
    "..ooggggo..",
    ".oGgggggGo.",
    "ooooooooooo",
  },
}, { { "idle", 1, 2 } }, { 0.5, 0.5 })
