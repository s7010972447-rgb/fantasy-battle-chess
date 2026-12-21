extends SceneTree
## Epic cinematic upgrade tests (v3.4.0): real captures by knight
## (spear throw), rook (bomb), king (heavy greatsword), bishop (faction
## magic), queen (sky lightning from a storm cloud) — both factions —
## scene order (prep -> release -> impact -> removal -> advance),
## staying on the square before release, dynamic ground damage + reset,
## checkmate collapse only from a real engine mate + skip, intro
## duration/scenes/skip/seen/replay, main music/SFX slider independence
## + persistence, epic assets/music. Excluded from export.
var inst
var passed := 0
var failed := 0

const RELEASE = {"lance": "knight_release", "rook": "rook_launch",
	"king": "king_cleave", "magic": "bishop_cast", "queen": "queen_strike"}
const IMPACT = {"lance": "knight_impact", "rook": "rook_impact",
	"king": "king_impact", "magic": "bishop_impact", "queen": "queen_impact"}

func check(name: String, cond: bool, detail := "") -> void:
	if cond:
		passed += 1
		print("PASS ", name, " ", detail)
	else:
		failed += 1
		print("FAIL ", name, " ", detail)

func ev_index(ev_name: String) -> int:
	for i in inst.proof_events.size():
		if inst.proof_events[i].ev == ev_name:
			return i
	return -1

## Direct legal position: kings + attacker + victim, then a real capture
## through _execute_move (move must be in engine.legal_moves()).
func setup_position(pieces: Dictionary, turn: int) -> void:
	inst._start_game("pass")
	inst.engine.board = []
	for i in 64:
		inst.engine.board.append(0)
	for sq in pieces:
		inst.engine.board[sq] = pieces[sq]
	inst.engine.turn = turn
	inst.engine.castling = {"K": false, "Q": false, "k": false, "q": false}
	inst.engine.ep_square = -1
	inst.engine.halfmove = 0
	inst.engine.history.clear()
	inst.engine.position_counts.clear()
	inst._spawn_all_pieces()
	inst.busy = false
	inst.game_active = true
	inst.auto_orbit = false
	inst.menu_panel.visible = false

func sampled_capture(profile: String, from_sq: int, to_sq: int) -> Dictionary:
	var attacker = inst.piece_nodes.get(from_sq)
	var victim = inst.piece_nodes.get(to_sq)
	var origin: Vector3 = attacker.position
	var target: Vector3 = inst.sq_to_pos(to_sq)
	var move = null
	for m in inst.engine.legal_moves():
		if m.from == from_sq and m.to == to_sq:
			move = m
	var s := {"move_found": move != null, "max_dev_before_release": 0.0,
		"saw_projectile": false, "victim_alive_at_impact": false,
		"dist_at_advance": -1.0, "victim_gone_at_advance": false,
		"ground_before": inst.ground_damage.size()}
	if move == null:
		return s
	inst.proof_events.clear()
	inst._execute_move.call_deferred(move)
	var guard := 0
	while not inst.busy and guard < 240:
		guard += 1
		await process_frame
	guard = 0
	while inst.busy and guard < 4000:
		guard += 1
		await process_frame
		if not is_instance_valid(attacker):
			break
		var released := ev_index(RELEASE[profile]) >= 0
		if not released:
			s.max_dev_before_release = maxf(s.max_dev_before_release,
				attacker.position.distance_to(origin))
		if inst.projectile_in_flight:
			s.saw_projectile = true
		if ev_index(IMPACT[profile]) >= 0 and is_instance_valid(victim):
			s.victim_alive_at_impact = true
		if ev_index("advance") >= 0 and s.dist_at_advance < 0.0:
			s.dist_at_advance = attacker.position.distance_to(target)
			s.victim_gone_at_advance = not is_instance_valid(victim)
	s["final_dist"] = attacker.position.distance_to(target) \
		if is_instance_valid(attacker) else 99.0
	s["ground_after"] = inst.ground_damage.size()
	s["checkmate_active"] = inst.checkmate_active
	return s

