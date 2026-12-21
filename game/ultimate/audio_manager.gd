class_name UltimateAudioManager
extends Node
## UltimateAudioManager — music / SFX / ambient for Fantasy Battle Chess.
##
## Master update: six AudioServer buses (Music/Combat/Magic/Environment/
## UI/Dragons -> Master) with independent saved levels, headroom on Master
## (-3 dB + limiter) so stacked effects cannot hard-clip, per-sound
## cooldowns (no repeated fall/hit spam), per-bus polyphony caps with
## priority stealing, and staged weapon/magic/dragon sounds from
## res://assets/audio3/ (original procedural synthesis, see
## tools-master/audio/AUDIO-LICENSES-AR.md). Legacy names from the
## Ultimate phase keep working and route to the new staged sounds;
## res://assets/audio2/ files stay on disk and several are still used
## (music, 5 ambient beds, UI, move/check/promote/fanfares).
##
## Volumes are linear 0.0..1.0 per bus. Streams load lazily and cache.

const DIR_OLD := "res://assets/audio2/"
const DIR_NEW := "res://assets/audio3/"
const SFX_POOL_SIZE := 24
const MASTER_HEADROOM_DB := -3.0

const BUS_NAMES: Array[String] = ["Music", "Combat", "Magic",
	"Environment", "UI", "Dragons"]
const BUS_DEFAULTS := {"Music": 0.55, "Combat": 0.9, "Magic": 0.9,
	"Environment": 0.5, "UI": 0.8, "Dragons": 0.85}
## Max simultaneous one-shots per bus before priority stealing kicks in.
const BUS_CAPS := {"Combat": 7, "Magic": 5, "UI": 4, "Dragons": 4}

