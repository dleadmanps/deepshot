extends Node2D
## The cave: every pixel is a cell of some material, simulated falling-sand style.
##
## Performance (the usual approach for cellular worlds): the grid is split into 32x32 chunks and
## only chunks where something changed last step are simulated ("dirty chunks"); the rest sleep.
## Cells live in flat PackedByteArrays, the picture is one RGBA buffer that changed cells write
## into, uploaded to one texture per frame. Loose flying pixels ("debris") are a separate,
## capped particle list that settles back into the grid when it lands.

enum { EMPTY, BEDROCK, ROCK, REGOLITH, METAL, BIOMASS, CRYSTAL, LAMP,
	DUST, RUBBLE, GRAVEL, SHARDS,
	WATER, FUEL, ACID, ICHOR,
	FIRE, SMOKE, STEAM, LAVA, METHANE, HEARTSTONE, NMAT }

const W := 640
const H := 1280
const CH := 32
const CW := W / CH
const CHH := H / CH
const MAX_DEBRIS := 1800
const GRAVITY := 260.0

# Density decides what can move into what: a cell sinks into anything lighter. Static solids are
# 255 and never move or get displaced; 0 is empty, 1 gas.
var DENS := PackedByteArray()
var COLORS := []          # per material: [base Color, variation, glow]
# Lighting mask, one RG pair per cell, uploaded with the picture: R is how much the cell blocks
# light (solids 0.55 per pixel, so light soaks a couple of pixels into a surface), G how much it
# glows. The lighting shader marches through it for shadows.
var OPAQUE := PackedByteArray()
var GLOW := PackedByteArray()
var LIGHT_COLOR := []     # per material: the colour of the light it gives off (or null)
var mask := PackedByteArray()
var mask_img: Image
var mask_tex: ImageTexture
var lut := PackedByteArray()   # material * 16 shades * RGBA

var mat := PackedByteArray()
var shade := PackedByteArray()
var life := PackedByteArray()
var stamp := PackedByteArray()
var tick := 0
var awake := PackedByteArray()      # chunks to simulate this step
var wake_next := PackedByteArray()  # chunks touched during this step
var rgba := PackedByteArray()
var img: Image
var tex: ImageTexture
var view: Sprite2D
var rng := RandomNumberGenerator.new()

# Debris (flying pixels): parallel arrays, compacted when one settles.
var dx := PackedFloat32Array()
var dy := PackedFloat32Array()
var dvx := PackedFloat32Array()
var dvy := PackedFloat32Array()
var dmat := PackedByteArray()
var dshade := PackedByteArray()

var on_cell_burn: Callable   # game hooks (sound etc.), optional


