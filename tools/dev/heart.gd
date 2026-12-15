extends SceneTree
## Test run: counts heartstone vs crystal, drills a heartstone cluster with low armour and
## screenshots it (OUT_heart.png). args: OUT_PREFIX
func _initialize() -> void:
	DisplayServer.window_set_current_screen(DisplayServer.get_primary_screen())
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	var out := OS.get_cmdline_user_args()[0]
	var scene: Node = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	current_scene = scene
	var g = scene
	for i in 30:
		await physics_frame
	var nh := 0
	var nc := 0
	for m in g.world.mat:
		if m == g.Sand.HEARTSTONE: nh += 1
		elif m == g.Sand.CRYSTAL: nc += 1
	print("HEARTSTONE cells ", nh, "  CRYSTAL cells ", nc)
	# Find a heartstone cell with open space beside it.
	var spot := Vector2.ZERO
	for y in range(80, g.Sand.H - 30):
		for x in range(20, g.Sand.W - 20):
			if g.world.get_mat(x, y) == g.Sand.HEARTSTONE and g.world.get_mat(x - 12, y) == g.Sand.EMPTY and g.world.get_mat(x - 12, y - 10) == g.Sand.EMPTY and not g.arena.has_point(Vector2(x, y)):
				spot = Vector2(x, y)
				break
		if spot != Vector2.ZERO:
			break
	g.hint_t = 0.0
	g.hp = 30.0
	g.hero.place(spot + Vector2(-12, 6))
	g.cam.reset_smoothing()
	for i in 40:
		await physics_frame
	root.get_texture().get_image().save_png(out + "_heart_before.png")
	for i in 50:
		g.aim = (spot - (g.hero.centre() + Vector2(0, -1))).normalized()
		g._drill(1.0 / 60)
		await physics_frame
	root.get_texture().get_image().save_png(out + "_heart.png")
	print("ARMOUR 30 -> ", g.hp)
	quit()
