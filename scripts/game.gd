extends Node2D
## Deepshot: a pixel-physics roguelike shooter. A recon scout drops into a derelict mining colony
## under an alien world and fights down through it, level by level, with energy weapons that cut
## and blast the simulated terrain. Reach the exit at the bottom of each level, pick an upgrade,
## go deeper. Mod chips found on the way are socketed into weapons at the modify bench (Tab).

const Sand := preload("res://scripts/sand.gd")
const Body := preload("res://scripts/body.gd")
const Sprites := preload("res://scripts/sprites.gd")
const Mods := preload("res://scripts/mods.gd")

const VIEW := Vector2(384, 216)
const SAVE := "user://deepshot.cfg"
const ZOOM := 2.0
const MAX_SHOTS := 500
# Energy: every weapon runs on it, and the only way to get more is to drill the glowing blue
# crystal in the cave walls. Cost per shot (the cutting laser's is per second of beam); each chip
# fitted adds 15% to its weapon's cost.
const AMMO_START := 160.0
const AMMO_MAX := 300.0
const AMMO_PER_CRYSTAL := 1.2
const HP_PER_HEARTSTONE := 0.9   # armour back per cell of heartstone drilled
# The surface shop: four chips on kiosks around the landing pad at the start of each level, paid
# for in energy (the same energy your weapons run on).
const CHIP_PRICE := {"stat": 25, "path": 30, "hit": 35, "multi": 45, "form": 50, "trigger": 60}
const AMMO_COST := {"blaster": 1.0, "scatter": 4.0, "cutter": 6.0, "plasma": 10.0, "ion": 0.5, "rail": 8.0, "arc": 3.0}

# Weapons as they behave with no chips in them. With chips, every weapon fires projectiles built
# by scripts/mods.gd (Mods.BASES says what each starts from). `power`: 1 scratches rock, 2 breaks
# rock, 3 breaks metal plating. Nothing breaks bedrock.
const GUNS := {
	"blaster": {"name": "Pulse Blaster", "color": Color("3ff2ff")},
	"scatter": {"name": "Scatter Blaster", "color": Color("ff5cf0")},
	"cutter": {"name": "Cutting Laser", "beam": true, "dps": 55.0, "range": 150.0, "r": 2.2, "power": 2,
		"color": Color("ff4a5c")},
	"plasma": {"name": "Plasma Launcher", "color": Color("7dff3a")},
	"ion": {"name": "Ion Repeater", "color": Color("5c8cff")},
	"rail": {"name": "Rail Lance", "rail": true, "cd": 1.0, "dmg": 60.0, "range": 260.0, "dig": 40, "r": 1.6,
		"power": 2, "color": Color("fff4c2")},
	"arc": {"name": "Arc Caster", "arc": true, "cd": 0.35, "dmg": 22.0, "range": 95.0, "chain": 2, "r": 2.0,
		"power": 1, "color": Color("b98cff")},
}

const UPGRADES := [
	{"id": "dmg", "name": "Overcharged Cells", "text": "+30% weapon damage"},
	{"id": "rate", "name": "Rapid Capacitors", "text": "Fire 25% faster"},
	{"id": "split", "name": "Split Emitter", "text": "+1 projectile per shot"},
	{"id": "breach", "name": "Breacher Rounds", "text": "Shots carve 60% bigger holes"},
	{"id": "volatile", "name": "Volatile Bolts", "text": "Shots burst on impact"},
	{"id": "bounce", "name": "Reflective Bolts", "text": "Shots bounce off walls once"},
	{"id": "gun_scatter", "name": "Scatter Blaster", "text": "New weapon: a spread of bolts"},
	{"id": "gun_cutter", "name": "Cutting Laser", "text": "New weapon: a beam that mines"},
	{"id": "gun_plasma", "name": "Plasma Launcher", "text": "New weapon: big plasma blasts"},
	{"id": "chips", "name": "Salvage Cache", "text": "3 random mod chips"},
	{"id": "fuel", "name": "Extended Thruster", "text": "+50% jetpack fuel"},
	{"id": "hp", "name": "Reinforced Plates", "text": "+25 max armour, full repair"},
	{"id": "heal", "name": "Field Repair", "text": "Restore 60 armour"},
	{"id": "fireproof", "name": "Thermal Lining", "text": "Immune to fire and acid, lava hurts less"},
	{"id": "siphon", "name": "Siphon Module", "text": "Kills restore 4 armour"},
	{"id": "legs", "name": "Servo Legs", "text": "Run 20% faster, jump higher"},
	{"id": "coolant", "name": "Coolant Loop", "text": "Cutting laser heats 40% slower"},
]

var world
var overlay: Node2D
var hud: Control
var cam: Camera2D
var rng := RandomNumberGenerator.new()
var font: Font
var light_vp: SubViewport
var lm_mat: ShaderMaterial
var lm_rect: ColorRect
var tex := {}
var sfx := {}
var players: Array = []

var state := "play"     # play, upgrade, dead, paused, bench
var depth := 1
var kills := 0
var best_depth := 0
var t := 0.0
var shake := 0.0
var hint_t := 8.0
var msg := ""
var msg_t := 0.0

# The scout.
var hero
var hp := 100.0
var max_hp := 100.0
var fuel := 1.4
var max_fuel := 1.4
var speed := 72.0
var jump := 180.0
var aim := Vector2.RIGHT
var hurt_t := 0.0
var owned: Array = ["blaster"]
var gun := 0
var cooldown := 0.0
var heat := 0.0
var overheated := false
var beam_on := false
var beam_end := Vector2.ZERO
var thrusting := false
var drilling := false
var drill_tip := Vector2.ZERO
var drill_cd := 0.0
var ammo := AMMO_START
var dry_t := 0.0           # "out of energy" warning timer
# Upgrade stats.
var dmg_mult := 1.0
var rate_mult := 1.0
var extra := 0
var carve_mult := 1.0
var power_bonus := 0
var volatile := false
var bounces := 0
var fireproof := false
var siphon := 0.0
var cool_mult := 1.0

# Mods: chips you carry, and each weapon's socketed chain (left to right).
var inventory := {}        # mod id -> count
var chains := {}           # gun id -> Array of mod ids
var bench_gun := 0         # which owned weapon the bench is editing
var enemy_bolt: Dictionary
var enemy_glob: Dictionary
var ember: Dictionary

var vs := VIEW             # current viewport size (the window decides; see project stretch)
var backdrop: Node2D
var bg := {}
var light_mat: ShaderMaterial
var world_lights: Array = []   # [pos, radius, strength, colour, weight] from glowing cells
var light_scan := 0
var vis_tick := 0
var hit_snd := 0.0

var pickups: Array = []
var shop: Array = []       # {id, p, price, sold}
var vents: Array = []      # fire vents: {p, period, t}
var springs: Array = []    # water and lava pouring from cracks in cave ceilings: {p, m, left}
var nums: Array = []       # damage numbers: {p, v, t, n}
var burning := 0.0         # seconds the scout stays on fire (water puts it out)
var boss = null            # the Maw guarding the exit, while it lives
var portal_open := false
var arena := Rect2()       # the great hall around the exit portal
var mono: SystemFont       # visor readouts
var caps: FontVariation    # visor prompts: spaced capitals
var shots: Array = []      # projectiles in flight
var enemies: Array = []
var fx: Array = []         # flashes, sparks, lines, wells
var portal := Vector2.ZERO
var choices: Array = []


func _ready() -> void:
	rng.randomize()
	font = ThemeDB.fallback_font
	mono = SystemFont.new()
	mono.font_names = PackedStringArray(["JetBrainsMono Nerd Font", "JetBrains Mono", "DejaVu Sans Mono", "monospace"])
	mono.font_weight = 700
	caps = FontVariation.new()
	caps.base_font = font
	caps.spacing_glyph = 1
	for n in ["hero", "crawler", "drone", "worm", "chip", "swarmer", "brute", "spitter", "kiosk", "maw"]:
		tex[n] = Sprites.load_sheet(n)
	for g in GUNS:
		tex["gun_" + g] = Sprites.load_sheet("gun_" + g)
	bg.far = load("res://assets/sprites/bg_far.png")
	bg.mid = load("res://assets/sprites/bg_mid.png")
	enemy_bolt = Mods.DEFAULT.duplicate()
	enemy_bolt.merge({"color": Color("ff4a5c"), "len": 5.0, "r": 2.0, "speed": 230.0, "life": 2.0, "knock": 0.0}, true)
	enemy_glob = Mods.DEFAULT.duplicate()
	enemy_glob.merge({"kind": "glob", "color": Color("b6ff3a"), "r": 2.0, "gravity": 260.0, "life": 3.0, "acid": true, "knock": 0.0}, true)
	ember = Mods.DEFAULT.duplicate()
	ember.merge({"kind": "ember", "dmg": 3.0, "speed": 50.0, "gravity": 300.0, "life": 0.8, "r": 1.0, "heat": 0.6,
		"burn": true, "color": Color("ff8a2a"), "len": 0.0, "size": 0.6, "knock": 0.0}, true)
	_load_sounds()
	var cfg := ConfigFile.new()
	if cfg.load(SAVE) == OK:
		best_depth = cfg.get_value("best", "depth", 0)

	backdrop = Node2D.new()
	backdrop.draw.connect(_draw_backdrop)
	add_child(backdrop)
	world = Sand.new()
	add_child(world)
	overlay = Node2D.new()
	overlay.draw.connect(_draw_overlay)
	add_child(overlay)
	cam = Camera2D.new()
	cam.limit_left = 0
	cam.limit_top = 0
	cam.limit_right = Sand.W
	cam.limit_bottom = Sand.H
	cam.position_smoothing_enabled = true
	cam.position_smoothing_speed = 9.0
	cam.zoom = Vector2(ZOOM, ZOOM)
	add_child(cam)
	# Lighting: a full-screen pass over everything drawn so far (backdrop, world, actors).
	var light_layer := CanvasLayer.new()
	light_layer.layer = 1
	add_child(light_layer)
	var light_rect := ColorRect.new()
	light_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	light_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	light_mat = ShaderMaterial.new()
	light_mat.shader = load("res://scripts/lighting.gdshader")
	# The light map is worked out at one texel per world cell in its own small viewport.
	light_vp = SubViewport.new()
	light_vp.disable_3d = true
	light_vp.transparent_bg = false
	light_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	light_vp.size = Vector2i(200, 120)
	add_child(light_vp)
	lm_mat = ShaderMaterial.new()
	lm_mat.shader = load("res://scripts/lightmap.gdshader")
	lm_mat.set_shader_parameter("mask", world.mask_tex)
	lm_mat.set_shader_parameter("world_size", Vector2(Sand.W, Sand.H))
	lm_rect = ColorRect.new()
	lm_rect.size = Vector2(light_vp.size)
	lm_rect.material = lm_mat
	light_vp.add_child(lm_rect)
	light_mat.set_shader_parameter("mask", world.mask_tex)
	light_mat.set_shader_parameter("world_size", Vector2(Sand.W, Sand.H))
	light_mat.set_shader_parameter("light_map", light_vp.get_texture())
	light_rect.material = light_mat
	light_layer.add_child(light_rect)
	var layer := CanvasLayer.new()
	layer.layer = 2
	add_child(layer)
	hud = Control.new()
	hud.size = VIEW
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.draw.connect(_draw_hud)
	layer.add_child(hud)
	new_run()


# ---------------------------------------------------------------- runs and levels

func new_run() -> void:
	depth = 1
	kills = 0
	max_hp = 100.0
	hp = max_hp
	max_fuel = 1.4
	speed = 72.0
	jump = 180.0
	owned = ["blaster"]
	chains = {"blaster": []}
	inventory = {}
	ammo = AMMO_START
	gun = 0
	dmg_mult = 1.0; rate_mult = 1.0; extra = 0; carve_mult = 1.0; power_bonus = 0
	volatile = false; bounces = 0; fireproof = false; siphon = 0.0; cool_mult = 1.0
	hint_t = 14.0
	start_level()


func start_level() -> void:
	state = "play"
	shots.clear()
	enemies.clear()
	fx.clear()
	pickups.clear()
	shop.clear()
	vents.clear()
	springs.clear()
	nums.clear()
	burning = 0.0
	boss = null
	portal_open = false
	heat = 0.0
	overheated = false
	world.dx.clear(); world.dy.clear(); world.dvx.clear(); world.dvy.clear(); world.dmat.clear(); world.dshade.clear()
	var spawn := _generate(depth, rng.randi())
	# Let loose ground, liquids and gas settle before anyone arrives, so the first seconds of a
	# level don't pay for the whole cave shifting at once (and nothing spawns where sand will fall).
	for k in 150:
		world.step()
		if world.awake.count(1) < 12:
			break
	hero = Body.new()
	hero.w = 6
	hero.h = 12
	hero.place(spawn)
	fuel = max_fuel
	cam.position = hero.centre()
	cam.reset_smoothing()
	_spawn_enemies()
	_spawn_boss()
	_place_pickups()
	_make_shop()
	_place_vents()
	light_scan = 0
	_say("DEPTH %d" % depth)


func _say(text: String) -> void:
	msg = text
	msg_t = 2.5