func _init() -> void:
	DENS.resize(NMAT)
	for m in NMAT:
		DENS[m] = 255
	DENS[EMPTY] = 0
	for m in [SMOKE, STEAM, FIRE]:
		DENS[m] = 1
	DENS[FUEL] = 2
	DENS[WATER] = 3
	DENS[ICHOR] = 3
	DENS[ACID] = 4
	DENS[LAVA] = 5        # heavy and slow
	DENS[METHANE] = 1     # pools under ceilings and goes up in a flash near fire
	for m in [DUST, RUBBLE, SHARDS]:
		DENS[m] = 6
	DENS[GRAVEL] = 7
	OPAQUE.resize(NMAT)
	GLOW.resize(NMAT)
	LIGHT_COLOR.resize(NMAT)
	for m in NMAT:
		OPAQUE[m] = 140 if DENS[m] >= 6 else (60 if DENS[m] >= 2 else (25 if m == SMOKE else 0))
	OPAQUE[CRYSTAL] = 70
	OPAQUE[HEARTSTONE] = 70
	OPAQUE[LAMP] = 40
	OPAQUE[LAVA] = 90
	OPAQUE[METHANE] = 0
	for m in [CRYSTAL, SHARDS, FIRE, ACID, LAMP, LAVA, HEARTSTONE]:
		GLOW[m] = 255
	GLOW[SHARDS] = 150
	GLOW[ACID] = 170
	LIGHT_COLOR[CRYSTAL] = Color("3fd8ff")
	LIGHT_COLOR[HEARTSTONE] = Color("ff5a2a")
	LIGHT_COLOR[SHARDS] = Color("6fe8ff")
	LIGHT_COLOR[FIRE] = Color("ff8a2a")
	LIGHT_COLOR[ACID] = Color("7dff3a")
	LIGHT_COLOR[LAMP] = Color("b8ffd8")
	LIGHT_COLOR[LAVA] = Color("ff5a1a")
	COLORS.resize(NMAT)
	COLORS[EMPTY] = [Color(0, 0, 0, 0), 0.0, false]
	COLORS[BEDROCK] = [Color("2b2738"), 0.09, false]   # unbreakable: dark slate with a violet cast
	COLORS[ROCK] = [Color("4a4656"), 0.08, false]
	COLORS[REGOLITH] = [Color("6b4e3d"), 0.09, false]
	COLORS[METAL] = [Color("5d6676"), 0.05, false]
	COLORS[BIOMASS] = [Color("3f6b3a"), 0.12, false]
	COLORS[CRYSTAL] = [Color("57e0e6"), 0.12, true]
	COLORS[HEARTSTONE] = [Color("ff6a3a"), 0.14, true]   # rare: heals the scout when drilled
	COLORS[LAMP] = [Color("d8fff0"), 0.05, true]
	COLORS[DUST] = [Color("a9875d"), 0.08, false]
	COLORS[RUBBLE] = [Color("7a5a45"), 0.1, false]
	COLORS[GRAVEL] = [Color("5a5664"), 0.1, false]
	COLORS[SHARDS] = [Color("7ff0f2"), 0.1, true]
	COLORS[WATER] = [Color("2f6fd0", 0.8), 0.05, false]
	COLORS[FUEL] = [Color("8a3fb8", 0.85), 0.05, false]
	COLORS[ACID] = [Color("7dff3a", 0.85), 0.08, true]
	COLORS[ICHOR] = [Color("c7f046", 0.9), 0.08, false]
	COLORS[FIRE] = [Color("ff8a2a"), 0.25, true]
	COLORS[SMOKE] = [Color("2c2a30", 0.7), 0.06, false]
	COLORS[STEAM] = [Color("c8d6e0", 0.5), 0.06, false]
	COLORS[LAVA] = [Color("ff5a1a"), 0.2, true]
	COLORS[METHANE] = [Color("7fa04a", 0.22), 0.05, false]
	lut.resize(NMAT * 16 * 4)
	for m in NMAT:
		var c: Color = COLORS[m][0]
		var v: float = COLORS[m][1]
		for s in 16:
			var k := (s / 15.0 - 0.5) * 2.0 * v
			var cc := Color(clampf(c.r + k, 0, 1), clampf(c.g + k, 0, 1), clampf(c.b + k, 0, 1), c.a)
			if m == FIRE:   # flames run from deep orange to near-white
				cc = Color("ff4d1a").lerp(Color("ffe9a0"), s / 15.0)
			elif m == LAVA:  # dark crust to bright molten
				cc = Color("a3200c").lerp(Color("ffb02a"), s / 15.0)
			var o := (m * 16 + s) * 4
			lut[o] = int(cc.r * 255)
			lut[o + 1] = int(cc.g * 255)
			lut[o + 2] = int(cc.b * 255)
			lut[o + 3] = int(cc.a * 255)


func _ready() -> void:
	rng.randomize()
	mat.resize(W * H)
	shade.resize(W * H)
	life.resize(W * H)
	stamp.resize(W * H)
	rgba.resize(W * H * 4)
	awake.resize(CW * CHH)
	wake_next.resize(CW * CHH)
	mask.resize(W * H * 2)
	mask_img = Image.create_empty(W, H, false, Image.FORMAT_RG8)
	mask_tex = ImageTexture.create_from_image(mask_img)
	img = Image.create_empty(W, H, false, Image.FORMAT_RGBA8)
	tex = ImageTexture.create_from_image(img)
	view = Sprite2D.new()
	view.centered = false
	view.texture = tex
	add_child(view)


# ---------------------------------------------------------------- cells