## Sound registry: name -> [dir, file stem, bus, priority, cooldown_ms,
## pitch_var_cap]. Priority: higher survives stealing. Cooldown blocks
## the same event retriggering (e.g. a fall sound every frame).
const SOUNDS := {
	"select": [DIR_OLD, "select", "UI", 2, 60, 0.0],
	"ui_click": [DIR_OLD, "ui_click", "UI", 2, 40, 0.0],
	"check": [DIR_OLD, "check", "UI", 6, 300, 0.0],
	"promote": [DIR_OLD, "promote", "UI", 6, 400, 0.0],
	"victory_fanfare": [DIR_OLD, "victory_fanfare", "UI", 8, 800, 0.0],
	"defeat": [DIR_OLD, "defeat", "UI", 8, 800, 0.0],
	"castle": [DIR_OLD, "castle", "Combat", 4, 400, 0.02],
	"move_step": [DIR_OLD, "move_step", "Combat", 2, 90, 0.06],
	"sword_draw": [DIR_OLD, "sword_draw", "Combat", 3, 200, 0.04],
	"hit": [DIR_OLD, "hit", "Combat", 5, 70, 0.05],
	"sword_clash": [DIR_NEW, "sword_impact", "Combat", 5, 70, 0.05],
	"slash_hit": [DIR_NEW, "sword_swing", "Combat", 4, 60, 0.06],
	"spear_thrust": [DIR_NEW, "spear_swing", "Combat", 4, 60, 0.06],
	"axe_heavy": [DIR_NEW, "axe_impact", "Combat", 5, 80, 0.05],
	"dagger_fast": [DIR_NEW, "dagger_swing", "Combat", 4, 50, 0.06],
	"bow_shoot": [DIR_NEW, "bow_release", "Combat", 5, 120, 0.04],
	"arrow_fly_hit": [DIR_NEW, "arrow_impact", "Combat", 6, 120, 0.04],
	"crossbow_shoot": [DIR_NEW, "crossbow_release", "Combat", 5, 150, 0.04],
	"magic_cast": [DIR_NEW, "magic_charge", "Magic", 5, 200, 0.03],
	"magic_projectile": [DIR_NEW, "magic_travel", "Magic", 5, 150, 0.03],
	"lightning": [DIR_NEW, "lightning_strike_1", "Magic", 7, 250, 0.03],
	"death_fall": [DIR_NEW, "fall_medium", "Combat", 7, 500, 0.04],
	"capture": [DIR_NEW, "capture_complete", "Combat", 6, 500, 0.02],
	"dragon_roar": [DIR_NEW, "dragon_roar_1", "Dragons", 6, 1500, 0.05],
	"dragon_wing": [DIR_NEW, "dragon_wing_flap", "Dragons", 3, 900, 0.05],
	"dragon_breath_fire": [DIR_NEW, "dragon_fire_breath", "Dragons", 6, 800, 0.04],
	"dragon_breath_ice": [DIR_NEW, "dragon_ice_breath", "Dragons", 6, 800, 0.04],
	"lightning_charge": [DIR_NEW, "lightning_charge", "Magic", 5, 300, 0.03],
	"lightning_strike": [DIR_NEW, "lightning_strike_1", "Magic", 7, 250, 0.03],
	"lightning_travel": [DIR_NEW, "lightning_travel", "Magic", 5, 200, 0.04],
	"lightning_impact": [DIR_NEW, "lightning_impact", "Magic", 7, 250, 0.03],
	"lightning_sparks_after": [DIR_NEW, "lightning_sparks_after", "Magic", 4, 300, 0.05],
	"magic_charge": [DIR_NEW, "magic_charge", "Magic", 5, 200, 0.03],
	"magic_launch": [DIR_NEW, "magic_launch", "Magic", 6, 200, 0.03],
	"magic_travel": [DIR_NEW, "magic_travel", "Magic", 5, 150, 0.03],
	"magic_impact": [DIR_NEW, "magic_impact", "Magic", 7, 250, 0.03],
	"bow_draw": [DIR_NEW, "bow_draw", "Combat", 4, 200, 0.04],
	"bow_release": [DIR_NEW, "bow_release", "Combat", 5, 120, 0.04],
	"arrow_fly": [DIR_NEW, "arrow_fly", "Combat", 4, 150, 0.05],
	"arrow_impact": [DIR_NEW, "arrow_impact", "Combat", 6, 120, 0.04],
	"crossbow_mechanism": [DIR_NEW, "crossbow_mechanism", "Combat", 4, 250, 0.03],
	"crossbow_release": [DIR_NEW, "crossbow_release", "Combat", 5, 150, 0.04],
	"bolt_fly": [DIR_NEW, "bolt_fly", "Combat", 4, 150, 0.05],
	"bolt_impact": [DIR_NEW, "bolt_impact", "Combat", 6, 120, 0.04],
	"sword_swing": [DIR_NEW, "sword_swing", "Combat", 4, 60, 0.06],
	"sword_impact": [DIR_NEW, "sword_impact", "Combat", 6, 70, 0.05],
	"axe_swing": [DIR_NEW, "axe_swing", "Combat", 4, 70, 0.05],
	"axe_impact": [DIR_NEW, "axe_impact", "Combat", 6, 80, 0.05],
	"spear_swing": [DIR_NEW, "spear_swing", "Combat", 4, 60, 0.06],
	"spear_impact": [DIR_NEW, "spear_impact", "Combat", 6, 70, 0.05],
	"dagger_swing": [DIR_NEW, "dagger_swing", "Combat", 4, 50, 0.07],
	"dagger_impact": [DIR_NEW, "dagger_impact", "Combat", 6, 60, 0.06],
	"mace_swing": [DIR_NEW, "mace_swing", "Combat", 4, 70, 0.05],
	"mace_impact": [DIR_NEW, "mace_impact", "Combat", 6, 80, 0.05],
	"halberd_swing": [DIR_NEW, "halberd_swing", "Combat", 4, 70, 0.05],
	"halberd_impact": [DIR_NEW, "halberd_impact", "Combat", 6, 80, 0.05],
	"king_swing": [DIR_NEW, "king_swing", "Combat", 5, 90, 0.04],
	"king_impact": [DIR_NEW, "king_impact", "Combat", 7, 100, 0.04],
	"rook_swing": [DIR_NEW, "rook_swing", "Combat", 5, 100, 0.03],
	"rook_impact": [DIR_NEW, "rook_impact", "Combat", 7, 120, 0.03],
	"lance_swing": [DIR_NEW, "lance_swing", "Combat", 4, 70, 0.05],
	"lance_impact": [DIR_NEW, "lance_impact", "Combat", 6, 80, 0.05],
	"armor_hit_heavy": [DIR_NEW, "armor_hit_heavy", "Combat", 6, 80, 0.05],
	"armor_hit_light": [DIR_NEW, "armor_hit_light", "Combat", 5, 70, 0.06],
	"fall_heavy": [DIR_NEW, "fall_heavy", "Combat", 8, 500, 0.03],
	"fall_medium": [DIR_NEW, "fall_medium", "Combat", 8, 500, 0.04],
	"fall_light": [DIR_NEW, "fall_light", "Combat", 7, 500, 0.05],
	"capture_complete": [DIR_NEW, "capture_complete", "Combat", 6, 500, 0.02],
	"dragon_wing_flap": [DIR_NEW, "dragon_wing_flap", "Dragons", 3, 900, 0.05],
	"dragon_flyby": [DIR_NEW, "dragon_flyby", "Dragons", 4, 2000, 0.04],
	"dragon_fire_breath": [DIR_NEW, "dragon_fire_breath", "Dragons", 6, 800, 0.04],
	"dragon_ice_breath": [DIR_NEW, "dragon_ice_breath", "Dragons", 6, 800, 0.04],
	"dragon_land": [DIR_NEW, "dragon_land", "Dragons", 6, 800, 0.04],
	"dragon_takeoff": [DIR_NEW, "dragon_takeoff", "Dragons", 6, 800, 0.04],
	# Epic cinematic SFX (original procedural synthesis, tools-epic/)
	"explosion_big": [DIR_NEW, "explosion_big", "Combat", 9, 300, 0.03],
	"bomb_launch": [DIR_NEW, "bomb_launch", "Combat", 7, 300, 0.03],
	"bomb_whistle": [DIR_NEW, "bomb_whistle", "Combat", 6, 300, 0.02],
	"thunder_crack": [DIR_NEW, "thunder_crack", "Magic", 9, 300, 0.02],
	"cloud_rumble": [DIR_NEW, "cloud_rumble", "Magic", 5, 400, 0.03],
	"spear_throw": [DIR_NEW, "spear_throw", "Combat", 6, 150, 0.04],
	"king_heavy_swing": [DIR_NEW, "king_heavy_swing", "Combat", 7, 150, 0.03],
	"ground_crack": [DIR_NEW, "ground_crack", "Environment", 6, 250, 0.04],
	"castle_collapse": [DIR_NEW, "castle_collapse", "Environment", 9, 800, 0.0],
	"holy_cast": [DIR_NEW, "holy_cast", "Magic", 6, 250, 0.02],
	"shadow_cast": [DIR_NEW, "shadow_cast", "Magic", 6, 250, 0.02],
	"storm_charge": [DIR_NEW, "storm_charge", "Magic", 6, 300, 0.02],
}

