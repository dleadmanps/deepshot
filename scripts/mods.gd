extends RefCounted
## Weapon mods. Chips found in the caves go into your inventory; at the modify bench (Tab) you
## socket them into a weapon. A weapon's chain is read left to right and turned into a projectile
## spec: forms change what it fires, multipliers how many, paths how it flies, hit mods what it
## does on contact. A trigger (split, cluster, timer) ends the chain for the projectile itself and
## hands every chip after it to the child projectiles it releases, so chains nest:
## Fireball > Split > Triple > Homing = a fireball that bursts into homing triples.

const MAX_SLOTS := 8

const CATS := {
	"form": {"name": "Form", "color": Color("ff9a3c")},
	"multi": {"name": "Multiplier", "color": Color("3ff2ff")},
	"path": {"name": "Path", "color": Color("ff5cf0")},
	"hit": {"name": "On hit", "color": Color("ff4a5c")},
	"trigger": {"name": "Trigger", "color": Color("7dff3a")},
	"stat": {"name": "Stat", "color": Color("ffe066")},
}

const ALL := {
	# Forms: what the weapon fires.
	"fireball": {"cat": "form", "code": "FB", "name": "Fireball", "text": "Slow fireballs that burst into flame", "color": Color("ff8a2a")},
	"orb": {"cat": "form", "code": "PL", "name": "Plasma Orb", "text": "Accelerating orbs, huge blast (hurts you too)", "color": Color("7dff3a")},
	"glob": {"cat": "form", "code": "AG", "name": "Acid Glob", "text": "Lobbed globs that spill acid", "color": Color("b6ff3a")},
	"shard": {"cat": "form", "code": "IS", "name": "Ice Shard", "text": "Fast shards that chill and pierce", "color": Color("c8f4ff")},
	"spark": {"cat": "form", "code": "LT", "name": "Lightning", "text": "Very fast sparks that chain to 3 more foes", "color": Color("b98cff")},
	"void": {"cat": "form", "code": "VO", "name": "Void Eater", "text": "Slow orb that eats terrain and pulls foes in", "color": Color("8a3fff")},
	"mine": {"cat": "form", "code": "MN", "name": "Mine", "text": "Stops and waits, blows up when a foe comes close", "color": Color("ff4a5c")},
	"saw": {"cat": "form", "code": "SB", "name": "Saw Blade", "text": "Short-lived saws that cut through ground and foes", "color": Color("e9edf2")},
	"bubble": {"cat": "form", "code": "WB", "name": "Water Bubble", "text": "Bubbles that burst into water (puts out fire)", "color": Color("4f9fff")},
	# Multipliers.
	"double": {"cat": "multi", "code": "x2", "name": "Double Shot", "text": "Twice the projectiles", "color": Color("3ff2ff")},
	"triple": {"cat": "multi", "code": "x3", "name": "Triple Shot", "text": "Three times the projectiles", "color": Color("3ff2ff")},
	"shotgun": {"cat": "multi", "code": "SG", "name": "Shotgun", "text": "Five times the projectiles, wide and weaker", "color": Color("3ff2ff")},
	"ring": {"cat": "multi", "code": "RG", "name": "Nova Ring", "text": "Fires a ring of 8 in every direction", "color": Color("3ff2ff")},
	"focus": {"cat": "multi", "code": "FO", "name": "Focus Lens", "text": "No spread, faster, harder", "color": Color("3ff2ff")},
	# Paths.
	"homing": {"cat": "path", "code": "HM", "name": "Homing", "text": "Steers toward the nearest foe", "color": Color("ff5cf0")},
	"wander": {"cat": "path", "code": "WD", "name": "Chaos", "text": "Flies off in random directions", "color": Color("ff5cf0")},
	"sine": {"cat": "path", "code": "SN", "name": "Sine Wave", "text": "Weaves side to side", "color": Color("ff5cf0")},
	"boomerang": {"cat": "path", "code": "BM", "name": "Boomerang", "text": "Comes back to you", "color": Color("ff5cf0")},
	"orbit": {"cat": "path", "code": "OR", "name": "Orbit", "text": "Spirals out around you", "color": Color("ff5cf0")},
	"lob": {"cat": "path", "code": "LO", "name": "Lob", "text": "Arcs under gravity and bounces once", "color": Color("ff5cf0")},
	"accel": {"cat": "path", "code": "AC", "name": "Accelerator", "text": "Starts slow and keeps speeding up", "color": Color("ff5cf0")},
	"phase": {"cat": "path", "code": "PH", "name": "Phasing", "text": "Passes through walls", "color": Color("ff5cf0")},
	"ricochet": {"cat": "path", "code": "RC", "name": "Ricochet", "text": "Bounces off walls twice", "color": Color("ff5cf0")},
	"pierce": {"cat": "path", "code": "PC", "name": "Piercing", "text": "Goes through 2 foes", "color": Color("ff5cf0")},
	"fast": {"cat": "path", "code": "SP", "name": "Velocity", "text": "60% faster", "color": Color("ff5cf0")},
	"slow": {"cat": "path", "code": "SL", "name": "Heavy", "text": "Slower, lasts longer, hits harder", "color": Color("ff5cf0")},
	# On hit.
	"explosive": {"cat": "hit", "code": "EX", "name": "Explosive", "text": "Explodes on impact", "color": Color("ff4a5c")},
	"incendiary": {"cat": "hit", "code": "IN", "name": "Incendiary", "text": "Sets ground and foes on fire", "color": Color("ff8a2a")},
	"cryo": {"cat": "hit", "code": "CR", "name": "Cryo", "text": "Hits slow foes down", "color": Color("9fe6ff")},
	"chain": {"cat": "hit", "code": "CL", "name": "Chain Lightning", "text": "Hits arc to 2 nearby foes", "color": Color("b98cff")},
	"vamp": {"cat": "hit", "code": "VP", "name": "Siphon", "text": "Hits repair your armour", "color": Color("ff4a5c")},
	"knock": {"cat": "hit", "code": "KB", "name": "Concussive", "text": "Hits knock foes flying", "color": Color("ff4a5c")},
	"well": {"cat": "hit", "code": "GW", "name": "Gravity Well", "text": "Impact pulls foes together", "color": Color("8a3fff")},
	"acid": {"cat": "hit", "code": "AS", "name": "Acid Splash", "text": "Impact splashes acid", "color": Color("b6ff3a")},
	"excavator": {"cat": "hit", "code": "XC", "name": "Excavator", "text": "Bigger holes, breaks metal", "color": Color("ffb03a")},
	"firetrail": {"cat": "hit", "code": "FT", "name": "Fire Trail", "text": "Leaves a trail of fire", "color": Color("ff8a2a")},
	"embers": {"cat": "hit", "code": "EM", "name": "Ember Rain", "text": "Drops burning embers as it flies", "color": Color("ff8a2a")},
	# Triggers.
	"split": {"cat": "trigger", "code": "SPL", "name": "Split on Impact", "text": "Bursts into 3; later chips go to them", "color": Color("7dff3a")},
	"cluster": {"cat": "trigger", "code": "CB", "name": "Cluster", "text": "Bursts into 6 all round; later chips go to them", "color": Color("7dff3a")},
	"timer": {"cat": "trigger", "code": "TM", "name": "Timer", "text": "Splits in 3 mid-air; later chips go to them", "color": Color("7dff3a")},
	# Stats.
	"damage": {"cat": "stat", "code": "DM", "name": "Overcharge", "text": "+40% damage", "color": Color("ffe066")},
	"rapid": {"cat": "stat", "code": "RF", "name": "Rapid Fire", "text": "Fires 40% faster", "color": Color("ffe066")},
	"big": {"cat": "stat", "code": "BG", "name": "Magnify", "text": "Bigger projectiles and holes", "color": Color("ffe066")},
	"longlife": {"cat": "stat", "code": "LL", "name": "Long Range", "text": "Projectiles last twice as long", "color": Color("ffe066")},
}