## Builds the level: noise caves through regolith with rock and crystal veins, unbreakable bedrock
## shelves and boulders, wrecked colony modules (metal rooms with fuel tanks and lamps), fungus on
## the floors, pools of water, fuel and acid, one guaranteed winding shaft from the landing pad to
## the exit, and the exit chamber.
func _generate(level: int, seed_value: int) -> Vector2:
	var r := RandomNumberGenerator.new()
	r.seed = seed_value
	var W: int = Sand.W
	var H: int = Sand.H
	var caves := FastNoiseLite.new()
	caves.seed = seed_value
	caves.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	caves.frequency = 0.014
	caves.fractal_octaves = 4
	var veins := FastNoiseLite.new()
	veins.seed = seed_value + 7
	veins.frequency = 0.028
	var open := -0.02 - level * 0.012     # deeper levels are tighter
	var mat: PackedByteArray = world.mat
	var shade: PackedByteArray = world.shade
	var life: PackedByteArray = world.life
	life.fill(0)
	for y in H:
		for x in W:
			var m := Sand.EMPTY
			if x < 4 or x >= W - 4 or y >= H - 4:
				m = Sand.BEDROCK
			elif y >= 34:
				var v := caves.get_noise_2d(x, y * 1.3)
				if v > open:
					var q := veins.get_noise_2d(x, y)
					if q > 0.45:
						m = Sand.ROCK
					elif q < -0.58:
						m = Sand.CRYSTAL
					elif q < -0.42:
						m = Sand.DUST
					else:
						m = Sand.REGOLITH
			var i := y * W + x
			mat[i] = m
			shade[i] = r.randi() & 15
	# Bedrock nothing can break: long wavy shelves with a few gaps, and boulders, so the way down
	# has to be found rather than dug straight through.
	var shelf_y := 140
	while shelf_y < H - 90:
		var thick := r.randi_range(4, 7)
		var gaps: Array = []
		for n in r.randi_range(1, 3):
			gaps.append(Vector2i(r.randi_range(20, W - 80), r.randi_range(28, 56)))
		var x0 := r.randi_range(4, 110)
		var x1 := r.randi_range(W - 110, W - 4)
		var ph := r.randf() * TAU
		for x in range(x0, x1):
			var in_gap := false
			for gp in gaps:
				if x >= gp.x and x < gp.x + gp.y:
					in_gap = true
					break
			if in_gap:
				continue
			var wy := shelf_y + int(sin(x * 0.03 + ph) * 7.0 + sin(x * 0.11 + ph * 2.0) * 2.0)
			for yy in thick + int(sin(x * 0.2 + ph) * 1.5):
				var y := wy + yy
				if y > 36 and y < H - 4:
					mat[y * W + x] = Sand.BEDROCK
		shelf_y += r.randi_range(120, 180)
	for n in 16 + level * 4:
		var bx := r.randi_range(10, W - 10)
		var by := r.randi_range(60, H - 30)
		var br := r.randi_range(4, 9)
		for oy in range(-br, br + 1):
			for ox in range(-br - 3, br + 4):
				var d := Vector2(ox * 0.75, oy).length() + r.randf() * 1.5
				var x := bx + ox
				var y := by + oy
				if d < br and x > 3 and x < W - 4 and y > 36 and y < H - 4:
					mat[y * W + x] = Sand.BEDROCK
	# The surface crust the scout lands on, and the landing pad.
	var sx := W / 2
	_fill_rect(sx - 26, 30, 52, 3, Sand.METAL)
	_fill_rect(4, 33, W - 8, 6, Sand.REGOLITH)
	# Colony wreckage.
	for n in 3 + level:
		var rw := r.randi_range(36, 70)
		var rh := r.randi_range(20, 30)
		var rx := r.randi_range(10, W - rw - 10)
		var ry := r.randi_range(90, H - 120)
		_fill_rect(rx, ry, rw, rh, Sand.METAL)
		_fill_rect(rx + 2, ry + 2, rw - 4, rh - 4, Sand.EMPTY)
		var door_left := r.randf() < 0.5
		_fill_rect(rx if door_left else rx + rw - 2, ry + rh - 12, 2, 10, Sand.EMPTY)
		# A fuel tank: shoot it and it spills and burns.
		var tx := rx + r.randi_range(6, rw - 16)
		_fill_rect(tx, ry + rh - 11, 10, 9, Sand.METAL)
		_fill_rect(tx + 1, ry + rh - 10, 8, 7, Sand.FUEL)
		# A ceiling lamp still running on emergency power.
		_fill_rect(rx + rw / 2 - 3, ry + 2, 6, 1, Sand.LAMP)
	# Most passages tall enough to walk through (the scout is 12 px).
	_clearance(18)
	# The shaft: a winding tunnel from the pad down to the exit (it cuts through bedrock too, so
	# every level can be finished).
	var ex := r.randi_range(110, W - 110)
	var p := Vector2(sx, 36)
	var lamps: Array = []
	while p.y < H - 40:
		p.y += r.randf_range(1.0, 3.0)
		p.x += clampf((ex - p.x) * 0.02 + r.randf_range(-3.0, 3.0), -4.0, 4.0)
		p.x = clampf(p.x, 20, W - 20)
		_carve(int(p.x), int(p.y), 9)
		if int(p.y) % 150 < 3 and (lamps.is_empty() or p.y - lamps[-1].y > 100):
			lamps.append(p)
	# Survey lamps the colony bolted along the main shaft.
	for lp in lamps:
		_fill_rect(int(lp.x) + 9, int(lp.y) - 1, 2, 3, Sand.LAMP)
	# The exit: a great domed hall on the bedrock floor, where the Maw waits by the sealed portal.
	portal = Vector2(ex, H - 26)
	arena = Rect2(ex - 96, H - 92, 192, 88)
	_fill_rect(ex - 88, H - 52, 176, 40, Sand.EMPTY)       # flat-floored hall...
	for k in range(-80, 81, 8):
		_carve(ex + k, H - 52, 30 - absi(k) / 5)           # ...under a dome
	_fill_rect(ex - 92, H - 12, 184, 8, Sand.METAL)
	for k in range(-80, 81, 32):
		_fill_rect(ex + k - 1, H - 13, 3, 1, Sand.LAMP)
	# Fungus carpets on cave floors (it burns), and pools that settle where they fall.
	for y in range(40, H - 6):
		for x in range(5, W - 5):
			var i := y * W + x
			if mat[i] == Sand.EMPTY and mat[i + W] == Sand.REGOLITH and r.randf() < 0.07:
				for k in r.randi_range(1, 3):
					if mat[i - k * W] == Sand.EMPTY:
						mat[i - k * W] = Sand.BIOMASS
	for n in 9 + level * 2:
		var lx := r.randi_range(20, W - 30)
		var ly := r.randi_range(70, H - 60)
		var liquid := Sand.WATER
		var roll := r.randf()
		if roll < 0.15:
			liquid = Sand.FUEL
		elif roll < 0.3 + 0.04 * level:
			liquid = Sand.ACID
		for yy in 6:
			for xx in 14:
				var i := (ly + yy) * W + lx + xx
				if mat[i] == Sand.EMPTY:
					mat[i] = liquid
	# Hazards. Sealed pockets of lava, acid or methane inside solid ground that spill out when you
	# drill or blast into them; lava lakes in the deeper half; methane clouds under cave ceilings.
	for n in 16 + level * 5:
		var px := r.randi_range(14, W - 14)
		var py := r.randi_range(70, H - 20)
		var here := mat[py * W + px]
		if here == Sand.EMPTY or here == Sand.BEDROCK or here == Sand.METAL:
			continue
		var roll2 := r.randf()
		var fill := Sand.METHANE
		if roll2 < 0.28:
			fill = Sand.WATER
		elif py > 220 and roll2 < 0.5 + 0.05 * level:
			fill = Sand.LAVA
		elif roll2 < 0.78:
			fill = Sand.ACID
		var rx2 := r.randi_range(4, 9)
		var ry2 := r.randi_range(3, 6)
		for oy in range(-ry2, ry2 + 1):
			for ox in range(-rx2, rx2 + 1):
				var x := px + ox
				var y := py + oy
				if x < 5 or x > W - 6 or y < 40 or y > H - 6:
					continue
				if float(ox * ox) / (rx2 * rx2) + float(oy * oy) / (ry2 * ry2) <= 1.0:
					var m := mat[y * W + x]
					if m == Sand.REGOLITH or m == Sand.ROCK or m == Sand.DUST or m == Sand.CRYSTAL:
						mat[y * W + x] = fill
	for n in 2 + level * 2:
		var lx := r.randi_range(20, W - 56)
		var ly := r.randi_range(int(H * 0.35), H - 60)
		for yy in 10:
			for xx in 36:
				var i := (ly + yy) * W + lx + xx
				if mat[i] == Sand.EMPTY:
					mat[i] = Sand.LAVA
	for n in 3 + level:
		var gx := r.randi_range(20, W - 40)
		var gy := r.randi_range(90, H - 60)
		for yy in 6:
			for xx in 16:
				var i := (gy + yy) * W + gx + xx
				if mat[i] == Sand.EMPTY:
					mat[i] = Sand.METHANE
	# Keep the landing site safe: nothing nasty in the first stretch below the pad.
	for y in range(34, 110):
		for x in range(sx - 40, sx + 40):
			var m := mat[y * W + x]
			if m == Sand.LAVA or m == Sand.ACID or m == Sand.METHANE:
				mat[y * W + x] = Sand.REGOLITH if y > 40 else Sand.EMPTY
	# Heartstone: small glowing orange-red clusters, much rarer than the blue crystal.
	var hearts := 0
	var htries := 0
	while hearts < 18 + level * 2 and htries < 2000:
		htries += 1
		var hx := r.randi_range(12, W - 12)
		var hy := r.randi_range(60, H - 30)
		var hm := mat[hy * W + hx]
		if hm != Sand.REGOLITH and hm != Sand.ROCK and hm != Sand.DUST:
			continue
		hearts += 1
		var hr := r.randf_range(2.8, 4.5)
		for oy in range(-4, 5):
			for ox in range(-4, 5):
				var x := hx + ox
				var y := hy + oy
				if Vector2(ox, oy * 1.3).length() + r.randf() * 1.2 > hr:
					continue
				var m := mat[y * W + x]
				if m == Sand.REGOLITH or m == Sand.ROCK or m == Sand.DUST:
					mat[y * W + x] = Sand.HEARTSTONE
	# ...and the Maw's hall clear for the fight.
	for y in range(int(arena.position.y), int(arena.end.y)):
		for x in range(int(arena.position.x), int(arena.end.x)):
			var m := mat[y * W + x]
			if m == Sand.LAVA or m == Sand.ACID or m == Sand.METHANE or m == Sand.FUEL:
				mat[y * W + x] = Sand.EMPTY
	# Springs: cracks in cave ceilings that pour water (and, deeper, lava) while you're near, so
	# there is always something flowing. Each runs dry eventually.
	var tries := 0
	while springs.size() < 5 + level * 2 and tries < 4000:
		tries += 1
		var lava := springs.size() >= 4 + level
		var x := r.randi_range(16, W - 16)
		var y := r.randi_range(int(H * 0.35) if lava else 80, H - 90)
		if mat[y * W + x] != Sand.EMPTY or arena.grow(20).has_point(Vector2(x, y)) or absi(x - sx) < 50 and y < 120:
			continue
		while y > 40 and mat[(y - 1) * W + x] == Sand.EMPTY:
			y -= 1
		if y <= 40:
			continue
		springs.append({"p": Vector2(x, y), "m": Sand.LAVA if lava else Sand.WATER, "left": 350 if lava else 900})
	world.repaint_all()
	# Only wake chunks that hold something that can move; the rest sleep until disturbed.
	world.wake_next.fill(0)
	for i in W * H:
		var m := mat[i]
		if world.DENS[m] < 255 and m != Sand.EMPTY:
			world.wake_next[(i / W / Sand.CH) * Sand.CW + (i % W) / Sand.CH] = 1
	return Vector2(sx, 30)


func _fill_rect(x: int, y: int, w: int, h: int, m: int) -> void:
	for yy in range(y, y + h):
		for xx in range(x, x + w):
			if xx > 3 and xx < Sand.W - 4 and yy > 0 and yy < Sand.H - 4:
				world.mat[yy * Sand.W + xx] = m


## Raises low ceilings: any open run shorter than `need` in a column is extended upward through
## soft ground (not colony metal or bedrock), so the scout fits through most passages.
func _clearance(need: int) -> void:
	var W := Sand.W
	var mat: PackedByteArray = world.mat
	for x in range(5, W - 5):
		var y := 40
		while y < Sand.H - 6:
			if mat[y * W + x] != Sand.EMPTY:
				y += 1
				continue
			var top := y
			while y < Sand.H - 6 and mat[y * W + x] == Sand.EMPTY:
				y += 1
			var run := y - top
			if run >= 4 and run < need:
				for yy in range(maxi(top - (need - run), 36), top):
					var m := mat[yy * W + x]
					if m != Sand.METAL and m != Sand.BEDROCK and m != Sand.FUEL and m != Sand.LAMP:
						mat[yy * W + x] = Sand.EMPTY


func _carve(cx: int, cy: int, r: int) -> void:
	for yy in range(-r, r + 1):
		for xx in range(-r, r + 1):
			if xx * xx + yy * yy <= r * r:
				var x := cx + xx
				var y := cy + yy
				if x > 3 and x < Sand.W - 4 and y > 34 and y < Sand.H - 4:
					world.mat[y * Sand.W + x] = Sand.EMPTY


## Enemies come in groups: crawler packs, drone wings, swarms, spitter rows along a ceiling, brute
## pairs. Roughly 60 at depth 1 and a dozen more every level after.
func _spawn_enemies() -> void:
	var count := 48 + depth * 12
	var tries := 0
	while enemies.size() < count and tries < 8000:
		tries += 1
		var x := rng.randi_range(16, Sand.W - 16)
		var y := rng.randi_range(110, Sand.H - 60)
		if world.get_mat(x, y) != Sand.EMPTY or arena.has_point(Vector2(x, y)):
			continue
		var roll := rng.randf()
		var kind := "crawler"
		var n := rng.randi_range(2, 4)
		if roll < 0.2:
			kind = "drone"
			n = rng.randi_range(2, 3)
		elif roll < 0.36:
			kind = "swarmer"
			n = rng.randi_range(4, 7)
		elif roll < 0.5:
			kind = "spitter"
			n = rng.randi_range(2, 3)
		elif roll < 0.6 + 0.02 * depth:
			kind = "brute"
			n = rng.randi_range(1, 2)
		elif depth >= 2 and roll < 0.66 + 0.04 * depth and enemies.filter(func(e): return e.kind == "worm").size() < 1 + depth / 2:
			kind = "worm"
			n = 1
		var spread := Vector2(10, 8) if kind == "swarmer" else Vector2(14 + n * 4, 6)
		for k in n:
			var q := Vector2(x, y) + Vector2(rng.randf_range(-spread.x, spread.x), rng.randf_range(-spread.y, spread.y))
			if k == 0:
				q = Vector2(x, y)
			if world.get_mat(int(q.x), int(q.y)) == Sand.EMPTY and q.x > 8 and q.x < Sand.W - 8:
				_spawn(kind, q)


func _spawn(kind: String, p: Vector2) -> void:
	var e := {"kind": kind, "cd": rng.randf_range(0.5, 2.0), "flash": 0.0, "dir": 1.0, "ph": rng.randf() * 10.0,
		"vis": 0.0, "aware": false}
	match kind:
		"crawler":
			var b = Body.new()
			b.w = 9; b.h = 6; b.climb = 2
			b.place(p)
			while not b.hits(world, b.ix, b.iy + 1) and b.iy < Sand.H - 6:
				b.iy += 1
			e.body = b
			e.hp = 30.0 + depth * 4
		"drone":
			var b = Body.new()
			b.w = 9; b.h = 8; b.climb = 0
			b.place(p)
			e.body = b
			e.hp = 22.0 + depth * 3
			e.orbit = rng.randf() * TAU
		"swarmer":
			if world.solid(int(p.x), int(p.y)):
				return
			var b = Body.new()
			b.w = 5; b.h = 4; b.climb = 0
			b.place(p)
			e.body = b
			e.hp = 8.0 + depth * 2
			e.home = p
		"brute":
			var b = Body.new()
			b.w = 13; b.h = 10; b.climb = 3
			b.place(p)
			while not b.hits(world, b.ix, b.iy + 1) and b.iy < Sand.H - 6:
				b.iy += 1
			e.body = b
			e.hp = 110.0 + depth * 18
			e.charge = 0.0
		"spitter":
			# Hangs from the nearest ceiling above.
			var y := int(p.y)
			while y > 40 and not world.solid(int(p.x), y - 1) and int(p.y) - y < 90:
				y -= 1
			if not world.solid(int(p.x), y - 1):
				return
			e.p = Vector2(p.x, y + 4)
			e.hp = 40.0 + depth * 6
		"worm":
			e.p = p
			e.heading = Vector2.from_angle(rng.randf() * TAU)
			e.trail = [] as Array
			e.segvis = [] as Array
			e.hp = 70.0 + depth * 10
	e.max_hp = e.hp
	e.hp_lag = e.hp
	enemies.append(e)


# ---------------------------------------------------------------- the surface shop and vents

## Four kiosks on the surface either side of the landing pad, each selling one random chip.
func _make_shop() -> void:
	var ids: Array = Mods.ALL.keys()
	ids.shuffle()
	var sx := Sand.W / 2
	for k in 4:
		var id: String = ids[k]
		shop.append({"id": id, "p": Vector2(sx + [-88, -58, 58, 88][k], 33), "sold": false,
			"price": CHIP_PRICE[Mods.ALL[id].cat] + (depth - 1) * 5})


func _near_kiosk() -> int:
	if not hero:
		return -1
	for k in shop.size():
		var q: Dictionary = shop[k]
		if not q.sold and absf(hero.ix - q.p.x) < 9.0 and absf(hero.iy - q.p.y) < 8.0:
			return k
	return -1


func _buy() -> void:
	var k := _near_kiosk()
	if k < 0:
		return
	var q: Dictionary = shop[k]
	if ammo < q.price:
		_say("Not enough energy")
		_play("overheat", -10.0, 1.6)
		return
	ammo -= q.price
	q.sold = true
	inventory[q.id] = inventory.get(q.id, 0) + 1
	_flash(q.p + Vector2(0, -22), 8.0, Mods.CATS[Mods.ALL[q.id].cat].color)
	_play("upgrade", -4.0, 1.2)
	_say("Bought %s  -  Tab to fit it" % Mods.ALL[q.id].name)


## Fire vents on cave floors: they glow red as a warning, then roar a column of fire.
func _place_vents() -> void:
	var tries := 0
	while vents.size() < 4 + depth * 2 and tries < 3000:
		tries += 1
		var x := rng.randi_range(14, Sand.W - 14)
		var y := rng.randi_range(140, Sand.H - 30)
		if world.get_mat(x, y) != Sand.EMPTY:
			continue
		while y < Sand.H - 6 and not world.solid(x, y + 1):
			y += 1
		if world.get_mat(x, y) != Sand.EMPTY or y >= Sand.H - 8:
			continue
		var per := rng.randf_range(4.0, 7.0)
		vents.append({"p": Vector2(x, y), "period": per, "t": rng.randf() * per})


func _vent_phase(v: Dictionary) -> String:
	var ph := fmod(v.t, v.period)
	if ph < 1.3:
		return "fire"
	if ph > v.period - 0.9:
		return "warn"
	return "idle"


func _update_vents(dt: float) -> void:
	var hr: Rect2 = hero.rect()
	for v in vents:
		var was := _vent_phase(v)
		v.t += dt
		var now := _vent_phase(v)
		if now != "fire":
			continue
		if was != "fire" and v.p.distance_to(hero.centre()) < 160.0:
			_play("boom", -14.0, 0.5)
		var x := int(v.p.x)
		var y := int(v.p.y)
		for k in 3:
			var cx := x + rng.randi_range(-1, 1)
			var cy := y - rng.randi_range(0, 5)
			var m: int = world.get_mat(cx, cy)
			if m == Sand.EMPTY or m == Sand.METHANE or m == Sand.SMOKE:
				world.set_cell(cx, cy, Sand.FIRE, 18 + rng.randi() % 14)
		fx.append({"kind": "spark", "p": v.p + Vector2(rng.randf_range(-2, 2), -2), "v": Vector2(rng.randf_range(-12, 12), rng.randf_range(-160, -90)),
			"t": 0.4, "c": Color("ffb03a")})
		if not fireproof and hr.intersects(Rect2(v.p.x - 4, v.p.y - 34, 8, 34)):
			_hurt(40.0 * dt, false)


## Springs pour while the scout is within earshot, a cell or two a frame, until they run dry.
func _update_springs() -> void:
	var hc: Vector2 = hero.centre()
	for sp in springs:
		if sp.left <= 0 or sp.p.distance_to(hc) > 220.0:
			continue
		if (Engine.get_physics_frames() % (3 if sp.m == Sand.LAVA else 2)) != 0:
			continue
		var x := int(sp.p.x) + rng.randi_range(-1, 1)
		var y := int(sp.p.y)
		if world.get_mat(x, y) == Sand.EMPTY:
			world.set_cell(x, y, sp.m)
			sp.left -= 1