## Rotating file variants (never the same twice in a row).
const VARIANTS := {
	"lightning": ["lightning_strike_1", "lightning_strike_2", "lightning_strike_3"],
	"lightning_strike": ["lightning_strike_1", "lightning_strike_2", "lightning_strike_3"],
	"dragon_roar": ["dragon_roar_1", "dragon_roar_2", "dragon_roar_3"],
}

## Royal original score (v3.6.0, locally composed/synthesized: flute/ney
## lead, epic drums, strings, brass, light choir). Epic tracks stay on
## disk, excluded from export, unused.
const MUSIC_TRACKS := {
	"match": "music_royal_match",
	"menu": "music_royal_menu",
	"intro": "music_royal_intro",
}

## Ambient beds: key -> [dir, stem]. All loop; level sits under gameplay.
const AMBIENT_TRACKS := {
	"castle": [DIR_NEW, "ambient_castle"],
	"magic_hall": [DIR_NEW, "ambient_magic_hall"],
	"burning_siege": [DIR_NEW, "ambient_burning_siege"],
	"kingdom": [DIR_OLD, "ambient_kingdom"],
	"frozen": [DIR_OLD, "ambient_frozen"],
	"volcano": [DIR_OLD, "ambient_volcano"],
	"forest": [DIR_OLD, "ambient_forest"],
	"sky": [DIR_OLD, "ambient_sky"],
}

