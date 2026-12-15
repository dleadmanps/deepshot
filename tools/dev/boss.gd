extends SceneTree
## Test run: hit feedback on ordinary enemies (OUT_hits.png), the Maw waking in its hall and taking
## fire (OUT_boss.png), catching fire and putting it out in water. args: OUT_PREFIX
func _initialize() -> void:
	DisplayServer.window_set_current_screen(DisplayServer.get_primary_screen())
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	var out := OS.get_cmdline_user_args()[0]
	var scene: Node = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	current_scene = scene
	var g = scene
	for i in 40:
		await physics_frame
	g.hp = 100000.0
	g.max_hp = 100000.0
	g.hint_t = 0.0
	print("SPRINGS ", g.springs.size(), " water=", g.springs.filter(func(s): return s.m == g.Sand.WATER).size(), " arena=", g.arena, " boss hp=", g.boss.hp)
	# Hit feedback: a crawler in plain view on the surface.
	g.hero.place(Vector2(g.Sand.W / 2 - 30, 30))
	g._spawn("crawler", Vector2(g.Sand.W / 2 + 10, 28))
	var target = g.enemies[-1]
	g.cam.reset_smoothing()
	for i in 30:
		await physics_frame
	for k in 3:
		g._damage(target, 9.0, Vector2(80, 0))
		for i in 3:
			await physics_frame
	root.get_texture().get_image().save_png(out + "_hits.png")
	print("CRAWLER hp ", target.hp, "/", target.max_hp, " nums=", g.nums.size(), " hit=", target.get("hit"))
	# The Maw.
	g.hero.place(g.portal + Vector2(60, 14))
	g.cam.reset_smoothing()
	for i in 90:
		await physics_frame
	print("MAW mode ", g.boss.mode, " aware ", g.boss.aware, " vis ", g.boss.vis)
	for k in 6:
		g._damage(g.boss, 40.0, Vector2(-50, 0))
		for i in 8:
			await physics_frame
	for i in 30:
		await physics_frame
	root.get_texture().get_image().save_png(out + "_boss.png")
	print("MAW hp ", g.boss.hp, "/", g.boss.max_hp, " mode ", g.boss.mode, " enraged ", g.boss.enraged, " portal_open ", g.portal_open)
	g._damage(g.boss, 99999.0, Vector2.ZERO)
	for i in 20:
		await physics_frame
	print("AFTER KILL portal_open ", g.portal_open, " boss ", g.boss)
	# Fire and water.
	g._ignite(4.0)
	for i in 30:
		await physics_frame
	root.get_texture().get_image().save_png(out + "_fire.png")
	var water := Vector2.ZERO
	for y in range(120, g.Sand.H - 10, 2):
		for x in range(10, g.Sand.W - 10, 2):
			if g.world.get_mat(x, y) == g.Sand.WATER and g.world.get_mat(x, y - 3) == g.Sand.WATER:
				water = Vector2(x, y)
				break
		if water != Vector2.ZERO:
			break
	var b0: float = g.burning
	g.hero.place(water + Vector2(0, 4))
	for i in 10:
		await physics_frame
	print("BURNING before water ", b0, " after ", g.burning)
	print("DONE fps=", Engine.get_frames_per_second())
	quit()
