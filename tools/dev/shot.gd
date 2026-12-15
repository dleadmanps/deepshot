extends SceneTree
## Test run. Saves OUT_start.png (spawn), OUT_mods.png (chained mods firing), OUT_bench.png (the
## modify bench), OUT_crystal.png (drilling crystal for energy). Prints counts for checking.
## args: OUT_PREFIX
func _initialize() -> void:
	DisplayServer.window_set_current_screen(DisplayServer.get_primary_screen())
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	var out := OS.get_cmdline_user_args()[0]
	var scene: Node = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	current_scene = scene
	for i in 90:
		await physics_frame
	var g = scene
	root.get_texture().get_image().save_png(out + "_start.png")
	var kinds := {}
	for e in g.enemies:
		kinds[e.kind] = kinds.get(e.kind, 0) + 1
	print("ENEMIES ", g.enemies.size(), " ", kinds, " visible=", g.enemies.filter(func(e): return e.vis > 0.5).size())
	# A nested chain on the blaster: fireballs that split into homing triples, and a void on ion.
	g._give_gun("ion")
	g.gun = 0
	g.chains["blaster"] = ["fireball", "triple", "split", "triple", "homing", "incendiary"]
	g.chains["ion"] = ["shotgun", "wander", "ricochet"]
	g.inventory = {"orb": 2, "cluster": 1, "sine": 3, "chain": 1, "mine": 1, "lob": 1}
	print("SPEC blaster: ", g._spec_text(g._spec("blaster")))
	print("SPEC ion: ", g._spec_text(g._spec("ion")))
	var a0: float = g.ammo
	for i in 70:
		g.aim = Vector2(0.6, 1).normalized()
		if i % 10 == 0:
			var sp: Dictionary = g._spec("blaster")
			g._emit(sp, g._muzzle(), g.aim)
			g.ammo -= 1.9
		if i == 40:
			g._emit(g._spec("ion"), g._muzzle(), Vector2(-1, 0.3).normalized())
		await physics_frame
	print("SHOTS ", g.shots.size(), " ammo ", a0, " -> ", g.ammo)
	root.get_texture().get_image().save_png(out + "_mods.png")
	g.state = "bench"
	g.bench_gun = 0
	await process_frame
	await process_frame
	root.get_texture().get_image().save_png(out + "_bench.png")
	g.state = "play"
	# Bury the scout next to a crystal seam and drill into it.
	for y in range(560, 640):
		for x in range(150, 260):
			g.world.set_cell(x, y, g.Sand.REGOLITH if x < 215 else g.Sand.CRYSTAL)
	g.hero.place(Vector2(200, 600))
	g.ammo = 40.0
	g.cam.reset_smoothing()
	for i in 120:
		g.aim = Vector2(1, 0)
		g._drill(1.0 / 60.0)
		g.drilling = true
		await physics_frame
	print("AMMO after drilling crystal: ", g.ammo)
	root.get_texture().get_image().save_png(out + "_crystal.png")
	print("DONE fps=", Engine.get_frames_per_second())
	quit()