## Arena id (arena select) -> ambient key: every arena has its own bed now.
const ARENA_AMBIENT := {
	"castle": "castle",
	"magic_hall": "magic_hall",
	"burning_siege": "burning_siege",
	"dragon_kingdom": "kingdom",
	"frozen_citadel": "frozen",
	"infernal_fortress": "volcano",
	"enchanted_forest": "forest",
	"sky_kingdom": "sky",
}

var _sfx_enabled := true
var _music_enabled := true
var _bus_volumes: Dictionary = BUS_DEFAULTS.duplicate()

var _cache: Dictionary = {}
var _pool: Array[AudioStreamPlayer] = []
var _pool_meta: Array = []
var _last_played_ms: Dictionary = {}
var _variant_cursor: Dictionary = {}
var _music_player: AudioStreamPlayer
var _ambient_player: AudioStreamPlayer
var _current_music := ""
var _current_ambient := ""
var _fade_tween: Tween
## Diagnostic/test log of successful plays: {name, stem, bus, ms}.
var play_history: Array = []
var last_rejected := ""


func _ready() -> void:
	_ensure_buses()
	for i in SFX_POOL_SIZE:
		var p := AudioStreamPlayer.new()
		p.bus = "Combat"
		add_child(p)
		_pool.append(p)
		_pool_meta.append({"name": "", "bus": "", "priority": -1, "start_ms": 0})
	_music_player = AudioStreamPlayer.new()
	_music_player.bus = "Music"
	add_child(_music_player)
	_ambient_player = AudioStreamPlayer.new()
	_ambient_player.bus = "Environment"
	add_child(_ambient_player)


## Create the six buses (idempotent) + Master headroom and limiter.
## Programmatic layout: no .tres to drift, identical on every platform.
func _ensure_buses() -> void:
	for bus_name in BUS_NAMES:
		if AudioServer.get_bus_index(bus_name) < 0:
			AudioServer.add_bus()
			var idx := AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, bus_name)
			AudioServer.set_bus_send(idx, "Master")
		_apply_bus_volume(bus_name)
	AudioServer.set_bus_volume_db(0, MASTER_HEADROOM_DB)
	var has_limiter := false
	for i in AudioServer.get_bus_effect_count(0):
		if AudioServer.get_bus_effect(0, i) is AudioEffectLimiter:
			has_limiter = true
	if not has_limiter:
		var limiter := AudioEffectLimiter.new()
		limiter.ceiling_db = -1.0
		limiter.threshold_db = -6.0
		limiter.soft_clip_db = 2.0
		AudioServer.add_bus_effect(0, limiter)


func _apply_bus_volume(bus_name: String) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx >= 0:
		var v: float = _bus_volumes.get(bus_name, 0.8)
		AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(v, 0.0001)))
		AudioServer.set_bus_mute(idx, v <= 0.001)


