extends SceneTree
func _init() -> void:
	var scene: PackedScene = load("res://main.tscn")
	var inst = scene.instantiate()
	root.add_child(inst)
	await create_timer(1.0).timeout
	inst._start_game("pvp")
	await create_timer(1.0).timeout
	var t0 = Time.get_ticks_msec()
	for i in 120:
		await RenderingServer.frame_post_draw
	print("PERF 32 pieces 120 frames ms=", Time.get_ticks_msec() - t0, " pieces=", inst.piece_nodes.size(), " vp_renders=", inst.vp_render_requests)
	quit()