func idx(x: int, y: int) -> int:
	return y * W + x


func inside(x: int, y: int) -> bool:
	return x >= 0 and x < W and y >= 0 and y < H


func get_mat(x: int, y: int) -> int:
	if x < 0 or x >= W or y < 0 or y >= H:
		return BEDROCK
	return mat[y * W + x]


## Solid for walking and collision: static solids and powder piles. Liquids and gases are not.
func solid(x: int, y: int) -> bool:
	if x < 0 or x >= W or y < 0 or y >= H:
		return true
	return DENS[mat[y * W + x]] >= 6


func _paint(i: int) -> void:
	var o := (mat[i] * 16 + (shade[i] & 15)) * 4
	var p := i * 4
	rgba[p] = lut[o]
	rgba[p + 1] = lut[o + 1]
	rgba[p + 2] = lut[o + 2]
	rgba[p + 3] = lut[o + 3]
	var q := i * 2
	mask[q] = OPAQUE[mat[i]]
	mask[q + 1] = GLOW[mat[i]]


func _wake(i: int) -> void:
	var x := i % W
	var y := i / W
	var cx := x / CH
	var cy := y / CH
	wake_next[cy * CW + cx] = 1
	var lx := x - cx * CH
	var ly := y - cy * CH
	if lx == 0 and cx > 0: wake_next[cy * CW + cx - 1] = 1
	if lx == CH - 1 and cx < CW - 1: wake_next[cy * CW + cx + 1] = 1
	if ly == 0 and cy > 0: wake_next[(cy - 1) * CW + cx] = 1
	if ly == CH - 1 and cy < CHH - 1: wake_next[(cy + 1) * CW + cx] = 1


func set_cell(x: int, y: int, m: int, l: int = 0) -> void:
	if x < 0 or x >= W or y < 0 or y >= H:
		return
	var i := y * W + x
	mat[i] = m
	shade[i] = rng.randi() & 15
	life[i] = l
	_paint(i)
	_wake(i)


func _swap(i: int, j: int, par: int) -> void:
	var m := mat[i]; mat[i] = mat[j]; mat[j] = m
	var s := shade[i]; shade[i] = shade[j]; shade[j] = s
	var l := life[i]; life[i] = life[j]; life[j] = l
	stamp[j] = par
	stamp[i] = par
	_paint(i)
	_paint(j)
	_wake(i)
	_wake(j)


func wake_all() -> void:
	for c in wake_next.size():
		wake_next[c] = 1


func repaint_all() -> void:
	for i in W * H:
		_paint(i)


# ---------------------------------------------------------------- simulation

func step() -> void:
	tick += 1
	var par := (tick & 1) + 1
	var tmp := awake
	awake = wake_next
	wake_next = tmp
	wake_next.fill(0)
	for cy in range(CHH - 1, -1, -1):
		for cx in CW:
			if awake[cy * CW + cx] == 0:
				continue
			_step_chunk(cx * CH, cy * CH, par)
	_step_debris(1.0 / 60.0)


func _step_chunk(x0: int, y0: int, par: int) -> void:
	var dens := DENS
	for y in range(y0 + CH - 1, y0 - 1, -1):
		var ltr := ((y + tick) & 1) == 0
		for k in CH:
			var x := x0 + k if ltr else x0 + CH - 1 - k
			var i := y * W + x
			var m := mat[i]
			if m == EMPTY or stamp[i] == par:
				continue
			var d := dens[m]
			if d == 255:
				continue
			if d >= 6:
				_powder(x, y, i, m, d, par)
			elif d >= 2:
				_liquid(x, y, i, m, d, par)
			elif m == FIRE:
				_fire(x, y, i, par)
			else:
				_gas(x, y, i, m, par)


func _powder(x: int, y: int, i: int, m: int, d: int, par: int) -> void:
	if y + 1 >= H:
		return
	var b := i + W
	if DENS[mat[b]] < d:
		_swap(i, b, par)
		return
	var dir := 1 if (rng.randi() & 1) == 0 else -1
	var nx := x + dir
	if nx >= 0 and nx < W and DENS[mat[b + dir]] < d and DENS[mat[i + dir]] < d:
		_swap(i, b + dir, par)
		return
	nx = x - dir
	if nx >= 0 and nx < W and DENS[mat[b - dir]] < d and DENS[mat[i - dir]] < d:
		_swap(i, b - dir, par)


