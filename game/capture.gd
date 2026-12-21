extends SceneTree

func _init() -> void:
	var scene: PackedScene = load("res://main.tscn")
	var inst = scene.instantiate()
	root.add_child(inst)
	await create_timer(1.0).timeout
	inst._start_game("pvp")
	await create_timer(1.0).timeout
	# e2e4, d7d5, bishop f1-b5? use legal sequence via engine moves list
	var seq = [[12, 28], [51, 35], [5, 26], [57, 42], [26, 35]]
	for mv in seq:
		var legal = inst.engine.legal_moves()
		var found = null
		for m in legal:
			if m.from == mv[0] and m.to == mv[1]:
				found = m
				break
		if found == null:
			print("ILLEGAL ", mv)
			break
		await inst._execute_move(found)
		print("MOVED ", mv)
	inst.auto_orbit = false
	inst.pitch = 0.62
	inst.distance = 24.0
	await create_timer(0.8).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0])
	print("CAPTURE TEST DONE")
	quit()