const DEFAULT := {"kind": "bolt", "cd": 0.2, "dmg": 10.0, "speed": 500.0, "spread": 2.0, "count": 1, "ring": false,
	"r": 2.5, "power": 1, "color": Color.WHITE, "len": 6.0, "life": 2.5, "size": 1.0, "heat": 0.0,
	"home": 0, "wander": 0.0, "sine": false, "boomerang": false, "orbit": false, "gravity": 0.0, "accel": 1.0,
	"phase": false, "bounce": 0, "pierce": 0, "dig": 0, "eat": 0.0, "explode": 0.0, "splash": 0.0, "self_hurt": false,
	"fire_trail": false, "embers": false, "acid": false, "water": false, "cryo": false, "burn": false, "chain": 0,
	"vamp": 0.0, "knock": 60.0, "well": false, "mine": false, "trig": "", "child": null,
	"sound": "blaster", "pitch": 1.0}

## What each weapon fires when it has chips in it (the cutter, rail and arc then fire projectiles
## instead of their beam, slug or arc).
const BASES := {
	"blaster": {"cd": 0.18, "dmg": 14.0, "speed": 520.0, "spread": 2.0, "r": 3.0, "color": Color("3ff2ff"), "len": 7.0},
	"scatter": {"cd": 0.7, "dmg": 9.0, "speed": 470.0, "spread": 18.0, "count": 6, "r": 2.4, "color": Color("ff5cf0"),
		"len": 5.0, "sound": "scatter"},
	"plasma": {"kind": "orb", "cd": 1.0, "dmg": 45.0, "speed": 210.0, "spread": 0.0, "r": 13.0, "power": 3, "heat": 0.3,
		"splash": 24.0, "self_hurt": true, "accel": 2.4, "color": Color("7dff3a"), "len": 4.0, "sound": "plasma"},
	"ion": {"cd": 0.07, "dmg": 6.0, "speed": 600.0, "spread": 5.0, "r": 1.8, "color": Color("5c8cff"), "len": 6.0, "pitch": 1.45},
	"cutter": {"kind": "laser", "cd": 0.09, "dmg": 7.0, "speed": 700.0, "spread": 1.0, "r": 2.2, "power": 2,
		"color": Color("ff4a5c"), "len": 9.0, "sound": "cutter", "pitch": 1.3},
	"rail": {"kind": "slug", "cd": 0.9, "dmg": 50.0, "speed": 900.0, "spread": 0.0, "r": 1.6, "power": 2, "pierce": 99,
		"dig": 40, "color": Color("fff4c2"), "len": 14.0, "sound": "plasma", "pitch": 1.7},
	"arc": {"kind": "spark", "cd": 0.3, "dmg": 16.0, "speed": 420.0, "spread": 3.0, "r": 2.0, "chain": 2,
		"color": Color("b98cff"), "len": 6.0, "sound": "cutter", "pitch": 1.6},
}