# ------------------------------------------------------------------ loading
func _load_stream(stem: String, loop: bool, dir := DIR_OLD) -> AudioStream:
	if stem.begins_with("music_epic") or stem.begins_with("music_royal"):
		dir = DIR_NEW
	var key := dir + stem
	if _cache.has(key):
		return _cache[key]
	var ext := ".ogg" if stem.begins_with("music_") or stem.begins_with("ambient_") else ".wav"
	var path := dir + stem + ext
	if not ResourceLoader.exists(path):
		push_warning("UltimateAudioManager: missing audio file " + path)
		return null
	var stream: AudioStream = load(path)
	if loop and stream is AudioStreamWAV:
		stream = (stream as AudioStreamWAV).duplicate()
		(stream as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD
		(stream as AudioStreamWAV).loop_begin = 0
		(stream as AudioStreamWAV).loop_end = 0
	elif loop and stream is AudioStreamOggVorbis:
		stream = (stream as AudioStreamOggVorbis).duplicate()
		(stream as AudioStreamOggVorbis).loop = true
	_cache[key] = stream
	return stream


func preload_all() -> void:
	for stem in MUSIC_TRACKS.values():
		_load_stream(stem, true)
	for key in AMBIENT_TRACKS:
		_load_stream(AMBIENT_TRACKS[key][1], true, AMBIENT_TRACKS[key][0])
	for sfx_name in SOUNDS:
		_load_stream(SOUNDS[sfx_name][1], false, SOUNDS[sfx_name][0])


# ---------------------------------------------------------------------- SFX
## Play a one-shot through the pool on its registry bus. Returns false if
## disabled, unknown, inside its cooldown, or rejected by the bus cap.
func play_sfx(sfx_name: String, pitch_variation := 0.0, volume_scale := 1.0) -> bool:
	if not _sfx_enabled:
		return false
	if not SOUNDS.has(sfx_name):
		push_warning("UltimateAudioManager: unknown sfx '" + sfx_name + "'")
		return false
	var def: Array = SOUNDS[sfx_name]
	var now := Time.get_ticks_msec()
	var cooldown := int(def[4])
	if cooldown > 0 and now - int(_last_played_ms.get(sfx_name, -100000)) < cooldown:
		last_rejected = sfx_name
		return false
	var stem: String = def[1]
	if VARIANTS.has(sfx_name):
		var opts: Array = VARIANTS[sfx_name]
		var cur := int(_variant_cursor.get(sfx_name, -1))
		var nxt := randi() % opts.size()
		if opts.size() > 1 and nxt == cur:
			nxt = (nxt + 1) % opts.size()
		_variant_cursor[sfx_name] = nxt
		stem = opts[nxt]
	var stream := _load_stream(stem, false, def[0])
	if stream == null:
		return false
	var bus_name: String = def[2]
	var priority := int(def[3])
	var player := _acquire_player(bus_name, priority)
	if player == null:
		last_rejected = sfx_name
		return false
	var idx := _pool.find(player)
	_pool_meta[idx] = {"name": sfx_name, "bus": bus_name,
		"priority": priority, "start_ms": now}
	player.bus = bus_name
	player.stream = stream
	player.volume_db = linear_to_db(maxf(volume_scale, 0.0001))
	var pv := minf(pitch_variation, float(def[5]))
	player.pitch_scale = 1.0 + randf_range(-pv, pv) if pv > 0.0 else 1.0
	player.play()
	_last_played_ms[sfx_name] = now
	play_history.append({"name": sfx_name, "stem": stem, "bus": bus_name, "ms": now})
	if play_history.size() > 400:
		play_history.pop_front()
	return true


## Free player, else steal oldest lowest-priority in the same bus when the
## bus cap is hit (or globally when the pool is exhausted). Null = reject.
func _acquire_player(bus_name: String, priority: int) -> AudioStreamPlayer:
	var bus_playing := 0
	for i in _pool.size():
		if _pool[i].playing and _pool_meta[i].bus == bus_name:
			bus_playing += 1
	var cap := int(BUS_CAPS.get(bus_name, SFX_POOL_SIZE))
	if bus_playing >= cap:
		var victim := -1
		for i in _pool.size():
			if _pool[i].playing and _pool_meta[i].bus == bus_name:
				if victim < 0 or _pool_meta[i].priority < _pool_meta[victim].priority \
						or (_pool_meta[i].priority == _pool_meta[victim].priority
						and _pool_meta[i].start_ms < _pool_meta[victim].start_ms):
					victim = i
		if victim >= 0 and priority >= int(_pool_meta[victim].priority):
			_pool[victim].stop()
			return _pool[victim]
		return null
	for i in _pool.size():
		if not _pool[i].playing:
			return _pool[i]
	var victim2 := 0
	for i in _pool.size():
		if _pool_meta[i].priority < _pool_meta[victim2].priority:
			victim2 = i
	if priority >= int(_pool_meta[victim2].priority):
		_pool[victim2].stop()
		return _pool[victim2]
	return null


func history_count(sfx_name: String) -> int:
	var n := 0
	for h in play_history:
		if h.name == sfx_name:
			n += 1
	return n


func stop_all_sfx() -> void:
	for p in _pool:
		p.stop()


# -------------------------------------------------------------------- music
func play_music(track: String, fade_seconds := 1.2) -> bool:
	if not MUSIC_TRACKS.has(track):
		push_warning("UltimateAudioManager: unknown music track '" + track + "'")
		return false
	_current_music = track
	if not _music_enabled:
		return true
	var stream := _load_stream(MUSIC_TRACKS[track], true)
	if stream == null:
		return false
	if _music_player.playing and _music_player.stream == stream:
		return true
	_crossfade_to(_music_player, stream, 0.0, fade_seconds)
	return true


func stop_music(fade_seconds := 0.8) -> void:
	_current_music = ""
	_fade_out(_music_player, fade_seconds)


func current_music() -> String:
	return _current_music


# ------------------------------------------------------------------ ambient
## Ambient follows the music enable flag (background sound) but has its
## own Environment bus level.
func set_ambient(key: String, fade_seconds := 1.5) -> bool:
	if key == "":
		_current_ambient = ""
		_fade_out(_ambient_player, fade_seconds)
		return true
	if not AMBIENT_TRACKS.has(key):
		push_warning("UltimateAudioManager: unknown ambient '" + key + "'")
		return false
	_current_ambient = key
	if not _music_enabled:
		return true
	var def: Array = AMBIENT_TRACKS[key]
	var stream := _load_stream(def[1], true, def[0])
	if stream == null:
		return false
	if _ambient_player.playing and _ambient_player.stream == stream:
		return true
	_crossfade_to(_ambient_player, stream, 0.0, fade_seconds)
	return true


func set_ambient_for_arena(arena_id: String) -> bool:
	if ARENA_AMBIENT.has(arena_id):
		return set_ambient(ARENA_AMBIENT[arena_id])
	push_warning("UltimateAudioManager: no ambient mapped for arena '" + arena_id + "'")
	return false


func current_ambient() -> String:
	return _current_ambient


# ------------------------------------------------------------------ settings
func sync_from_settings(sound_on: bool, music_on: bool) -> void:
	set_sfx_enabled(sound_on)
	set_music_enabled(music_on)


func set_sfx_enabled(enabled: bool) -> void:
	_sfx_enabled = enabled
	if not enabled:
		stop_all_sfx()


func set_music_enabled(enabled: bool) -> void:
	_music_enabled = enabled
	if not enabled:
		_fade_out(_music_player, 0.4)
		_fade_out(_ambient_player, 0.4)
	else:
		if _current_music != "":
			play_music(_current_music, 0.6)
		if _current_ambient != "":
			set_ambient(_current_ambient, 0.6)


func is_sfx_enabled() -> bool:
	return _sfx_enabled


func is_music_enabled() -> bool:
	return _music_enabled


## Per-bus linear volume 0..1, applied to AudioServer immediately.
func set_bus_volume(bus_name: String, v: float) -> void:
	if not BUS_NAMES.has(bus_name):
		return
	_bus_volumes[bus_name] = clampf(v, 0.0, 1.0)
	_apply_bus_volume(bus_name)


func get_bus_volume(bus_name: String) -> float:
	return float(_bus_volumes.get(bus_name, 0.0))


func bus_volumes() -> Dictionary:
	return _bus_volumes.duplicate()


## Legacy volume API (Ultimate settings): music -> Music bus,
## sfx -> all effect buses, ambient -> Environment bus.
func set_sfx_volume(v: float) -> void:
	for b in ["Combat", "Magic", "UI", "Dragons"]:
		set_bus_volume(b, v)


func set_music_volume(v: float) -> void:
	set_bus_volume("Music", v)


func set_ambient_volume(v: float) -> void:
	set_bus_volume("Environment", v)


func get_sfx_volume() -> float:
	return get_bus_volume("Combat")


func get_music_volume() -> float:
	return get_bus_volume("Music")


func get_ambient_volume() -> float:
	return get_bus_volume("Environment")


# --------------------------------------------------------------------- fades
func _crossfade_to(player: AudioStreamPlayer, stream: AudioStream,
		target_db: float, fade_seconds: float) -> void:
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	if not player.playing or fade_seconds <= 0.0:
		player.stream = stream
		player.volume_db = target_db
		player.play()
		return
	_fade_tween = create_tween()
	_fade_tween.tween_property(player, "volume_db", -60.0, fade_seconds * 0.5)
	_fade_tween.tween_callback(func() -> void:
		player.stream = stream
		player.play())
	_fade_tween.tween_property(player, "volume_db", target_db, fade_seconds * 0.5)


func _fade_out(player: AudioStreamPlayer, fade_seconds: float) -> void:
	if player == null or not player.playing:
		return
	if fade_seconds <= 0.0:
		player.stop()
		return
	var tw := create_tween()
	tw.tween_property(player, "volume_db", -60.0, fade_seconds)
	tw.tween_callback(player.stop)