## Molten rock never sits still: re-shade random lava cells in view so pools churn and glow
## without waking the simulation.
func _churn_lava() -> void:
	var view := _view_rect()
	for k in 220:
		var x := int(view.position.x + rng.randf() * view.size.x)
		var y := int(view.position.y + rng.randf() * view.size.y)
		if x < 0 or y < 0 or x >= Sand.W or y >= Sand.H:
			continue
		var i := y * Sand.W + x
		if world.mat[i] == Sand.LAVA:
			world.shade[i] = rng.randi() & 15
			world._paint(i)


# ---------------------------------------------------------------- the Maw

## The boss: a huge hunched cave predator that sleeps in the exit hall until you come in.
func _spawn_boss() -> void:
	var b = Body.new()
	b.w = 26; b.h = 32; b.climb = 4
	b.place(Vector2(portal.x - 52, Sand.H - 14))
	while not b.hits(world, b.ix, b.iy + 1) and b.iy < Sand.H - 6:
		b.iy += 1
	var e := {"kind": "maw", "body": b, "hp": 650.0 + depth * 250.0, "cd": 1.0, "flash": 0.0, "dir": 1.0, "ph": 0.0,
		"vis": 0.0, "aware": false, "mode": "sleep", "mt": 0.0, "leap_cd": 3.0, "throw_cd": 2.5, "enraged": false}
	e.max_hp = e.hp
	e.hp_lag = e.hp
	enemies.append(e)
	boss = e


func _maw_roar(e: Dictionary) -> void:
	e.mode = "roar"
	e.mt = 1.1
	e.aware = true
	e.body.vel.x = 0.0
	shake = maxf(shake, 1.6)
	_play("boom", -2.0, 0.3)
	_say("THE MAW AWAKENS" if not e.enraged else "THE MAW IS ENRAGED")
	# The roar's blast of air shoves you back.
	var d: Vector2 = hero.centre() - e.body.centre()
	if d.length() < 90.0:
		hero.vel += d.normalized() * 180.0


func _update_maw(e: Dictionary, dt: float, ep: Vector2, hc: Vector2, dist: float, slow: float) -> void:
	var b = e.body
	e.mt -= dt
	e.leap_cd -= dt
	e.throw_cd -= dt
	var head := ep + Vector2(0, -16)
	match e.mode:
		"sleep":
			b.vel.x = 0.0
			if e.aware or arena.has_point(hc):
				_maw_roar(e)
		"roar":
			b.vel.x = 0.0
			if e.mt <= 0.0:
				e.mode = "hunt"
		"hunt":
			var face := signf(hc.x - ep.x)
			if face != 0.0:
				e.dir = face
			b.vel.x = move_toward(b.vel.x, e.dir * (46.0 if e.enraged else 30.0) * slow, 300.0 * dt)
			# It shoulders its way through soft ground to get at you.
			if b.hit_wall and Engine.get_physics_frames() % 6 == 0:
				world.blast(ep.x + e.dir * 16.0, ep.y - 6.0, 10.0, 2, 0.0, 0.3)
			var dx := absf(hc.x - ep.x)
			if dx < 32.0 and absf(hc.y - ep.y) < 34.0 and e.cd <= 0.0:
				e.mode = "windup"
				e.mt = 0.32 if e.enraged else 0.45
				b.vel.x = 0.0
				_play("boom", -16.0, 0.4)
			elif dist > 70.0 and e.leap_cd <= 0.0 and b.on_ground and _sees(head, hc):
				e.mode = "leap"
				e.mt = 0.25
				e.leap_cd = 2.8 if e.enraged else 4.2
				b.vel = Vector2(clampf((hc.x - ep.x) / 0.8, -230.0, 230.0), -270.0)
				_play("jump", -4.0, 0.35)
			elif dist > 90.0 and e.throw_cd <= 0.0 and _sees(head, hc):
				e.throw_cd = 2.0 if e.enraged else 3.0
				_maw_throw(e, ep, hc)
		"windup":
			b.vel.x = 0.0
			if e.mt <= 0.0:
				# The claws come down and rake the ground in front of it.
				e.mode = "swipe"
				e.mt = 0.35
				var cp := ep + Vector2(e.dir * 24.0, -8.0)
				world.blast(cp.x, cp.y + 6.0, 9.0, 2, 0.0, 0.5)
				shake = maxf(shake, 0.9)
				_play("boom", -8.0, 0.6)
				if hero.rect().intersects(Rect2(cp - Vector2(18, 20), Vector2(36, 34))):
					_hurt(26.0 + depth * 3.0)
					hero.vel += Vector2(e.dir * 340.0, -210.0)
		"swipe":
			if e.mt <= 0.0:
				e.mode = "hunt"
				e.cd = 0.9 if e.enraged else 1.4
		"leap":
			if e.mt <= 0.0 and b.on_ground:
				# Lands with a quake that knocks you off your feet.
				e.mode = "hunt"
				shake = maxf(shake, 1.4)
				world.blast(ep.x, ep.y + 2.0, 12.0, 2, 0.0, 0.6)
				_play("boom", -4.0, 0.45)
				if absf(hc.x - ep.x) < 44.0 and absf(hc.y - ep.y) < 26.0:
					_hurt(18.0 + depth * 2.0)
					hero.vel += Vector2(signf(hc.x - ep.x) * 200.0, -240.0)
	b.move(world, dt)
	if e.mode != "sleep" and b.rect().intersects(hero.rect()):
		_hurt(14.0)
		hero.vel += Vector2(signf(hc.x - ep.x) * 260.0, -150.0)


## Tears a boulder out of the floor and hurls it in an arc at you.
func _maw_throw(e: Dictionary, ep: Vector2, hc: Vector2) -> void:
	world.blast(ep.x + e.dir * 12.0, ep.y + 2.0, 5.0, 2, 0.0, 0.4)
	var rock := enemy_glob.duplicate()
	rock.merge({"color": Color("7a6048"), "r": 3.5, "dmg": 18.0 + depth * 2.0, "acid": false, "explode": 3.0, "power": 2}, true)
	var tf := clampf(ep.distance_to(hc) / 150.0, 0.5, 1.3)
	var from := ep + Vector2(e.dir * 10.0, -30.0)
	var d := hc - from
	var v := Vector2(d.x / tf, d.y / tf - 0.5 * rock.gravity * tf)
	rock.speed = v.length()
	_spawn_shot(rock, from, v.normalized(), null, true)
	_play("enemy_shot", -6.0, 0.4)


func _maw_dead(p: Vector2) -> void:
	boss = null
	portal_open = true
	world.spray(p.x, p.y, Sand.ICHOR, 260, 150)
	for k in 7:
		_flash(p + Vector2(rng.randf_range(-16, 16), rng.randf_range(-24, 4)), 14.0, Color("ffb03a"))
	shake = 2.0
	_play("portal", 0.0, 0.8)
	_say("THE MAW IS DEAD  -  PORTAL OPEN")


# ---------------------------------------------------------------- pickups

## Mod chips sit on cave floors; a couple of weapons you don't have yet lie deeper.
func _place_pickups() -> void:
	var guns_left: Array = GUNS.keys().filter(func(k): return not owned.has(k))
	guns_left.shuffle()
	var gun_count := mini(2, guns_left.size())
	var total := 2 + depth / 2 + gun_count     # chips are rare out in the caves
	var tries := 0
	while pickups.size() < total and tries < 8000:
		tries += 1
		var x := rng.randi_range(12, Sand.W - 12)
		var y := rng.randi_range(70 if pickups.size() >= gun_count else 300, Sand.H - 40)
		if world.get_mat(x, y) != Sand.EMPTY:
			continue
		while y < Sand.H - 6 and not world.solid(x, y + 1):
			y += 1
		if y >= Sand.H - 8 or world.get_mat(x, y) != Sand.EMPTY:
			continue
		var p := Vector2(x, y - 5)
		if pickups.any(func(q): return q.p.distance_to(p) < 55.0):
			continue
		if pickups.size() < gun_count:
			pickups.append({"kind": "gun", "id": guns_left[pickups.size()], "p": p, "ph": rng.randf() * 6.0})
		else:
			pickups.append({"kind": "chip", "id": Mods.ALL.keys().pick_random(), "p": p, "ph": rng.randf() * 6.0})


func _update_pickups(dt: float) -> void:
	var hc: Vector2 = hero.centre()
	for i in range(pickups.size() - 1, -1, -1):
		var q: Dictionary = pickups[i]
		# Dig the floor out from under one and it drops.
		if not world.solid(int(q.p.x), int(q.p.y) + 6):
			q.p.y += 60.0 * dt
		if hc.distance_to(q.p) < 10.0:
			pickups.remove_at(i)
			_flash(q.p, 8.0, _pickup_color(q))
			_play("upgrade", -6.0, 1.3)
			if q.kind == "chip":
				inventory[q.id] = inventory.get(q.id, 0) + 1
				_say("%s chip  -  Tab to fit it" % Mods.ALL[q.id].name)
			else:
				_give_gun(q.id)
				_say("NEW WEAPON: %s" % GUNS[q.id].name)


func _give_gun(id: String) -> void:
	if not owned.has(id):
		owned.append(id)
		chains[id] = []
	gun = owned.find(id)


func _pickup_color(q: Dictionary) -> Color:
	return Mods.CATS[Mods.ALL[q.id].cat].color if q.kind == "chip" else GUNS[q.id].color


# ---------------------------------------------------------------- the loop

func _physics_process(dt: float) -> void:
	t += dt
	if state == "paused" or state == "bench":
		return
	world.step()
	if state == "play":
		_update_hero(dt)
		_update_weapons(dt)
		_update_enemies(dt)
		_update_pickups(dt)
		_update_vents(dt)
		_update_springs()
		if hero.centre().distance_to(portal) < 14.0:
			if portal_open:
				_reach_portal()
			elif msg_t < 0.3:
				_say("PORTAL SEALED  -  KILL THE MAW")
	_update_shots(dt)
	_update_fx(dt)
	_update_visibility(dt)
	hint_t -= dt
	msg_t -= dt
	dry_t -= dt
	shake = maxf(shake - dt * 3.0, 0.0)


func _process(_dt: float) -> void:
	vs = get_viewport_rect().size
	hud.size = vs
	world.upload()
	if hero:
		var target: Vector2 = hero.centre() + aim * 18.0
		cam.position = target
		cam.offset = Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * shake * 2.0
	_update_lighting()
	_churn_lava()
	backdrop.queue_redraw()
	overlay.queue_redraw()
	hud.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var k: int = event.physical_keycode
		if state == "bench":
			if k == KEY_TAB or k == KEY_F or k == KEY_ESCAPE:
				state = "play"
			elif k == KEY_Q or k == KEY_E:
				bench_gun = posmod(bench_gun + (-1 if k == KEY_Q else 1), owned.size())
			elif k >= KEY_1 and k <= KEY_9 and k - KEY_1 < owned.size():
				bench_gun = k - KEY_1
			return
		if k == KEY_ESCAPE:
			if state == "play":
				state = "paused"
			elif state == "paused":
				state = "play"
		elif state == "play" and (k == KEY_TAB or k == KEY_F):
			state = "bench"
			bench_gun = gun
			_play("switch", -8.0, 0.8)
		elif state == "upgrade" and k >= KEY_1 and k <= KEY_3:
			_choose(k - KEY_1)
		elif state == "dead" and (k == KEY_R or k == KEY_SPACE):
			new_run()
		elif state == "play" and k >= KEY_1 and k <= KEY_9:
			_select(k - KEY_1)
		elif state == "play" and (k == KEY_Q or k == KEY_E):
			_cycle(-1 if k == KEY_Q else 1)
		elif state == "play" and (k == KEY_S or k == KEY_DOWN):
			_buy()
	elif event is InputEventMouseButton and event.pressed:
		if state == "bench":
			_bench_click(hud.get_local_mouse_position(), event.button_index)
		elif state == "play" and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_cycle(-1)
		elif state == "play" and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_cycle(1)
		elif state == "upgrade" and event.button_index == MOUSE_BUTTON_LEFT:
			var mp := hud.get_local_mouse_position()
			for i in choices.size():
				if _card_rect(i).has_point(mp):
					_choose(i)
		elif state == "dead" and event.button_index == MOUSE_BUTTON_LEFT:
			new_run()


func _select(i: int) -> void:
	if i < owned.size():
		gun = i
		_play("switch", -8.0)


func _cycle(d: int) -> void:
	gun = posmod(gun + d, owned.size())
	_play("switch", -8.0)


# ---------------------------------------------------------------- the modify bench

func _bench_tab_rect(i: int) -> Rect2:
	return Rect2(vs.x * 0.5 - owned.size() * 15 + i * 30, 30, 28, 18)


func _bench_slot_rect(i: int) -> Rect2:
	return Rect2(vs.x * 0.5 - Mods.MAX_SLOTS * 12 + i * 24 + 2, 74, 20, 20)


func _bench_inv_ids() -> Array:
	var ids: Array = []
	for id in Mods.ALL:
		if inventory.get(id, 0) > 0:
			ids.append(id)
	return ids


func _bench_inv_rect(i: int) -> Rect2:
	var per := 14
	return Rect2(vs.x * 0.5 - per * 11 + (i % per) * 22 + 1, 124 + (i / per) * 22, 20, 20)


## Left click: a weapon tab edits that weapon; a chip in the inventory goes into the next free
## slot; a socketed chip comes back out. Right click on a socketed chip moves it one slot left.
func _bench_click(mp: Vector2, button: int) -> void:
	for i in owned.size():
		if _bench_tab_rect(i).has_point(mp):
			bench_gun = i
			return
	var id: String = owned[bench_gun]
	var chain: Array = chains[id]
	for i in chain.size():
		if _bench_slot_rect(i).has_point(mp):
			if button == MOUSE_BUTTON_RIGHT:
				if i > 0:
					var m = chain[i]
					chain[i] = chain[i - 1]
					chain[i - 1] = m
			else:
				inventory[chain[i]] = inventory.get(chain[i], 0) + 1
				chain.remove_at(i)
			_play("switch", -10.0, 1.2)
			return
	var ids := _bench_inv_ids()
	for i in ids.size():
		if _bench_inv_rect(i).has_point(mp) and button == MOUSE_BUTTON_LEFT:
			if chain.size() >= Mods.MAX_SLOTS:
				_play("overheat", -10.0)
				return
			chain.append(ids[i])
			inventory[ids[i]] -= 1
			_play("upgrade", -10.0, 1.5)
			return


## One line describing what a spec fires, nesting payloads: "3 x FIREBALL (homing) > 3 x bolt".
func _spec_text(sp: Dictionary) -> String:
	var tags: Array = []
	for f in ["home", "wander", "sine", "boomerang", "orbit", "phase", "cryo", "burn", "acid", "well", "fire_trail", "embers"]:
		var v = sp[f]
		if (v is bool and v) or ((v is int or v is float) and v > 0 and not v is bool):
			tags.append({"home": "homing", "wander": "chaos", "fire_trail": "fire trail", "burn": "burns", "well": "gravity well"}.get(f, f))
	if sp.bounce > 0:
		tags.append("bounce %d" % sp.bounce)
	if sp.pierce > 0 and sp.pierce < 90:
		tags.append("pierce %d" % sp.pierce)
	if sp.chain > 0:
		tags.append("chain %d" % sp.chain)
	if sp.explode > 0:
		tags.append("explodes")
	var s := "%d x %s  %d dmg" % [sp.count, String(sp.kind).to_upper(), int(sp.dmg)]
	if not tags.is_empty():
		s += " (" + ", ".join(tags) + ")"
	if sp.child:
		s += "  >  " + {"impact": "on impact: ", "cluster": "cluster: ", "timer": "mid-air: "}[sp.trig] + _spec_text(sp.child)
	return s


# ---------------------------------------------------------------- the scout

func _update_hero(dt: float) -> void:
	var left := Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT)
	var right := Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT)
	var up := Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_SPACE) or Input.is_physical_key_pressed(KEY_UP)
	var move := float(right) - float(left)
	var accel := 900.0 if hero.on_ground else 520.0
	hero.vel.x = move_toward(hero.vel.x, move * speed, accel * dt)
	# Jump off the ground; held in the air, the backpack thruster lifts (until its fuel runs out).
	thrusting = false
	if up:
		if hero.on_ground:
			hero.vel.y = -jump
			_play("jump", -10.0)
		elif fuel > 0.0 and hero.vel.y > -140.0:
			hero.vel.y -= 900.0 * dt
			fuel -= dt
			thrusting = true
		elif hero.in_liquid:
			hero.vel.y -= 500.0 * dt
	if hero.on_ground:
		fuel = minf(fuel + dt * 1.6, max_fuel)
	hero.move(world, dt)
	aim = (get_global_mouse_position() - (hero.centre() + Vector2(0, -2))).normalized()
	if aim == Vector2.ZERO:
		aim = Vector2.RIGHT
	if thrusting and rng.randf() < 0.8:
		fx.append({"kind": "spark", "p": hero.centre() + Vector2(-2 * signf(aim.x), 2), "v": Vector2(rng.randf_range(-15, 15), rng.randf_range(50, 90)),
			"t": 0.25, "c": Color("ff9a3c")})
	# The cave hurts: fire and acid burn through armour.
	hurt_t -= dt
	if not fireproof:
		if hero.touches(world, Sand.FIRE):
			_hurt(22.0 * dt, false)
			_ignite(3.0)
		if hero.touches(world, Sand.ACID):
			_hurt(30.0 * dt, false)
	if hero.touches(world, Sand.LAVA):
		_hurt((20.0 if fireproof else 65.0) * dt, false)
		hero.vel.y = minf(hero.vel.y, 30.0)   # lava is thick: you sink slowly
		_ignite(1.5 if fireproof else 4.0)
	# On fire: it burns through armour until it goes out, or you get into water.
	if burning > 0.0:
		if hero.touches(world, Sand.WATER):
			burning = 0.0
			_say("FIRE OUT")
			_play("overheat", -8.0, 1.7)
			for k in 10:
				fx.append({"kind": "spark", "p": hero.centre() + Vector2(rng.randf_range(-4, 4), -4), "v": Vector2(rng.randf_range(-20, 20), rng.randf_range(-70, -30)),
					"t": 0.6, "c": Color("c8d6e0")})
		else:
			burning -= dt
			_hurt(14.0 * dt, false)
			for k in 2:
				fx.append({"kind": "spark", "p": hero.centre() + Vector2(rng.randf_range(-3, 3), rng.randf_range(-5, 5)),
					"v": Vector2(rng.randf_range(-10, 10), rng.randf_range(-70, -35)), "t": 0.35,
					"c": Color("ffd27a") if rng.randf() < 0.3 else Color("ff6a1a")})