func _liquid(x: int, y: int, i: int, m: int, d: int, par: int) -> void:
	if m == LAVA:
		# Lava only simulates while its chunk is awake (it moved, or something touched it), so
		# still pools sleep like any other liquid; their glow and flicker come from the lighting.
		if (tick & 3) == 0:
			_lava_touch(x, y, i)
			if mat[i] != LAVA:
				return
		if rng.randf() < 0.3:
			# Viscous: skips about a third of its moves. Keep the chunk awake only if this cell
			# actually has somewhere to go, so settled pools sleep.
			if y + 1 < H and (DENS[mat[i + W]] < d or (x > 0 and DENS[mat[i - 1]] < d) or (x < W - 1 and DENS[mat[i + 1]] < d)):
				_wake(i)
			return
	if m == ACID and (tick & 3) == 0:
		_acid_eat(x, y, i)
		if mat[i] != ACID:
			return
	if y + 1 < H:
		var b := i + W
		if DENS[mat[b]] < d:
			_swap(i, b, par)
			return
		var dir0 := 1 if (rng.randi() & 1) == 0 else -1
		for s in 2:
			var dir := dir0 if s == 0 else -dir0
			var nx := x + dir
			if nx >= 0 and nx < W and DENS[mat[b + dir]] < d:
				_swap(i, b + dir, par)
				return
	# Spread sideways: up to 4 cells, to the farthest one it can reach.
	var dir := 1 if (rng.randi() & 1) == 0 else -1
	var best := -1
	for n in range(1, 5):
		var nx := x + dir * n
		if nx < 0 or nx >= W:
			break
		var j := i + dir * n
		if DENS[mat[j]] < d:
			best = j
		else:
			break
	if best >= 0:
		_swap(i, best, par)


## Lava sets what burns alight, flashes gas, and meets water in a burst of steam that leaves rock.
func _lava_touch(x: int, y: int, i: int) -> void:
	for o in [-W, W, -1, 1]:
		var j: int = i + o
		if j < 0 or j >= W * H:
			continue
		var t := mat[j]
		if t == WATER:
			mat[i] = ROCK; life[i] = 0; _paint(i)
			mat[j] = STEAM; life[j] = 90; _paint(j); _wake(j)
			return
		if (t == BIOMASS and rng.randf() < 0.2) or t == FUEL or t == METHANE:
			mat[j] = FIRE; life[j] = 30 + (rng.randi() & 31); _paint(j); _wake(j)
		elif t == EMPTY and o == -W and rng.randf() < 0.01:
			mat[j] = FIRE; life[j] = 6 + (rng.randi() & 7); _paint(j); _wake(j)


func _acid_eat(x: int, y: int, i: int) -> void:
	# Acid dissolves soft ground and biomass it touches, and is used up doing it.
	for o in [W, -1, 1, -W]:
		var j: int = i + o
		if j < 0 or j >= W * H:
			continue
		var t := mat[j]
		if t == REGOLITH or t == BIOMASS or t == RUBBLE or t == DUST:
			if rng.randf() < 0.25:
				mat[j] = SMOKE if rng.randf() < 0.3 else EMPTY
				life[j] = 40
				_paint(j)
				_wake(j)
				if rng.randf() < 0.3:
					mat[i] = EMPTY
					_paint(i)
					_wake(i)
				return


