extends SceneTree
## Test run: the surface shop card (OUT_shop.png), a purchase, then a lava lake (OUT_lava.png) and a
## fire vent mid-eruption (OUT_vent.png). Prints counts. args: OUT_PREFIX
func _initialize() -> void:
	DisplayServer.window_set_current_screen(DisplayServer.get_primary_screen())
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	var out := OS.get_cmdline_user_args()[0]
	var scene: Node = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	current_scene = scene
	for i in 60:
		await physics_frame
	var g = scene
	var q: Dictionary = g.shop[2]
	g.hero.place(q.p)
	for i in 30:
		await physics_frame
	root.get_texture().get_image().save_png(out + "_shop.png")
	var a0: float = g.ammo
	g._buy()
	print("SHOP ", g.shop.map(func(s): return "%s:%d" % [s.id, s.price]), " bought=", q.sold, " ammo ", a0, "->", g.ammo, " inv=", g.inventory)
	print("MAP CHIPS ", g.pickups.filter(func(p): return p.kind == "chip").size(), " vents=", g.vents.size())
	var counts := {}
	for m in g.world.mat:
		if m == g.Sand.LAVA or m == g.Sand.ACID or m == g.Sand.METHANE or m == g.Sand.FIRE:
			counts[m] = counts.get(m, 0) + 1
	print("HAZARD CELLS lava=", counts.get(g.Sand.LAVA, 0), " acid=", counts.get(g.Sand.ACID, 0), " methane=", counts.get(g.Sand.METHANE, 0))
	# Find some lava and look at it.
	var lava := Vector2.ZERO
	for y in range(300, g.Sand.H - 10, 3):
		for x in range(10, g.Sand.W - 10, 3):
			if g.world.get_mat(x, y) == g.Sand.LAVA and g.world.get_mat(x, y - 20) == g.Sand.EMPTY:
				lava = Vector2(x, y)
				break
		if lava != Vector2.ZERO:
			break
	g.hero.place(lava + Vector2(-30, -20))
	g.hp = 10000.0
	g.cam.reset_smoothing()
	for i in 60:
		await physics_frame
	root.get_texture().get_image().save_png(out + "_lava.png")
	var v: Dictionary = g.vents[0]
	g.hero.place(v.p + Vector2(-25, 0))
	v.t = v.period - 0.2
	g.cam.reset_smoothing()
	for i in 45:
		await physics_frame
	root.get_texture().get_image().save_png(out + "_vent.png")
	print("DONE fps=", Engine.get_frames_per_second())
	quit()