func _ignite(secs: float) -> void:
	if burning <= 0.0:
		_say("ON FIRE  -  GET TO WATER")
		_play("boom", -16.0, 1.6)
	burning = maxf(burning, secs)


func _hurt(amount: float, flinch := true) -> void:
	if state != "play":
		return
	if flinch:
		if hurt_t > 0.0:
			return
		hurt_t = 0.5
		shake = maxf(shake, 0.6)
		_play("hurt", -4.0)
	hp -= amount
	if hp <= 0.0:
		hp = 0.0
		_die()


func _die() -> void:
	state = "dead"
	world.spray(hero.centre().x, hero.centre().y, Sand.SHARDS, 40, 110)
	_flash(hero.centre(), 18.0, Color("3ff2ff"))
	shake = 1.5
	_play("boom", 0.0)
	if depth > best_depth:
		best_depth = depth
		var cfg := ConfigFile.new()
		cfg.set_value("best", "depth", best_depth)
		cfg.save(SAVE)


# ---------------------------------------------------------------- weapons

func _muzzle() -> Vector2:
	return hero.centre() + Vector2(0, -2) + aim * 9.0


## What weapon `id` fires right now: its base, its chips, then the run's upgrades.
func _spec(id: String) -> Dictionary:
	var sp := Mods.build(Mods.base(id), chains.get(id, []))
	sp.count += extra
	_apply_upgrades(sp)
	return sp


func _apply_upgrades(sp: Dictionary) -> void:
	sp.dmg *= dmg_mult
	sp.r *= carve_mult
	sp.power += power_bonus
	sp.bounce += bounces
	if volatile:
		sp.explode += 2.5
	if sp.child:
		_apply_upgrades(sp.child)


func _update_weapons(dt: float) -> void:
	var id: String = owned[gun]
	var g: Dictionary = GUNS[id]
	var modded: bool = not chains.get(id, []).is_empty()
	cooldown -= dt
	var firing := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	beam_on = false
	drilling = Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
	if drilling:
		_drill(dt)
	if g.get("beam", false) and not modded:
		heat = maxf(heat - dt * 0.45, 0.0) if not firing or overheated else heat
		if overheated and heat < 0.25:
			overheated = false
		var beam_cost: float = AMMO_COST.cutter * dt
		if firing and not overheated and ammo < beam_cost:
			_dry()
		elif firing and not overheated:
			ammo -= beam_cost
			_fire_beam(g, dt)
			heat += dt * 0.55 * cool_mult
			if heat >= 1.0:
				overheated = true
				_play("overheat", -4.0)
		return
	heat = maxf(heat - dt * 0.6, 0.0)
	if not firing or cooldown > 0.0:
		return
	var cost: float = AMMO_COST[id] * (1.0 + 0.15 * chains.get(id, []).size())
	if ammo < cost:
		_dry()
		return
	ammo -= cost
	var col: Color = g.color
	if g.get("rail", false) and not modded:
		cooldown = g.cd / rate_mult
		_fire_rail(g)
		_play("plasma", -4.0, 1.7)
	elif g.get("arc", false) and not modded:
		cooldown = g.cd / rate_mult
		_fire_arc(g)
		_play("cutter", -6.0, 1.6)
	else:
		var sp := _spec(id)
		cooldown = maxf(sp.cd / rate_mult, 0.03)
		_emit(sp, _muzzle(), aim)
		_play(sp.sound, -10.0 if sp.cd < 0.1 else -6.0, sp.pitch)
		col = sp.color
	_flash(_muzzle(), 3.0, col)
	hero.vel -= aim * {"plasma": 60.0, "rail": 90.0}.get(id, 8.0)


## Out of energy: a dry click and a reminder where to get more.
func _dry() -> void:
	if dry_t <= 0.0:
		dry_t = 0.6
		cooldown = 0.25
		_play("overheat", -12.0, 1.6)
		_say("OUT OF ENERGY  -  drill blue crystal")


func _count_mat(c: Vector2, r: float, m: int) -> int:
	var n := 0
	var ir := int(ceil(r))
	for oy in range(-ir, ir + 1):
		for ox in range(-ir, ir + 1):
			if ox * ox + oy * oy <= r * r and world.get_mat(int(c.x) + ox, int(c.y) + oy) == m:
				n += 1
	return n


## Fires `sp.count` projectiles from `p` around `dir` (or a full ring).
func _emit(sp: Dictionary, p: Vector2, dir: Vector2, last = null) -> void:
	var n: int = maxi(sp.count, 1)
	for k in n:
		var d: Vector2
		if sp.ring:
			d = dir.rotated(TAU * k / n)
		elif n == 1:
			d = dir.rotated(deg_to_rad(rng.randf_range(-sp.spread, sp.spread)))
		else:
			d = dir.rotated(deg_to_rad(lerpf(-sp.spread, sp.spread, (k + 0.5) / n) + rng.randf_range(-2, 2)))
		_spawn_shot(sp, p, d, last)


func _spawn_shot(sp: Dictionary, p: Vector2, dir: Vector2, last = null, enemy := false) -> void:
	if shots.size() >= MAX_SHOTS:
		return
	var s := {"p": p, "v": dir * sp.speed, "sp": sp, "life": sp.life, "age": 0.0, "bounce": sp.bounce,
		"pierce": sp.pierce, "last": last, "enemy": enemy, "ph": rng.randf() * TAU, "dug": 0, "ember": 0.0}
	if sp.orbit:
		s.oa = (p - hero.centre()).angle() if hero else dir.angle()
		s.orad = p.distance_to(hero.centre()) if hero else 6.0
	shots.append(s)


## The cutting laser: a hitscan beam that melts what it touches and burns what can burn.
func _fire_beam(g: Dictionary, dt: float) -> void:
	beam_on = true
	var from := _muzzle()
	var range_px: float = g.range
	var end := from + aim * range_px
	for s in int(range_px):
		var p := from + aim * s
		if world.solid(int(p.x), int(p.y)):
			end = p
			break
		var hit = _enemy_at(p, 2.0)
		if hit:
			_damage(hit, g.dps * dmg_mult * dt, aim * 20.0)
			end = p
			break
	beam_end = end
	if world.solid(int(end.x), int(end.y)):
		world.blast(end.x, end.y, g.r * carve_mult, g.power + power_bonus, 0.06)
		if rng.randf() < 0.5:
			fx.append({"kind": "spark", "p": end, "v": Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(30, 80), "t": 0.2, "c": g.color})
	if int(t * 20.0) % 3 == 0 and rng.randf() < 0.2:
		_play("cutter", -14.0)


## Rail Lance: an instant slug that punches through every enemy in line and bores a narrow tunnel
## through up to `dig` pixels of ground.
func _fire_rail(g: Dictionary) -> void:
	var from := _muzzle()
	var end := from
	var dug := 0
	var hit: Array = []
	for st in int(g.range):
		var p := from + aim * st
		end = p
		var m: int = world.get_mat(int(p.x), int(p.y))
		if m == Sand.BEDROCK or (m == Sand.METAL and g.power + power_bonus < 3):
			break
		if world.solid(int(p.x), int(p.y)):
			dug += 1
			if dug > g.dig:
				break
			if st % 2 == 0:
				world.blast(p.x, p.y, g.r * carve_mult, g.power + power_bonus, 0.0, 0.25)
		var e = _enemy_at(p, 1.5)
		if e and not hit.any(func(h): return is_same(h, e)):
			hit.append(e)
	for e in hit:
		_damage(e, g.dmg * dmg_mult, aim * 140.0)
	fx.append({"kind": "line", "pts": PackedVector2Array([from, end]), "t": 0.25, "t0": 0.25, "c": g.color, "w": 2.0})
	_flash(end, 6.0, g.color)
	shake = maxf(shake, 0.5)


## Arc Caster: lightning jumps to the nearest enemy in front of you, then chains on to others.
## With nothing to hit it grounds itself in the wall.
func _fire_arc(g: Dictionary) -> void:
	var from := _muzzle()
	var best = null
	var bd: float = g.range
	for e in enemies:
		var ep := _enemy_pos(e)
		var d := ep.distance_to(from)
		if d < bd and (ep - from).normalized().dot(aim) > 0.45 and _sees(from, ep):
			bd = d
			best = e
	if best == null:
		var end := from + aim * 40.0
		for st in 40:
			var p := from + aim * st
			if world.solid(int(p.x), int(p.y)):
				end = p
				break
		world.blast(end.x, end.y, g.r * carve_mult, g.power + power_bonus)
		_arc_fx(from, end, g.color)
		return
	_arc_fx(from, _enemy_pos(best), g.color)
	_damage(best, g.dmg * dmg_mult, aim * 30.0)
	_zap(_enemy_pos(best), g.chain, g.dmg * dmg_mult * 0.75, best, g.color)


## Lightning hops from `from` to up to `n` more enemies it can see, each hit weaker.
func _zap(from: Vector2, n: int, dmg: float, skip, c: Color) -> void:
	var done: Array = [skip]
	var cur := from
	for k in n:
		var nb = null
		var nd := 60.0
		for o in enemies:
			if done.any(func(h): return is_same(h, o)):
				continue
			var d := _enemy_pos(o).distance_to(cur)
			if d < nd and _sees(cur, _enemy_pos(o)):
				nd = d
				nb = o
		if nb == null:
			return
		var np := _enemy_pos(nb)
		_arc_fx(cur, np, c)
		_damage(nb, dmg, (np - cur).normalized() * 30.0)
		done.append(nb)
		cur = np
		dmg *= 0.75


func _arc_fx(a: Vector2, b: Vector2, c: Color) -> void:
	var pts := PackedVector2Array([a])
	var side := (b - a).orthogonal().normalized()
	for k in range(1, 6):
		pts.append(a.lerp(b, k / 6.0) + side * rng.randf_range(-3.0, 3.0))
	pts.append(b)
	fx.append({"kind": "line", "pts": pts, "t": 0.12, "t0": 0.12, "c": c, "w": 1.0})
	_flash(b, 4.0, c)


## Right mouse: the mining drill. Bores a scout-sized tunnel (13 px across) toward the aim through
## anything but bedrock, a bite at a time, without digging the floor out from under your feet.
func _drill(dt: float) -> void:
	var from: Vector2 = hero.centre() + Vector2(0, -1)
	drill_tip = from + aim * 14.0
	for st in range(4, 15):
		var p := from + aim * st
		if world.solid(int(p.x), int(p.y)):
			drill_tip = p
			break
	drill_cd -= dt
	if drill_cd > 0.0:
		return
	drill_cd = 0.06
	var c := from + aim * minf(from.distance_to(drill_tip) + 3.0, 12.0)
	# Crystal the drill bites into is absorbed as energy.
	var crystal := _count_mat(c, 6.4, Sand.CRYSTAL)
	if crystal > 0 and ammo < AMMO_MAX:
		ammo = minf(ammo + crystal * AMMO_PER_CRYSTAL, AMMO_MAX)
		for k in mini(crystal, 4):
			fx.append({"kind": "spark", "p": c + Vector2(rng.randf_range(-5, 5), rng.randf_range(-5, 5)),
				"v": (hero.centre() - c) * 4.0, "t": 0.2, "c": Color("57e0e6")})
		if rng.randf() < 0.5:
			_play("upgrade", -16.0, 2.0)
	# Heartstone mends the suit.
	var heart := _count_mat(c, 6.4, Sand.HEARTSTONE)
	if heart > 0:
		var gain := minf(heart * HP_PER_HEARTSTONE, max_hp - hp)
		hp += gain
		for k in mini(heart, 4):
			fx.append({"kind": "spark", "p": c + Vector2(rng.randf_range(-5, 5), rng.randf_range(-5, 5)),
				"v": (hero.centre() - c) * 4.0, "t": 0.2, "c": Color("ff6a3a")})
		if gain >= 1.0:
			nums.append({"p": hero.centre() + Vector2(rng.randf_range(-3, 3), -12), "v": Vector2(0, -36), "t": 0.8,
				"n": int(roundf(gain)), "s": "+%d" % int(roundf(gain)), "c": Color("5dff7a")})
			_play("upgrade", -12.0, 1.5)
	if world.blast(c.x, c.y, 6.4, 3, 0.0, 0.12) > 0:
		for k in 2:
			fx.append({"kind": "spark", "p": drill_tip, "v": (-aim).rotated(rng.randf_range(-0.9, 0.9)) * rng.randf_range(40, 90),
				"t": 0.25, "c": Color("ffb03a") if k == 0 else Color("e9edf2")})
		if rng.randf() < 0.35:
			_play("cutter", -16.0, 0.55)
	elif world.get_mat(int(drill_tip.x), int(drill_tip.y)) == Sand.BEDROCK and rng.randf() < 0.4:
		# Bedrock: the bit just skids and sparks.
		fx.append({"kind": "spark", "p": drill_tip, "v": (-aim).rotated(rng.randf_range(-1.2, 1.2)) * 70.0, "t": 0.15, "c": Color("e9edf2")})
	var e = _enemy_at(drill_tip, 3.0)
	if e:
		_damage(e, 9.0, aim * 40.0)


# ---------------------------------------------------------------- projectiles

func _update_shots(dt: float) -> void:
	for i in range(shots.size() - 1, -1, -1):
		var s: Dictionary = shots[i]
		var sp: Dictionary = s.sp
		s.life -= dt
		s.age += dt
		if s.life <= 0.0:
			if sp.mine or sp.kind == "orb" or sp.kind == "fireball":
				_impact(s, s.p, null)
			shots.remove_at(i)
			continue
		if sp.trig == "timer" and s.age >= 0.35:
			_trigger(s, s.p, null)
			shots.remove_at(i)
			continue
		if sp.mine:
			if s.age > 0.25:
				s.v = s.v.move_toward(Vector2.ZERO, 900.0 * dt)
			if s.age > 0.4 and enemies.any(func(e): return _enemy_pos(e).distance_to(s.p) < 14.0):
				_impact(s, s.p, null)
				shots.remove_at(i)
				continue
		_steer(s, sp, dt)
		var vel: Vector2 = s.v
		if sp.sine:
			vel += s.v.orthogonal().normalized() * cos(s.age * 16.0 + s.ph) * s.v.length() * 0.7
		if sp.orbit and hero:
			s.oa += dt * 7.0
			s.orad += dt * 40.0
			vel = (hero.centre() + Vector2.from_angle(s.oa) * s.orad - s.p) / dt
		# Trails and auras.
		if sp.fire_trail and rng.randf() < 0.6:
			var fc := Vector2i(s.p)
			if world.get_mat(fc.x, fc.y) == Sand.EMPTY:
				world.set_cell(fc.x, fc.y, Sand.FIRE, 15 + rng.randi() % 15)
		if sp.embers:
			s.ember -= dt
			if s.ember <= 0.0:
				s.ember = 0.07
				_spawn_shot(ember, s.p, Vector2.DOWN.rotated(rng.randf_range(-0.5, 0.5)))
		if sp.eat > 0.0 and int(s.age * 60.0) % 2 == 0:
			world.blast(s.p.x, s.p.y, sp.eat * sp.size, 2, 0.0, 0.3)
		if sp.well:
			_pull(s.p, 40.0, 220.0, dt)
		var step: Vector2 = vel * dt
		var n := maxi(int(ceil(step.length())), 1)
		var p: Vector2 = s.p
		var gone := false
		for k in n:
			var np: Vector2 = p + step / n
			var cx := int(np.x)
			var cy := int(np.y)
			if world.solid(cx, cy) and (s.enemy or not sp.phase):
				var m: int = world.get_mat(cx, cy)
				if not s.enemy and sp.dig > 0 and s.dug < sp.dig and m != Sand.BEDROCK and not (m == Sand.METAL and sp.power < 3):
					s.dug += 1
					if s.dug % 2 == 0:
						world.blast(np.x, np.y, sp.r * sp.size, sp.power, sp.heat * 0.3, 0.25)
				elif s.bounce > 0:
					s.bounce -= 1
					var v: Vector2 = s.v
					if world.solid(cx, int(p.y)):
						v.x = -v.x
					if world.solid(int(p.x), cy):
						v.y = -v.y
					s.v = v * (0.75 if sp.gravity > 0.0 else 1.0)
					break
				elif sp.mine:
					s.v = Vector2.ZERO
					break
				else:
					_impact(s, np, null)
					gone = true
					break
			if s.enemy:
				if hero.rect().grow(1).has_point(np):
					_hurt(sp.dmg)
					_flash(np, 4.0, sp.color)
					if sp.acid:
						world.spray(np.x, np.y, Sand.ACID, 4, 30)
					gone = true
					break
			elif not sp.mine:
				var pad: float = 1.5 * sp.size + (1.5 if sp.kind in ["orb", "fireball", "void"] else 0.0)
				var e = _enemy_at(np, pad)
				if e and is_same(e, s.last):
					e = null
				if e:
					_hit(s, e, np)
					if s.pierce > 0:
						s.pierce -= 1
						s.last = e
					else:
						_impact(s, np, e)
						gone = true
						break
			# Hot shots boil water they pass through.
			if world.get_mat(cx, cy) == Sand.WATER and rng.randf() < (0.8 if sp.kind == "fireball" else 0.3):
				world.set_cell(cx, cy, Sand.STEAM, 60)
			p = np
		s.p = p
		if sp.accel != 1.0:
			s.v *= pow(sp.accel, dt)
			s.v = s.v.limit_length(900.0)
		if sp.gravity > 0.0:
			s.v.y += sp.gravity * dt
		if sp.boomerang and s.age > 0.3 and hero:
			var back: Vector2 = hero.centre() - s.p
			s.v = s.v.lerp(back.normalized() * maxf(s.v.length(), 220.0), clampf(dt * 5.0, 0.0, 1.0))
			if back.length() < 8.0 and s.age > 0.5:
				gone = true
		if gone:
			shots.remove_at(i)


