extends SceneTree
## Pawn-proof evidence video choreography (Godot Movie Maker).
## User arg selects: spear_match | sword_match | spear_close | sword_close
## Real pass-and-play match moves; close-up zooms in after duel framing.
## Excluded from export.
var inst

func play_one(from_sq: int, to_sq: int) -> void:
	for m in inst.engine.legal_moves():
		if m.from == from_sq and m.to == to_sq:
			await inst._execute_move(m)
			return
	print("VIDEO MOVE NOT FOUND ", from_sq, "->", to_sq)

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var mode: String = args[0] if args.size() > 0 else "spear_match"
	var scene: PackedScene = load("res://main.tscn")
	inst = scene.instantiate()
	root.add_child(inst)
	await create_timer(1.2).timeout
	inst._start_game("pass")
	await create_timer(0.8).timeout
	inst.auto_orbit = false
	inst.yaw = 0.35
	inst.pitch = 0.55
	inst.distance = 20.0
	inst.camera.fov = 46.0
	inst.menu_panel.visible = false
	var closeup := mode.ends_with("_close")
	inst.proof_events.clear()
	if mode.begins_with("spear"):
		await play_one(9, 25)   # b4
		await play_one(48, 32)  # a5
		await create_timer(0.35).timeout
		if closeup:
			_zoom_soon()
		print("VIDEO_CAPTURE_FRAME ", Engine.get_process_frames())
		await play_one(25, 32)  # bxa5 spear throw capture
	else:
		await play_one(8, 24)   # a4
		await play_one(49, 33)  # b5
		await create_timer(0.35).timeout
		if closeup:
			_zoom_soon()
		print("VIDEO_CAPTURE_FRAME ", Engine.get_process_frames())
		await play_one(24, 33)  # axb5 sword slash capture
	await create_timer(0.9).timeout
	print("VIDEO_END_FRAME ", Engine.get_process_frames())
	print("VIDEO PAWN PROOF DONE ", mode)
	quit()

func _zoom_soon() -> void:
	# real close-up: as soon as the raise starts (framing glide done),
	# push in fast on the two fighters and hold it through the capture
	while inst.proof_events.is_empty():
		await process_frame
	var tw = inst.create_tween().set_parallel(true)
	tw.tween_property(inst, "distance", 5.2, 0.30) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(inst, "pitch", 0.36, 0.30) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