func _fire(x: int, y: int, i: int, par: int) -> void:
	var l := life[i]
	_wake(i)   # burning keeps its chunk awake
	if l <= 1:
		mat[i] = SMOKE if rng.randf() < 0.45 else EMPTY
		life[i] = 60 + (rng.randi() & 31)
		_paint(i)
		return
	life[i] = l - 1
	shade[i] = rng.randi() & 15
	_paint(i)
	# Spread to what burns, quench in water.
	for o in [-W, W, -1, 1]:
		var j: int = i + o
		if j < 0 or j >= W * H:
			continue
		var t := mat[j]
		if t == BIOMASS and rng.randf() < 0.035:
			mat[j] = FIRE; life[j] = 70 + (rng.randi() & 63); _paint(j); _wake(j)
		elif t == FUEL and rng.randf() < 0.35:
			mat[j] = FIRE; life[j] = 35 + (rng.randi() & 31); _paint(j); _wake(j)
		elif t == METHANE:
			mat[j] = FIRE; life[j] = 8 + (rng.randi() & 7); _paint(j); _wake(j)
		elif t == WATER:
			mat[i] = STEAM; life[i] = 90; _paint(i)
			if rng.randf() < 0.4:
				mat[j] = STEAM; life[j] = 90; _paint(j); _wake(j)
			return
	# Flames lick upward.
	if y > 0 and rng.randf() < 0.4:
		var up := i - W + (rng.randi() % 3 - 1)
		if up >= 0 and mat[up] == EMPTY:
			_swap(i, up, par)


func _gas(x: int, y: int, i: int, m: int, par: int) -> void:
	if m == METHANE:
		_methane(x, y, i, par)
		return
	var l := life[i]
	_wake(i)
	if l <= 1:
		if m == STEAM and rng.randf() < 0.15:
			mat[i] = WATER
		else:
			mat[i] = EMPTY
		_paint(i)
		return
	life[i] = l - 1
	if y == 0:
		return
	var dir := rng.randi() % 3 - 1
	var nx := x + dir
	if nx < 0 or nx >= W:
		dir = 0
	var up := i - W + dir
	if DENS[mat[up]] == 0 or (DENS[mat[up]] >= 2 and DENS[mat[up]] < 6 and rng.randf() < 0.3):
		_swap(i, up, par)
		return
	var side := i + (1 if (rng.randi() & 1) == 0 else -1)
	if side >= 0 and side < W * H and mat[side] == EMPTY:
		_swap(i, side, par)


## Methane lingers until something lights it. It rises, slides up sloping ceilings, and once it
## is trapped it stops moving (so its chunk can sleep).
func _methane(x: int, y: int, i: int, par: int) -> void:
	if y == 0:
		return
	var up := i - W
	if mat[up] == EMPTY:
		_swap(i, up, par)
		return
	var dir := 1 if (rng.randi() & 1) == 0 else -1
	for s in 2:
		var d := dir if s == 0 else -dir
		var nx := x + d
		if nx > 0 and nx < W - 1 and mat[up + d] == EMPTY and mat[i + d] == EMPTY:
			_swap(i, up + d, par)
			return


# ---------------------------------------------------------------- blasts and debris

## Carves a hole: cells inside `r` are blown out; some fly off as debris. `power` 1 only
## scratches rock, 2 breaks rock, 3 breaks metal. `heat` > 0 leaves fire behind.
func blast(cx: float, cy: float, r: float, power: int, heat: float = 0.0, debris: float = 0.45) -> int:
	var broken := 0
	var ir := int(ceil(r))
	var r2 := r * r
	for oy in range(-ir, ir + 1):
		for ox in range(-ir, ir + 1):
			var d2 := float(ox * ox + oy * oy)
			if d2 > r2:
				continue
			var x := int(cx) + ox
			var y := int(cy) + oy
			if x < 0 or x >= W or y < 0 or y >= H:
				continue
			var i := y * W + x
			var m := mat[i]
			if m == EMPTY or m == BEDROCK or m == FIRE:
				continue
			if m == METAL and power < 3:
				continue
			if m == ROCK and power < 2 and d2 > r2 * 0.25:
				continue
			if DENS[m] <= 1:
				continue
			if DENS[m] < 6 and DENS[m] >= 2:
				# Liquids splash rather than vanish.
				if rng.randf() < 0.5:
					_add_debris(x, y, m, shade[i], ox, oy, r, power)
				mat[i] = EMPTY
			else:
				if rng.randf() < debris:
					_add_debris(x, y, _loose(m), shade[i], ox, oy, r, power)
				mat[i] = EMPTY
				broken += 1
			if heat > 0.0 and rng.randf() < heat:
				mat[i] = FIRE
				life[i] = 20 + (rng.randi() & 31)
			_paint(i)
			_wake(i)
	return broken