func _steer(s: Dictionary, sp: Dictionary, dt: float) -> void:
	if s.enemy:
		return
	if sp.home > 0:
		var best = null
		var bd := 140.0
		for e in enemies:
			var ep := _enemy_pos(e)
			var d := ep.distance_to(s.p)
			if d < bd and e.vis > 0.3 and (ep - s.p).normalized().dot(s.v.normalized()) > -0.2:
				bd = d
				best = e
		if best:
			var want: float = (_enemy_pos(best) - s.p).angle()
			var turn: float = clampf(angle_difference(s.v.angle(), want), -1.0, 1.0) * (3.0 + 2.5 * sp.home) * dt
			s.v = s.v.rotated(turn)
	if sp.wander > 0.0:
		s.v = s.v.rotated(rng.randf_range(-1.0, 1.0) * sp.wander * 8.0 * dt)
		if rng.randf() < 3.0 * sp.wander * dt:
			s.v = s.v.rotated(rng.randf_range(-1.4, 1.4))


func _hit(s: Dictionary, e: Dictionary, p: Vector2) -> void:
	var sp: Dictionary = s.sp
	_damage(e, sp.dmg, s.v.normalized() * sp.knock)
	if sp.cryo:
		e.slow = 2.5
	if sp.burn:
		e.burn = 3.0
	if sp.vamp > 0.0:
		hp = minf(hp + sp.vamp, max_hp)
	if sp.chain > 0:
		_zap(p, sp.chain, sp.dmg * 0.5, e, sp.color)
	_flash(p, 3.0 * sp.size, sp.color)


func _impact(s: Dictionary, p: Vector2, struck) -> void:
	var sp: Dictionary = s.sp
	var r: float = (sp.r + sp.explode) * sp.size
	world.blast(p.x, p.y, r, sp.power, sp.heat)
	_flash(p, r + 3.0, sp.color)
	if s.enemy:
		if sp.acid:
			world.spray(p.x, p.y, Sand.ACID, 5, 40)
		return
	var splash: float = sp.splash * sp.size
	if sp.explode > 0.0 and splash <= 0.0:
		splash = r * 2.2
	if splash > 0.0:
		for e in enemies.duplicate():
			if is_same(e, struck):
				continue
			var d := _enemy_pos(e).distance_to(p)
			if d < splash:
				_damage(e, sp.dmg * (1.0 - d / splash * 0.6), (_enemy_pos(e) - p).normalized() * 120.0)
				if sp.burn:
					e.burn = 3.0
				if sp.cryo:
					e.slow = 2.5
		if sp.self_hurt and hero.centre().distance_to(p) < splash * 0.7:
			_hurt(sp.dmg * 0.35)    # big blasts hurt you too: keep your distance
		shake = maxf(shake, clampf(splash / 30.0, 0.2, 0.9))
		_play("boom", -3.0 if splash > 20.0 else -12.0, 1.0 if splash > 20.0 else 1.4)
	elif rng.randf() < 0.4:
		_play("hit", -14.0)
	if sp.acid:
		world.spray(p.x, p.y, Sand.ACID, 14, 70)
	if sp.water:
		world.spray(p.x, p.y, Sand.WATER, 36, 90)
	if sp.well:
		fx.append({"kind": "well", "p": p, "t": 0.8, "c": sp.color})
	if sp.chain > 0 and struck == null:
		_zap(p, sp.chain, sp.dmg * 0.5, null, sp.color)
	if sp.trig == "impact" or sp.trig == "cluster":
		_trigger(s, p, struck)


## A trigger releases its payload: the child spec built from the chips after the trigger.
func _trigger(s: Dictionary, p: Vector2, struck) -> void:
	var sp: Dictionary = s.sp
	var c = sp.child
	if c == null:
		return
	var v: Vector2 = s.v.normalized() if s.v.length() > 1.0 else aim
	match sp.trig:
		"impact":
			var base_dir := v if struck != null else -v
			for k in 3:
				_emit(c, p - v * 2.0, base_dir.rotated(rng.randf_range(-1.1, 1.1)), struck)
		"cluster":
			for k in 6:
				_emit(c, p - v * 2.0, Vector2.from_angle(TAU * k / 6.0 + rng.randf() * 0.3), struck)
		"timer":
			for k in 3:
				_emit(c, p, v.rotated((k - 1) * 0.35), struck)


## Pulls enemies with bodies toward `p`.
func _pull(p: Vector2, radius: float, force: float, dt: float) -> void:
	for e in enemies:
		if e.has("body"):
			var d: Vector2 = p - e.body.centre()
			if d.length() < radius:
				e.body.vel += d.normalized() * force * dt


# ---------------------------------------------------------------- enemies

func _enemy_pos(e: Dictionary) -> Vector2:
	return e.body.centre() if e.has("body") else e.p


func _enemy_at(p: Vector2, pad: float):
	for e in enemies:
		if e.has("body"):
			if e.body.rect().grow(pad).has_point(p):
				return e
		else:
			if e.p.distance_to(p) < 5.0 + pad:
				return e
			if e.has("trail"):
				for k in range(0, e.trail.size(), 4):
					if e.trail[k].distance_to(p) < 4.0 + pad:
						return e
	return null


func _damage(e: Dictionary, amount: float, push: Vector2, flash := true) -> void:
	e.hp -= amount
	e.aware = true
	e.hit = true
	e.dmg_acc = e.get("dmg_acc", 0.0) + amount
	if flash:
		# A hit lands: white then red flash, a little shove and hop, a number pops off.
		e.flash = 0.16
		if push != Vector2.ZERO:
			e.kick = push.normalized() * 2.0
		if e.get("num_cd", 0.0) <= 0.0:
			_emit_num(e, 0.07)
		if hit_snd <= 0.0:
			hit_snd = 0.05
			_play("hit", -16.0, rng.randf_range(0.9, 1.25))
	if e.has("body"):
		var res: float = {"brute": 0.3, "maw": 0.03}.get(e.kind, 1.0)
		var kb := push
		if flash and kb != Vector2.ZERO and kb.length() < 70.0:
			kb = kb.normalized() * 70.0
		e.body.vel += kb * res
		if flash and kb != Vector2.ZERO and e.kind != "drone" and e.kind != "swarmer":
			e.body.vel.y = minf(e.body.vel.y, -30.0 * res)
	if e.kind == "maw" and not e.enraged and e.hp < e.max_hp * 0.5 and e.hp > 0.0:
		e.enraged = true
		_maw_roar(e)
	if e.hp <= 0.0 and enemies.has(e):
		_emit_num(e, 0.0)
		enemies.erase(e)
		kills += 1
		var p := _enemy_pos(e)
		if e.kind == "maw":
			_maw_dead(p)
		world.spray(p.x, p.y, Sand.ICHOR, {"worm": 60, "brute": 50, "swarmer": 8}.get(e.kind, 24), 80.0)
		if e.kind == "drone":
			world.blast(p.x, p.y, 6.0, 2, 0.4)    # drones go up in flames
		if e.kind == "spitter":
			world.spray(p.x, p.y, Sand.ACID, 10, 50)
		_flash(p, 9.0, Color("c7f046"))
		_play("kill", -4.0 if e.kind != "swarmer" else -10.0)
		if siphon > 0.0:
			hp = minf(hp + siphon, max_hp)


## Pops the damage taken since the last number off the enemy's head.
func _emit_num(e: Dictionary, cd: float) -> void:
	var n: float = e.get("dmg_acc", 0.0)
	if n < 0.5:
		return
	e.dmg_acc = 0.0
	e.num_cd = cd
	nums.append({"p": _enemy_pos(e) + Vector2(rng.randf_range(-3, 3), -_enemy_top(e)), "v": Vector2(rng.randf_range(-14, 14), -46),
		"t": 0.7, "n": int(roundf(n))})


func _enemy_top(e: Dictionary) -> float:
	return {"crawler": 7, "drone": 9, "swarmer": 5, "brute": 13, "spitter": 6, "worm": 6, "maw": 40}.get(e.kind, 7)


func _sees(a: Vector2, b: Vector2) -> bool:
	var d := b - a
	var n := int(d.length() / 2.0)
	for k in range(1, n):
		var p := a + d * (float(k) / n)
		if world.solid(int(p.x), int(p.y)):
			return false
	return true


## You only see enemies you have a line of sight to; they fade in and out as you round corners.
func _update_visibility(dt: float) -> void:
	if not hero:
		return
	vis_tick += 1
	var hc: Vector2 = hero.centre() + Vector2(0, -3)
	var view := _view_rect().grow(24.0)
	for e in enemies:
		var ep := _enemy_pos(e)
		var target := 0.0
		if view.has_point(ep):
			target = 1.0 if _sees(hc, ep) else 0.0
		e.vis = move_toward(e.vis, target, dt * 6.0)
		if e.kind == "worm" and vis_tick % 3 == 0:
			var sv: Array = []
			for k in range(0, e.trail.size(), 4):
				var tp: Vector2 = e.trail[k]
				sv.append(view.has_point(tp) and _sees(hc, tp))
			e.segvis = sv


func _update_enemies(dt: float) -> void:
	var hc: Vector2 = hero.centre()
	for e in enemies.duplicate():
		e.flash = maxf(e.flash - dt, 0.0)
		e.kick = (e.get("kick", Vector2.ZERO) as Vector2).move_toward(Vector2.ZERO, dt * 16.0)
		e.num_cd = e.get("num_cd", 0.0) - dt
		if e.num_cd <= 0.0 and e.get("dmg_acc", 0.0) >= 1.0:
			_emit_num(e, 0.35)   # burning and beams: tally the damage every third of a second
		e.hp_lag = move_toward(e.hp_lag, e.hp, e.max_hp * dt * (0.6 if e.flash <= 0.0 else 0.0))
		# Cryo hits slow an enemy down; burning ones take damage until it goes out.
		var slow := 0.4 if e.get("slow", 0.0) > 0.0 else 1.0
		e.slow = maxf(e.get("slow", 0.0) - dt, 0.0)
		if e.get("burn", 0.0) > 0.0:
			e.burn -= dt
			if rng.randf() < 0.5:
				fx.append({"kind": "spark", "p": _enemy_pos(e) + Vector2(rng.randf_range(-3, 3), 0), "v": Vector2(rng.randf_range(-10, 10), -40),
					"t": 0.3, "c": Color("ff8a2a")})
			_damage(e, 10.0 * dt, Vector2.ZERO, false)
			if not enemies.has(e):
				continue
		if e.has("body") and int(t * 10.0) % 3 == 0 and e.body.touches(world, Sand.LAVA):
			e.burn = 2.0
			_damage(e, 12.0, Vector2.ZERO, false)
			if not enemies.has(e):
				continue
		e.cd -= dt * slow
		var ep := _enemy_pos(e)
		var dist := ep.distance_to(hc)
		if not e.aware and dist < 150.0 and e.vis > 0.5:
			e.aware = true
		if not e.aware and dist > 240.0:
			continue   # far off and hasn't noticed you: idle until you come near
		match e.kind:
			"crawler":
				var b = e.body
				if dist < 170.0:
					e.dir = signf(hc.x - ep.x)
				elif b.hit_wall or rng.randf() < 0.005:
					e.dir = -e.dir
				b.vel.x = move_toward(b.vel.x, e.dir * (40.0 if dist < 170.0 else 18.0) * slow, 300.0 * dt)
				if b.on_ground and (b.hit_wall or (dist < 90.0 and hc.y < ep.y - 10.0 and e.cd <= 0.0)):
					b.vel.y = -170.0
					e.cd = 1.0
				b.move(world, dt)
				if b.rect().intersects(hero.rect()):
					_hurt(10.0)
					hero.vel += Vector2(signf(hc.x - ep.x) * 120.0, -80.0)
			"drone":
				var b = e.body
				e.orbit += dt * 0.7
				var want := hc + Vector2.from_angle(e.orbit) * Vector2(85, 45) + Vector2(0, -30)
				if dist > 230.0:
					want = ep + Vector2(sin(t + ep.x), cos(t * 0.7 + ep.y)) * 20.0
				b.vel = b.vel.move_toward((want - ep).limit_length(55.0 * slow), 160.0 * dt)
				b.vel.y += sin(t * 3.0 + ep.x) * 6.0 * dt
				b.move(world, dt, false)
				if e.cd <= 0.0 and dist < 210.0 and _sees(ep, hc):
					e.cd = rng.randf_range(1.4, 2.2)
					var bolt := enemy_bolt.duplicate()
					bolt.dmg = 8.0 + depth
					_spawn_shot(bolt, ep, (hc - ep).normalized(), null, true)
					_play("enemy_shot", -10.0)
			"swarmer":
				# Packs of fliers: they flutter round their roost until one notices you, then dive.
				var b = e.body
				var want: Vector2
				if e.aware and dist < 260.0:
					want = (hc - ep).normalized() * 75.0 + Vector2(sin(t * 9.0 + e.ph), cos(t * 7.0 + e.ph)) * 30.0
				else:
					want = (e.home + Vector2(sin(t * 1.7 + e.ph), cos(t * 2.3 + e.ph)) * 14.0 - ep) * 2.0
				b.vel = b.vel.move_toward(want * slow, 260.0 * dt)
				b.move(world, dt, false)
				if b.rect().intersects(hero.rect()):
					_hurt(6.0)
					b.vel = -b.vel
				# One aware swarmer wakes its pack.
				if e.aware and int(t * 10.0) % 10 == 0:
					for o in enemies:
						if o.kind == "swarmer" and not o.aware and _enemy_pos(o).distance_to(ep) < 40.0:
							o.aware = true
			"brute":
				# Plods toward you; when it sees you close it lowers its ram and charges, burrowing
				# straight through soft ground.
				var b = e.body
				if e.charge > 0.0:
					e.charge -= dt
					b.vel.x = e.dir * 95.0 * slow
					if int(t * 20.0) % 2 == 0:
						world.blast(ep.x + e.dir * 9.0, ep.y, 6.0, 2, 0.0, 0.3)
				else:
					if e.aware and dist < 220.0:
						e.dir = signf(hc.x - ep.x)
					elif b.hit_wall or rng.randf() < 0.004:
						e.dir = -e.dir
					b.vel.x = move_toward(b.vel.x, e.dir * 22.0 * slow, 200.0 * dt)
					if e.aware and dist < 120.0 and e.cd <= 0.0 and absf(hc.y - ep.y) < 30.0 and _sees(ep, hc):
						e.charge = 1.1
						e.cd = 3.0
						_play("boom", -14.0, 0.6)
				b.move(world, dt)
				if b.rect().intersects(hero.rect()):
					_hurt(20.0)
					hero.vel += Vector2(signf(hc.x - ep.x) * 220.0, -120.0)
			"maw":
				_update_maw(e, dt, ep, hc, dist, slow)
			"spitter":
				# Hangs from the ceiling and lobs acid globs; drops if its ceiling is shot away.
				if not world.solid(int(ep.x), int(ep.y) - 5) and not world.solid(int(ep.x), int(ep.y) + 4):
					e.p.y += 90.0 * dt
				if e.cd <= 0.0 and dist < 190.0 and _sees(ep, hc):
					e.cd = rng.randf_range(1.8, 2.6)
					var tf := clampf(dist / 140.0, 0.4, 1.4)
					var glob := enemy_glob.duplicate()
					glob.dmg = 10.0 + depth
					var d := hc - ep
					var v := Vector2(d.x / tf, d.y / tf - 0.5 * glob.gravity * tf)
					glob.speed = v.length()
					_spawn_shot(glob, ep + Vector2(0, 4), v.normalized(), null, true)
					e.spit = 0.3
					_play("enemy_shot", -12.0, 0.7)
				e.spit = maxf(e.get("spit", 0.0) - dt, 0.0)
			"worm":
				# Tunnels through anything short of bedrock, turning toward you once it knows you're there.
				var to_hero: Vector2 = (hc - e.p).normalized()
				if dist < 280.0:
					e.heading = (e.heading as Vector2).slerp(to_hero, clampf(dt * 1.3, 0.0, 1.0)).normalized()
				else:
					e.heading = (e.heading as Vector2).rotated(sin(t * 0.8 + e.p.x) * dt)
				var speed_w := 34.0 if dist < 280.0 else 18.0
				var np: Vector2 = e.p + e.heading * speed_w * slow * dt
				if world.get_mat(int(np.x), int(np.y)) == Sand.BEDROCK:
					e.heading = (e.heading as Vector2).rotated(PI * 0.5 * (1.0 if rng.randf() < 0.5 else -1.0))
				else:
					e.p = np
				e.p = e.p.clamp(Vector2(8, 40), Vector2(Sand.W - 8, Sand.H - 8))
				e.trail.push_front(e.p)
				if e.trail.size() > 44:
					e.trail.pop_back()
				if int(t * 60.0) % 3 == 0:
					world.blast(e.p.x, e.p.y, 4.0, 2)
				if dist < 7.0 or is_same(_enemy_at(hc, 0.0), e):
					_hurt(16.0)
					hero.vel += to_hero * 160.0


