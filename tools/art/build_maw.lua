-- The Maw: the boss guarding each level's exit portal. A huge hunched cave predator: a hump of
-- folded, ridged hide, a low head sunk between the shoulders with a gaping red maw full of teeth,
-- small amber eyes, and two enormous arms whose clawed hands drag along the ground.
-- (Original design; shape and mood taken from references/rancor-inspiration.)
--
-- Drawn procedurally: each body part is a shaded ellipse or tapering capsule lit from the top left,
-- painted back to front into a tone buffer, then given a dark outline. Faces right.
--
--   aseprite -b --script-param out=art --script tools/art/build_maw.lua

local W, H = 54, 42
local out = (app.params and app.params.out) or "art"

local SKIN = { "2a170c", "452a17", "65401f", "86592f", "a8743f", "c99358" }
local MOUTH = { "2a0808", "5a1010", "8e1f1a", "b8352a" }
local BONE = { "7a6e58", "b8ad92", "e6dcc4" }
local OUTLINE = "1c1009"
local EYE = { "ff7a1a", "ffd27a" }

local function hex(h)
  return app.pixelColor.rgba(tonumber(h:sub(1, 2), 16), tonumber(h:sub(3, 4), 16), tonumber(h:sub(5, 6), 16), 255)
end

-- light from the top left, a little toward the viewer
local LX, LY, LZ = -0.55, -0.7, 0.45
local function lit(nx, ny)
  local nz = math.sqrt(math.max(0, 1 - nx * nx - ny * ny))
  return nx * LX + ny * LY + nz * LZ
end

local function hash(x, y)
  local n = math.sin(x * 12.9898 + y * 78.233) * 43758.5453
  return n - math.floor(n)
end

local function new_buf()
  local b = {}
  for y = 0, H - 1 do
    b[y] = {}
  end
  return b
end

-- every primitive gets its own id, so creases can be drawn where one part overlaps another
local cur_id = 0
local function put(b, x, y, kind, tone)
  x = math.floor(x + 0.5); y = math.floor(y + 0.5)
  if x < 0 or x >= W or y < 0 or y >= H then return end
  b[y][x] = { kind, tone, cur_id }
end

local function skin_tone(l, x, y, bias, folds)
  local v = l * 0.55 + 0.42 + (hash(x, y) - 0.5) * 0.16 + (bias or 0)
  if folds and ((y + math.floor(x * 0.35)) % 4 == 0) then v = v - 0.17 end  -- hide folds
  local i = math.floor(v * 6) + 1
  return math.max(1, math.min(6, i))
end

local function ellipse(b, cx, cy, rx, ry, bias, folds, kind)
  cur_id = cur_id + 1
  for y = math.floor(cy - ry) - 1, math.ceil(cy + ry) + 1 do
    for x = math.floor(cx - rx) - 1, math.ceil(cx + rx) + 1 do
      local nx, ny = (x - cx) / rx, (y - cy) / ry
      if nx * nx + ny * ny <= 1 then
        if kind then
          put(b, x, y, kind, 1)
        else
          put(b, x, y, "skin", skin_tone(lit(nx, ny), x, y, bias, folds))
        end
      end
    end
  end
end

-- tapering capsule from (x0,y0) radius r0 to (x1,y1) radius r1
local function limb(b, x0, y0, r0, x1, y1, r1, bias)
  cur_id = cur_id + 1
  local dx, dy = x1 - x0, y1 - y0
  local len2 = dx * dx + dy * dy
  local rmax = math.max(r0, r1)
  for y = math.floor(math.min(y0, y1) - rmax) - 1, math.ceil(math.max(y0, y1) + rmax) + 1 do
    for x = math.floor(math.min(x0, x1) - rmax) - 1, math.ceil(math.max(x0, x1) + rmax) + 1 do
      local t = len2 > 0 and math.max(0, math.min(1, ((x - x0) * dx + (y - y0) * dy) / len2)) or 0
      local px, py = x0 + dx * t, y0 + dy * t
      local r = r0 + (r1 - r0) * t
      local ox, oy = x - px, y - py
      if ox * ox + oy * oy <= r * r then
        put(b, x, y, "skin", skin_tone(lit(ox / r, oy / r), x, y, bias, true))
      end
    end
  end
end

-- a curved claw from (x,y) heading (dx,dy), bending downward
local function claw(b, x, y, dx, dy, len)
  cur_id = cur_id + 1
  for k = 0, len do
    local f = k / len
    local px = x + dx * k
    local py = y + dy * k + f * f * 1.6
    put(b, px, py, "bone", f < 0.4 and 2 or (f < 0.8 and 3 or 1))
  end
end

