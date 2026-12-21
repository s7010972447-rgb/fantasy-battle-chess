extends SceneTree
## Evidence video: real match moves + cinematic capture, recorded with
## Godot Movie Maker (--write-movie). Excluded from APK export.
func _init() -> void:
	var scene: PackedScene = load("res://main.tscn")
	var inst = scene.instantiate()
	root.add_child(inst)
	await create_timer(1.2).timeout
	inst._start_game("pass")
	inst.auto_orbit = false
	inst.yaw = 0.35
	inst.pitch = 0.55
	inst.distance = 19.0
	await create_timer(1.0).timeout
	var seq = [[12, 28], [51, 35], [5, 26], [57, 42], [26, 35], [58, 35]]
	for mv in seq:
		var found = null
		for m in inst.engine.legal_moves():
			if m.from == mv[0] and m.to == mv[1]:
				found = m
				break
		if found:
			await inst._execute_move(found)
		await create_timer(0.5).timeout
	await create_timer(1.0).timeout
	print("VIDEO DONE")
	quit()