# ---------------------------------------------------------------- portal and upgrades

func _reach_portal() -> void:
	state = "upgrade"
	_play("portal", -2.0)
	var pool := UPGRADES.filter(func(u):
		if u.id.begins_with("gun_"):
			return not owned.has(u.id.substr(4))
		if u.id == "fireproof" and fireproof:
			return false
		if u.id == "coolant" and not owned.has("cutter"):
			return false
		return true)
	pool.shuffle()
	choices = pool.slice(0, 3)


func _choose(i: int) -> void:
	if i >= choices.size():
		return
	var u: Dictionary = choices[i]
	match u.id:
		"dmg": dmg_mult *= 1.3
		"rate": rate_mult *= 1.25
		"split": extra += 1
		"breach":
			carve_mult *= 1.6
			power_bonus = mini(power_bonus + 1, 2)
		"volatile": volatile = true
		"bounce": bounces += 1
		"gun_scatter", "gun_cutter", "gun_plasma":
			_give_gun(u.id.substr(4))
		"chips":
			for k in 3:
				var id: String = Mods.ALL.keys().pick_random()
				inventory[id] = inventory.get(id, 0) + 1
		"fuel": max_fuel *= 1.5
		"hp":
			max_hp += 25.0
			hp = max_hp
		"heal": hp = minf(hp + 60.0, max_hp)
		"fireproof": fireproof = true
		"siphon": siphon += 4.0
		"legs":
			speed *= 1.2
			jump *= 1.12
		"coolant": cool_mult *= 0.6
	_play("upgrade", -4.0)
	depth += 1
	start_level()


# ---------------------------------------------------------------- effects and sound

func _flash(p: Vector2, r: float, c: Color) -> void:
	fx.append({"kind": "flash", "p": p, "r": r, "t": 0.12, "c": c})


func _update_fx(dt: float) -> void:
	hit_snd -= dt
	for i in range(nums.size() - 1, -1, -1):
		var n: Dictionary = nums[i]
		n.t -= dt
		n.p += n.v * dt
		n.v *= 0.9
		if n.t <= 0.0:
			nums.remove_at(i)
	for i in range(fx.size() - 1, -1, -1):
		var f: Dictionary = fx[i]
		f.t -= dt
		if f.kind == "spark":
			f.p += f.v * dt
			f.v.y += 120.0 * dt
		elif f.kind == "well":
			_pull(f.p, 55.0, 500.0, dt)
		if f.t <= 0.0:
			fx.remove_at(i)


func _load_sounds() -> void:
	for n in ["blaster", "scatter", "cutter", "plasma", "boom", "hit", "kill", "hurt", "jump", "switch",
			"enemy_shot", "portal", "upgrade", "overheat"]:
		var path := "res://sounds/%s.wav" % n
		if ResourceLoader.exists(path):
			sfx[n] = load(path)
	for i in 16:
		var p := AudioStreamPlayer.new()
		add_child(p)
		players.append(p)


func _play(name: String, db: float, pitch := 1.0) -> void:
	if not sfx.has(name):
		return
	for p in players:
		if not p.playing:
			p.stream = sfx[name]
			p.volume_db = db
			p.pitch_scale = rng.randf_range(0.93, 1.07) * pitch
			p.play()
			return


## The view in world space: top-left corner and size (the camera zooms and shakes).
func _view_rect() -> Rect2:
	var xf := get_viewport().get_canvas_transform()
	return Rect2(xf.affine_inverse() * Vector2.ZERO, vs / xf.get_scale())


## Parallax: two tiled layers painted in Aseprite (art/bg_far, art/bg_mid) behind the cave,
## scrolling slower than the world so they read as far away. Above the surface, the alien sky.
func _draw_backdrop() -> void:
	var b := backdrop
	var view := _view_rect()
	var centre := view.get_center()
	for layer in [[bg.far, 0.18], [bg.mid, 0.45]]:
		var tx: Texture2D = layer[0]
		var f: float = layer[1]
		var ts := tx.get_size()
		var shift := (centre * (1.0 - f)).round()
		var start := shift + ((view.position - shift) / ts).floor() * ts
		var y := start.y
		while y < view.end.y:
			var x := start.x
			while x < view.end.x:
				b.draw_texture(tx, Vector2(x, y))
				x += ts.x
			y += ts.y
	# Sky: a violet dusk over the colony's landing site, with a few stars.
	var bands := [Color("120d24"), Color("1d1536"), Color("2c1f4a"), Color("43305e"), Color("6a4670")]
	for k in bands.size():
		var top := -200.0 + k * 46.0
		var bottom := top + 46.0 if k < bands.size() - 1 else 33.0
		b.draw_rect(Rect2(-64, top, Sand.W + 128, bottom - top), bands[k])
	for k in 40:
		var sx := fposmod(float((k * 7919) % (Sand.W + 100)) + centre.x * 0.1, Sand.W + 100.0) - 50.0
		var sy := float((k * 104729) % 26)
		b.draw_rect(Rect2(Vector2(sx, sy), Vector2(1, 1)), Color(1, 1, 1, 0.35 + 0.3 * sin(t * 2.0 + k)))


## Feeds the lighting shader: up to 64 lights in view, most important first.
func _update_lighting() -> void:
	var view := _view_rect()
	light_mat.set_shader_parameter("view_origin", view.position)
	light_mat.set_shader_parameter("view_span", view.size)
	var lo := view.position.floor() - Vector2(1, 1)
	var ls := Vector2i(int(ceil(view.size.x)) + 3, int(ceil(view.size.y)) + 3)
	if light_vp.size != ls:
		light_vp.size = ls
		lm_rect.size = Vector2(ls)
	for mt in [light_mat, lm_mat]:
		mt.set_shader_parameter("lm_origin", lo)
		mt.set_shader_parameter("lm_size", Vector2(ls))
	if light_scan <= 0:
		_scan_emitters(view.grow(48.0))
		light_scan = 6
	light_scan -= 1
	var L: Array = []
	var add := func(p: Vector2, r: float, st: float, c: Color) -> void:
		if L.size() < 64 and view.grow(r).has_point(p):
			L.append([p, r, st, c])
	if hero and state != "dead":
		var face := -1.0 if aim.x < 0.0 else 1.0
		add.call(hero.centre() + Vector2(3 * face, -4), 70.0, 0.85, Color(0.85, 0.95, 1.0))   # helmet lamp
		add.call(hero.centre(), 120.0, 0.32, Color(0.7, 0.8, 1.0))                            # suit glow
		if thrusting:
			add.call(hero.centre() + Vector2(-3 * face, 6), 28.0, 0.9, Color("ff9a3c"))
		if burning > 0.0:
			add.call(hero.centre(), 40.0, 0.8 + 0.3 * sin(t * 25.0), Color("ff7a2a"))
		if beam_on:
			add.call(beam_end, 30.0, 1.0, GUNS.cutter.color)
		if drilling:
			add.call(drill_tip, 22.0, 0.8, Color("ffb03a"))
	if portal_open:
		add.call(portal, 90.0, 1.0, Color("3fe08a"))
	else:
		add.call(portal, 50.0, 0.5, Color("ff4a5c"))
	for k in range(-80, 81, 32):
		add.call(Vector2(portal.x + k, Sand.H - 15), 60.0, 0.55, Color("b8ffd8"))
	for sp in springs:
		if sp.m == Sand.LAVA and sp.left > 0:
			add.call(sp.p + Vector2(0, 4), 40.0, 0.7, Color("ff5a1a"))
	for f in fx:
		if f.kind == "flash":
			add.call(f.p, f.r * 5.0, 1.6 * f.t / 0.12, f.c)
		elif f.kind == "line":
			add.call(f.pts[-1], 40.0, 1.2 * f.t / f.t0, f.c)
	for k in mini(shots.size(), 16):
		var sh: Dictionary = shots[shots.size() - 1 - k]
		var big: bool = sh.sp.kind in ["orb", "fireball", "void"]
		add.call(sh.p, (40.0 if big else 22.0) * sh.sp.size, 0.9, sh.sp.color)
	for q in pickups:
		add.call(q.p, 24.0, 0.6, _pickup_color(q))
	for v in vents:
		var vp := _vent_phase(v)
		if vp == "fire":
			add.call(v.p + Vector2(0, -12), 50.0, 1.1, Color("ff8a2a"))
		elif vp == "warn":
			add.call(v.p, 18.0, 0.5 + 0.4 * sin(t * 20.0), Color("ff4a5c"))
	for e in enemies:
		if e.kind == "drone" and e.vis > 0.3:
			add.call(_enemy_pos(e), 18.0, 0.5 * e.vis, Color("ff4a5c"))
	for wl in world_lights:
		var c: Color = wl[3]
		var flick: float = rng.randf_range(0.8, 1.1) if c.r > 0.9 else 1.0   # fire flickers
		add.call(wl[0], wl[1], wl[2] * flick, c)
	var lp := PackedVector4Array()
	var lc := PackedVector4Array()
	lp.resize(64)
	lc.resize(64)
	for k in L.size():
		var lpos: Vector2 = L[k][0]
		var lcol: Color = L[k][3]
		lp[k] = Vector4(lpos.x, lpos.y, L[k][1], L[k][2])
		lc[k] = Vector4(lcol.r, lcol.g, lcol.b, 1.0)
	lm_mat.set_shader_parameter("lights", lp)
	lm_mat.set_shader_parameter("light_colors", lc)
	lm_mat.set_shader_parameter("light_count", L.size())


## Glowing cells (crystal veins, lamps, fire, acid) become lights: glow cells are binned into
## 12 px squares around the view and each busy square shines with their average colour.
func _scan_emitters(rect: Rect2) -> void:
	world_lights.clear()
	var x0 := maxi(int(rect.position.x), 0)
	var y0 := maxi(int(rect.position.y), 0)
	var x1 := mini(int(rect.end.x), Sand.W - 1)
	var y1 := mini(int(rect.end.y), Sand.H - 1)
	var mat: PackedByteArray = world.mat
	var glow: PackedByteArray = world.GLOW
	var bins := {}
	for y in range(y0, y1, 2):
		var row := y * Sand.W
		for x in range(x0, x1, 2):
			var m := mat[row + x]
			if glow[m] == 0:
				continue
			var key := (y / 12) * 1000 + x / 12
			if not bins.has(key):
				bins[key] = [Vector2.ZERO, Color(0, 0, 0, 0), 0]
			var b: Array = bins[key]
			b[0] += Vector2(x, y)
			b[1] += world.LIGHT_COLOR[m]
			b[2] += 1
	for b in bins.values():
		var n: int = b[2]
		if n < 2:
			continue
		var c: Color = b[1] * (1.0 / n)
		c.a = 1.0
		world_lights.append([b[0] / n, clampf(14.0 + sqrt(n) * 7.0, 18.0, 64.0), clampf(n / 18.0, 0.3, 1.0), c, n])
	world_lights.sort_custom(func(a, b): return a[4] > b[4])
	if world_lights.size() > 30:
		world_lights.resize(30)


# ---------------------------------------------------------------- drawing