func run_case(label: String, profile: String, pieces: Dictionary,
		turn: int, from_sq: int, to_sq: int, prep_ev: String) -> void:
	setup_position(pieces, turn)
	await create_timer(0.35).timeout
	var s: Dictionary = await sampled_capture(profile, from_sq, to_sq)
	check(label + " legal capture found", s.move_found)
	check(label + " order prep<release<impact<advance",
		ev_index(prep_ev) >= 0
		and ev_index(prep_ev) < ev_index(RELEASE[profile])
		and ev_index(RELEASE[profile]) < ev_index(IMPACT[profile])
		and ev_index(IMPACT[profile]) < ev_index("advance"),
		"prep=%d rel=%d imp=%d adv=%d" % [ev_index(prep_ev),
			ev_index(RELEASE[profile]), ev_index(IMPACT[profile]),
			ev_index("advance")])
	check(label + " stays on square before release",
		s.max_dev_before_release < 0.50,
		"dev=%.2f" % s.max_dev_before_release)
	if profile != "king":
		check(label + " projectile/effect travelled", s.saw_projectile)
	check(label + " victim alive at impact, gone at advance",
		s.victim_alive_at_impact and s.victim_gone_at_advance)
	check(label + " advance starts after removal (not yet on square)",
		s.dist_at_advance > 0.45, "dist=%.2f" % s.dist_at_advance)
	check(label + " ends on capture square", s.final_dist < 0.05,
		"dist=%.3f" % s.final_dist)
	check(label + " ground damage added", s.ground_after > s.ground_before,
		"%d->%d" % [s.ground_before, s.ground_after])
	check(label + " no checkmate scene on normal capture",
		not s.checkmate_active)

