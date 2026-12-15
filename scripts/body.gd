extends RefCounted
## A box that moves through the pixel world one pixel at a time, so it never tunnels through a
## wall, and climbs up to `climb` pixels of slope as it walks. `ix, iy` is the bottom-centre
## pixel (the feet); `rx, ry` hold the fraction of a pixel not moved yet.

var ix := 0
var iy := 0
var rx := 0.0
var ry := 0.0
var vel := Vector2.ZERO
var w := 6
var h := 12
var climb := 3
var gravity := 430.0
var on_ground := false
var in_liquid := false
var hit_wall := false
var hit_ceiling := false


func place(p: Vector2) -> void:
	ix = int(p.x)
	iy = int(p.y)
	rx = 0.0
	ry = 0.0


func pos() -> Vector2:
	return Vector2(ix + rx, iy + ry)


func centre() -> Vector2:
	return Vector2(ix, iy - h * 0.5)


func rect() -> Rect2:
	return Rect2(ix - w / 2, iy - h, w, h)


func hits(world, px: int, py: int) -> bool:
	var x0 := px - w / 2
	for y in range(py - h, py):
		for x in range(x0, x0 + w):
			if world.solid(x, y):
				return true
	return false


func touches(world, m: int) -> bool:
	var x0 := ix - w / 2
	for y in range(iy - h, iy, 2):
		for x in range(x0, x0 + w, 2):
			if world.get_mat(x, y) == m:
				return true
	return false


func move(world, dt: float, use_gravity := true) -> void:
	var c: int = world.get_mat(ix, iy - h / 2)
	in_liquid = world.DENS[c] >= 2 and world.DENS[c] < 6
	if use_gravity:
		vel.y += gravity * dt * (0.35 if in_liquid else 1.0)
	if in_liquid:
		vel *= 0.94
	vel.y = minf(vel.y, 320.0)
	hit_wall = _move_x(world, vel.x * dt)
	if hit_wall:
		vel.x = 0.0
	var was_down := vel.y >= 0.0
	var blocked := _move_y(world, vel.y * dt)
	on_ground = false
	hit_ceiling = false
	if blocked:
		if was_down:
			on_ground = true
		else:
			hit_ceiling = true
		vel.y = 0.0
	elif vel.y >= 0.0 and hits(world, ix, iy + 1):
		on_ground = true


func _move_x(world, amount: float) -> bool:
	rx += amount
	var m := roundi(rx)
	if m == 0:
		return false
	rx -= m
	var s := signi(m)
	while m != 0:
		if not hits(world, ix + s, iy):
			ix += s
			m -= s
			continue
		var stepped := false
		for up in range(1, climb + 1):
			if not hits(world, ix + s, iy - up):
				ix += s
				iy -= up
				m -= s
				stepped = true
				break
		if not stepped:
			rx = 0.0
			return true
	return false


func _move_y(world, amount: float) -> bool:
	ry += amount
	var m := roundi(ry)
	if m == 0:
		return false
	ry -= m
	var s := signi(m)
	while m != 0:
		if not hits(world, ix, iy + s):
			iy += s
			m -= s
		else:
			ry = 0.0
			return true
	return false