local function arm(b, s, e, h, bias, reach)
  limb(b, s[1], s[2], 4.2, e[1], e[2], 3.4, bias)
  limb(b, e[1], e[2], 3.4, h[1], h[2], 2.8, bias)
  -- big knuckled hand
  ellipse(b, h[1] + 0.5, h[2] + 0.5, 3.6, 3.0, bias, false)
  local dx, dy = h[1] - e[1], h[2] - e[2]
  local l = math.sqrt(dx * dx + dy * dy)
  dx, dy = dx / l, dy / l
  -- three long claws fanned around the forearm's direction
  for i = -1, 1 do
    local a = math.atan(dy, dx) + i * 0.45 + (reach or 0)
    claw(b, h[1] + math.cos(a) * 2.6, h[2] + math.sin(a) * 2.6, math.cos(a), math.sin(a), 4)
  end
end

local function leg(b, hip, knee, foot, bias)
  limb(b, hip[1], hip[2], 4.6, knee[1], knee[2], 3.8, bias)
  limb(b, knee[1], knee[2], 3.8, foot[1], foot[2] - 1, 3.0, bias)
  ellipse(b, foot[1] + 1.5, foot[2], 4.2, 1.8, bias, false)
  for i = 0, 2 do
    put(b, foot[1] + 4 + i * 0.0, foot[2] - 0.5 + i * 0.6, "bone", 2)
  end
end