static func base(gun: String) -> Dictionary:
	var s := DEFAULT.duplicate()
	s.merge(BASES.get(gun, {}), true)
	return s


## Turns a weapon's base spec and its chain (from `start`) into the spec of what it fires.
static func build(s: Dictionary, chain: Array, start := 0) -> Dictionary:
	for i in range(start, chain.size()):
		var id: String = chain[i]
		match id:
			"fireball":
				s.kind = "fireball"; s.speed *= 0.55; s.dmg *= 1.4; s.r += 2.0; s.heat = maxf(s.heat, 0.5)
				s.burn = true; s.explode += 2.0; s.color = ALL[id].color; s.cd *= 1.3; s.len = 0.0
			"orb":
				s.kind = "orb"; s.speed *= 0.4; s.accel *= 2.4; s.dmg *= 2.2; s.power = maxi(s.power, 3)
				s.splash = maxf(s.splash, 22.0); s.explode += 6.0; s.self_hurt = true; s.color = ALL[id].color; s.cd *= 1.6
			"glob":
				s.kind = "glob"; s.gravity += 260.0; s.speed *= 0.6; s.acid = true; s.color = ALL[id].color
			"shard":
				s.kind = "shard"; s.speed *= 1.3; s.cryo = true; s.dmg *= 0.9; s.pierce += 1; s.color = ALL[id].color
			"spark":
				s.kind = "spark"; s.speed *= 1.8; s.chain += 3; s.dmg *= 0.8; s.color = ALL[id].color
			"void":
				s.kind = "void"; s.speed *= 0.3; s.eat = maxf(s.eat, 4.5); s.well = true; s.life *= 1.5
				s.dmg *= 0.5; s.pierce = 99; s.color = ALL[id].color; s.cd *= 1.8
			"mine":
				s.kind = "mine"; s.mine = true; s.life = 8.0; s.explode += 8.0; s.splash = maxf(s.splash, 26.0)
				s.dmg *= 2.0; s.color = ALL[id].color; s.cd *= 1.5
			"saw":
				s.kind = "saw"; s.pierce = 99; s.dig = maxi(s.dig, 60); s.life = minf(s.life, 0.7); s.speed *= 0.7
				s.dmg *= 0.7; s.power = maxi(s.power, 2); s.color = ALL[id].color
			"bubble":
				s.kind = "bubble"; s.water = true; s.speed *= 0.5; s.dmg *= 0.3; s.color = ALL[id].color
			"double":
				s.count *= 2; s.spread += 6.0
			"triple":
				s.count *= 3; s.spread += 10.0; s.cd *= 1.15
			"shotgun":
				s.count *= 5; s.spread += 22.0; s.dmg *= 0.55; s.cd *= 1.25
			"ring":
				s.ring = true; s.count = maxi(s.count, 1) * 8; s.dmg *= 0.6; s.cd *= 1.4
			"focus":
				s.spread *= 0.15; s.speed *= 1.25; s.dmg *= 1.15
			"homing": s.home += 1
			"wander": s.wander += 1.0
			"sine": s.sine = true
			"boomerang":
				s.boomerang = true; s.life = maxf(s.life, 1.6); s.pierce += 1
			"orbit":
				s.orbit = true; s.life = maxf(s.life, 3.0); s.pierce += 3
			"lob":
				s.gravity += 300.0; s.speed *= 1.1; s.bounce += 1
			"accel":
				s.accel *= 3.0; s.speed *= 0.5; s.dmg *= 1.2
			"phase": s.phase = true
			"ricochet": s.bounce += 2
			"pierce": s.pierce += 2
			"fast":
				s.speed *= 1.6; s.dmg *= 1.1
			"slow":
				s.speed *= 0.45; s.dmg *= 1.4; s.life *= 2.2
			"explosive":
				s.explode += 5.0; s.splash += 18.0; s.power += 1
			"incendiary":
				s.heat = maxf(s.heat, 0.45); s.burn = true
			"cryo": s.cryo = true
			"chain": s.chain += 2
			"vamp": s.vamp += 1.5
			"knock": s.knock += 260.0
			"well": s.well = true
			"acid": s.acid = true
			"excavator":
				s.power += 1; s.r *= 1.8
			"firetrail": s.fire_trail = true
			"embers": s.embers = true
			"damage": s.dmg *= 1.4
			"rapid": s.cd *= 0.6
			"big":
				s.r *= 1.6; s.size *= 1.6; s.dmg *= 1.15; s.speed *= 0.85
			"longlife": s.life *= 2.0
			"split", "cluster", "timer":
				s.trig = {"split": "impact", "cluster": "cluster", "timer": "timer"}[id]
				s.child = build(child_of(s), chain, i + 1)
				return s
	return s


## The payload a trigger releases: smaller copies of the parent's form, fresh otherwise.
static func child_of(p: Dictionary) -> Dictionary:
	var c := DEFAULT.duplicate()
	c.kind = "bolt" if p.kind in ["mine", "void", "orb"] else p.kind
	c.color = p.color
	c.power = p.power
	c.len = p.len * 0.7
	c.dmg = p.dmg * 0.45
	c.r = p.r * 0.65
	c.size = p.size * 0.7
	c.speed = maxf(p.speed * 0.8, 260.0)
	c.life = 0.9
	c.spread = 0.0
	if p.kind == "fireball":
		c.burn = true
		c.heat = 0.3
	return c
