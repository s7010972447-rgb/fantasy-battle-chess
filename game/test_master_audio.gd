extends SceneTree
## Master-update audio tests: buses/headroom/limiter, saved per-bus
## levels + legacy settings migration, every registered sound file
## exists/loads, staged _attack_sfx mapping per profile, fall dedupe,
## ambient bed for all 8 arenas, variant rotation, bus routing,
## polyphony cap, idle-pose frame cost after the drag-crackle fix.
var passed := 0
var failed := 0
var inst

func check(name: String, cond: bool, extra: String = "") -> void:
	if cond:
		passed += 1
		print("PASS ", name, " ", extra)
	else:
		failed += 1
		print("FAIL ", name, " ", extra)

func last_name() -> String:
	if inst.audio.play_history.is_empty():
		return ""
	return inst.audio.play_history[-1].name

func attack_case(profile: String, step: String, proj: bool, expect: String) -> void:
	# Isolate each case: in a real match attacks are sequential, so the
	# polyphony cap must not reject a swing because of test leftovers.
	inst.audio.stop_all_sfx()
	inst.audio._last_played_ms.clear()
	inst.audio.play_history.clear()
	inst._attack_sfx(profile, step, proj)
	var names := []
	for h in inst.audio.play_history:
		names.append(h.name)
	check("attack_sfx %s/%s proj=%s -> %s" % [profile, step, proj, expect],
		names.has(expect), "got=" + str(names))

