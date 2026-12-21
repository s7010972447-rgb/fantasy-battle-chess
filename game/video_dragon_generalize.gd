extends SceneTree
## v3.2.0 evidence video choreography (Godot Movie Maker):
## frost arena dragon dive+ice breath, perch+takeoff; infernal fire
## breath; forest nature dragon; real match with staged weapon attacks
## (bow arrow, axe, magic orb) incl. edge capture. Excluded from export.
var inst

func tour_arena(aid: int, secs: float, breathe_at: float) -> void:
	inst.arena_id = aid
	inst._rebuild_arena()
	await create_timer(0.4).timeout
	inst.hud.visible = false
	inst.menu_panel.visible = false
	inst.auto_orbit = true
	inst.yaw = 0.0
	inst.pitch = inst.TOUR_PITCH
	inst.distance = inst.TOUR_DIST
	inst.cam_look_y = inst.TOUR_LOOK_Y
	inst.camera.fov = inst.TOUR_FOV
	for d in inst.dragons:
		d.set_camera_azimuth(0.0)
	await create_timer(breathe_at).timeout
	for d in inst.dragons:
		d.breathe(2.4)
	inst.sfx("dragon_roar", 0.6)
	await create_timer(maxf(secs - breathe_at, 0.1)).timeout

func play(moves: Array) -> void:
	for mv in moves:
		for m in inst.engine.legal_moves():
			if m.from == mv[0] and m.to == mv[1]:
				await inst._execute_move(m)
				break
		await create_timer(0.35).timeout

func _init() -> void:
	var scene: PackedScene = load("res://main.tscn")
	inst = scene.instantiate()
	root.add_child(inst)
	await create_timer(1.2).timeout
	inst.language = "ar"
	inst._refresh_texts()
	# 1) Frozen Citadel: frost dragon flight + ice breath, then perch
	await tour_arena(4, 5.0, 1.6)
	var d = inst.dragons[0]
	d.set_flying(false)
	inst.sfx("dragon_land", 0.5)
	await create_timer(4.5).timeout
	d.breathe(1.8)
	await create_timer(2.2).timeout
	d.set_flying(true)
	inst.sfx("dragon_takeoff", 0.5)
	await create_timer(3.5).timeout
	# 2) Infernal Fortress: approved fire dragon + fire breath
	await tour_arena(5, 5.0, 1.6)
	# 3) Enchanted Forest: nature dragon
	await tour_arena(6, 4.5, 1.4)
	# 4) Sky Kingdom: two feathered dragons
	await tour_arena(7, 4.5, 1.4)
	# 5) Real match, Dragon Kingdom: staged weapons
	inst.arena_id = 3
	inst._rebuild_arena()
	await create_timer(0.4).timeout
	inst._start_game("pass")
	await create_timer(0.8).timeout
	inst.auto_orbit = false
	inst.yaw = 0.35
	inst.pitch = 0.55
	inst.distance = 20.0
	inst.cam_look_y = 0.7
	inst.camera.fov = 46.0
	# e4 d5 Bc4 Nc6 Bxd5 (magic orb) Qxd5 (queen lightning)
	await play([[12, 28], [51, 35], [5, 26], [57, 42], [26, 35], [59, 35]])
	# Nf3 e5 Nxe5 (knight lance leap)
	await play([[6, 21], [52, 36], [21, 36]])
	await create_timer(1.0).timeout
	if not inst.dragons.is_empty():
		inst.dragons[0].breathe(2.4)
	await create_timer(2.5).timeout
	print("VIDEO DRAGON GENERALIZE DONE")
	quit()
