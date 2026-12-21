extends SceneTree
## Ultimate showcase video choreography (Godot Movie Maker).
## 8 arenas with dragons, then a real match segment: bishop magic capture
## and queen lightning capture from her own square. Excluded from export.
func _init() -> void:
	var scene: PackedScene = load("res://main.tscn")
	var inst = scene.instantiate()
	root.add_child(inst)
	await create_timer(1.2).timeout
	inst.language = "ar"
	inst._refresh_texts()
	# Arena tour: every arena, camera orbiting, dragons breathing
	for aid in 8:
		inst._select_arena(aid)
		if aid == 0:
			inst._show_arena_tour()
		inst.yaw = float(aid) * 0.7
		inst.pitch = inst.TOUR_PITCH
		inst.distance = inst.TOUR_DIST
		inst.cam_look_y = inst.TOUR_LOOK_Y
		inst.camera.fov = inst.TOUR_FOV
		inst.auto_orbit = true
		if not inst.dragons.is_empty():
			inst.dragons[0].breathe(2.4)
			inst.sfx("dragon_roar", 0.7)
		await create_timer(3.2).timeout
	# Real match in the Dragon Kingdom
	inst._hide_arena_tour()
	inst._select_arena(3)
	inst._start_game("pass")
	await create_timer(0.8).timeout
	inst.auto_orbit = false
	inst.yaw = 0.35
	inst.pitch = 0.55
	inst.distance = 20.0
	# e4 d5 Bc4 Nc6 Bxd5 (bishop arcane orb) Qxd5 (queen lightning)
	var seq = [[12, 28], [51, 35], [5, 26], [57, 42], [26, 35], [59, 35]]
	for mv in seq:
		var found = null
		for m in inst.engine.legal_moves():
			if m.from == mv[0] and m.to == mv[1]:
				found = m
				break
		if found:
			await inst._execute_move(found)
		await create_timer(0.5).timeout
	# Closing orbit over the board and dragon
	inst.auto_orbit = true
	inst.pitch = inst.TOUR_PITCH
	inst.distance = inst.TOUR_DIST
	inst.cam_look_y = inst.TOUR_LOOK_Y
	inst.camera.fov = inst.TOUR_FOV
	if not inst.dragons.is_empty():
		inst.dragons[0].breathe(2.4)
	await create_timer(3.5).timeout
	print("VIDEO ULTIMATE DONE")
	quit()