## What a solid becomes once it is knocked loose.
func _loose(m: int) -> int:
	match m:
		ROCK, METAL: return GRAVEL
		CRYSTAL, LAMP: return SHARDS
		BIOMASS, REGOLITH, HEARTSTONE: return RUBBLE
	return m


func _add_debris(x: int, y: int, m: int, s: int, ox: int, oy: int, r: float, power: int) -> void:
	if dx.size() >= MAX_DEBRIS:
		return
	var dist := maxf(sqrt(float(ox * ox + oy * oy)), 0.5)
	var speed := rng.randf_range(40.0, 110.0) * (0.6 + power * 0.35) * (1.2 - dist / (r + 1.0))
	dx.append(x + 0.5)
	dy.append(y + 0.5)
	dvx.append(ox / dist * speed + rng.randf_range(-15, 15))
	dvy.append(oy / dist * speed - rng.randf_range(20, 70))
	dmat.append(m)
	dshade.append(s)


## Throws loose material (enemy remains, splashes) from a point.
func spray(x: float, y: float, m: int, count: int, speed: float) -> void:
	for n in count:
		if dx.size() >= MAX_DEBRIS:
			return
		var a := rng.randf() * TAU
		var v := rng.randf_range(0.3, 1.0) * speed
		dx.append(x)
		dy.append(y)
		dvx.append(cos(a) * v)
		dvy.append(sin(a) * v - speed * 0.5)
		dmat.append(m)
		dshade.append(rng.randi() & 15)


func _step_debris(dt: float) -> void:
	var n := dx.size()
	var k := 0
	while k < n:
		dvy[k] += GRAVITY * dt
		var px := dx[k]
		var py := dy[k]
		var tx := px + dvx[k] * dt
		var ty := py + dvy[k] * dt
		var steps := int(ceil(maxf(absf(tx - px), absf(ty - py))))
		var landed := false
		var lx := int(px)
		var ly := int(py)
		for s in range(1, steps + 1):
			var f := float(s) / steps
			var cx := int(px + (tx - px) * f)
			var cy := int(py + (ty - py) * f)
			if cx < 0 or cx >= W or cy >= H or (cy >= 0 and mat[cy * W + cx] != EMPTY and DENS[mat[cy * W + cx]] >= 2):
				landed = true
				break
			lx = cx
			ly = cy
		if landed or absf(dvx[k]) + absf(dvy[k]) < 2.0:
			if lx >= 0 and lx < W and ly >= 0 and ly < H and mat[ly * W + lx] == EMPTY:
				var i := ly * W + lx
				mat[i] = dmat[k]
				shade[i] = dshade[k]
				life[i] = 0
				_paint(i)
				_wake(i)
			# Remove by moving the last one into this slot.
			n -= 1
			dx[k] = dx[n]; dy[k] = dy[n]; dvx[k] = dvx[n]; dvy[k] = dvy[n]
			dmat[k] = dmat[n]; dshade[k] = dshade[n]
			continue
		dx[k] = tx
		dy[k] = ty
		if ty < 0:
			dvy[k] = absf(dvy[k])
		k += 1
	dx.resize(n); dy.resize(n); dvx.resize(n); dvy.resize(n); dmat.resize(n); dshade.resize(n)


# ---------------------------------------------------------------- drawing

func upload() -> void:
	img.set_data(W, H, false, Image.FORMAT_RGBA8, rgba)
	tex.update(img)
	mask_img.set_data(W, H, false, Image.FORMAT_RG8, mask)
	mask_tex.update(mask_img)
	queue_redraw()


func _draw() -> void:
	for k in dx.size():
		var o := (dmat[k] * 16 + (dshade[k] & 15)) * 4
		draw_rect(Rect2(int(dx[k]), int(dy[k]), 1, 1),
			Color8(lut[o], lut[o + 1], lut[o + 2], maxi(lut[o + 3], 200)))


func color_of(m: int) -> Color:
	var o := (m * 16 + 8) * 4
	return Color8(lut[o], lut[o + 1], lut[o + 2], lut[o + 3])
