extends SceneTree
## Pawn-proof keyframe screenshots from real captures (event-driven):
## spear + sword, match framing and close-up. Excluded from export.
var inst
var out_dir := ""

func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(out_dir + name + ".png")
	print("SHOT ", name, " ", img.get_width(), "x", img.get_height())

func play_one(from_sq: int, to_sq: int) -> void:
	for m in inst.engine.legal_moves():
		if m.from == from_sq and m.to == to_sq:
			await inst._execute_move(m)
			return

func fresh_game() -> void:
	inst._start_game("pass")
	await create_timer(0.7).timeout
	inst.auto_orbit = false
	inst.yaw = 0.35
	inst.pitch = 0.55
	inst.distance = 20.0
	inst.camera.fov = 46.0
	inst.hud.visible = true
	inst.menu_panel.visible = false

## Capture while photographing each proof event as it fires.
func capture_shots(from_sq: int, to_sq: int, prefix: String,
		closeup: bool) -> void:
	var move = null
	for m in inst.engine.legal_moves():
		if m.from == from_sq and m.to == to_sq:
			move = m
	inst.proof_events.clear()
	# slow-motion evidence capture: software rendering runs at a few fps,
	# so at full speed an event shot lands phases late (flight shot was
	# already through the victim). 0.25x keeps each shot on its event.
	Engine.time_scale = 0.25
	inst._execute_move.call_deferred(move)
	var wait_guard := 0
	while not inst.busy and wait_guard < 240:
		wait_guard += 1
		await process_frame
	var seen := {}
	while inst.busy:
		await process_frame
		if Engine.time_scale == 1.0: # hit-stop restored it; re-apply
			Engine.time_scale = 0.25
		for e in inst.proof_events:
			if not seen.has(e.ev):
				seen[e.ev] = true
				if closeup:
					# real close-up on the two fighters from the raise
					# frame onward (duel target kept, distance pushed in)
					inst.distance = 5.2
					inst.pitch = 0.36
				await shot(prefix + "_" + e.ev)
	Engine.time_scale = 1.0
	await create_timer(0.4).timeout
	await shot(prefix + "_settled")

func _init() -> void:
	out_dir = ProjectSettings.globalize_path("res://") + \
		"../tools-pawn-proof/evidence/shots/"
	DirAccess.make_dir_recursive_absolute(out_dir)
	var scene: PackedScene = load("res://main.tscn")
	inst = scene.instantiate()
	root.add_child(inst)
	await create_timer(1.2).timeout
	# spear match framing: b4 a5 bxa5
	await fresh_game()
	await play_one(9, 25)
	await play_one(48, 32)
	await capture_shots(25, 32, "spear_match", false)
	# spear close-up
	await fresh_game()
	await play_one(9, 25)
	await play_one(48, 32)
	await capture_shots(25, 32, "spear_close", true)
	# sword match framing: a4 b5 axb5
	await fresh_game()
	await play_one(8, 24)
	await play_one(49, 33)
	await capture_shots(24, 33, "sword_match", false)
	# sword close-up
	await fresh_game()
	await play_one(8, 24)
	await play_one(49, 33)
	await capture_shots(24, 33, "sword_close", true)
	print("CAPTURE PAWN PROOF DONE")
	quit()