-- one pose -> image
local function pose(p)
  local b = new_buf()
  local bob, jaw, hd = p.bob or 0, p.jaw or 0.3, p.head or 0
  local la, lb = p.legA or 0, p.legB or 0
  -- far side first, pushed into shadow
  arm(b, { p.bs[1], p.bs[2] + bob }, { p.be[1], p.be[2] + bob }, p.bh, -0.22)
  leg(b, { 19, 29 + bob }, { 16 + lb, 35 }, { 17 + lb, 40 }, -0.2)
  -- the body: a great hump, the barrel of the chest, a sagging belly
  ellipse(b, 22, 21 + bob, 14, 11, 0, true)
  ellipse(b, 17, 14 + bob, 10, 8, 0.03, true)
  ellipse(b, 27, 26 + bob, 10, 7, -0.05, true)
  ellipse(b, 31, 17 + bob, 8, 7, 0.02, true)   -- shoulders
  -- ridges along the spine
  for k = 0, 7 do
    local a = math.pi * (1.05 + k * 0.085)
    local rx, ry = 17 + math.cos(a) * 10.5, 14 + bob + math.sin(a) * 8.5
    put(b, rx, ry, "skin", 1)
    put(b, rx + 1, ry, "skin", 2)
    put(b, rx, ry + 1, "skin", 4)
  end
  leg(b, { 26, 30 + bob }, { 24 + la, 35 }, { 25 + la, 40 }, 0)
  -- head, low and thrust forward under a heavy brow
  local hx, hy = 39, 20 + bob + hd
  ellipse(b, hx, hy, 7.5, 6.5, 0.04, true)
  ellipse(b, hx - 1, hy - 4.5, 6, 2.6, -0.1, false)          -- brow ridge
  ellipse(b, hx + 2, hy + 3 + jaw * 3, 6.5, 3.2, -0.02, false) -- lower jaw drops as it opens
  -- the maw
  cur_id = cur_id + 1
  local mx, my = hx + 3.5, hy + 1.5 + jaw * 1.5
  local mrx, mry = 5.2, 0.8 + jaw * 3.6
  for y = math.floor(my - mry) - 1, math.ceil(my + mry) + 1 do
    for x = math.floor(mx - mrx) - 1, math.ceil(mx + mrx) + 1 do
      local nx, ny = (x - mx) / mrx, (y - my) / mry
      if nx * nx + ny * ny <= 1 then
        local depth = 1 - math.min(1, math.sqrt(nx * nx + ny * ny))
        local t = 2 + (depth > 0.55 and -1 or 0) + (ny > 0.35 and 1 or 0)
        if x > mx + 2 then t = math.min(4, t + 1) end
        put(b, x, y, "mouth", math.max(1, math.min(4, t)))
      end
    end
  end
  -- teeth: a ragged row on each jaw
  if mry > 1.4 then
    for x = math.floor(mx - mrx + 1), math.floor(mx + mrx) do
      if (x % 2) == 0 then
        put(b, x, my - mry + 0.6, "bone", 3)
        if mry > 2.5 and (x % 4) == 0 then put(b, x, my - mry + 1.6, "bone", 2) end
        put(b, x + 1, my + mry - 0.6, "bone", 3)
      end
    end
  end
  -- small deep-set eyes that catch the light
  put(b, hx + 1, hy - 3, "eye", 1)
  put(b, hx + 2, hy - 3, "eye", 2)
  put(b, hx - 2, hy - 2, "eye", 1)
  -- near arm in front of everything
  arm(b, { p.fs[1], p.fs[2] + bob }, { p.fe[1], p.fe[2] + bob }, p.fh, 0.02, p.reach)

  -- creases: skin just behind a part that overlaps it goes two tones darker
  local dark = {}
  for y = 0, H - 1 do
    for x = 0, W - 1 do
      local c = b[y][x]
      if c and c[1] == "skin" then
        for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
          local n = (b[y + d[2]] or {})[x + d[1]]
          if n and n[3] > c[3] and n[1] ~= "bone" and n[1] ~= "eye" then
            dark[#dark + 1] = c
            break
          end
        end
      end
    end
  end
  for _, c in ipairs(dark) do c[2] = math.max(1, c[2] - 2) end

  local img = Image(W, H, ColorMode.RGB)
  img:clear(app.pixelColor.rgba(0, 0, 0, 0))
  for y = 0, H - 1 do
    for x = 0, W - 1 do
      local c = b[y][x]
      if c then
        local k, t = c[1], c[2]
        local col
        if k == "skin" then col = SKIN[t]
        elseif k == "mouth" then col = MOUTH[t]
        elseif k == "bone" then col = BONE[t]
        else col = EYE[t] end
        img:drawPixel(x, y, hex(col))
      end
    end
  end
  -- outline: every empty pixel touching the creature
  local ol = {}
  for y = 0, H - 1 do
    for x = 0, W - 1 do
      if not b[y][x] then
        for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
          local nx, ny = x + d[1], y + d[2]
          if nx >= 0 and nx < W and ny >= 0 and ny < H and b[ny][nx] then
            ol[#ol + 1] = { x, y }
            break
          end
        end
      end
    end
  end
  for _, q in ipairs(ol) do img:drawPixel(q[1], q[2], hex(OUTLINE)) end
  return img
end

-- arms at rest: shoulders high, elbows out, knuckles on the ground
local function rest(o)
  o.fs = o.fs or { 33, 17 }; o.fe = o.fe or { 40, 27 }; o.fh = o.fh or { 44, 36 }
  o.bs = o.bs or { 26, 16 }; o.be = o.be or { 31, 27 }; o.bh = o.bh or { 35, 36 }
  return o
end

local poses = {
  rest({ bob = 0, jaw = 0.25 }),                                      -- 1 idle
  rest({ bob = 1, jaw = 0.4, fh = { 44, 37 }, bh = { 35, 37 } }),     -- 2 idle
  rest({ legA = -2, legB = 2, fh = { 42, 36 }, bh = { 37, 36 } }),    -- 3 walk
  rest({ bob = 1, jaw = 0.35, fh = { 45, 36 }, bh = { 34, 36 } }),    -- 4 walk
  rest({ legA = 2, legB = -2, fh = { 47, 36 }, bh = { 32, 36 } }),    -- 5 walk
  rest({ bob = 1, jaw = 0.35, fh = { 45, 36 }, bh = { 34, 36 } }),    -- 6 walk
  rest({ bob = -1, jaw = 0.75, fe = { 35, 8 }, fh = { 31, 2 }, reach = -0.6 }),   -- 7 windup
  rest({ jaw = 1.0, fe = { 43, 17 }, fh = { 51, 20 }, reach = 0.3 }),            -- 8 swipe
  rest({ bob = 1, jaw = 0.6, fe = { 43, 26 }, fh = { 50, 35 } }),                -- 9 swipe follow-through
  rest({ bob = -1, head = -3, jaw = 1.0, fe = { 40, 13 }, fh = { 47, 8 }, be = { 31, 14 }, bh = { 37, 8 } }), -- 10 roar
  rest({ bob = -2, jaw = 0.8, legA = -3, legB = 3, fe = { 43, 22 }, fh = { 50, 27 }, be = { 36, 22 }, bh = { 42, 28 } }), -- 11 leap
}
local durs = { 0.5, 0.5, 0.15, 0.15, 0.15, 0.15, 0.4, 0.12, 0.2, 0.6, 0.3 }

local spr = Sprite(W, H, ColorMode.RGB)
for i = 2, #poses do spr:newEmptyFrame() end
for i, p in ipairs(poses) do
  spr:newCel(spr.layers[1], spr.frames[i], pose(p), Point(0, 0))
  spr.frames[i].duration = durs[i]
end
local function tag(name, a, b)
  local t = spr:newTag(a, b)
  t.name = name
end
tag("idle", 1, 2)
tag("walk", 3, 6)
tag("windup", 7, 7)
tag("swipe", 8, 9)
tag("roar", 10, 10)
tag("leap", 11, 11)
spr:saveAs(out .. "/maw.aseprite")
spr:close()