func _draw_overlay() -> void:
	var o := overlay
	# Exit portal: sealed (a slow red ring behind a barrier) until the Maw is dead.
	if portal_open:
		for k in 24:
			var a := t * 2.0 + k * TAU / 24.0
			var rr := 12.0 + sin(t * 4.0 + k) * 1.5
			o.draw_rect(Rect2(portal + Vector2(cos(a), sin(a)) * rr, Vector2(2, 2)), Color("3fe08a") if k % 2 else Color("3ff2ff"))
		o.draw_circle(portal, 6.0 + sin(t * 5.0), Color(0.25, 1.0, 0.6, 0.25))
	else:
		for k in 16:
			var a := t * 0.4 + k * TAU / 16.0
			o.draw_rect(Rect2(portal + Vector2(cos(a), sin(a)) * 12.0, Vector2(2, 2)), Color("ff4a5c", 0.7) if k % 2 else Color("5a2030"))
		for k in 5:
			var x := portal.x - 10.0 + k * 5.0
			o.draw_line(Vector2(x, portal.y - 13), Vector2(x, portal.y + 13), Color("ff4a5c", 0.25 + 0.15 * sin(t * 6.0 + k)), 1.0)
	# Springs: a dark crack in the ceiling, lit orange if it pours lava.
	for sp in springs:
		o.draw_rect(Rect2(sp.p + Vector2(-2, -1), Vector2(5, 1)), Color("ff8a2a") if sp.m == Sand.LAVA and sp.left > 0 else Color("0c0e12"))
	# The surface shop.
	for q in shop:
		tex.kiosk.draw(o, tex.kiosk.frame_at("idle", t), (q.p - Vector2(5.5, 16)).round())
		if not q.sold:
			var cc: Color = Mods.CATS[Mods.ALL[q.id].cat].color
			var cp: Vector2 = q.p + Vector2(0, -24 + roundf(sin(t * 2.5 + q.p.x) * 1.5))
			o.draw_circle(cp, 6.0, Color(cc, 0.2))
			tex.chip.draw(o, tex.chip.frame_at("blink", t + q.p.x), cp - Vector2(3.5, 3.5), cc)
	# Fire vents: a grate that glows before it blows.
	for v in vents:
		var vp := _vent_phase(v)
		var gc := Color("ff4a5c") if vp == "warn" and int(t * 10.0) % 2 == 0 else (Color("ffb03a") if vp == "fire" else Color("3a3f4d"))
		o.draw_rect(Rect2(v.p.x - 4, v.p.y - 1, 9, 2), Color("1a1c24"))
		for k in 3:
			o.draw_rect(Rect2(v.p.x - 3 + k * 3, v.p.y - 1, 1, 1), gc)
	# Pickups: mod chips blink in their category's colour, weapons hover in a glow.
	for q in pickups:
		var bob := Vector2(0, roundf(sin(t * 3.0 + q.ph) * 1.5))
		var qc := _pickup_color(q)
		o.draw_circle(q.p + bob, 6.0, Color(qc, 0.18))
		if q.kind == "chip":
			tex.chip.draw(o, tex.chip.frame_at("blink", t + q.ph), q.p + bob - Vector2(3.5, 3.5), qc)
		else:
			var gs: Vector2 = tex["gun_" + q.id].size
			tex["gun_" + q.id].draw(o, 0, (q.p + bob - gs * 0.5).round())
	# Enemies, only where you can see them.
	for e in enemies:
		var mod := Color.WHITE
		if e.flash > 0.08:
			mod = Color(6, 6, 6)            # white...
		elif e.flash > 0.0:
			mod = Color(5, 0.55, 0.5)       # ...then red
		var kk: Vector2 = e.get("kick", Vector2.ZERO)
		o.draw_set_transform(kk)
		if e.get("slow", 0.0) > 0.0:
			mod *= Color(0.6, 0.9, 1.4)
		mod.a = e.vis
		if e.kind != "worm" and e.vis < 0.02:
			continue
		match e.kind:
			"crawler":
				var b = e.body
				o.draw_set_transform(Vector2(b.ix, b.iy - 3) + kk, 0.0, Vector2(-e.dir if e.dir != 0 else 1.0, 1.0))
				var cf: int = tex.crawler.frame_at("walk", t + e.ph) if absf(b.vel.x) > 2.0 else 0
				tex.crawler.draw(o, cf, Vector2(-5.5, -4), mod)
				o.draw_set_transform(Vector2.ZERO)
			"drone":
				var b = e.body
				tex.drone.draw(o, tex.drone.frame_at("hover", t + e.ph), Vector2(b.ix - 5.5, b.iy - 9 + sin(t * 6.0) * 0.6), mod)
			"swarmer":
				var b = e.body
				tex.swarmer.draw(o, tex.swarmer.frame_at("flap", t + e.ph), Vector2(b.ix - 4.5, b.iy - 5), mod)
			"brute":
				var b = e.body
				o.draw_set_transform(Vector2(b.ix, b.iy) + kk, 0.0, Vector2(-e.dir if e.dir != 0 else 1.0, 1.0))
				var bf: int = tex.brute.frame_at("walk", t * (2.5 if e.charge > 0.0 else 1.0) + e.ph) if absf(b.vel.x) > 2.0 else 0
				tex.brute.draw(o, bf, Vector2(-7.5, -11), mod)
				o.draw_set_transform(Vector2.ZERO)
			"spitter":
				tex.spitter.draw(o, 1 if e.get("spit", 0.0) > 0.0 else 0, e.p - Vector2(4.5, 4), mod)
			"worm":
				var ks: Array = range(0, e.trail.size(), 4)
				ks.reverse()
				for k in ks:
					if k / 4 >= e.segvis.size() or not e.segvis[k / 4]:
						continue
					var sp: Vector2 = e.trail[k]
					var rr: float = 4.0 - k * 0.04
					o.draw_circle(sp, rr + 1.0, Color("101018"))
					o.draw_circle(sp, rr, Color("6a2a91") if (k / 4) % 2 else Color("c45cff"))
				if e.vis > 0.02:
					tex.worm.draw(o, tex.worm.frame_at("bite", t + e.ph), e.p - Vector2(3.5, 3.5), mod)
			"maw":
				var b = e.body
				var anim := "idle"
				match e.mode:
					"hunt": anim = "walk" if absf(b.vel.x) > 3.0 else "idle"
					"roar": anim = "roar"
					"windup": anim = "windup"
					"swipe": anim = "swipe"
					"leap": anim = "leap"
				var mf: int = tex.maw.frame_at(anim, (0.35 - e.mt) if anim == "swipe" else t)
				o.draw_set_transform(Vector2(b.ix, b.iy) + kk, 0.0, Vector2(e.dir if e.dir != 0 else 1.0, 1.0))
				tex.maw.draw(o, mf, Vector2(-26, -41), mod)
		o.draw_set_transform(Vector2.ZERO)
	# Projectiles.
	for s in shots:
		_draw_shot(o, s)
	# Gravity wells: a swirl that pulls.
	for f in fx:
		if f.kind == "well":
			for k in 6:
				var a: float = t * 9.0 + k * TAU / 6.0
				var rr: float = 4.0 + 10.0 * (f.t / 0.8)
				o.draw_rect(Rect2(f.p + Vector2.from_angle(a) * rr, Vector2(1, 1)), f.c)
	# The cutting beam.
	if beam_on:
		var g: Dictionary = GUNS.cutter
		var flick := 0.6 + rng.randf() * 0.4
		o.draw_line(_muzzle(), beam_end, Color(g.color, 0.35 * flick), 4.0)
		o.draw_line(_muzzle(), beam_end, g.color, 2.0)
		o.draw_line(_muzzle(), beam_end, Color(1, 0.9, 0.9), 1.0)
		o.draw_circle(beam_end, 3.0 + rng.randf() * 2.0, Color(g.color, 0.5))
	# The mining drill: a spinning bit out to where it bites.
	if drilling and hero and state == "play":
		var from: Vector2 = hero.centre() + Vector2(0, -1) + aim * 5.0
		var side := aim.orthogonal()
		var tip := drill_tip
		if from.distance_to(tip) > 1.0:
			o.draw_colored_polygon(PackedVector2Array([from + side * 3.0, from - side * 3.0, tip]), Color("6b7280"))
		for k in 3:
			var f := fposmod(t * 14.0 + k / 3.0, 1.0)
			var a := from.lerp(tip, f)
			var w := 3.0 * (1.0 - f)
			o.draw_line(a + side * w, a - side * w, Color("ffb03a"), 1.0)
	# The scout and its weapon.
	if hero and state != "dead":
		var face := -1.0 if aim.x < 0.0 else 1.0
		var blink := hurt_t > 0.0 and int(t * 20.0) % 2 == 0
		o.draw_set_transform(Vector2(hero.ix, hero.iy), 0.0, Vector2(face, 1.0))
		var anim := "air"
		if thrusting:
			anim = "thrust"
		elif hero.on_ground:
			anim = "run" if absf(hero.vel.x) > 8.0 else "idle"
		# Run cycle runs backwards when walking away from where the scout is aiming.
		var at := t if anim != "run" or signf(hero.vel.x) == face else -t
		var hf: int = tex.hero.frame_at(anim, at if at >= 0.0 else 100.0 + at)
		var hmod := Color(3, 3, 3) if blink else Color.WHITE
		if burning > 0.0:
			hmod = hmod * Color(1.6, 0.9 + 0.3 * sin(t * 30.0), 0.5)
		tex.hero.draw(o, hf, Vector2(-6, -16), hmod)
		# The weapon, held at the chest and turned to the aim (flipped so it is never upside down).
		var grip: Vector2 = hero.centre() + Vector2(0, -2)
		o.draw_set_transform(grip, aim.angle(), Vector2(1.0, face))
		tex["gun_" + owned[gun]].draw(o, 0, Vector2(-1, -3), Color(3, 3, 3) if blink else Color.WHITE)
		o.draw_set_transform(Vector2.ZERO)
	# Flashes, sparks and lightning.
	for f in fx:
		if f.kind == "flash":
			var k: float = f.t / 0.12
			o.draw_circle(f.p, f.r * (1.4 - k * 0.4), Color(f.c, 0.35 * k))
			o.draw_circle(f.p, f.r * 0.45 * k, Color(1, 1, 1, 0.8 * k))
		elif f.kind == "line":
			var k: float = f.t / f.t0
			o.draw_polyline(f.pts, Color(f.c, 0.4 * k), f.w + 2.0)
			o.draw_polyline(f.pts, Color(f.c, k), f.w)
			o.draw_polyline(f.pts, Color(1, 1, 1, k), 1.0)
		elif f.kind == "spark":
			o.draw_rect(Rect2(f.p, Vector2(1, 1)), f.c)
	# Crosshair.
	if state == "play":
		var m := get_global_mouse_position()
		var c := Color(GUNS[owned[gun]].color, 0.9)
		for d in [Vector2(3, 0), Vector2(-3, 0), Vector2(0, 3), Vector2(0, -3)]:
			o.draw_line(m + d * 0.6, m + d * 1.3, c, 1.0)


func _draw_shot(o: CanvasItem, s: Dictionary) -> void:
	var sp: Dictionary = s.sp
	var c: Color = sp.color
	var z: float = sp.size
	var p: Vector2 = s.p
	var dir: Vector2 = s.v.normalized() if s.v.length() > 0.5 else Vector2.RIGHT
	match sp.kind:
		"orb":
			o.draw_circle(p, 4.0 * z, Color(c, 0.35))
			o.draw_circle(p, 2.5 * z, c)
			o.draw_circle(p, 1.2 * z, Color.WHITE)
		"fireball":
			var fl := rng.randf_range(0.0, 0.8)
			o.draw_circle(p - dir * 2.0 * z, (2.5 + fl) * z, Color(c, 0.35))
			o.draw_circle(p, (3.0 + fl) * z, Color(c, 0.5))
			o.draw_circle(p, 2.2 * z, c)
			o.draw_circle(p, 1.1 * z, Color("ffe066"))
		"glob":
			o.draw_circle(p, 2.2 * z, Color(c, 0.85))
			o.draw_rect(Rect2(p - Vector2(1, 1), Vector2(1, 1)), Color(1, 1, 0.8))
		"void":
			o.draw_circle(p, 5.0 * z, Color(c, 0.3))
			o.draw_circle(p, 3.2 * z, Color("0a0612"))
			o.draw_arc(p, 3.6 * z, t * 8.0, t * 8.0 + PI * 1.4, 8, c, 1.0)
		"mine":
			o.draw_rect(Rect2(p - Vector2(1.5, 1.5) * z, Vector2(3, 3) * z), Color("2a2d36"))
			if int(t * 6.0 + s.ph) % 2 == 0:
				o.draw_rect(Rect2(p - Vector2(0.5, 0.5), Vector2(1, 1)), c)
		"saw":
			for k in 4:
				o.draw_line(p, p + Vector2.from_angle(t * 30.0 + k * PI * 0.5) * 3.0 * z, c, 1.0)
			o.draw_circle(p, 1.2 * z, Color("6b7280"))
		"bubble":
			o.draw_arc(p, 2.5 * z, 0.0, TAU, 10, c, 1.0)
			o.draw_rect(Rect2(p + Vector2(-1, -1.5) * z, Vector2(1, 1)), Color(1, 1, 1, 0.8))
		"spark":
			var side := dir.orthogonal()
			var pts := PackedVector2Array([p - dir * 6.0 * z, p - dir * 3.0 * z + side * rng.randf_range(-1.5, 1.5), p])
			o.draw_polyline(pts, Color(c, 0.5), 2.0)
			o.draw_polyline(pts, Color.WHITE, 1.0)
		"shard":
			o.draw_line(p - dir * 4.0 * z, p, Color(c, 0.6), 2.0)
			o.draw_line(p - dir * 3.0 * z, p, Color.WHITE, 1.0)
		"ember":
			o.draw_rect(Rect2(p, Vector2(1, 1)), c)
		_:
			var tail: Vector2 = p - dir * sp.len * z
			o.draw_line(tail, p, Color(c, 0.45), 3.0 * z)
			o.draw_line(tail + dir, p, c, maxf(1.0, z))
			o.draw_rect(Rect2(p - Vector2(0.5, 0.5), Vector2(1, 1)), Color.WHITE)


func _bar(h: Control, p: Vector2, w: float, frac: float, c: Color) -> void:
	h.draw_rect(Rect2(p - Vector2(1, 1), Vector2(w + 2, 5)), Color("101018"))
	h.draw_rect(Rect2(p, Vector2(w, 3)), Color(c, 0.25))
	h.draw_rect(Rect2(p, Vector2(w * clampf(frac, 0, 1), 3)), c)