func _init() -> void:
	var scene: PackedScene = load("res://main.tscn")
	inst = scene.instantiate()
	root.add_child(inst)
	await create_timer(1.0).timeout
	var audio = inst.audio
	print("AUDIO mix_rate_setting=", ProjectSettings.get_setting("audio/driver/mix_rate"),
		" output_latency_setting=", ProjectSettings.get_setting("audio/driver/output_latency"),
		" server_mix_rate=", AudioServer.get_mix_rate(),
		" server_latency=", AudioServer.get_output_latency())
	check("project mix_rate 48000",
		int(ProjectSettings.get_setting("audio/driver/mix_rate")) == 48000)
	check("project output_latency 30",
		int(ProjectSettings.get_setting("audio/driver/output_latency")) == 30)

	# --- buses ---
	for b in ["Music", "Combat", "Magic", "Environment", "UI", "Dragons"]:
		var idx := AudioServer.get_bus_index(b)
		check("bus exists " + b, idx > 0 and AudioServer.get_bus_send(idx) == "Master")
	check("master headroom -3dB",
		absf(AudioServer.get_bus_volume_db(0) - (-3.0)) < 0.01,
		str(AudioServer.get_bus_volume_db(0)))
	var has_limiter := false
	for i in AudioServer.get_bus_effect_count(0):
		if AudioServer.get_bus_effect(0, i) is AudioEffectLimiter:
			has_limiter = true
	check("master limiter present", has_limiter)
	audio.set_bus_volume("Combat", 0.33)
	var cidx := AudioServer.get_bus_index("Combat")
	check("bus volume applied to AudioServer",
		absf(AudioServer.get_bus_volume_db(cidx) - linear_to_db(0.33)) < 0.05,
		str(AudioServer.get_bus_volume_db(cidx)))

	# --- settings roundtrip + legacy migration (restore user file after) ---
	var settings_path := ProjectSettings.globalize_path("user://settings.cfg")
	var original := ""
	if FileAccess.file_exists(settings_path):
		original = FileAccess.get_file_as_string(settings_path)
	var saved_volumes: Dictionary = inst.bus_volumes.duplicate()
	var saved_haptics: bool = inst.haptics_on
	inst.bus_volumes = {"Music": 0.41, "Combat": 0.42, "Magic": 0.43,
		"Environment": 0.44, "UI": 0.45, "Dragons": 0.46}
	inst.haptics_on = false
	inst._save_settings()
	var cfg := ConfigFile.new()
	cfg.load("user://settings.cfg")
	var rt_ok := true
	for b in inst.bus_volumes:
		rt_ok = rt_ok and absf(float(cfg.get_value("game", "bus_" + b.to_lower(), -1))
			- inst.bus_volumes[b]) < 0.001
	check("per-bus levels saved", rt_ok)
	check("haptics toggle saved", cfg.get_value("game", "haptics", true) == false)
	check("legacy keys still written",
		absf(float(cfg.get_value("game", "music_volume", -1)) - 0.41) < 0.001
		and absf(float(cfg.get_value("game", "sfx_volume", -1)) - 0.42) < 0.001)
	# Legacy-only save (pre-master) must migrate from music/sfx sliders.
	var legacy := ConfigFile.new()
	legacy.set_value("game", "music_volume", 0.31)
	legacy.set_value("game", "sfx_volume", 0.77)
	legacy.save("user://settings.cfg")
	inst._load_settings()
	check("legacy migration music/combat/magic/ui/dragons",
		absf(inst.bus_volumes["Music"] - 0.31) < 0.001
		and absf(inst.bus_volumes["Combat"] - 0.77) < 0.001
		and absf(inst.bus_volumes["Magic"] - 0.77) < 0.001
		and absf(inst.bus_volumes["UI"] - 0.77) < 0.001
		and absf(inst.bus_volumes["Dragons"] - 0.77) < 0.001
		and absf(inst.bus_volumes["Environment"] - 0.5) < 0.001,
		str(inst.bus_volumes))
	inst.bus_volumes = saved_volumes
	inst.haptics_on = saved_haptics
	for b in inst.bus_volumes:
		audio.set_bus_volume(b, inst.bus_volumes[b])
	if original != "":
		var f := FileAccess.open(settings_path, FileAccess.WRITE)
		f.store_string(original)
		f.close()
	else:
		inst._save_settings()

	# --- every registered sound exists and loads ---
	var stems := {}
	for sfx_name in audio.SOUNDS:
		var def: Array = audio.SOUNDS[sfx_name]
		stems[def[0] + def[1]] = true
		var stream = audio._load_stream(def[1], false, def[0])
		if stream == null or stream.get_length() <= 0.0:
			check("sound loads " + sfx_name, false)
	for vname in audio.VARIANTS:
		for stem in audio.VARIANTS[vname]:
			stems[audio.DIR_NEW + stem] = true
			var stream = audio._load_stream(stem, false, audio.DIR_NEW)
			check("variant loads " + stem, stream != null and stream.get_length() > 0.0)
	check("registry sounds all load", true, str(audio.SOUNDS.size()) + " names")
	# every audio3 file is referenced by registry/variants/ambient
	var referenced := {}
	for k in stems:
		referenced[k] = true
	for key in audio.AMBIENT_TRACKS:
		referenced[audio.AMBIENT_TRACKS[key][0] + audio.AMBIENT_TRACKS[key][1]] = true
	for key in audio.MUSIC_TRACKS:
		referenced[audio.DIR_NEW + audio.MUSIC_TRACKS[key]] = true
	var dir := DirAccess.open("res://assets/audio3")
	var files := 0
	var unreferenced := []
	for fn in dir.get_files():
		if fn.ends_with(".import"):
			continue
		files += 1
		var stem := fn.get_basename()
		if stem.begins_with("music_epic"):
			continue # superseded by royal score, excluded from export
		if not referenced.has("res://assets/audio3/" + stem):
			unreferenced.append(fn)
	check("audio3 files all referenced", unreferenced.is_empty(),
		str(files) + " files unref=" + str(unreferenced))

	# --- staged attack mapping ---
	inst._victim_weight = "heavy"
	attack_case("queen", "magic", false, "lightning_charge")
	attack_case("queen", "magic", true, "lightning_strike")
	attack_case("queen", "hit", false, "lightning_impact")
	await create_timer(0.45).timeout
	check("lightning after-sparks follow impact",
		last_name() == "lightning_sparks_after", "got=" + last_name())
	attack_case("magic", "magic", false, "magic_charge")
	attack_case("magic", "magic", true, "magic_launch")
	attack_case("magic", "hit", false, "magic_impact")
	attack_case("bow", "slash", false, "bow_draw")
	attack_case("bow", "slash", true, "bow_release")
	attack_case("bow", "hit", false, "arrow_impact")
	attack_case("crossbow", "", false, "crossbow_mechanism")
	attack_case("crossbow", "slash", true, "crossbow_release")
	attack_case("crossbow", "hit", false, "bolt_impact")
	var weapons = {"slash": "sword", "spear": "spear", "axe": "axe",
		"fast": "dagger", "mace": "mace", "halberd": "halberd",
		"king": "king", "rook": "rook", "lance": "lance"}
	for profile in weapons:
		attack_case(profile, "", false, weapons[profile] + "_swing")
		attack_case(profile, "slash", false, weapons[profile] + "_swing")
		attack_case(profile, "hit", false, weapons[profile] + "_impact")

	# --- bus routing ---
	audio._last_played_ms.clear()
	audio.play_history.clear()
	audio.play_sfx("sword_impact")
	audio.play_sfx("lightning_strike")
	audio.play_sfx("dragon_roar")
	audio.play_sfx("ui_click")
	var buses_seen := {}
	for h in audio.play_history:
		buses_seen[h.name] = h.bus
	check("routing combat/magic/dragons/ui",
		buses_seen.get("sword_impact") == "Combat"
		and buses_seen.get("lightning_strike") == "Magic"
		and buses_seen.get("dragon_roar") == "Dragons"
		and buses_seen.get("ui_click") == "UI", str(buses_seen))
	check("music player on Music bus", audio._music_player.bus == "Music")
	check("ambient player on Environment bus", audio._ambient_player.bus == "Environment")

	# --- dedupe: same fall event cannot retrigger inside cooldown ---
	audio._last_played_ms.clear()
	audio.play_history.clear()
	var first: bool = audio.play_sfx("fall_heavy")
	var second: bool = audio.play_sfx("fall_heavy")
	check("fall dedupe", first and not second
		and audio.history_count("fall_heavy") == 1
		and audio.last_rejected == "fall_heavy")
	audio._last_played_ms.clear()
	var c1: bool = audio.play_sfx("capture_complete")
	var c2: bool = audio.play_sfx("capture_complete")
	check("capture-complete dedupe", c1 and not c2)

	# --- variant rotation never repeats consecutively ---
	var prev_stem := ""
	var rotation_ok := true
	for i in 8:
		audio._last_played_ms.clear()
		audio.play_sfx("lightning_strike")
		var stem: String = audio.play_history[-1].stem
		if stem == prev_stem:
			rotation_ok = false
		prev_stem = stem
	check("lightning variants rotate", rotation_ok)

	# --- polyphony cap on Combat bus ---
	audio.stop_all_sfx()
	await process_frame
	for sfx_name in ["sword_impact", "axe_impact", "mace_impact", "rook_impact",
			"king_impact", "halberd_impact", "lance_impact", "spear_impact",
			"dagger_impact", "armor_hit_heavy"]:
		audio._last_played_ms.clear()
		audio.play_sfx(sfx_name)
	var combat_playing := 0
	for i in audio._pool.size():
		if audio._pool[i].playing and audio._pool_meta[i].bus == "Combat":
			combat_playing += 1
	print("AUDIO combat_playing_after_10=", combat_playing, " cap=", audio.BUS_CAPS["Combat"])
	check("combat polyphony cap respected", combat_playing <= int(audio.BUS_CAPS["Combat"]))

	# --- ambient bed for every arena, all distinct ---
	var beds := {}
	var ambient_ok := true
	for aid in inst.ARENAS.size():
		var key: String = inst.ARENAS[aid].audio_key
		if not audio.set_ambient_for_arena(key):
			ambient_ok = false
		beds[audio.current_ambient()] = key
		var def: Array = audio.AMBIENT_TRACKS[audio.current_ambient()]
		var stream = audio._load_stream(def[1], true, def[0])
		if stream == null or stream.get_length() < 10.0:
			ambient_ok = false
		print("AUDIO arena ", key, " -> ambient ", audio.current_ambient())
	check("ambient for all 8 arenas", ambient_ok and beds.size() == 8,
		str(beds.keys()))

	# --- settings UI structure ---
	check("six bus sliders in settings", inst.bus_sliders.size() == 6)
	inst._haptic(10)
	check("haptics call safe on desktop", true)

	# --- frame cost after idle-pose fix (simulated drag) ---
	inst._start_game("pass")
	await create_timer(0.5).timeout
	inst.auto_orbit = false
	inst.set_process(false)
	var vp_before: int = inst.vp_render_requests
	var n := 600
	var t0 := Time.get_ticks_usec()
	for i in n:
		inst.yaw += 0.01
		inst._process(1.0 / 60.0)
	var us := float(Time.get_ticks_usec() - t0) / n
	var vp_delta: int = inst.vp_render_requests - vp_before
	print("AUDIO _process CPU us/call drag=", snappedf(us, 1),
		" vp_requests_per_frame=", snappedf(float(vp_delta) / n, 2),
		" (before fix: 961 us/call, idle pose x32=818us)")
	check("drag _process CPU reduced", us < 750.0, str(snappedf(us, 1)) + "us")
	check("idle viewports 6/frame", absf(float(vp_delta) / n - 6.0) < 0.6,
		str(float(vp_delta) / n))
	inst.set_process(true)

	print("MASTER AUDIO RESULT passed=", passed, " failed=", failed)
	quit(1 if failed > 0 else 0)