func _init() -> void:
	var scene: PackedScene = load("res://main.tscn")
	inst = scene.instantiate()
	root.add_child(inst)
	await create_timer(1.2).timeout

	# ---- assets ----
	var poses_ok := true
	for kind in ["light_knight", "shadow_knight", "light_rook",
			"shadow_rook", "light_king", "shadow_king", "light_bishop",
			"shadow_bishop", "light_queen", "shadow_queen"]:
		for i in range(1, 5):
			if not ResourceLoader.exists(
					"res://assets/epic/%s_%d.png" % [kind, i]):
				poses_ok = false
	check("40 epic pose assets exist", poses_ok)
	for f in ["intro_shadow_bg.jpg", "intro_light_bg.jpg",
			"storm_cloud_light.png", "storm_cloud_shadow.png",
			"ground_crack_bomb.png", "ground_crack_lightning.png",
			"ground_circle_holy.png", "dragon_royal_full.png",
			"dragon_fire_full.png", "crystal_bolt_light.png",
			"crystal_bolt_shadow.png", "bomb_light.png", "bomb_shadow.png",
			"fireball.png", "fireball_shadow.png", "abyss_light.png",
			"abyss_shadow.png", "castle_wall_light.png",
			"castle_wall_shadow.png", "king_sword_light.png",
			"king_sword_shadow.png", "intro_board.png", "soft_dot.png",
			"breath_ice.png", "breath_arcane.png",
			"intro_dragon_royal.png", "intro_dragon_arcane.png"]:
		check("epic asset " + f,
			ResourceLoader.exists("res://assets/epic/" + f))
	for kind in ["fire", "frost", "nature", "royal", "arcane", "sky"]:
		var tex: Texture2D = load(
			"res://assets/dragons/%s/fly_mid_base.png" % kind)
		check("dragon " + kind + " enhanced texture loads",
			tex != null and tex.get_width() >= 600,
			"w=%d" % (tex.get_width() if tex else 0))
	# music streams + durations
	for track in ["intro", "menu", "match"]:
		var stem: String = inst.audio.MUSIC_TRACKS[track]
		var stream: AudioStream = inst.audio._load_stream(stem, true)
		check("music " + track + " loads (" + stem + ")", stream != null)
		if stream:
			var want := 40.2 if track == "intro" else 48.0
			check("music " + track + " duration ~%.0fs" % want,
				absf(stream.get_length() - want) < 1.5,
				"len=%.2f" % stream.get_length())
	for sfx_name in ["explosion_big", "bomb_launch", "bomb_whistle",
			"thunder_crack", "cloud_rumble", "spear_throw",
			"king_heavy_swing", "ground_crack", "castle_collapse",
			"holy_cast", "shadow_cast", "storm_charge"]:
		check("sfx registered " + sfx_name,
			inst.audio.SOUNDS.has(sfx_name))

	# ---- captures, both factions ----
	# kings e1=4 / e8=60 unless the king is the attacker
	await run_case("knight light", "lance",
		{4: 6, 60: -6, 18: 2, 28: -1}, 1, 18, 28, "knight_ready")
	check("knight projectile kind", inst.last_projectile_kind == "knight_lance")
	await run_case("knight shadow", "lance",
		{4: 6, 60: -6, 42: -2, 27: 1}, -1, 42, 27, "knight_ready")
	await run_case("rook light", "rook",
		{4: 6, 60: -6, 0: 4, 32: -1}, 1, 0, 32, "rook_charge")
	check("rook bomb parts >= 6", int(inst.epic_last.get("bomb_parts", 0)) >= 6,
		str(inst.epic_last.get("bomb_parts", 0)))
	check("rook bomb flew before impact",
		ev_index("rook_bomb_mid") > ev_index("rook_launch")
		and ev_index("rook_bomb_mid") < ev_index("rook_impact"))
	await run_case("rook shadow", "rook",
		{4: 6, 60: -6, 56: -4, 24: 1}, -1, 56, 24, "rook_charge")
	await run_case("king light", "king",
		{28: 6, 60: -6, 36: -1}, 1, 28, 36, "king_raise")
	await run_case("king shadow", "king",
		{0: 6, 36: -6, 28: 1}, -1, 36, 28, "king_raise")
	await run_case("bishop light", "magic",
		{4: 6, 60: -6, 9: 3, 36: -1}, 1, 9, 36, "bishop_gather")
	check("bishop bolt parts >= 8 (not a ball)",
		int(inst.epic_last.get("bolt_parts", 0)) >= 8,
		str(inst.epic_last.get("bolt_parts", 0)))
	await run_case("bishop shadow", "magic",
		{4: 6, 60: -6, 49: -3, 28: 1}, -1, 49, 28, "bishop_gather")
	await run_case("queen light", "queen",
		{4: 6, 60: -6, 3: 5, 35: -1}, 1, 3, 35, "queen_summon")
	check("queen cloud above victim before strike",
		ev_index("queen_cloud_ready") > ev_index("queen_summon")
		and ev_index("queen_cloud_ready") < ev_index("queen_strike"))
	check("queen bolt from sky (from_y>3.4, to_y<1.5)",
		float(inst.epic_last.get("bolt_from_y", 0)) > 3.4
		and float(inst.epic_last.get("bolt_to_y", 9)) < 1.5,
		"from=%.2f to=%.2f" % [float(inst.epic_last.get("bolt_from_y", 0)),
			float(inst.epic_last.get("bolt_to_y", 9))])
	await run_case("queen shadow", "queen",
		{4: 6, 60: -6, 59: -5, 27: 1}, -1, 59, 27, "queen_summon")

	# ---- ground damage reset ----
	check("ground damage present after captures",
		inst.ground_damage.size() > 0, str(inst.ground_damage.size()))
	inst._start_game("pass")
	await create_timer(0.3).timeout
	check("ground restored on new game", inst.ground_damage.is_empty())
	setup_position({4: 6, 60: -6, 0: 4, 32: -1}, 1)
	await create_timer(0.3).timeout
	await sampled_capture("rook", 0, 32)
	check("ground damage again", inst.ground_damage.size() > 0)
	inst._rebuild_arena()
	await create_timer(0.3).timeout
	check("ground restored on arena change", inst.ground_damage.is_empty())

	# ---- checkmate only from real engine mate (fool's mate) ----
	inst._start_game("pass")
	await create_timer(0.35).timeout
	inst.auto_orbit = false
	inst.proof_events.clear()
	for mv in [[13, 21], [52, 36], [14, 30]]:
		for m in inst.engine.legal_moves():
			if m.from == mv[0] and m.to == mv[1]:
				await inst._execute_move(m)
	check("no checkmate scene before mate",
		ev_index("checkmate_start") < 0 and not inst.checkmate_active)
	var mate_move = null
	for m in inst.engine.legal_moves():
		if m.from == 59 and m.to == 31:
			mate_move = m
	check("fools mate move legal", mate_move != null)
	inst._execute_move.call_deferred(mate_move)
	var guard := 0
	while not inst.checkmate_active and guard < 3000:
		guard += 1
		await process_frame
	check("checkmate scene started from engine mate", inst.checkmate_active)
	check("checkmate skip button visible",
		inst.checkmate_skip_btn != null and inst.checkmate_skip_btn.visible)
	if inst.checkmate_skip_btn:
		inst.checkmate_skip_btn.pressed.emit()
	guard = 0
	while not inst.over_panel.visible and guard < 3000:
		guard += 1
		await process_frame
	check("skip ends scene, end panel shows", inst.over_panel.visible)
	check("checkmate winner is shadow",
		int(inst.epic_last.get("checkmate_winner", 0)) == -1)
	check("checkmate events ordered",
		ev_index("checkmate_start") >= 0
		and ev_index("checkmate_start") < ev_index("checkmate_end"))

	# ---- main slider independence + persistence ----
	var saved_buses: Dictionary = inst.bus_volumes.duplicate()
	var saved_master: float = inst.sfx_master
	inst.bus_volumes = {"Music": 0.55, "Combat": 0.9, "Magic": 0.9,
		"Environment": 0.5, "UI": 0.8, "Dragons": 0.85}
	inst.sfx_master = 0.9
	for b in inst.bus_volumes:
		inst.audio.set_bus_volume(b, inst.bus_volumes[b])
	inst._on_main_volume_changed(0.30, "music")
	check("music slider sets Music bus only",
		absf(inst.bus_volumes["Music"] - 0.30) < 0.001
		and absf(inst.bus_volumes["Combat"] - 0.9) < 0.001
		and absf(inst.bus_volumes["Magic"] - 0.9) < 0.001
		and absf(inst.sfx_master - 0.9) < 0.001)
	check("music slider reaches AudioServer bus",
		absf(inst.audio.get_bus_volume("Music") - 0.30) < 0.001)
	inst._on_main_volume_changed(0.45, "sfx")
	check("sfx slider leaves music untouched",
		absf(inst.bus_volumes["Music"] - 0.30) < 0.001)
	check("sfx slider scales all 5 effect buses proportionally",
		absf(inst.bus_volumes["Combat"] - 0.45) < 0.001
		and absf(inst.bus_volumes["Magic"] - 0.45) < 0.001
		and absf(inst.bus_volumes["Environment"] - 0.25) < 0.001
		and absf(inst.bus_volumes["UI"] - 0.40) < 0.001
		and absf(inst.bus_volumes["Dragons"] - 0.425) < 0.001,
		str(inst.bus_volumes))
	check("sfx slider reaches AudioServer buses",
		absf(inst.audio.get_bus_volume("Combat") - 0.45) < 0.001
		and absf(inst.audio.get_bus_volume("Dragons") - 0.425) < 0.001)
	inst._on_main_volume_changed(0.0, "sfx")
	inst._on_main_volume_changed(0.8, "sfx")
	check("sfx slider recovers from zero with default ratios",
		absf(inst.bus_volumes["Combat"] - 0.8) < 0.001
		and inst.bus_volumes["Environment"] > 0.4)
	# persistence: save, scramble, reload
	inst._on_main_volume_changed(0.33, "music")
	inst._save_settings()
	inst.bus_volumes["Music"] = 0.99
	inst.sfx_master = 0.11
	inst._load_settings()
	check("volumes persist after reload",
		absf(inst.bus_volumes["Music"] - 0.33) < 0.001
		and absf(inst.sfx_master - 0.8) < 0.001,
		"music=%.2f sfx=%.2f" % [inst.bus_volumes["Music"], inst.sfx_master])
	# restore the player's real levels
	inst.bus_volumes = saved_buses
	inst.sfx_master = saved_master
	for b in inst.bus_volumes:
		inst.audio.set_bus_volume(b, inst.bus_volumes[b])
	inst._save_settings()
	inst._refresh_texts()

	# ---- intro: scenes, skip, seen flag, replay, full duration ----
	inst.intro_seen = false
	inst.proof_events.clear()
	inst._epic_play_intro()
	await create_timer(0.4).timeout
	check("intro active, scene 0 (shadow)", inst.intro_active
		and inst.intro_scene == 0)
	check("intro skip button visible",
		inst.intro_skip_btn != null and inst.intro_skip_btn.visible)
	check("intro music playing",
		inst.audio.current_music() == "intro")
	inst.intro_skip_btn.pressed.emit()
	await create_timer(0.4).timeout
	check("intro skip -> menu, seen saved",
		not inst.intro_active and inst.intro_seen
		and inst.menu_panel.visible)
	# replay from settings handler
	inst._on_settings_button("intro_replay")
	await create_timer(0.4).timeout
	check("intro replay from settings", inst.intro_active
		and inst.intro_scene == 0)
	# full run at 10x: 40 s timeline -> ~4 s, all 5 scenes in order
	Engine.time_scale = 10.0
	var t0 := Time.get_ticks_msec()
	guard = 0
	while inst.intro_active and guard < 3000:
		guard += 1
		await process_frame
	Engine.time_scale = 1.0
	var wall := (Time.get_ticks_msec() - t0) / 1000.0
	check("intro completes to menu", not inst.intro_active
		and inst.menu_panel.visible)
	check("intro duration ~40s (10x wall %.2fs)" % wall,
		wall > 3.2 and wall < 5.6, "wall=%.2f" % wall)
	var scenes_ok := true
	var last := -1
	for i in 5:
		var idx := ev_index("intro_scene_%d" % i)
		if idx <= last:
			scenes_ok = false
		last = idx
	check("intro 5 scenes in order", scenes_ok)
	var end_idx := -1
	for i in inst.proof_events.size():
		if inst.proof_events[i].ev == "intro_end":
			end_idx = i
	check("intro end event", end_idx > last)

	print("RESULT passed=%d failed=%d" % [passed, failed])
	quit(1 if failed > 0 else 0)