func _text(h: Control, p: Vector2, s: String, c := Color("e9edf2"), size := 8, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	h.draw_string(font, p + Vector2(1, 1), s, align, width, size, Color(0, 0, 0, 0.8))
	h.draw_string(font, p, s, align, width, size, c)


func _card_rect(i: int) -> Rect2:
	return Rect2(vs.x * 0.5 - 164 + i * 112, vs.y * 0.5 - 38, 104, 78)


## A mod chip as a tile: category colour frame, the mod's short code in its own colour.
func _chip_tile(h: Control, r: Rect2, id: String, hot := false) -> void:
	var m: Dictionary = Mods.ALL[id]
	var cc: Color = Mods.CATS[m.cat].color
	h.draw_rect(r, Color("101018"))
	h.draw_rect(r.grow(-1), Color(cc, 0.22 if not hot else 0.45))
	h.draw_rect(r, cc if hot else Color(cc, 0.7), false, 1.0)
	_text(h, Vector2(r.position.x, r.position.y + r.size.y * 0.5 + 3), m.code, m.color.lightened(0.3), 7, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)


func _draw_hud() -> void:
	var h := hud
	if state == "play" or state == "bench":
		_draw_enemy_bars(h)
		_draw_nums(h)
	_draw_visor(h)
	if hint_t > 0.0 and state == "play":
		var a := clampf(hint_t, 0, 1)
		var hy := vs.y - 58
		for line in ["A/D MOVE   W/SPACE JUMP, HOLD TO THRUST   LEFT CLICK FIRE   RIGHT CLICK DRILL",
				"1-9 / WHEEL WEAPONS   S AT A KIOSK: BUY A CHIP   TAB: FIT CHIPS INTO YOUR WEAPON",
				"DRILL BLUE CRYSTAL FOR ENERGY, RED HEARTSTONE FOR ARMOUR. WATER PUTS OUT FIRE."]:
			_ctext(h, Vector2(0, hy), line, Color("cfe3f2", a * 0.85), 5, HORIZONTAL_ALIGNMENT_CENTER, vs.x)
			hy += 8
	if state == "play":
		_draw_shop_cards(h)
	if msg_t > 0.0:
		_ctext(h, Vector2(0, 50), msg, Color("dff1ff", clampf(msg_t, 0, 1)), 8, HORIZONTAL_ALIGNMENT_CENTER, vs.x)
	match state:
		"paused":
			h.draw_rect(Rect2(Vector2.ZERO, vs), Color(0, 0, 0, 0.6))
			_text(h, Vector2(0, vs.y * 0.5 - 8), "PAUSED", Color("3ff2ff"), 16, HORIZONTAL_ALIGNMENT_CENTER, vs.x)
			_text(h, Vector2(0, vs.y * 0.5 + 10), "Esc to resume", Color("aeb6c2"), 8, HORIZONTAL_ALIGNMENT_CENTER, vs.x)
		"dead":
			h.draw_rect(Rect2(Vector2.ZERO, vs), Color(0, 0, 0, 0.6))
			_text(h, Vector2(0, vs.y * 0.5 - 18), "SIGNAL LOST", Color("ff4a5c"), 18, HORIZONTAL_ALIGNMENT_CENTER, vs.x)
			_text(h, Vector2(0, vs.y * 0.5 + 2), "Depth %d   Kills %d   Best %d" % [depth, kills, best_depth], Color("e9edf2"), 8, HORIZONTAL_ALIGNMENT_CENTER, vs.x)
			_text(h, Vector2(0, vs.y * 0.5 + 18), "R or click to redeploy", Color("aeb6c2"), 8, HORIZONTAL_ALIGNMENT_CENTER, vs.x)
		"upgrade":
			h.draw_rect(Rect2(Vector2.ZERO, vs), Color(0, 0, 0, 0.65))
			_text(h, Vector2(0, vs.y * 0.5 - 58), "DEPTH %d CLEARED  -  CHOOSE AN UPGRADE" % depth, Color("3fe08a"), 10, HORIZONTAL_ALIGNMENT_CENTER, vs.x)
			var mp := h.get_local_mouse_position()
			for i in choices.size():
				var r := _card_rect(i)
				var hot := r.has_point(mp)
				h.draw_rect(r, Color("101018"))
				h.draw_rect(r.grow(-1), Color("1d2130") if not hot else Color("26314a"))
				h.draw_rect(r, Color("3ff2ff") if hot else Color("43608a"), false, 1.0)
				_text(h, r.position + Vector2(6, 12), str(i + 1), Color("ff9a3c"), 9)
				_text(h, r.position + Vector2(6, 30), choices[i].name, Color("e9edf2"), 8, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 10)
				_text(h, r.position + Vector2(6, 48), choices[i].text, Color("aeb6c2"), 7, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 10)
			_text(h, Vector2(0, vs.y * 0.5 + 60), "Press 1, 2 or 3, or click a card", Color("aeb6c2"), 7, HORIZONTAL_ALIGNMENT_CENTER, vs.x)
		"bench":
			_draw_bench(h)


# ---------------------------------------------------------------- the visor
# The HUD is the inside of the scout's helmet: a ribbed brow across the top, the visor's curved
# edges down each side, and heavy cheek plates in the bottom corners with the readouts built in
# (armour on the left, energy and the weapon on the right). Prompts appear in spaced capitals
# under the brow; alerts light amber panels on the visor glass.

const VISOR_ARMOR := Color("14171d")
const VISOR_PLATE := Color("222832")
const VISOR_RIM := Color("8fd6ff")


func _brow_y(x: float) -> float:
	var c := vs.x * 0.5
	return 7.0 + 9.0 * pow(absf(x - c) / c, 2.0)


func _draw_visor(h: Control) -> void:
	var Wd := vs.x
	var Hd := vs.y
	# Brow: dark ribbed armour arching over the view, lit along its lower edge.
	var brow := PackedVector2Array([Vector2(0, 0), Vector2(Wd, 0)])
	var rim := PackedVector2Array()
	for k in range(32, -1, -1):
		var x := Wd * k / 32.0
		brow.append(Vector2(x, _brow_y(x)))
		rim.append(Vector2(x, _brow_y(x)))
	h.draw_colored_polygon(brow, VISOR_ARMOR)
	for k in range(1, 40):
		var x := Wd * k / 40.0
		h.draw_line(Vector2(x, 1), Vector2(x, _brow_y(x) - 3), VISOR_PLATE, 1.0)
	h.draw_polyline(rim, Color(VISOR_RIM, 0.55), 1.0)
	var rim2 := PackedVector2Array()
	for q in rim:
		rim2.append(q + Vector2(0, 1.5))
	h.draw_polyline(rim2, Color(VISOR_RIM, 0.12), 1.0)
	# Brow readouts.
	_ctext(h, Vector2(0, 6), "DEPTH %02d" % depth, Color("9fc4dc"), 5, HORIZONTAL_ALIGNMENT_RIGHT, Wd * 0.5 - 40)
	_ctext(h, Vector2(Wd * 0.5 + 40, 6), "KILLS %03d" % kills, Color("9fc4dc"), 5)
	if best_depth > 0:
		_ctext(h, Vector2(0, 5), "BEST %02d" % best_depth, Color("5d7a90"), 4, HORIZONTAL_ALIGNMENT_CENTER, Wd)
	# The visor glass curving away at the sides: thin arcs with tick marks.
	var cx := Wd * 0.5
	var cy := Hd * 0.52
	var rx := Wd * 0.48
	var ry := Hd * 0.62
	for side in [-1.0, 1.0]:
		var arc := PackedVector2Array()
		for k in 25:
			var a := deg_to_rad(-34.0 + k * 68.0 / 24.0)
			arc.append(Vector2(cx + side * cos(a) * rx, cy + sin(a) * ry))
		h.draw_polyline(arc, Color(1, 1, 1, 0.3), 1.5)
		for k in range(0, 25, 4):
			var a := deg_to_rad(-34.0 + k * 68.0 / 24.0)
			var q := Vector2(cx + side * cos(a) * rx, cy + sin(a) * ry)
			h.draw_line(q, q + Vector2(side * 3.0, 0), Color(1, 1, 1, 0.22), 1.0)
	h.draw_arc(Vector2(cx - cos(deg_to_rad(-22)) * rx + 7, cy + sin(deg_to_rad(-22)) * ry), 3.0, 0, TAU, 16, Color(1, 1, 1, 0.35), 1.0)
	# Cheek plates, drawn full size and scaled down into the corners.
	var ck := 0.6
	var tl := Vector2(0, Hd * (1.0 - ck))
	var tr := Vector2(Wd * (1.0 - ck), Hd * (1.0 - ck))
	for side in [0, 1]:
		h.draw_set_transform(tl if side == 0 else tr, 0.0, Vector2(ck, ck))
		var pts := [Vector2(0, Hd), Vector2(0, Hd - 52), Vector2(18, Hd - 58), Vector2(72, Hd - 52), Vector2(102, Hd - 30), Vector2(114, Hd)]
		var poly := PackedVector2Array()
		var edge := PackedVector2Array()
		for q in pts:
			var v: Vector2 = q if side == 0 else Vector2(Wd - q.x, q.y)
			poly.append(v)
		for k in range(1, pts.size()):
			edge.append(poly[k])
		h.draw_colored_polygon(poly, VISOR_ARMOR)
		var inner := PackedVector2Array()
		for q in pts:
			var v: Vector2 = q + Vector2(6, 6) if q.y < Hd else q
			v = v if side == 0 else Vector2(Wd - v.x, v.y)
			inner.append(v)
		h.draw_colored_polygon(inner, VISOR_PLATE)
		h.draw_polyline(edge, Color(VISOR_RIM, 0.85), 1.5)
		var edge2 := PackedVector2Array()
		for q in edge:
			edge2.append(q + Vector2(0, 2))
		h.draw_polyline(edge2, Color(VISOR_RIM, 0.2), 1.0)
	# Left cheek: armour as a ladder of bars (green, then amber, then red), the number beside it,
	# and the jet fuel gauge.
	h.draw_set_transform(tl, 0.0, Vector2(ck, ck))
	var hf := hp / max_hp
	var hc := Color("5dff7a") if hf > 0.5 else (Color("ffc53a") if hf > 0.25 else Color("ff4a5c"))
	if hf <= 0.25 and int(t * 4.0) % 2 == 0:
		hc = Color("ff4a5c", 0.4)
	_ladder(h, Vector2(8, Hd - 8), hf, hc, false)
	_ctext(h, Vector2(36, Hd - 36), "ARMOUR", Color("7f9cb2"), 6)
	h.draw_string(mono, Vector2(35, Hd - 21), "%03d" % int(ceilf(hp)), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, hc)
	_ctext(h, Vector2(36, Hd - 13), "JET", Color("7f9cb2"), 6)
	var jf := fuel / max_fuel
	for k in 10:
		h.draw_rect(Rect2(52 + k * 4.2, Hd - 16, 3, 3), Color("ff9a3c") if k < ceili(jf * 10.0 - 0.01) else Color("ff9a3c", 0.15))
	var carried := 0
	for k in inventory:
		carried += inventory[k]
	if carried > 0 and state == "play":
		_ctext(h, Vector2(36, Hd - 45), "TAB  FIT %d CHIP%s" % [carried, "" if carried == 1 else "S"], Color("7dff3a", 0.55 + 0.45 * sin(t * 4.0)), 6)
	# Right cheek: energy ladder and number, the weapon and its chain, the weapon slots.
	h.draw_set_transform(tr, 0.0, Vector2(ck, ck))
	var ef := ammo / AMMO_MAX
	var low := ammo < 20.0
	var ec := Color("57e0e6") if not low else (Color("ff4a5c") if int(t * 4.0) % 2 == 0 else Color("ff4a5c", 0.4))
	_ladder(h, Vector2(Wd - 30, Hd - 8), ef, ec, true)
	h.draw_string(mono, Vector2(Wd - 112, Hd - 9), "%03d" % int(ammo), HORIZONTAL_ALIGNMENT_RIGHT, 78, 13, ec)
	_ctext(h, Vector2(Wd - 112, Hd - 24), "ENERGY", Color("7f9cb2"), 6, HORIZONTAL_ALIGNMENT_RIGHT, 78)
	var id: String = owned[gun]
	var g: Dictionary = GUNS[id]
	_ctext(h, Vector2(Wd - 160, Hd - 49), g.name.to_upper(), g.color, 7, HORIZONTAL_ALIGNMENT_RIGHT, 152)
	var chain: Array = chains[id]
	for k in chain.size():
		var cc: Color = Mods.CATS[Mods.ALL[chain[k]].cat].color
		var x := Wd - 38 - (chain.size() - k) * 6
		h.draw_rect(Rect2(x, Hd - 43, 5, 4), Color("0b0d11"))
		h.draw_rect(Rect2(x + 1, Hd - 42, 3, 2), cc)
	for i in owned.size():
		var x := Wd - 40 - (owned.size() - i) * 9
		var r := Rect2(x, Hd - 36, 8, 7)
		h.draw_rect(r, Color("0b0d11"))
		h.draw_rect(r, Color(VISOR_RIM, 0.9) if i == gun else Color(VISOR_RIM, 0.25), false, 1.0)
		_text(h, r.position + Vector2(0, 6), str(i + 1), Color("e9edf2") if i == gun else Color("7f9cb2"), 6, HORIZONTAL_ALIGNMENT_CENTER, 8)
	if g.get("beam", false) and chains[id].is_empty():
		var hb := Rect2(Wd - 112, Hd - 20, 40, 2)
		h.draw_rect(hb, Color(1, 1, 1, 0.12))
		h.draw_rect(Rect2(hb.position, Vector2(hb.size.x * heat, 2)), Color("ff4a5c") if overheated else Color("e9edf2"))
	h.draw_set_transform(Vector2.ZERO)
	# Amber alert panels on the glass.
	if burning > 0.0 and state == "play":
		_alert_panel(h, Rect2(10, Hd * 0.36, 52, 46), "ON FIRE", "FIND WATER", false)
	if low and state == "play":
		_alert_panel(h, Rect2(Wd - 62, Hd * 0.36, 52, 46), "ENERGY LOW", "DRILL CRYSTAL", true)
	# The Maw's health, under the brow, once it's awake.
	if boss != null and boss.mode != "sleep" and state != "dead":
		var bw := 150.0
		var bx := (Wd - bw) * 0.5
		_ctext(h, Vector2(0, 31), "THE MAW", Color("ff6a5c"), 5, HORIZONTAL_ALIGNMENT_CENTER, Wd)
		for k in 30:
			var f := float(k) / 30.0
			var segc := Color("ff4a5c") if f < boss.hp / boss.max_hp else (Color(1, 1, 1, 0.6) if f < boss.hp_lag / boss.max_hp else Color("ff4a5c", 0.12))
			h.draw_rect(Rect2(bx + k * 5.0, 34, 4, 3), segc)


## A ladder of stacked bars, filled from the bottom (like the helmet's health and ammo stacks).
func _ladder(h: Control, base: Vector2, frac: float, c: Color, right: bool) -> void:
	var n := 8
	var lit := ceili(frac * n - 0.01)
	for k in n:
		var w := 20.0 - k * 0.8
		var x := base.x if not right else base.x + (20.0 - w)
		h.draw_rect(Rect2(x, base.y - k * 5.0 - 3.0, w, 3.0), c if k < lit else Color(c, 0.12))


func _alert_panel(h: Control, r: Rect2, title: String, sub: String, right: bool) -> void:
	var a := 0.55 + 0.45 * sin(t * 6.0)
	var sl := 6.0
	var poly := PackedVector2Array([r.position + Vector2(0 if right else sl, 0), r.position + Vector2(r.size.x - (sl if right else 0), 0),
		r.end + Vector2(0 if right else 0, 0), r.position + Vector2(0, r.size.y)])
	h.draw_colored_polygon(poly, Color("ffae1a", 0.16 * a + 0.06))
	poly.append(poly[0])
	h.draw_polyline(poly, Color("ffae1a", 0.6 * a), 1.0)
	for k in 4:
		h.draw_line(r.position + Vector2(6, 22 + k * 4), r.position + Vector2(r.size.x - 6, 22 + k * 4), Color("ffae1a", 0.14), 1.0)
	_ctext(h, r.position + Vector2(0, 13), title, Color("ffd27a", a), 5, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	_ctext(h, r.position + Vector2(0, r.size.y - 6), sub, Color("ffd27a", 0.8), 4, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)


## Spaced capitals with a soft shadow, for everything printed on the visor.
func _ctext(h: Control, p: Vector2, s: String, c := Color("e9edf2"), size := 6, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	h.draw_string(caps, p + Vector2(0.6, 0.6), s, align, width, size, Color(0, 0, 0, 0.7 * c.a))
	h.draw_string(caps, p, s, align, width, size, c)


## Health bars over enemies you've hit, while you can see them.
func _draw_enemy_bars(h: Control) -> void:
	var xf := get_viewport().get_canvas_transform()
	for e in enemies:
		if not e.get("hit", false) or e.vis < 0.5 or e.kind == "maw":
			continue
		var top: Vector2 = xf * (_enemy_pos(e) + Vector2(0, -_enemy_top(e) - 3))
		var w := clampf(e.max_hp / 5.0, 10.0, 24.0)
		var r := Rect2(top.x - w * 0.5, top.y - 1.0, w, 2.0)
		var f := clampf(e.hp / e.max_hp, 0, 1)
		h.draw_rect(r.grow(0.6), Color(0, 0, 0, 0.75))
		h.draw_rect(Rect2(r.position, Vector2(w * clampf(e.hp_lag / e.max_hp, 0, 1), 2)), Color(1, 1, 1, 0.75))
		h.draw_rect(Rect2(r.position, Vector2(w * f, 2)), Color("5dff7a") if f > 0.5 else (Color("ffc53a") if f > 0.25 else Color("ff4a5c")))


func _draw_nums(h: Control) -> void:
	var xf := get_viewport().get_canvas_transform()
	for n in nums:
		var a := clampf(n.t / 0.3, 0, 1)
		var big: bool = n.n >= 25
		var c := Color("ffd23a", a) if big else Color(1, 1, 1, a)
		if n.has("c"):
			c = Color(n.c, a)
		var txt: String = n.get("s", str(n.n))
		var p: Vector2 = xf * n.p
		h.draw_string(mono, p + Vector2(-20.5, 0.7), txt, HORIZONTAL_ALIGNMENT_CENTER, 40, 7 if big else 6, Color("0a2a10", a) if n.has("c") else Color("8a0d14", a))
		h.draw_string(mono, p + Vector2(-20, 0), txt, HORIZONTAL_ALIGNMENT_CENTER, 40, 7 if big else 6, c)


## Over each kiosk: a price tag, and for the one you're standing at, a card with the chip's name
## at the top, what it does, and its price.
func _draw_shop_cards(h: Control) -> void:
	var xf := get_viewport().get_canvas_transform()
	var near := _near_kiosk()
	for k in shop.size():
		var q: Dictionary = shop[k]
		if q.sold:
			continue
		var m: Dictionary = Mods.ALL[q.id]
		var cc: Color = Mods.CATS[m.cat].color
		var top: Vector2 = xf * (q.p + Vector2(0, -30))
		var afford: bool = ammo >= q.price
		if k != near:
			_ctext(h, (xf * (q.p + Vector2(0, 5))) + Vector2(-20, 7), "%dE" % q.price, Color("57e0e6") if afford else Color("ff4a5c"), 6, HORIZONTAL_ALIGNMENT_CENTER, 40)
			continue
		# The card hangs just below the kiosk's base, clear of the HUD and the level banner.
		var base: Vector2 = xf * (q.p + Vector2(0, 5))
		var r := Rect2(base.x - 62, base.y, 124, 54)
		r.position.x = clampf(r.position.x, 4, vs.x - r.size.x - 4)
		r.position.y = clampf(r.position.y, 4, vs.y - r.size.y - 30)
		h.draw_rect(r, Color("101018"))
		h.draw_rect(r.grow(-1), Color("1a1d2a"))
		h.draw_rect(r, cc, false, 1.0)
		_text(h, r.position + Vector2(0, 10), m.name, cc, 8, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
		_text(h, r.position + Vector2(0, 18), Mods.CATS[m.cat].name.to_upper(), Color(cc, 0.6), 6, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
		h.draw_multiline_string(font, r.position + Vector2(5, 28), m.text, HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 10, 7, 2, Color("e9edf2"))
		var price_txt := "%d ENERGY  -  S to buy" % q.price if afford else "%d ENERGY  -  not enough" % q.price
		_text(h, r.position + Vector2(0, r.size.y - 4), price_txt, Color("57e0e6") if afford else Color("ff4a5c"), 7, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)


func _draw_bench(h: Control) -> void:
	h.draw_rect(Rect2(Vector2.ZERO, vs), Color(0.02, 0.02, 0.04, 0.86))
	var mp := h.get_local_mouse_position()
	var hover := ""
	_text(h, Vector2(0, 20), "MODIFY WEAPON", Color("7dff3a"), 10, HORIZONTAL_ALIGNMENT_CENTER, vs.x)
	# Weapon tabs.
	for i in owned.size():
		var r := _bench_tab_rect(i)
		var on := i == bench_gun
		h.draw_rect(r, Color("1d2130") if not on else Color("26314a"))
		h.draw_rect(r, GUNS[owned[i]].color if on else Color("43608a"), false, 1.0)
		var gt = tex["gun_" + owned[i]]
		gt.draw(h, 0, (r.get_center() - gt.size * 0.5).round())
	var id: String = owned[bench_gun]
	var chain: Array = chains[id]
	_text(h, Vector2(0, 62), GUNS[id].name, GUNS[id].color, 8, HORIZONTAL_ALIGNMENT_CENTER, vs.x)
	# The chain: slots left to right; chips after a trigger go into its payload (green underline).
	var in_payload := false
	for i in Mods.MAX_SLOTS:
		var r := _bench_slot_rect(i)
		if i < chain.size():
			var hot := r.has_point(mp)
			_chip_tile(h, r, chain[i], hot)
			if hot:
				hover = chain[i]
			if in_payload:
				h.draw_rect(Rect2(r.position + Vector2(0, r.size.y + 2), Vector2(r.size.x, 2)), Color("7dff3a"))
			if Mods.ALL[chain[i]].cat == "trigger":
				in_payload = true
		else:
			h.draw_rect(r, Color("16181f"))
			h.draw_rect(r, Color("2b3040"), false, 1.0)
		if i < Mods.MAX_SLOTS - 1:
			_text(h, Vector2(r.end.x - 1, r.position.y + 13), ">", Color("43608a"), 6)
	var sp := _spec(id)
	var desc := "Fires: " + _spec_text(sp) if not chain.is_empty() or not (GUNS[id].get("beam", false) or GUNS[id].get("rail", false) or GUNS[id].get("arc", false)) else "No chips: fires its standard " + ("beam" if GUNS[id].get("beam", false) else "shot")
	_text(h, Vector2(10, 110), desc, Color("aeb6c2"), 6, HORIZONTAL_ALIGNMENT_CENTER, vs.x - 20)
	# Inventory.
	var ids := _bench_inv_ids()
	if ids.is_empty():
		_text(h, Vector2(0, 140), "No chips carried. Find them on cave floors.", Color("6b7280"), 7, HORIZONTAL_ALIGNMENT_CENTER, vs.x)
	for i in ids.size():
		var r := _bench_inv_rect(i)
		var hot := r.has_point(mp)
		_chip_tile(h, r, ids[i], hot)
		if hot:
			hover = ids[i]
		if inventory[ids[i]] > 1:
			_text(h, r.end - Vector2(6, 1), str(inventory[ids[i]]), Color.WHITE, 6)
	# Tooltip.
	if hover != "":
		var m: Dictionary = Mods.ALL[hover]
		var cat: Dictionary = Mods.CATS[m.cat]
		_text(h, Vector2(0, vs.y - 30), "%s  -  %s" % [m.name, cat.name], cat.color, 8, HORIZONTAL_ALIGNMENT_CENTER, vs.x)
		_text(h, Vector2(0, vs.y - 20), m.text, Color("e9edf2"), 7, HORIZONTAL_ALIGNMENT_CENTER, vs.x)
	_text(h, Vector2(0, vs.y - 6), "Click chip: fit / remove   Right click fitted chip: move left   Q/E weapon   Tab close", Color("6b7280"), 6, HORIZONTAL_ALIGNMENT_CENTER, vs.x)
