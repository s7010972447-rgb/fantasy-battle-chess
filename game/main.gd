extends Node3D
## Fantasy Battle Chess — full game: menus (AR/EN), 3 arenas, FIDE chess,
## AI, Pass & Play, clocks, cinematic captures, sound, quality settings.

const ChessEngine = preload("res://chess_engine.gd")
const BB = preload("res://ultimate/board_builder.gd") # professional board + indicators
const AP = preload("res://ultimate/anim_profiles.gd") # safe-angle poses + attack sequences
const ArenaLib = preload("res://ultimate/arenas.gd") # 5 new living arenas + dragons
const AudioLib = preload("res://ultimate/audio_manager.gd") # UltimateAudioManager
const SQ = 2.0 # reference spec: square 2.0m, board 16x16m

var engine
var piece_nodes := {} # square -> Node3D
var selected := -1
var legal_cache: Array = []
var highlights: Array = []
var busy := false
var game_active := false
var mode := "ai" # ai | pass
var human_color := 1
var difficulty := 2
var arena_id := 0
var language := "ar"
var quality := 1 # effective level 0 low 1 medium 2 high (preset for the fx below)
var quality_auto := false # saved; when true, `quality` is picked from device
# capabilities by _auto_quality_level() (button cycles Low/Medium/High/Auto)
var settings_scroll: ScrollContainer
var settings_list: VBoxContainer
# Settings drag-scroll state (see _input): Godot's ScrollContainer has no
# drag-to-scroll (wheel/scrollbar only), so touch/mouse drags are turned
# into scroll_vertical here once they pass a small threshold.
var _set_drag_active := false
var _set_drag_scrolling := false
var _set_drag_start := Vector2.ZERO
var _set_drag_last := Vector2.ZERO
var _set_drag_index := -2 # touch index, -1 = mouse
var _set_drag_slider: HSlider # slider the press started on, if any
var _set_drag_slider_active := false # horizontal drag adjusting it
var intro_battle_stats := {} # intro battle counters (tests/evidence)
# Independent effects quality (Master update), each 0 low 1 medium 2 high,
# saved in settings.cfg. Pressing the quality preset re-syncs all three;
# each can then be changed on its own without touching the others.
var fx_particles := 1
var fx_shadows := 1
var fx_effects := 1
var sound_on := true
var music_on := true
var music_volume := 0.55
var sfx_volume := 0.9
# Per-bus levels (Music/Combat/Magic/Environment/UI/Dragons), saved in
# settings.cfg as bus_<name>; legacy music_volume/sfx_volume keys are
# still read (migration) and written (downgrade compatibility).
var bus_volumes := {"Music": 0.55, "Combat": 0.9, "Magic": 0.9,
	"Environment": 0.5, "UI": 0.8, "Dragons": 0.85}
var haptics_on := true
var bus_sliders := {} # bus name -> HSlider (settings panel)
var _clock_shown := "" # last clock text (avoid relayout every frame)
var _victim_weight := "medium" # weight class of current capture victim
var audio # UltimateAudioManager (ultimate/audio_manager.gd)
var arena_new_root: Node3D # scale-1 root for the 5 new arenas (world coords)
var board_info := {}
var arena_info := {}
var dragons: Array = []
var persistent_indicators: Array = [] # last_move + check (survive selection)
var last_move_from := -1
var last_move_to := -1
var check_square := -1
var arena_select_panel: PanelContainer
var arena_cards := {}
var tour_active := false
var tour_ui: HBoxContainer
var cam_buttons := {}
var cam_tween: Tween
var cam_target := Vector3(0, 0.7, 0) # movable look target: board centre normally,
# duel midpoint during a cinematic capture (root-cause fix: the old camera
# always looked at the board centre, so edge/corner duels left the frame)
var cam_look_y := 0.7: # tour/select raise the look target so board+dragon frame together
	set(value):
		cam_look_y = value
		cam_target.y = value
var _cinematic_active := false # capture owns the camera; drag/pinch/buttons yield
var _duel_base_target := Vector3(0, 0.7, 0) # framed target (projectile tracking base)
var cam_grid: GridContainer # collapsible free-camera cluster (HUD)
var cam_toggle: Button
var cam_expanded := false
var moves_toggle: Button
var moves_expanded := false
var projectile_in_flight := false
var last_projectile_kind := ""
var _dragon_roar_t := 16.0
var _dragon_wing_t := 7.0
var music_vol_slider: HSlider
var sfx_vol_slider: HSlider
# Epic upgrade: two main independent sliders (music / all-effects),
# intro seen flag, dynamic ground damage + checkmate/intro state.
var main_music_slider: HSlider
var main_sfx_slider: HSlider
var sfx_master := 0.9 # legacy main effects level (kept for save compat)
# Royal: four independent volume groups. Music->[Music],
# SFX->[Environment,UI], Combat->[Combat], MagicDragons->[Magic,Dragons].
# Moving one group never touches another group's buses (tested).
var group_volumes := {"Music": 0.55, "SFX": 0.65, "Combat": 0.9,
	"MagicDragons": 0.9}
var group_sliders := {}
var menu_bg: Control
var update_manager: Node
var update_panel: PanelContainer
var update_label: Label
var update_progress: ProgressBar
var update_now_btn: Button
var update_later_btn: Button
var intro_seen := false
var intro_active := false
var intro_root: CanvasLayer
var intro_skip_btn: Button
var _intro_tween: Tween
var intro_scene := -1 # current intro scene index (tests/evidence)
var _intro_preload_paths: Array = [] # threaded battle-frame preloads, released on finish
var ground_damage: Array = [] # live ground-damage decals (cosmetic)
var checkmate_active := false
var checkmate_skip_btn: Button
var _checkmate_skip := false
var epic_last := {} # last epic attack diagnostics (tests)
var clocks := {1: 600.0, -1: 600.0}
var clock_enabled := true
var san_list: Array = []
var showcase_active := false
var showcase_root: Node3D
var showcase_nodes: Array = []

var camera: Camera3D
var yaw = 0.0
var pitch = 0.72
var distance = 23.6
var dragging = false
var drag_moved = 0.0
# Real multi-touch: every finger tracked by its InputEventScreenTouch.index.
# Two fingers = pinch zoom by distance ratio; one finger = drag/tap.
var _touches := {} # index -> Vector2 position
var _pinch_active := false
var _pinch_pair := [-1, -1]
var _pinch_dist := 0.0
var _touch_drag_index := -1
var _tap_candidate := false
var auto_orbit = true
var time = 0.0
var arena_root: Node3D
var board_root: Node3D
var pieces_root: Node3D
var fx_root: Node3D
var env_ref: Environment
var sun_ref: DirectionalLight3D

var ui: CanvasLayer
var menu_panel: PanelContainer
var hud: Control
var status_label: Label
var clock_label: Label
var moves_label: RichTextLabel
var title_label: Label
var promo_panel: PanelContainer
var over_panel: PanelContainer
var over_label: Label
var pause_panel: PanelContainer
var settings_panel: PanelContainer
var pending_promo: Array = []
var players := {}

# 8 arenas: 3 legacy (built in _rebuild_arena as before, arena_root scale 2)
# + 5 new (ultimate/arenas.gd, world coords under arena_new_root scale 1).
# arena_id 0..7; old saves (0..2) keep meaning the same arena (back-compat).
const ARENAS = [
	{"key": "castle", "new_key": "", "tex": "arena_castle", "audio_key": "castle",
	 "name_ar": "ساحة القلعة الملكية", "name_en": "Castle Courtyard",
	 "desc_ar": "فناء قلعة ملكية بأعلام وطيور فوق الرقعة.", "desc_en": "Royal castle courtyard, flags and birds above the board.",
	 "sky_top": Color(0.015,0.04,0.13), "sky_hor": Color(0.16,0.24,0.42), "fog": Color(0.35,0.42,0.58), "sun": Color(1,0.93,0.82), "accent": Color(0.25,0.55,1.0), "ring": Color(0.25,0.55,1.0), "flame": Color(1,0.5,0.12)},
	{"key": "magic_hall", "new_key": "", "tex": "arena_magic", "audio_key": "magic_hall",
	 "name_ar": "قاعة السحر الغامضة", "name_en": "Mystical Magic Hall",
	 "desc_ar": "قاعة سحر بنفسجية وبلورات عائمة متوهجة.", "desc_en": "Violet magic hall with floating glowing crystals.",
	 "sky_top": Color(0.05,0.01,0.12), "sky_hor": Color(0.22,0.08,0.38), "fog": Color(0.30,0.16,0.45), "sun": Color(0.85,0.70,1.0), "accent": Color(0.65,0.25,1.0), "ring": Color(0.65,0.25,1.0), "flame": Color(0.55,0.25,1.0)},
	{"key": "burning_siege", "new_key": "", "tex": "arena_siege", "audio_key": "burning_siege",
	 "name_ar": "ساحة الحصار المحترقة", "name_en": "Burning Siege Battlefield",
	 "desc_ar": "ميدان حصار مشتعل وجمر يتطاير في الهواء.", "desc_en": "Burning siege battlefield with drifting embers.",
	 "sky_top": Color(0.10,0.02,0.01), "sky_hor": Color(0.42,0.14,0.05), "fog": Color(0.45,0.20,0.10), "sun": Color(1,0.72,0.48), "accent": Color(1.0,0.32,0.08), "ring": Color(1.0,0.32,0.08), "flame": Color(1,0.38,0.05)},
	{"key": "dragon_kingdom", "new_key": "dragon", "tex": "arena_dragon", "audio_key": "dragon_kingdom",
	 "name_ar": "مملكة التنين", "name_en": "Dragon Kingdom",
	 "desc_ar": "قلعة وأبراج وجبال وتنين عملاق يدور حول الأبراج وينفث النار.", "desc_en": "Castle, towers and mountains; a giant dragon circles and breathes fire.",
	 "sky_top": Color(0.08,0.10,0.24), "sky_hor": Color(0.85,0.48,0.29), "fog": Color(0.45,0.30,0.38), "sun": Color(1.0,0.72,0.45), "accent": Color(0.95,0.62,0.20), "ring": Color(0.95,0.62,0.20), "flame": Color(1,0.5,0.12)},
	{"key": "frozen_citadel", "new_key": "frozen", "tex": "arena_frozen", "audio_key": "frozen_citadel",
	 "name_ar": "القلعة المتجمدة", "name_en": "Frozen Citadel",
	 "desc_ar": "جليد وبلورات وثلج متحرك وضباب وتنين جليدي.", "desc_en": "Ice, crystals, falling snow, fog and a frost dragon.",
	 "sky_top": Color(0.05,0.14,0.25), "sky_hor": Color(0.66,0.81,0.88), "fog": Color(0.42,0.60,0.75), "sun": Color(0.85,0.93,1.0), "accent": Color(0.45,0.90,1.0), "ring": Color(0.45,0.90,1.0), "flame": Color(0.55,0.85,1.0)},
	{"key": "infernal_fortress", "new_key": "infernal", "tex": "arena_infernal", "audio_key": "infernal_fortress",
	 "name_ar": "حصن الجحيم", "name_en": "Infernal Fortress",
	 "desc_ar": "حصن بركاني وحمم متحركة وجمر ودخان وتنين أحمر ينفث النار.", "desc_en": "Volcanic fortress, flowing lava, embers and a red fire dragon.",
	 "sky_top": Color(0.07,0.02,0.04), "sky_hor": Color(0.72,0.29,0.12), "fog": Color(0.36,0.14,0.12), "sun": Color(1.0,0.50,0.24), "accent": Color(1.0,0.48,0.12), "ring": Color(1.0,0.48,0.12), "flame": Color(1,0.38,0.05)},
	{"key": "enchanted_forest", "new_key": "forest", "tex": "arena_forest", "audio_key": "enchanted_forest",
	 "name_ar": "الغابة المسحورة", "name_en": "Enchanted Forest",
	 "desc_ar": "أشجار عملاقة وأطلال وجسور وأضواء سحرية وتنين أخضر.", "desc_en": "Giant trees, ruins, bridges, magic lights and a green dragon.",
	 "sky_top": Color(0.05,0.18,0.16), "sky_hor": Color(0.66,0.78,0.54), "fog": Color(0.42,0.62,0.48), "sun": Color(1.0,0.92,0.66), "accent": Color(0.54,1.0,0.72), "ring": Color(0.54,1.0,0.72), "flame": Color(0.45,1.0,0.55)},
	{"key": "sky_kingdom", "new_key": "sky", "tex": "arena_sky", "audio_key": "sky_kingdom",
	 "name_ar": "مملكة السماء", "name_en": "Sky Kingdom",
	 "desc_ar": "قلاع عائمة وجزر وشلالات وغيوم متحركة وتنينان في السماء.", "desc_en": "Floating castles, islands, waterfalls, clouds and two sky dragons.",
	 "sky_top": Color(0.16,0.37,0.66), "sky_hor": Color(0.82,0.76,0.62), "fog": Color(0.55,0.68,0.85), "sun": Color(1.0,0.95,0.82), "accent": Color(0.95,0.78,0.35), "ring": Color(0.95,0.78,0.35), "flame": Color(1,0.85,0.4)},
]

const T = {
	"title": {"ar": "شطرنج المعركة الخيالية", "en": "FANTASY BATTLE CHESS"},
	"play_ai": {"ar": "العب ضد الذكاء الاصطناعي", "en": "Play vs AI"},
	"pass": {"ar": "لعب محلي — لاعبان", "en": "Pass & Play"},
	"faction": {"ar": "الفصيل: ", "en": "Faction: "},
	"light": {"ar": "مملكة النور", "en": "Kingdom of Light"},
	"shadow": {"ar": "فيلق الظل والحديد", "en": "Shadow / Iron Legion"},
	"arena": {"ar": "الساحة: ", "en": "Arena: "},
	"diff": {"ar": "الصعوبة: ", "en": "Difficulty: "},
	"settings": {"ar": "الإعدادات", "en": "Settings"},
	"lang": {"ar": "English", "en": "العربية"},
	"white_turn": {"ar": "دور مملكة النور", "en": "Kingdom of Light to move"},
	"black_turn": {"ar": "دور فيلق الظل", "en": "Shadow Legion to move"},
	"check": {"ar": " — كش!", "en": " — Check!"},
	"thinking": {"ar": "الذكاء الاصطناعي يفكر…", "en": "AI thinking…"},
	"resign": {"ar": "استسلام", "en": "Resign"},
	"draw": {"ar": "تعادل", "en": "Draw"},
	"pause": {"ar": "إيقاف", "en": "Pause"},
	"resume": {"ar": "استئناف", "en": "Resume"},
	"restart": {"ar": "مباراة جديدة", "en": "New Game"},
	"menu": {"ar": "القائمة الرئيسية", "en": "Main Menu"},
	"promote": {"ar": "اختر الترقية", "en": "Choose promotion"},
	"queen": {"ar": "وزير", "en": "Queen"}, "rook": {"ar": "قلعة", "en": "Rook"},
	"bishop": {"ar": "فيل", "en": "Bishop"}, "knight": {"ar": "حصان", "en": "Knight"},
	"quality": {"ar": "جودة الرسوميات: ", "en": "Graphics quality: "},
	"fx_particles": {"ar": "جودة الجسيمات: ", "en": "Particles quality: "},
	"fx_shadows": {"ar": "جودة الظلال: ", "en": "Shadows quality: "},
	"fx_effects": {"ar": "جودة المؤثرات: ", "en": "Effects quality: "},
	"sound": {"ar": "المؤثرات الصوتية: ", "en": "Sound FX: "},
	"music": {"ar": "الموسيقى: ", "en": "Music: "},
	"on": {"ar": "تشغيل", "en": "On"}, "off": {"ar": "إيقاف", "en": "Off"},
	"close": {"ar": "إغلاق", "en": "Close"},
	"mate": {"ar": "كش مات!", "en": "Checkmate!"},
	"stalemate": {"ar": "جمود — تعادل", "en": "Stalemate — Draw"},
	"drawn": {"ar": "تعادل", "en": "Draw"},
	"light_wins": {"ar": "انتصرت مملكة النور!", "en": "Kingdom of Light wins!"},
	"shadow_wins": {"ar": "انتصر فيلق الظل والحديد!", "en": "Shadow / Iron Legion wins!"},
	"timeout": {"ar": "انتهى الوقت", "en": "Time out"},
	"resigned": {"ar": "استسلام", "en": "Resignation"},
	"moves": {"ar": "النقلات", "en": "Moves"},
	"showcase": {"ar": "معرض الشخصيات", "en": "Character Showcase"},
	"back": {"ar": "عودة", "en": "Back"},
	"attack_demo": {"ar": "عرض الهجوم", "en": "Attack Demo"},
	"arena_select": {"ar": "اختيار الساحة", "en": "Choose Arena"},
	"arena_tour": {"ar": "استعراض الساحات والتنانين", "en": "Arena & Dragon Tour"},
	"choose": {"ar": "اختيار", "en": "Select"},
	"chosen": {"ar": "مختارة ✓", "en": "Selected ✓"},
	"arena_hint": {"ar": "اختر بطاقة لمعاينة الساحة حياً خلف الواجهة — التنين يدور حولها", "en": "Pick a card to preview the arena live behind this panel"},
	"music_vol": {"ar": "مستوى الموسيقى", "en": "Music volume"},
	"sfx_vol": {"ar": "مستوى المؤثرات", "en": "SFX volume"},
	"vol_combat": {"ar": "مستوى القتال", "en": "Combat volume"},
	"vol_magic": {"ar": "مستوى السحر", "en": "Magic volume"},
	"vol_environment": {"ar": "مستوى البيئة", "en": "Environment volume"},
	"vol_ui": {"ar": "مستوى الواجهة", "en": "UI volume"},
	"vol_dragons": {"ar": "مستوى التنانين", "en": "Dragons volume"},
	"haptics": {"ar": "الاهتزاز: ", "en": "Haptics: "},
	"cam_up": {"ar": "رفع ▲", "en": "Up ▲"}, "cam_down": {"ar": "خفض ▼", "en": "Down ▼"},
	"cam_reset": {"ar": "المنظور ⌂", "en": "Reset ⌂"},
	"camera": {"ar": "الكاميرا", "en": "Camera"},
	"dragon_roar_btn": {"ar": "زئير ونفث التنين", "en": "Dragon Roar & Breath"},
	"main_music_vol": {"ar": "🎵 مستوى الموسيقى", "en": "🎵 Music volume"},
	"main_sfx_vol": {"ar": "🔊 مستوى المؤثرات الصوتية", "en": "🔊 Sound effects volume"},
	"intro_replay": {"ar": "▶ إعادة المقدمة السينمائية", "en": "▶ Replay Cinematic Intro"},
	"skip": {"ar": "تخطي ⏭", "en": "Skip ⏭"},
	"exit": {"ar": "خروج", "en": "Exit"},
	"vol_group_sfx": {"ar": "🔊 مستوى المؤثرات SFX", "en": "🔊 SFX volume"},
	"vol_group_combat": {"ar": "⚔ مستوى القتال", "en": "⚔ Combat volume"},
	"vol_group_magic_dragons": {"ar": "🐉 مستوى السحر والتنانين", "en": "🐉 Magic & Dragons volume"},
	"update_title": {"ar": "إشعار التحديث", "en": "Update available"},
	"update_now": {"ar": "تحديث الآن", "en": "Update now"},
	"update_later": {"ar": "لاحقاً", "en": "Later"},
	"update_downloading": {"ar": "جارٍ تنزيل التحديث…", "en": "Downloading update…"},
	"update_failed": {"ar": "تعذر التحديث، تستمر اللعبة بالإصدار الحالي.", "en": "Update failed; the game continues on this version."},
}

func tr_key(k: String) -> String:
	return T[k][language]

func _ready() -> void:
	randomize()
	_load_settings()
	_build_audio()
	_build_world()
	_build_ui()
	# Manual preset: keep saved independent fx levels. Auto: fx must
	# follow the resolved level, else Auto-Low could run saved High fx.
	_apply_quality(quality_auto)
	_show_menu()
	# Epic cinematic intro on first launch only (saved flag); never in
	# script/test runs (they drive the intro explicitly when needed).
	if not intro_seen and not ("--script" in OS.get_cmdline_args()):
		_epic_play_intro()
	_royal_start_update_check()

# ---------- settings ----------
func _load_settings() -> void:
	var cfg = ConfigFile.new()
	if cfg.load("user://settings.cfg") == OK:
		language = cfg.get_value("game", "language", "ar")
		quality = clampi(int(cfg.get_value("game", "quality", 1)), 0, 2)
		quality_auto = bool(cfg.get_value("game", "quality_auto", false))
		fx_particles = clampi(int(cfg.get_value("game", "fx_particles", quality)), 0, 2)
		fx_shadows = clampi(int(cfg.get_value("game", "fx_shadows", quality)), 0, 2)
		fx_effects = clampi(int(cfg.get_value("game", "fx_effects", quality)), 0, 2)
		sound_on = cfg.get_value("game", "sound", true)
		music_on = cfg.get_value("game", "music", true)
		difficulty = cfg.get_value("game", "difficulty", 2)
		arena_id = clampi(int(cfg.get_value("game", "arena", 0)), 0, 7) # 0..7, old saves 0..2 unchanged
		music_volume = clampf(float(cfg.get_value("game", "music_volume", 0.55)), 0.0, 1.0)
		sfx_volume = clampf(float(cfg.get_value("game", "sfx_volume", 0.9)), 0.0, 1.0)
		haptics_on = bool(cfg.get_value("game", "haptics", true))
		# Per-bus levels; absent keys (old saves) derive from the legacy
		# music/sfx sliders so an upgrade keeps the player's levels.
		var legacy = {"Music": music_volume, "Combat": sfx_volume,
			"Magic": sfx_volume, "Environment": 0.5, "UI": sfx_volume,
			"Dragons": sfx_volume}
		for b in bus_volumes:
			bus_volumes[b] = clampf(float(cfg.get_value("game",
				"bus_" + b.to_lower(), legacy[b])), 0.0, 1.0)
		music_volume = bus_volumes["Music"]
		sfx_volume = bus_volumes["Combat"]
		intro_seen = bool(cfg.get_value("game", "intro_seen", false))
		sfx_master = clampf(float(cfg.get_value("game", "sfx_master",
			bus_volumes["Combat"])), 0.0, 1.0)
		var group_legacy = {"Music": bus_volumes["Music"],
			"SFX": (bus_volumes["Environment"] + bus_volumes["UI"]) / 2.0,
			"Combat": bus_volumes["Combat"],
			"MagicDragons": (bus_volumes["Magic"] + bus_volumes["Dragons"]) / 2.0}
		for g in group_volumes:
			group_volumes[g] = clampf(float(cfg.get_value("game",
				"group_" + g.to_lower(), group_legacy[g])), 0.0, 1.0)
		if quality_auto:
			quality = _auto_quality_level(_device_caps())

func _save_settings() -> void:
	var cfg = ConfigFile.new()
	cfg.set_value("game", "language", language)
	cfg.set_value("game", "quality", quality)
	cfg.set_value("game", "quality_auto", quality_auto)
	cfg.set_value("game", "fx_particles", fx_particles)
	cfg.set_value("game", "fx_shadows", fx_shadows)
	cfg.set_value("game", "fx_effects", fx_effects)
	cfg.set_value("game", "sound", sound_on)
	cfg.set_value("game", "music", music_on)
	cfg.set_value("game", "difficulty", difficulty)
	cfg.set_value("game", "arena", arena_id)
	cfg.set_value("game", "music_volume", bus_volumes["Music"])
	cfg.set_value("game", "sfx_volume", bus_volumes["Combat"])
	cfg.set_value("game", "haptics", haptics_on)
	for b in bus_volumes:
		cfg.set_value("game", "bus_" + b.to_lower(), bus_volumes[b])
	cfg.set_value("game", "intro_seen", intro_seen)
	cfg.set_value("game", "sfx_master", sfx_master)
	for g in group_volumes:
		cfg.set_value("game", "group_" + g.to_lower(), group_volumes[g])
	cfg.save("user://settings.cfg")

## Quality preset: fps cap + MSAA + 3D render scale, and (unless sync_fx
## is false, used at startup) re-syncs the three independent fx levels to
## the preset. The fx levels stay independently adjustable afterwards.
## Low is a real reduction, not a label: 30 fps cap, MSAA off, 0.75x 3D
## render scale, and via the synced fx levels shadows off, glow/fog off,
## point lights off, DetailLOD scenery + second dragon hidden, particle
## amounts cut (arena ratio, combat bursts, projectile trails off).
## Characters, board, animations and the main dragon are never touched.
func _apply_quality(sync_fx := true) -> void:
	if sync_fx:
		fx_particles = quality
		fx_shadows = quality
		fx_effects = quality
	match quality:
		0:
			Engine.max_fps = 30
			get_viewport().msaa_3d = Viewport.MSAA_DISABLED
			get_viewport().scaling_3d_scale = 0.75
		1:
			Engine.max_fps = 60
			get_viewport().msaa_3d = Viewport.MSAA_2X
			get_viewport().scaling_3d_scale = 1.0
		2:
			Engine.max_fps = 60
			get_viewport().msaa_3d = Viewport.MSAA_4X
			get_viewport().scaling_3d_scale = 1.0
	_apply_fx_settings()

## Independent fx levels, each with a real effect:
## - fx_particles: GPUParticles3D amount_ratio in the arena + combat bursts
## - fx_shadows: sun shadow off / 2 splits 40 m / 4 splits 65 m
## - fx_effects: glow, point lights, DetailLOD scenery, second sky dragon
func _apply_fx_settings() -> void:
	if sun_ref:
		sun_ref.shadow_enabled = fx_shadows > 0
		if fx_shadows == 1:
			sun_ref.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			sun_ref.directional_shadow_max_distance = 40.0
		elif fx_shadows == 2:
			sun_ref.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
			sun_ref.directional_shadow_max_distance = 65.0
	if env_ref:
		env_ref.glow_enabled = fx_effects > 0
		env_ref.glow_intensity = 0.55 if fx_effects == 1 else 0.8
		env_ref.fog_enabled = fx_effects > 0
	# Soft-shadow filter cost follows the shadows level (off/low/high).
	var soft: RenderingServer.ShadowQuality = [RenderingServer.SHADOW_QUALITY_HARD,
		RenderingServer.SHADOW_QUALITY_SOFT_LOW,
		RenderingServer.SHADOW_QUALITY_SOFT_HIGH][fx_shadows]
	RenderingServer.directional_soft_shadow_filter_set_quality(soft)
	RenderingServer.positional_soft_shadow_filter_set_quality(soft)
	_apply_quality_to_arena()

func _apply_quality_to_arena() -> void:
	var ratio = [0.15, 0.6, 1.0][fx_particles]
	for root_node in [arena_root, arena_new_root]:
		if root_node == null:
			continue
		var stack: Array = [root_node]
		while not stack.is_empty():
			var c = stack.pop_back()
			if c is GPUParticles3D:
				c.amount_ratio = ratio
			elif c is OmniLight3D:
				c.visible = fx_effects > 0
			if c.name == "DetailLOD" or c.has_meta("lod_dragon"):
				c.visible = fx_effects > 0
			for ch in c.get_children():
				stack.append(ch)

## Device capabilities used by Auto quality. Every field may be missing
## or zero on some platforms (headless, desktop); the scorer treats
## unknown as neutral instead of guessing.
func _device_caps() -> Dictionary:
	var mem := OS.get_memory_info()
	var screen := DisplayServer.screen_get_size()
	if screen.x <= 0 or screen.y <= 0:
		var vp := get_viewport().get_visible_rect().size if is_inside_tree() \
			else Vector2(1280, 720)
		screen = Vector2i(vp)
	return {
		"ram_bytes": int(mem.get("physical", 0)),
		"cores": OS.get_processor_count(),
		"gpu": RenderingServer.get_video_adapter_name(),
		"screen_w": screen.x,
		"screen_h": screen.y,
	}

## Auto quality scoring (documented, unit-tested with simulated caps):
## hard Low for software renderers and < 2.5 GiB RAM. Otherwise points:
## RAM >= 8 GiB +2, >= 6 GiB +1, < 4 GiB -1, < 3 GiB -3;
## cores >= 8 +1, <= 4 -1; known strong GPU +2, known mid GPU +1,
## known weak GPU -2, unknown GPU 0; screen > 3.6 Mpx -1, <= 1 Mpx +1.
## Total >= 4 -> High only with a known strong GPU (RAM/cores alone
## must not promote a weak-GPU phone, e.g. Helio G99/Mali-G57, to
## MSAA 4x), <= -2 -> Low, else Medium. The chosen level is
## applied through the same _apply_quality() as a manual preset.
func _auto_quality_level(caps: Dictionary) -> int:
	# Real Android adapter names look like "Adreno (TM) 750"; normalise
	# so the keyword tables below match.
	var gpu := String(caps.get("gpu", "")).to_lower() \
		.replace("(tm)", "").replace("  ", " ")
	for weak in ["swiftshader", "llvmpipe", "microsoft basic"]:
		if weak in gpu:
			return 0
	var ram_gib := float(caps.get("ram_bytes", 0)) / 1073741824.0
	if ram_gib > 0.0 and ram_gib < 2.5:
		return 0
	var score := 0
	if ram_gib >= 8.0:
		score += 2
	elif ram_gib >= 6.0:
		score += 1
	elif ram_gib > 0.0 and ram_gib < 3.0:
		score -= 3
	elif ram_gib > 0.0 and ram_gib < 4.0:
		score -= 1
	var cores := int(caps.get("cores", 0))
	if cores >= 8:
		score += 1
	elif cores > 0 and cores <= 4:
		score -= 1
	var gpu_known := false
	var gpu_strong := false
	for weak in ["mali-g31", "mali-g51", "mali-g52", "mali-g57", "mali-t", "adreno 5",
			"adreno 61", "powervr"]:
		if weak in gpu:
			score -= 2
			gpu_known = true
			break
	if not gpu_known:
		for strong in ["adreno 7", "adreno 8", "mali-g7", "mali-g8",
				"immortalis", "xclipse", "apple m", "apple a17",
				"apple a18", "apple a19", "geforce", "radeon rx",
				"intel arc"]:
			if strong in gpu:
				score += 2
				gpu_known = true
				gpu_strong = true
				break
	if not gpu_known:
		for mid in ["adreno 64", "adreno 65", "adreno 66", "mali-g6"]:
			if mid in gpu:
				score += 1
				break
	var pixels := int(caps.get("screen_w", 0)) * int(caps.get("screen_h", 0))
	if pixels > 3600000:
		score -= 1
	elif pixels > 0 and pixels <= 1000000:
		score += 1
	if score >= 4 and gpu_strong:
		return 2
	if score <= -2:
		return 0
	return 1

func _quality_label() -> String:
	var names := ["Low", "Medium", "High"]
	return "Auto (%s)" % names[quality] if quality_auto else names[quality]

## Button cycle: Low -> Medium -> High -> Auto -> Low. Auto resolves the
## effective level from the device, then applies like any preset (fx
## levels re-sync once; they remain independently adjustable after).
func _cycle_quality() -> void:
	if quality_auto:
		quality_auto = false
		quality = 0
	elif quality < 2:
		quality += 1
	else:
		quality_auto = true
		quality = _auto_quality_level(_device_caps())
	_apply_quality()

# ---------- audio ----------
# UltimateAudioManager replaces the legacy players functionally; the old
# assets/audio/*.wav files stay on disk (excluded from export, unused).
const LEGACY_SFX = {"move": "move_step", "slash": "slash_hit", "magic": "magic_cast",
	"death": "death_fall", "select": "select", "hit": "hit", "check": "check"}

func _build_audio() -> void:
	audio = AudioLib.new()
	add_child(audio)
	for b in bus_volumes:
		audio.set_bus_volume(b, bus_volumes[b])
	audio.sync_from_settings(sound_on, music_on)

func sfx(sfx_name: String, volume_scale := 1.0) -> void:
	if audio:
		audio.play_sfx(LEGACY_SFX.get(sfx_name, sfx_name), 0.04, volume_scale)

func _play_music(track := "menu") -> void:
	if audio:
		audio.play_music(track)
		audio.set_ambient_for_arena(ARENAS[clampi(arena_id, 0, 7)].audio_key)

func _on_dragon_breath(kind: String) -> void:
	# v3.2.0 sprite dragons: frost/sky breathe ice, others fire/arcane/nature
	sfx("dragon_breath_ice" if kind in ["frost", "sky"] else "dragon_breath_fire", 0.8)

func _on_dragon_landed() -> void:
	sfx("dragon_land", 0.8)

func _on_dragon_took_off() -> void:
	sfx("dragon_takeoff", 0.8)

## Optional haptics (settings toggle, saved). No-op on desktop; on
## Android Input.vibrate_handheld pulses for the given milliseconds.
func _haptic(ms: int) -> void:
	if haptics_on:
		Input.vibrate_handheld(ms)

## Death/injury sound weight by piece type: king/queen/rook heavy,
## bishop/knight medium, pawn light.
func _weight_of(piece_value: int) -> String:
	match absi(piece_value):
		6, 5, 4: return "heavy"
		3, 2: return "medium"
		_: return "light"

# ---------- world ----------
func mat(color: Color, roughness = 0.6, metallic = 0.0, emission = Color.BLACK, energy = 0.0) -> StandardMaterial3D:
	var m = StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	if energy > 0.0:
		m.emission_enabled = true
		m.emission = emission
		m.emission_energy_multiplier = energy
	return m

func box(parent: Node3D, pos: Vector3, size: Vector3, material: Material) -> MeshInstance3D:
	var mi = MeshInstance3D.new()
	var mesh = BoxMesh.new()
	mesh.size = size
	mesh.material = material
	mi.mesh = mesh
	mi.position = pos
	parent.add_child(mi)
	return mi

func cylinder(parent: Node3D, pos: Vector3, radius: float, height: float, material: Material, sides = 24) -> MeshInstance3D:
	var mi = MeshInstance3D.new()
	var mesh = CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = sides
	mesh.material = material
	mi.mesh = mesh
	mi.position = pos
	parent.add_child(mi)
	return mi

func _build_world() -> void:
	var we = WorldEnvironment.new()
	env_ref = Environment.new()
	var sky = Sky.new()
	var sm = ProceduralSkyMaterial.new()
	sm.sun_angle_max = 25.0
	sky.sky_material = sm
	env_ref.sky = sky
	env_ref.background_mode = Environment.BG_SKY
	env_ref.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env_ref.ambient_light_energy = 0.45
	env_ref.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env_ref.tonemap_mode = Environment.TONE_MAPPER_ACES
	env_ref.glow_enabled = true
	env_ref.glow_intensity = 0.55
	env_ref.fog_enabled = true
	env_ref.fog_density = 0.008
	we.environment = env_ref
	add_child(we)
	sun_ref = DirectionalLight3D.new()
	sun_ref.rotation_degrees = Vector3(-52, -38, 0)
	sun_ref.light_energy = 2.2
	sun_ref.shadow_enabled = true
	sun_ref.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun_ref.directional_shadow_max_distance = 60.0
	add_child(sun_ref)
	var rim = DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-30, 140, 0)
	rim.light_color = Color(0.45, 0.62, 1.0)
	rim.light_energy = 0.7
	add_child(rim)
	# Scale decision (least risk, documented): legacy arenas keep their exact
	# old build under arena_root scale 2 (walls at 17 units = 34 m). The 5 new
	# arenas and the new board are built in world coordinates, so they get
	# their own scale-1 roots; arena_new_root is lowered 0.91 m so the new
	# arena ground (y=-0.24 local) sits at y=-1.15, under the board plinth
	# foot, instead of cutting through it.
	arena_new_root = Node3D.new()
	arena_new_root.position.y = -0.91
	add_child(arena_new_root)
	arena_root = Node3D.new()
	arena_root.scale = Vector3.ONE * 2.0
	add_child(arena_root)
	board_root = Node3D.new() # scale 1.0: BoardBuilder world coordinates
	add_child(board_root)
	pieces_root = Node3D.new()
	add_child(pieces_root)
	fx_root = Node3D.new()
	add_child(fx_root)
	camera = Camera3D.new()
	camera.fov = 46.0
	add_child(camera)
	_rebuild_arena()
	_update_camera()

func _rebuild_arena() -> void:
	_epic_clear_ground_damage() # arena change restores pristine ground
	arena_id = clampi(arena_id, 0, ARENAS.size() - 1)
	for c in arena_root.get_children(): c.queue_free()
	for c in arena_new_root.get_children(): c.queue_free()
	for c in board_root.get_children(): c.queue_free()
	dragons.clear()
	arena_info = {}
	var a = ARENAS[arena_id]
	var accent: Color = a.accent
	var sm = env_ref.sky.sky_material as ProceduralSkyMaterial
	if a.new_key != "":
		# New living arena + articulated dragon(s), world coordinates.
		arena_info = ArenaLib.build_arena(a.new_key, arena_new_root)
		accent = arena_info.accent
		dragons = arena_info.dragons.duplicate()
		for d in dragons:
			d.breath_started.connect(_on_dragon_breath)
			if d.has_signal("landed"):
				d.landed.connect(_on_dragon_landed)
			if d.has_signal("took_off"):
				d.took_off.connect(_on_dragon_took_off)
		sm.sky_top_color = arena_info.sky_top
		sm.sky_horizon_color = arena_info.sky_horizon
		sm.ground_bottom_color = Color(0.02, 0.02, 0.04)
		sm.ground_horizon_color = arena_info.sky_horizon * 0.6
		env_ref.fog_light_color = arena_info.fog
		# sky/frozen palettes are bright: lower ambient + sun so the plaza
		# reads blue instead of blown white (measured on screenshots)
		env_ref.ambient_light_energy = {"sky": 0.20, "frozen": 0.25}.get(a.new_key, 0.42)
		sun_ref.light_color = arena_info.sun
		sun_ref.light_energy = {"sky": 0.92, "frozen": 1.10}.get(a.new_key, 1.55) * arena_info.sun_energy
	else:
		# Modern Pixel Art arena backdrops (original art, four walls around board)
		var arena_files = ["arena_castle", "arena_magic", "arena_siege"]
		var tex = load("res://assets/" + arena_files[arena_id] + ".webp")
		for i in 4:
			var spr = Sprite3D.new()
			spr.texture = tex
			spr.pixel_size = 0.055
			spr.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
			spr.shaded = false
			var ang = TAU * float(i) / 4.0
			spr.position = Vector3(sin(ang) * 17.0, 8.0, -cos(ang) * 17.0)
			spr.rotation_degrees.y = rad_to_deg(ang)
			arena_root.add_child(spr)
		var amb = GPUParticles3D.new()
		amb.amount = 140
		amb.lifetime = 6.0
		var apm = ParticleProcessMaterial.new()
		apm.direction = Vector3(0, 1, 0)
		apm.spread = 25.0
		apm.initial_velocity_min = 0.25
		apm.initial_velocity_max = 0.7
		apm.gravity = Vector3(0, 0.12, 0)
		apm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		apm.emission_box_extents = Vector3(9, 0.5, 9)
		var amb_colors = [Color(1.0, 0.85, 0.5), Color(0.6, 0.5, 1.0), Color(1.0, 0.45, 0.15)]
		apm.color = amb_colors[arena_id]
		amb.process_material = apm
		var aquad = QuadMesh.new()
		aquad.size = Vector2(0.07, 0.07)
		aquad.material = mat(amb_colors[arena_id], 0.3, 0.0, amb_colors[arena_id], 2.5)
		aquad.material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		aquad.material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		aquad.material.albedo_texture = load("res://assets/epic/soft_dot.png")
		aquad.material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		amb.draw_pass_1 = aquad
		amb.position = Vector3(0, 0.4, 0)
		arena_root.add_child(amb)
		# Living arena: waving flags, flying birds, drifting clouds / floating crystals / fire
		var live_colors = [Color(0.2, 0.4, 0.95), Color(0.65, 0.4, 1.0), Color(0.95, 0.3, 0.1)]
		for i in 6:
			var flag = box(arena_root, Vector3(-7.5 + i * 3.0, 5.2, -8.5), Vector3(1.1, 0.65, 0.05), mat(live_colors[arena_id].darkened(0.45), 0.8, 0.0, live_colors[arena_id], 0.18))
			var ftw = flag.create_tween().set_loops()
			ftw.tween_property(flag, "rotation:y", 0.45, 0.8).set_trans(Tween.TRANS_SINE)
			ftw.tween_property(flag, "rotation:y", -0.45, 0.8).set_trans(Tween.TRANS_SINE)
		for i in 5:
			var bird = box(arena_root, Vector3(-9.0 + i * 2.5, 7.5 + (i % 3) * 0.7, -10.0), Vector3(0.55, 0.08, 0.18), mat(Color(0.08, 0.08, 0.12), 0.8))
			var btw = bird.create_tween().set_loops()
			btw.tween_property(bird, "position:x", bird.position.x + 7.0, 7.0 + i)
			btw.tween_property(bird, "position:x", bird.position.x, 0.01)
			var flap = bird.create_tween().set_loops()
			flap.tween_property(bird, "scale:y", 2.2, 0.28)
			flap.tween_property(bird, "scale:y", 0.6, 0.28)
		for i in 4:
			var cloud = MeshInstance3D.new()
			var sm2 = SphereMesh.new()
			sm2.radius = 1.3
			sm2.height = 0.8
			sm2.material = mat(live_colors[arena_id].lerp(Color.WHITE, 0.75), 0.9, 0.0, live_colors[arena_id], 0.35)
			cloud.mesh = sm2
			cloud.position = Vector3(-8.0 + i * 5.0, 8.6, -11.0)
			arena_root.add_child(cloud)
			var ctw = cloud.create_tween().set_loops()
			ctw.tween_property(cloud, "position:x", cloud.position.x + 3.5, 11.0 + i * 2.0).set_trans(Tween.TRANS_SINE)
			ctw.tween_property(cloud, "position:x", cloud.position.x, 11.0 + i * 2.0).set_trans(Tween.TRANS_SINE)
			var bob = cloud.create_tween().set_loops()
			bob.tween_property(cloud, "position:y", cloud.position.y + 0.45, 2.2).set_trans(Tween.TRANS_SINE)
			bob.tween_property(cloud, "position:y", cloud.position.y, 2.2).set_trans(Tween.TRANS_SINE)
		# Legacy identity kept (pixel backdrop + flags/birds/clouds above);
		# plaza, architecture, braziers and a perching dragon are added in
		# world coordinates under arena_new_root.
		arena_info = ArenaLib.build_legacy(a.key, arena_new_root)
		dragons = arena_info.dragons.duplicate()
		for d in dragons:
			d.breath_started.connect(_on_dragon_breath)
			if d.has_signal("landed"):
				d.landed.connect(_on_dragon_landed)
			if d.has_signal("took_off"):
				d.took_off.connect(_on_dragon_took_off)
		sm.sky_top_color = a.sky_top
		sm.sky_horizon_color = a.sky_hor
		sm.ground_bottom_color = Color(0.02, 0.02, 0.04)
		sm.ground_horizon_color = a.sky_hor * 0.6
		env_ref.fog_light_color = a.fog
		env_ref.ambient_light_energy = 0.45
		sun_ref.light_color = a.sun
		# Calibrated on play-camera screenshots (final-fixes evidence):
		# 2.2 washed the new legacy architecture out; 1.55 matches the
		# new arenas' board brightness, magic hall needs 1.35 (purple sun).
		sun_ref.light_energy = [1.55, 1.35, 1.55][arena_id]
	# Professional board always (ivory/dark-blue, royal frame, coordinates).
	# The old PlaneMesh board + cyan energy lines are gone; nothing else
	# referenced them (grep-verified), board_texture.webp stays on disk.
	board_info = BB.build_board(board_root, accent)
	if audio:
		audio.set_ambient_for_arena(a.audio_key)
	_apply_quality_to_arena()

func sq_to_pos(sq: int) -> Vector3:
	# rank 0 (rank1, White) at z=+3.5 near camera default
	return Vector3((ChessEngine.file_of(sq) - 3.5) * SQ, 0.12, (3.5 - ChessEngine.rank_of(sq)) * SQ)

# ---------- pieces ----------
# Asset Registry: every piece type/faction/pawn-variant has its OWN model file.
# True weapons in the sprites (documented correction): 0 sword, 1 spear,
# 2 axe, 3 bow, 4 dagger, 5 crossbow, 6 mace, 7 halberd (long spear).
const PAWN_VARIANTS = ["sword","spear","axe","bow","dagger","crossbow","mace","halberd"]
const TYPE_NAMES = {6:"king",5:"queen",3:"bishop",2:"knight",4:"rook",1:"pawn"}
const ATTACK_PROFILE = {"king":"king","queen":"queen","bishop":"magic","knight":"lance","rook":"rook",
	"sword":"slash","spear":"spear","axe":"axe","bow":"bow","dagger":"fast","crossbow":"crossbow","mace":"mace","halberd":"halberd"}
var piece_profile := {} # square -> attack profile
var piece_base_y := {}

func profile_of(p: int, sq: int) -> String:
	var t = absi(p)
	if t == 1:
		return AP.profile_for_pawn(ChessEngine.file_of(sq)) # correct weapon per pawn
	return ATTACK_PROFILE[TYPE_NAMES[t]]

func _spawn_all_pieces() -> void:
	for c in pieces_root.get_children(): c.queue_free()
	piece_nodes.clear()
	piece_profile.clear()
	for sq in 64:
		var p = engine.board[sq]
		if p != 0:
			_spawn_piece(sq, p)

const SPRITE_FILES = {
	"light_king": "light_king_sprite", "light_queen": "light_queen_sprite",
	"light_bishop": "light_bishop_sprite", "light_knight": "light_knight_sprite",
	"light_rook": "light_rook_sprite", "light_pawn": "light_pawn_sprite",
	"shadow_king": "shadow_king_sprite", "shadow_queen": "shadow_queen_sprite",
	"shadow_bishop": "shadow_bishop_sprite", "shadow_knight": "shadow_knight_sprite",
	"shadow_rook": "shadow_rook_sprite", "shadow_pawn": "shadow_pawn_sprite",
}

# ---------- animation state machine (every piece, every state) ----------
# States: idle / walk / attack / hit / death. All piece animation goes through
# _set_state(); entering a state kills the previous state's tween, so rapid
# captures cannot leave conflicting tweens fighting over the same bones.
const PAWN_SCALE = { # visual body-height normalisation (measured, see report)
	"light_pawn_0": 1.03, "light_pawn_1": 1.13, "light_pawn_2": 0.98,
	"light_pawn_3": 1.00, "light_pawn_4": 0.98, "light_pawn_5": 1.03,
	"light_pawn_6": 1.04, "light_pawn_7": 1.11,
	"shadow_pawn_0": 0.97, "shadow_pawn_1": 1.16, "shadow_pawn_2": 0.97,
	"shadow_pawn_3": 1.03, "shadow_pawn_4": 0.98, "shadow_pawn_5": 0.97,
	"shadow_pawn_6": 1.01, "shadow_pawn_7": 1.16,
}
var fx_nodes: Array = [] # animating nodes outside piece_nodes (capture victim)
var _vp_rr := 0 # round-robin cursor for idle SubViewport refresh
var vp_render_requests := 0 # measured SubViewport renders requested

func _set_state(node: Node3D, state: String) -> void:
	if node == null or not is_instance_valid(node):
		return
	var cur = node.get_meta("anim_state", "")
	if cur == "death":
		return # death is terminal; nothing may resurrect the piece
	if cur == state and state == "idle":
		return
	if node.has_meta("state_tween"):
		var old = node.get_meta("state_tween")
		if old is Tween and old.is_valid():
			old.kill()
	node.set_meta("anim_state", state)
	var hist: Array = node.get_meta("state_history", [])
	hist.append(state)
	node.set_meta("state_history", hist)
	if state == "idle":
		_start_idle(node)

func _start_idle(node: Node3D) -> void:
	# Idle pose is applied every frame in _process (sinusoidal sway, per-piece
	# phase) while the piece is in the idle state — no looping tween needed.
	if node.has_meta("bones"):
		var bb = node.get_meta("bones")
		for bn in bb:
			bb[bn].rotation = 0.0
	if not node.has_meta("idle_phase"):
		node.set_meta("idle_phase", randf() * TAU)

func _pose_bones(node: Node3D, pose: Dictionary, dur: float) -> Tween:
	# Every hand pose is clamped to the measured safe joint limits, so no
	# caller can tear the layers apart with a big angle again.
	pose = AP.clamp_pose(pose, node.get_meta("anim_class", "armored"))
	var tw = create_tween().set_parallel(true)
	if node.has_meta("bones"):
		var bb = node.get_meta("bones")
		for bn in pose:
			if bb.has(bn):
				tw.tween_property(bb[bn], "rotation", pose[bn], dur).set_trans(Tween.TRANS_SINE)
	node.set_meta("state_tween", tw)
	return tw

func _apply_pose(node: Node3D, pose: Dictionary) -> void:
	if node.has_meta("bones"):
		var bb = node.get_meta("bones")
		for bn in pose:
			if bb.has(bn):
				bb[bn].rotation = pose[bn]

func _spawn_piece(sq: int, p: int) -> Node3D:
	var faction = "light" if p > 0 else "shadow"
	var t = absi(p)
	var skey = faction + "_" + TYPE_NAMES[t]
	if t == 1:
		skey = faction + "_pawn_" + str(ChessEngine.file_of(sq))
	var tex_name = skey + "_sprite" if SPRITE_FILES.has(skey) else skey
	var tex = load("res://assets/" + tex_name + ".png")
	var node = Node3D.new()
	# Shadow King deliberately larger (approved); pawns normalised by measured body height
	var ps = 0.0048 if skey == "shadow_king" else (0.0031 * PAWN_SCALE.get(skey, 1.0) if t == 1 else 0.0037)
	# Skeleton2D rig rendered via SubViewport onto a billboard Sprite3D.
	# Perf: viewport renders ONCE on demand only (see _refresh_viewports):
	# active pieces every frame, idle pieces round-robin a few per frame.
	var vp = SubViewport.new()
	vp.size = Vector2i(256, 384)
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	node.add_child(vp)
	node.set_meta("viewport", vp)
	var skel = Skeleton2D.new()
	skel.name = "Skeleton2D"
	skel.position = Vector2(128, 368)
	var fit = 352.0 / float(tex.get_height())
	skel.scale = Vector2(fit, fit)
	vp.add_child(skel)
	var W = float(tex.get_width())
	var H = float(tex.get_height())
	var bones = {}
	var bone_pos = {} # bone name -> position in skeleton space (for layer alignment)
	var mk_bone = func(nm: String, pos: Vector2, parent: Node, parent_pos: Vector2) -> Bone2D:
		var b = Bone2D.new()
		b.name = nm
		b.position = pos
		b.rest = Transform2D(0.0, pos)
		parent.add_child(b)
		bones[nm] = b
		bone_pos[nm] = parent_pos + pos
		return b
	var hip = mk_bone.call("hip", Vector2(0, -H * 0.32), skel, Vector2.ZERO)
	var torso_b = mk_bone.call("torso", Vector2(0, -H * 0.20), hip, bone_pos["hip"])
	var head_b = mk_bone.call("head", Vector2(0, -H * 0.20), torso_b, bone_pos["torso"])
	var sh_l = mk_bone.call("shoulder_left", Vector2(-W * 0.22, -H * 0.14), torso_b, bone_pos["torso"])
	var el_l = mk_bone.call("elbow_left", Vector2(-W * 0.06, H * 0.16), sh_l, bone_pos["shoulder_left"])
	mk_bone.call("wrist_left", Vector2(0, H * 0.14), el_l, bone_pos["elbow_left"])
	var sh_r = mk_bone.call("shoulder_right", Vector2(W * 0.22, -H * 0.14), torso_b, bone_pos["torso"])
	var el_r = mk_bone.call("elbow_right", Vector2(W * 0.06, H * 0.16), sh_r, bone_pos["shoulder_right"])
	mk_bone.call("wrist_right", Vector2(0, H * 0.14), el_r, bone_pos["elbow_right"])
	var knee_l = mk_bone.call("knee_left", Vector2(-W * 0.12, H * 0.02), hip, bone_pos["hip"])
	mk_bone.call("ankle_left", Vector2(0, H * 0.15), knee_l, bone_pos["knee_left"])
	var knee_r = mk_bone.call("knee_right", Vector2(W * 0.12, H * 0.02), hip, bone_pos["hip"])
	mk_bone.call("ankle_right", Vector2(0, H * 0.15), knee_r, bone_pos["knee_right"])
	# Disjoint anatomical layers (assets/layers/, generated partition of the
	# sprite: every source pixel in exactly one layer; body carries underpaint
	# so rotated joints reveal fill instead of gaps). Full-canvas layers are
	# offset so they align pixel-exactly at rest pose.
	var layer_defs = [
		["cape", "torso", -3], ["leg_l", "knee_left", -1], ["leg_r", "knee_right", -1],
		["body", "torso", 0], ["arm_l", "shoulder_left", 1], ["arm_r", "shoulder_right", 1],
		["hair", "head", 2], ["weapon_l", "wrist_left", 3], ["weapon_r", "wrist_right", 3],
	]
	for ld in layer_defs:
		var sp = Sprite2D.new()
		sp.texture = load("res://assets/layers/" + tex_name + "_" + ld[0] + ".png")
		sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sp.z_index = ld[2]
		# canvas centre in skeleton space is (0,-H/2); offset from bone pivot
		sp.position = Vector2(0, -H * 0.5) - bone_pos[ld[1]]
		bones[ld[1]].add_child(sp)
	node.set_meta("bones", bones)
	node.set_meta("tex_name", tex_name)
	node.set_meta("anim_class", AP.class_of(tex_name))
	node.set_meta("anim_state", "")
	node.set_meta("state_history", [])
	var spr = Sprite3D.new()
	spr.texture = vp.get_texture()
	spr.pixel_size = ps * 1.55
	spr.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	spr.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	spr.position = Vector3(0, 384.0 * ps * 1.55 * 0.5, 0) # base exactly on board surface
	node.add_child(spr)
	var shadow = MeshInstance3D.new()
	var disc = CylinderMesh.new()
	disc.top_radius = 0.42
	disc.bottom_radius = 0.42
	disc.height = 0.02
	disc.material = mat(Color(0, 0, 0, 0.35), 1.0)
	disc.material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shadow.mesh = disc
	shadow.position = Vector3(0, 0.03, 0)
	node.add_child(shadow)
	node.position = sq_to_pos(sq)
	pieces_root.add_child(node)
	piece_nodes[sq] = node
	piece_profile[sq] = profile_of(p, sq)
	piece_base_y[sq] = node.position.y
	node.set_meta("base_y", node.position.y)
	_set_state(node, "idle")
	return node

# ---------- UI ----------
func _style_btn(b: Button) -> Button:
	b.add_theme_font_size_override("font_size", 22)
	var normal = StyleBoxFlat.new()
	normal.bg_color = Color(0.08, 0.11, 0.22, 0.92)
	normal.border_color = Color(0.85, 0.65, 0.25)
	normal.set_border_width_all(2)
	normal.set_corner_radius_all(10)
	normal.content_margin_left = 18
	normal.content_margin_right = 18
	normal.content_margin_top = 10
	normal.content_margin_bottom = 10
	var hover = normal.duplicate()
	hover.bg_color = Color(0.14, 0.20, 0.38, 0.95)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", hover)
	b.add_theme_color_override("font_color", Color(0.95, 0.88, 0.70))
	return b

## Compact semi-transparent HUD button: readable over the arena, never a
## solid slab over the board; 44-52 px tall keeps phone touch targets sane
## at the 1280x720 logical resolution.
func _style_hud_btn(b: Button) -> Button:
	b.add_theme_font_size_override("font_size", 18)
	var normal = StyleBoxFlat.new()
	normal.bg_color = Color(0.08, 0.11, 0.22, 0.55)
	normal.border_color = Color(0.85, 0.65, 0.25, 0.75)
	normal.set_border_width_all(2)
	normal.set_corner_radius_all(10)
	normal.content_margin_left = 8
	normal.content_margin_right = 8
	normal.content_margin_top = 6
	normal.content_margin_bottom = 6
	var hover = normal.duplicate()
	hover.bg_color = Color(0.14, 0.20, 0.38, 0.80)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", hover)
	b.add_theme_color_override("font_color", Color(0.95, 0.88, 0.70))
	return b

func _on_cam_toggle() -> void:
	cam_expanded = not cam_expanded
	cam_grid.visible = cam_expanded
	sfx("ui_click", 0.6)
	_refresh_texts()

func _on_moves_toggle() -> void:
	moves_expanded = not moves_expanded
	moves_label.visible = moves_expanded
	if moves_expanded:
		moves_label.scroll_to_line(100000)
	sfx("ui_click", 0.6)
	_refresh_texts()

func _panel() -> PanelContainer:
	var p = PanelContainer.new()
	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.05, 0.11, 0.88)
	sb.border_color = Color(0.85, 0.65, 0.25)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(16)
	sb.content_margin_left = 28
	sb.content_margin_right = 28
	sb.content_margin_top = 22
	sb.content_margin_bottom = 22
	p.add_theme_stylebox_override("panel", sb)
	return p

func _label(text: String, size = 20, color = Color(0.92, 0.88, 0.78)) -> Label:
	var l = Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l

func _centered(panel: PanelContainer) -> void:
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	ui.add_child(panel)

## Keep the whole settings panel inside the viewport on any window size:
## the scroll area (never the rows) shrinks, so every row stays reachable
## by scrolling and the pinned Close button is always on screen.
func _fit_settings_panel() -> void:
	if settings_scroll == null or not is_inside_tree():
		return
	var vp := get_viewport().get_visible_rect().size
	var avail_h := vp.y - 44.0 - 12.0 - 64.0 - 24.0 # margins+sep+close+safety
	settings_scroll.custom_minimum_size = Vector2(
		minf(470.0, maxf(300.0, vp.x - 120.0)),
		clampf(avail_h, 200.0, 500.0))

func _open_settings() -> void:
	_fit_settings_panel()
	if settings_scroll:
		settings_scroll.scroll_vertical = 0
	settings_panel.visible = true

var menu_buttons := {}
var opt_labels := {}

func _build_ui() -> void:
	ui = CanvasLayer.new()
	add_child(ui)
	# HUD
	hud = Control.new()
	hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(hud)
	status_label = _label("", 24, Color(0.95, 0.85, 0.55))
	status_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	status_label.position = Vector2(-300, 14)
	status_label.size = Vector2(600, 36)
	hud.add_child(status_label)
	clock_label = _label("", 22)
	clock_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	clock_label.position = Vector2(-300, 52)
	clock_label.size = Vector2(600, 32)
	hud.add_child(clock_label)
	# Moves list: collapsible, collapsed by default so it never covers pieces.
	# Toggle stays top-right (44 px tall, phone-tappable); panel is smaller
	# and semi-transparent when opened.
	moves_toggle = _style_hud_btn(Button.new())
	moves_toggle.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	moves_toggle.position = Vector2(-112, 10)
	moves_toggle.size = Vector2(102, 44)
	moves_toggle.pressed.connect(_on_moves_toggle)
	hud.add_child(moves_toggle)
	moves_label = RichTextLabel.new()
	moves_label.bbcode_enabled = false
	moves_label.fit_content = false
	moves_label.scroll_active = true
	moves_label.add_theme_font_size_override("normal_font_size", 16)
	moves_label.add_theme_color_override("default_color", Color(0.85, 0.88, 0.95))
	var msb = StyleBoxFlat.new()
	msb.bg_color = Color(0.02, 0.04, 0.09, 0.55)
	msb.set_corner_radius_all(10)
	moves_label.add_theme_stylebox_override("normal", msb)
	moves_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	moves_label.position = Vector2(-188, 60)
	moves_label.size = Vector2(178, 232)
	moves_label.visible = false
	hud.add_child(moves_label)
	# Game buttons: compact semi-transparent row, top-left above the board.
	var hud_btns = HBoxContainer.new()
	hud_btns.set_anchors_preset(Control.PRESET_TOP_LEFT)
	hud_btns.position = Vector2(10, 10)
	hud_btns.add_theme_constant_override("separation", 8)
	hud.add_child(hud_btns)
	for key in ["pause", "draw", "resign"]:
		var b = _style_hud_btn(Button.new())
		b.name = "hud_" + key
		b.custom_minimum_size = Vector2(88, 44)
		b.pressed.connect(_on_hud_button.bind(key))
		hud_btns.add_child(b)
		menu_buttons["hud_" + key] = b
	# Free-camera cluster: one toggle bottom-left; the 7 glyph buttons
	# (56x52, semi-transparent) expand upward only when asked, so the
	# default match view has no column covering squares/pieces.
	cam_toggle = _style_hud_btn(Button.new())
	cam_toggle.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	cam_toggle.position = Vector2(10, -58)
	cam_toggle.size = Vector2(102, 48)
	cam_toggle.pressed.connect(_on_cam_toggle)
	hud.add_child(cam_toggle)
	cam_grid = GridContainer.new()
	cam_grid.columns = 2
	cam_grid.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	cam_grid.position = Vector2(10, -290)
	cam_grid.add_theme_constant_override("h_separation", 6)
	cam_grid.add_theme_constant_override("v_separation", 6)
	cam_grid.visible = false
	hud.add_child(cam_grid)
	for key in ["zoom_in", "zoom_out", "cam_up", "cam_down", "cam_left", "cam_right", "cam_reset"]:
		var cb = _style_hud_btn(Button.new())
		cb.custom_minimum_size = Vector2(56, 52)
		cb.add_theme_font_size_override("font_size", 22)
		cb.pressed.connect(_on_cam_button.bind(key))
		cam_grid.add_child(cb)
		cam_buttons[key] = cb
	hud.visible = false
	# Royal main menu: live arena + animated dragons stay visible
	# behind a translucent royal veil; every control is a real Button
	# (nothing is drawn into a static image). Dark-blue/gold board.
	menu_bg = Control.new()
	menu_bg.name = "RoyalMenuBg"
	menu_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	menu_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(menu_bg)
	for side in [-1, 1]:
		var banner = TextureRect.new()
		banner.texture = load("res://assets/" + ("arena_castle.webp" if side < 0 else "arena_infernal.webp"))
		banner.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		banner.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		banner.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		banner.modulate = Color(1, 1, 1, 0.55)
		banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		banner.set_anchors_preset(Control.PRESET_CENTER_LEFT if side < 0 else Control.PRESET_CENTER_RIGHT)
		banner.position = Vector2(0 if side < 0 else -300, -360)
		banner.size = Vector2(300, 720)
		menu_bg.add_child(banner)
	var veil = ColorRect.new()
	veil.color = Color(0.02, 0.03, 0.09, 0.38)
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu_bg.add_child(veil)
	menu_panel = _panel()
	var msb2 = menu_panel.get_theme_stylebox("panel") as StyleBoxFlat
	msb2.bg_color = Color(0.03, 0.06, 0.16, 0.94)
	msb2.border_color = Color(0.95, 0.75, 0.25)
	msb2.set_border_width_all(3)
	msb2.set_corner_radius_all(20)
	_centered(menu_panel)
	menu_panel.visibility_changed.connect(func() -> void:
		if menu_bg: menu_bg.visible = menu_panel.visible)
	var v = VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	menu_panel.add_child(v)
	var crown = _label("♛  ⚔  ♛", 30, Color(0.95, 0.80, 0.42))
	v.add_child(crown)
	title_label = _label("", 44, Color(0.95, 0.80, 0.42))
	v.add_child(title_label)
	var sub = _label("FANTASY BATTLE CHESS", 20, Color(0.75, 0.82, 0.95))
	v.add_child(sub)
	opt_labels["menu_sub"] = sub
	var opt_row = HBoxContainer.new()
	opt_row.add_theme_constant_override("separation", 8)
	opt_row.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(opt_row)
	for key in ["faction", "arena", "diff"]:
		var b = _style_btn(Button.new())
		b.custom_minimum_size = Vector2(196, 46)
		b.add_theme_font_size_override("font_size", 17)
		b.pressed.connect(_on_option_button.bind(key))
		opt_row.add_child(b)
		opt_labels[key] = b
	var icons = {"play_ai": "♞  ", "pass": "⚔  ", "showcase": "♟  ",
		"arena_tour": "🐉  ", "settings": "⚙  "}
	for key in ["play_ai", "pass", "showcase", "arena_tour", "settings"]:
		var b = _style_btn(Button.new())
		b.custom_minimum_size = Vector2(520, 56)
		b.add_theme_font_size_override("font_size", 24)
		b.set_meta("icon", icons[key])
		b.pressed.connect(_on_menu_button.bind(key))
		v.add_child(b)
		menu_buttons[key] = b
	var bottom_row = HBoxContainer.new()
	bottom_row.add_theme_constant_override("separation", 8)
	bottom_row.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(bottom_row)
	for key in ["lang", "exit"]:
		var b = _style_btn(Button.new())
		b.custom_minimum_size = Vector2(256, 50)
		b.add_theme_font_size_override("font_size", 20)
		b.pressed.connect(_on_menu_button.bind(key))
		bottom_row.add_child(b)
		menu_buttons[key] = b
	# Promotion
	promo_panel = _panel()
	_centered(promo_panel)
	var pv = VBoxContainer.new()
	promo_panel.add_child(pv)
	opt_labels["promote"] = _label("", 26, Color(0.95, 0.80, 0.42))
	pv.add_child(opt_labels["promote"])
	var ph = HBoxContainer.new()
	ph.add_theme_constant_override("separation", 10)
	pv.add_child(ph)
	for key in ["queen", "rook", "bishop", "knight"]:
		var b = _style_btn(Button.new())
		b.pressed.connect(_on_promo_button.bind(key))
		ph.add_child(b)
		menu_buttons["promo_" + key] = b
	promo_panel.visible = false
	# Game over
	over_panel = _panel()
	_centered(over_panel)
	var ov = VBoxContainer.new()
	ov.add_theme_constant_override("separation", 14)
	over_panel.add_child(ov)
	over_label = _label("", 32, Color(0.95, 0.80, 0.42))
	ov.add_child(over_label)
	for key in ["restart", "menu"]:
		var b = _style_btn(Button.new())
		b.pressed.connect(_on_over_button.bind(key))
		ov.add_child(b)
		menu_buttons["over_" + key] = b
	over_panel.visible = false
	# Pause
	pause_panel = _panel()
	_centered(pause_panel)
	var pav = VBoxContainer.new()
	pav.add_theme_constant_override("separation", 12)
	pause_panel.add_child(pav)
	opt_labels["pause_title"] = _label("", 30, Color(0.95, 0.80, 0.42))
	pav.add_child(opt_labels["pause_title"])
	for key in ["resume", "restart", "settings", "menu"]:
		var b = _style_btn(Button.new())
		b.pressed.connect(_on_pause_button.bind(key))
		pav.add_child(b)
		menu_buttons["pause_" + key] = b
	pause_panel.visible = false
	# Settings
	settings_panel = _panel()
	(settings_panel.get_theme_stylebox("panel") as StyleBoxFlat).bg_color = Color(0.03, 0.05, 0.11, 0.97)
	_centered(settings_panel)
	# Outer column: scrollable options + Close pinned below the scroll
	# area, so closing never requires scrolling past the bus sliders.
	var outer = VBoxContainer.new()
	outer.add_theme_constant_override("separation", 12)
	settings_panel.add_child(outer)
	var scroll = ScrollContainer.new()
	scroll.name = "SettingsScroll"
	scroll.custom_minimum_size = Vector2(470, 500)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true # gamepad/keyboard focus scrolls into view
	# ScrollContainer alone cannot drag-scroll (wheel/scrollbar only) and
	# touch->mouse emulation is off for pinch, so on a phone the bottom
	# rows were unreachable. _input() implements drag scrolling; the
	# scrollbar is also widened as a visible, grabbable fallback.
	scroll.get_v_scroll_bar().custom_minimum_size = Vector2(26, 0)
	outer.add_child(scroll)
	settings_scroll = scroll
	var sv = VBoxContainer.new()
	sv.name = "SettingsList"
	sv.add_theme_constant_override("separation", 12)
	sv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(sv)
	settings_list = sv
	opt_labels["settings_title"] = _label("", 30, Color(0.95, 0.80, 0.42))
	sv.add_child(opt_labels["settings_title"])
	for key in ["quality", "fx_particles", "fx_shadows", "fx_effects", "sound", "music", "haptics", "intro_replay", "lang"]:
		var b = _style_btn(Button.new())
		b.pressed.connect(_on_settings_button.bind(key))
		sv.add_child(b)
		menu_buttons["set_" + key] = b
	var close_b = _style_btn(Button.new())
	close_b.pressed.connect(func(): settings_panel.visible = false)
	menu_buttons["set_close"] = close_b
	# Royal: FOUR independent volume groups. Slider direction is
	# reversed in VALUE (Johnson): dragging right lowers the volume,
	# dragging left raises it; slider.value == 1.0 - volume, and the
	# handler receives the real volume. Sliders are pinned LTR so the
	# physical direction is identical in Arabic RTL and English LTR.
	for group_key in ["Music", "SFX", "Combat", "MagicDragons"]:
		var mlab = _label("", 22, Color(0.95, 0.85, 0.55))
		sv.add_child(mlab)
		opt_labels["group_vol_" + group_key] = mlab
		var mslider = HSlider.new()
		mslider.min_value = 0.0
		mslider.max_value = 1.0
		mslider.step = 0.01
		mslider.custom_minimum_size = Vector2(320, 44)
		mslider.layout_direction = Control.LAYOUT_DIRECTION_LTR
		mslider.value_changed.connect(func(val: float) -> void:
			_on_group_volume_changed(1.0 - val, group_key))
		sv.add_child(mslider)
		group_sliders[group_key] = mslider
	main_music_slider = group_sliders["Music"]
	main_sfx_slider = group_sliders["SFX"]
	# Six bus sliders (Music/Combat/Magic/Environment/UI/Dragons).
	# music_vol_slider/sfx_vol_slider keep pointing at Music/Combat for
	# any legacy reference; levels persist per bus in settings.cfg.
	for bus_name in ["Music", "Combat", "Magic", "Environment", "UI", "Dragons"]:
		var lab = _label("", 19)
		sv.add_child(lab)
		opt_labels["vol_" + bus_name] = lab
		var slider = HSlider.new()
		slider.min_value = 0.0
		slider.max_value = 1.0
		slider.step = 0.05
		slider.custom_minimum_size = Vector2(300, 36)
		slider.layout_direction = Control.LAYOUT_DIRECTION_LTR
		slider.value_changed.connect(func(val: float) -> void:
			_on_volume_changed(1.0 - val, bus_name))
		sv.add_child(slider)
		bus_sliders[bus_name] = slider
	music_vol_slider = bus_sliders["Music"]
	sfx_vol_slider = bus_sliders["Combat"]
	outer.add_child(close_b) # pinned below the scroll area, always visible
	settings_panel.visible = false
	_fit_settings_panel()
	get_tree().root.size_changed.connect(_fit_settings_panel)
	# Royal update notice (hidden unless update_manager finds one)
	update_panel = _panel()
	(update_panel.get_theme_stylebox("panel") as StyleBoxFlat).bg_color = Color(0.03, 0.05, 0.11, 0.97)
	_centered(update_panel)
	var uv = VBoxContainer.new()
	uv.add_theme_constant_override("separation", 12)
	update_panel.add_child(uv)
	opt_labels["update_title"] = _label("", 28, Color(0.95, 0.80, 0.42))
	uv.add_child(opt_labels["update_title"])
	update_label = _label("", 19)
	update_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	update_label.custom_minimum_size = Vector2(460, 90)
	uv.add_child(update_label)
	update_progress = ProgressBar.new()
	update_progress.min_value = 0.0
	update_progress.max_value = 100.0
	update_progress.custom_minimum_size = Vector2(460, 28)
	update_progress.visible = false
	uv.add_child(update_progress)
	var urow = HBoxContainer.new()
	urow.add_theme_constant_override("separation", 10)
	urow.alignment = BoxContainer.ALIGNMENT_CENTER
	uv.add_child(urow)
	update_now_btn = _style_btn(Button.new())
	update_now_btn.pressed.connect(_on_update_now)
	urow.add_child(update_now_btn)
	update_later_btn = _style_btn(Button.new())
	update_later_btn.pressed.connect(func() -> void:
		update_panel.visible = false
		for key in menu_buttons:
			if menu_buttons[key] is Button:
				menu_buttons[key].disabled = false)
	urow.add_child(update_later_btn)
	update_panel.visible = false
	# Arena select: 8 cards, live preview behind the (translucent) panel
	arena_select_panel = _panel()
	var asb = arena_select_panel.get_theme_stylebox("panel") as StyleBoxFlat
	asb.bg_color = Color(0.03, 0.05, 0.11, 0.80)
	_centered(arena_select_panel)
	var av = VBoxContainer.new()
	av.add_theme_constant_override("separation", 10)
	arena_select_panel.add_child(av)
	opt_labels["arena_title"] = _label("", 30, Color(0.95, 0.80, 0.42))
	av.add_child(opt_labels["arena_title"])
	var grid = GridContainer.new()
	grid.name = "ArenaGrid"
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	av.add_child(grid)
	for aid in ARENAS.size():
		var card = PanelContainer.new()
		var csb = StyleBoxFlat.new()
		csb.bg_color = Color(0.05, 0.08, 0.16, 0.92)
		csb.border_color = Color(0.45, 0.38, 0.20)
		csb.set_border_width_all(2)
		csb.set_corner_radius_all(12)
		csb.content_margin_left = 10
		csb.content_margin_right = 10
		csb.content_margin_top = 10
		csb.content_margin_bottom = 10
		card.add_theme_stylebox_override("panel", csb)
		var cv = VBoxContainer.new()
		cv.add_theme_constant_override("separation", 6)
		card.add_child(cv)
		var tex_rect = TextureRect.new()
		tex_rect.texture = load("res://assets/" + ARENAS[aid].tex + ".webp")
		tex_rect.custom_minimum_size = Vector2(216, 104)
		tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tex_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		cv.add_child(tex_rect)
		var name_l = _label("", 20, Color(0.95, 0.85, 0.55))
		cv.add_child(name_l)
		var desc_l = _label("", 14)
		desc_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc_l.custom_minimum_size = Vector2(216, 40)
		cv.add_child(desc_l)
		var choose_b = _style_btn(Button.new())
		choose_b.add_theme_font_size_override("font_size", 19)
		choose_b.pressed.connect(_select_arena.bind(aid))
		cv.add_child(choose_b)
		grid.add_child(card)
		arena_cards[aid] = {"panel": card, "name": name_l, "desc": desc_l, "choose": choose_b}
	opt_labels["arena_hint"] = _label("", 16, Color(0.80, 0.85, 0.95))
	av.add_child(opt_labels["arena_hint"])
	var arena_close = _style_btn(Button.new())
	arena_close.pressed.connect(_hide_arena_select)
	av.add_child(arena_close)
	menu_buttons["arena_close"] = arena_close
	arena_select_panel.visible = false
	# Arena/dragon tour UI (in addition to the character showcase)
	tour_ui = HBoxContainer.new()
	tour_ui.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	tour_ui.position = Vector2(-260, -64)
	tour_ui.add_theme_constant_override("separation", 12)
	ui.add_child(tour_ui)
	var tour_back = _style_btn(Button.new())
	tour_back.name = "back"
	tour_back.pressed.connect(_hide_arena_tour)
	tour_ui.add_child(tour_back)
	var tour_roar = _style_btn(Button.new())
	tour_roar.name = "roar"
	tour_roar.pressed.connect(_tour_dragon_action)
	tour_ui.add_child(tour_roar)
	tour_ui.visible = false
	_refresh_texts()

func _refresh_texts() -> void:
	title_label.text = tr_key("title")
	if opt_labels.has("menu_sub"):
		opt_labels["menu_sub"].visible = language == "ar"
	for key in ["play_ai", "pass", "settings", "showcase", "arena_tour"]:
		menu_buttons[key].text = str(menu_buttons[key].get_meta("icon", "")) + tr_key(key)
	if menu_buttons.has("exit"):
		menu_buttons["exit"].text = "⏻  " + tr_key("exit")
	menu_panel.layout_direction = Control.LAYOUT_DIRECTION_RTL if language == "ar" else Control.LAYOUT_DIRECTION_LTR
	cam_buttons["zoom_in"].text = "+"
	cam_buttons["zoom_out"].text = "−"
	cam_buttons["cam_up"].text = "▲"
	cam_buttons["cam_down"].text = "▼"
	cam_buttons["cam_left"].text = "◀"
	cam_buttons["cam_right"].text = "▶"
	cam_buttons["cam_reset"].text = "⌂"
	if cam_toggle:
		cam_toggle.text = tr_key("camera") + (" ▾" if cam_expanded else " ▸")
	if moves_toggle:
		moves_toggle.text = tr_key("moves") + (" ▾" if moves_expanded else " ▸")
	opt_labels["arena_title"].text = tr_key("arena_select")
	opt_labels["arena_hint"].text = tr_key("arena_hint")
	menu_buttons["arena_close"].text = tr_key("back")
	var rtl = language == "ar"
	arena_select_panel.layout_direction = Control.LAYOUT_DIRECTION_RTL if rtl else Control.LAYOUT_DIRECTION_LTR
	for aid in arena_cards:
		var card = arena_cards[aid]
		card.name.text = ARENAS[aid]["name_" + language]
		card.desc.text = ARENAS[aid]["desc_" + language]
		card.choose.text = tr_key("chosen") if aid == arena_id else tr_key("choose")
		var csb2 = card.panel.get_theme_stylebox("panel") as StyleBoxFlat
		csb2.border_color = Color(0.95, 0.75, 0.25) if aid == arena_id else Color(0.45, 0.38, 0.20)
		csb2.set_border_width_all(4 if aid == arena_id else 2)
	var group_keys = {"Music": "main_music_vol", "SFX": "vol_group_sfx",
		"Combat": "vol_group_combat", "MagicDragons": "vol_group_magic_dragons"}
	for g in group_sliders:
		opt_labels["group_vol_" + g].text = tr_key(group_keys[g]) \
			+ "  " + str(int(group_volumes[g] * 100.0)) + "%"
		var gsl = group_sliders[g]
		if absf(gsl.value - (1.0 - group_volumes[g])) > 0.001:
			gsl.set_value_no_signal(1.0 - group_volumes[g])
	if opt_labels.has("update_title"):
		opt_labels["update_title"].text = tr_key("update_title")
		update_now_btn.text = tr_key("update_now")
		update_later_btn.text = tr_key("update_later")
	if menu_buttons.has("set_intro_replay"):
		menu_buttons["set_intro_replay"].text = tr_key("intro_replay")
	var vol_keys = {"Music": "music_vol", "Combat": "vol_combat",
		"Magic": "vol_magic", "Environment": "vol_environment",
		"UI": "vol_ui", "Dragons": "vol_dragons"}
	for bus_name in bus_sliders:
		opt_labels["vol_" + bus_name].text = tr_key(vol_keys[bus_name]) \
			+ "  " + str(int(bus_volumes[bus_name] * 100.0)) + "%"
		var slider = bus_sliders[bus_name]
		if absf(slider.value - (1.0 - bus_volumes[bus_name])) > 0.001:
			slider.set_value_no_signal(1.0 - bus_volumes[bus_name])
	if tour_ui:
		tour_ui.get_node("back").text = tr_key("back")
		tour_ui.get_node("roar").text = tr_key("dragon_roar_btn")
	menu_buttons["lang"].text = tr_key("lang")
	opt_labels["faction"].text = tr_key("faction") + (tr_key("light") if human_color == 1 else tr_key("shadow"))
	opt_labels["arena"].text = tr_key("arena") + ARENAS[arena_id]["name_" + language]
	opt_labels["diff"].text = tr_key("diff") + str(difficulty) + " / 4"
	opt_labels["promote"].text = tr_key("promote")
	for key in ["queen", "rook", "bishop", "knight"]:
		menu_buttons["promo_" + key].text = tr_key(key)
	opt_labels["pause_title"].text = tr_key("pause")
	opt_labels["settings_title"].text = tr_key("settings")
	for key in ["pause", "draw", "resign"]:
		menu_buttons["hud_" + key].text = tr_key(key)
	menu_buttons["over_restart"].text = tr_key("restart")
	menu_buttons["over_menu"].text = tr_key("menu")
	menu_buttons["pause_resume"].text = tr_key("resume")
	menu_buttons["pause_restart"].text = tr_key("restart")
	menu_buttons["pause_settings"].text = tr_key("settings")
	menu_buttons["pause_menu"].text = tr_key("menu")
	menu_buttons["set_quality"].text = tr_key("quality") + _quality_label()
	settings_panel.layout_direction = Control.LAYOUT_DIRECTION_RTL \
		if language == "ar" else Control.LAYOUT_DIRECTION_LTR
	menu_buttons["set_fx_particles"].text = tr_key("fx_particles") + ["Low", "Medium", "High"][fx_particles]
	menu_buttons["set_fx_shadows"].text = tr_key("fx_shadows") + ["Off", "Medium", "High"][fx_shadows]
	menu_buttons["set_fx_effects"].text = tr_key("fx_effects") + ["Low", "Medium", "High"][fx_effects]
	menu_buttons["set_sound"].text = tr_key("sound") + (tr_key("on") if sound_on else tr_key("off"))
	menu_buttons["set_music"].text = tr_key("music") + (tr_key("on") if music_on else tr_key("off"))
	menu_buttons["set_haptics"].text = tr_key("haptics") + (tr_key("on") if haptics_on else tr_key("off"))
	menu_buttons["set_lang"].text = tr_key("lang")
	menu_buttons["set_close"].text = tr_key("close")
	_update_status()

func _show_menu() -> void:
	game_active = false
	_cinematic_active = false
	tour_active = false
	auto_orbit = true
	menu_panel.visible = true
	hud.visible = false
	over_panel.visible = false
	pause_panel.visible = false
	if arena_select_panel: arena_select_panel.visible = false
	if tour_ui: tour_ui.visible = false
	if camera:
		_cam_tween_to(yaw, 0.72, 23.6, 0.8) # smooth return, no camera snap
	_play_music("menu")
	if engine == null:
		engine = ChessEngine.new()
		_spawn_all_pieces()

func _on_menu_button(key: String) -> void:
	sfx("select")
	match key:
		"play_ai": _start_game("ai")
		"pass": _start_game("pass")
		"settings": _open_settings()
		"showcase": _show_showcase()
		"arena_tour": _show_arena_tour()
		"lang":
			language = "en" if language == "ar" else "ar"
			_save_settings()
			_refresh_texts()
		"exit": get_tree().quit()

func _on_option_button(key: String) -> void:
	sfx("select")
	match key:
		"faction": human_color = -human_color
		"arena": _show_arena_select()
		"diff":
			difficulty = difficulty % 4 + 1
			_save_settings()
	_refresh_texts()

func _on_settings_button(key: String) -> void:
	match key:
		"quality":
			_cycle_quality()
			_rebuild_arena()
		"fx_particles":
			fx_particles = (fx_particles + 1) % 3
			_apply_fx_settings()
		"fx_shadows":
			fx_shadows = (fx_shadows + 1) % 3
			_apply_fx_settings()
		"fx_effects":
			fx_effects = (fx_effects + 1) % 3
			_apply_fx_settings()
		"sound":
			sound_on = not sound_on
			if audio: audio.set_sfx_enabled(sound_on)
		"music":
			music_on = not music_on
			if audio:
				audio.set_music_enabled(music_on)
				if music_on and audio.current_music() == "":
					_play_music("match" if game_active else "menu")
		"haptics":
			haptics_on = not haptics_on
			if haptics_on: _haptic(30)
		"intro_replay":
			settings_panel.visible = false
			_epic_play_intro()
			return
		"lang": language = "en" if language == "ar" else "ar"
	_save_settings()
	_refresh_texts()
	sfx("select")

## Main sliders (epic): music <-> Music bus only; effects scales the
## five effect buses (Combat/Magic/Environment/UI/Dragons)
## proportionally, preserving their relative balance. Fully
## independent: moving one never changes the other (asserted in tests).
const SFX_BUSES = ["Combat", "Magic", "Environment", "UI", "Dragons"]
const SFX_BUS_RATIO = {"Combat": 1.0, "Magic": 1.0, "Environment": 0.556,
	"UI": 0.889, "Dragons": 0.944}
const GROUP_BUSES = {"Music": ["Music"], "SFX": ["Environment", "UI"],
	"Combat": ["Combat"], "MagicDragons": ["Magic", "Dragons"]}
const GROUP_RATIO = {"Music": 1.0, "Environment": 0.77, "UI": 1.23,
	"Combat": 1.0, "Magic": 1.0, "Dragons": 0.94}
## Royal four-group volume: scales only that group's buses
## proportionally (ratios preserved, restore-from-zero via GROUP_RATIO);
## other groups and their buses are untouched (asserted in tests).
func _on_group_volume_changed(value: float, group: String) -> void:
	if not group_volumes.has(group):
		return
	value = clampf(value, 0.0, 1.0)
	var old: float = group_volumes[group]
	for b in GROUP_BUSES[group]:
		if old > 0.01:
			bus_volumes[b] = clampf(bus_volumes[b] * value / old, 0.0, 1.0)
		else:
			bus_volumes[b] = clampf(GROUP_RATIO[b] * value, 0.0, 1.0)
		if audio: audio.set_bus_volume(b, bus_volumes[b])
	group_volumes[group] = value
	music_volume = bus_volumes["Music"]
	sfx_volume = bus_volumes["Combat"]
	sfx_master = group_volumes["SFX"]
	_save_settings()
	_refresh_texts()

func _on_main_volume_changed(value: float, which: String) -> void:
	value = clampf(value, 0.0, 1.0)
	if which == "music":
		bus_volumes["Music"] = value
		music_volume = value
		if audio: audio.set_bus_volume("Music", value)
	else:
		if sfx_master > 0.01:
			var factor = value / sfx_master
			for b in SFX_BUSES:
				bus_volumes[b] = clampf(bus_volumes[b] * factor, 0.0, 1.0)
		else:
			for b in SFX_BUSES:
				bus_volumes[b] = clampf(SFX_BUS_RATIO[b] * value, 0.0, 1.0)
		sfx_master = value
		sfx_volume = bus_volumes["Combat"]
		if audio:
			for b in SFX_BUSES:
				audio.set_bus_volume(b, bus_volumes[b])
	_save_settings()
	_refresh_texts()

func _on_volume_changed(value: float, bus_name: String) -> void:
	# Legacy slider names from the Ultimate phase still accepted.
	bus_name = {"music": "Music", "sfx": "Combat"}.get(bus_name, bus_name)
	if not bus_volumes.has(bus_name):
		return
	bus_volumes[bus_name] = value
	music_volume = bus_volumes["Music"]
	sfx_volume = bus_volumes["Combat"]
	if bus_name == "Combat":
		sfx_master = value # legacy key tracks detailed Combat
	for g in GROUP_BUSES:
		if bus_name in GROUP_BUSES[g]:
			group_volumes[g] = clampf(value / GROUP_RATIO[bus_name], 0.0, 1.0)
	if audio: audio.set_bus_volume(bus_name, value)
	_save_settings()
	_refresh_texts()

# ---------- royal in-game update ----------
## Loads ultimate/update_manager.gd if present; absent/empty URL or
## offline simply never shows a notice and never blocks play.
func _royal_start_update_check() -> void:
	if "--script" in OS.get_cmdline_args():
		return
	var path := "res://ultimate/update_manager.gd"
	if not ResourceLoader.exists(path):
		return
	update_manager = load(path).new()
	add_child(update_manager)
	update_manager.update_available.connect(_on_update_available)
	update_manager.download_progress.connect(
		func(_recv: int, _total: int, ratio: float) -> void:
			update_progress.visible = true
			update_progress.value = ratio * 100.0)
	update_manager.download_finished.connect(func(apk_path: String) -> void:
		# SHA-256 already verified fail-closed inside the manager;
		# this only opens the official Android installer (no silent install).
		update_manager.open_installer(apk_path))
	var on_fail := func(_msg: String) -> void:
		if update_panel.visible:
			update_label.text = tr_key("update_failed")
		update_progress.visible = false
	update_manager.download_failed.connect(on_fail)
	update_manager.install_failed.connect(on_fail)
	# Empty placeholder URL / offline: check reports and returns,
	# never blocks or crashes play.
	update_manager.check_for_updates()

func _on_update_available(info: Dictionary) -> void:
	update_label.text = str(info.get("version_name", "")) + "\n" \
		+ str(info.get("release_notes", ""))
	var force := bool(info.get("force_update", false))
	update_later_btn.visible = not force
	for key in menu_buttons:
		if menu_buttons[key] is Button:
			menu_buttons[key].disabled = force
	update_panel.visible = true
	_refresh_texts()

func _on_update_now() -> void:
	update_label.text = tr_key("update_downloading")
	update_progress.visible = true
	update_progress.value = 0.0
	if update_manager:
		update_manager.download_update()

# ---------- arena select / tour / camera ----------
# Safe orbit (measured against every arena's geometry): horizontal radius
# ~20 m stays INSIDE the prop ring (corner towers r28.3, trees/canopy and
# sky islands inner edge ~20.5, mid backdrop planes r32.5, legacy walls
# r34), height ~8.8 m clears braziers/pillars; raised look target + wider
# FOV keep the whole board and the circling dragon (r~30, h~16.5) framed.
# The old tour path (pitch 0.22, distance 36, radius 35.1) flew through
# the legacy walls and the new arenas' mid layer - seconds of dark screen.
const TOUR_PITCH := 0.30
const TOUR_DIST := 20.9
const TOUR_LOOK_Y := 2.6
const TOUR_FOV := 54.0

func _show_arena_select() -> void:
	menu_panel.visible = false
	arena_select_panel.visible = true
	auto_orbit = true # slow live preview orbit behind the panel
	_cam_tween_to(yaw, TOUR_PITCH, TOUR_DIST, 0.8, TOUR_LOOK_Y, TOUR_FOV)
	_refresh_texts()

func _hide_arena_select() -> void:
	arena_select_panel.visible = false
	menu_panel.visible = true
	_cam_tween_to(yaw, 0.72, 23.6, 0.8)
	_refresh_texts()

func _select_arena(aid: int) -> void:
	arena_id = clampi(aid, 0, ARENAS.size() - 1)
	_rebuild_arena() # live preview: arena + dragon rebuild behind the panel
	_save_settings()
	auto_orbit = true
	if arena_select_panel and arena_select_panel.visible:
		_cam_tween_to(yaw, TOUR_PITCH, TOUR_DIST, 0.8, TOUR_LOOK_Y, TOUR_FOV)
	sfx("select")
	_refresh_texts()

func _show_arena_tour() -> void:
	tour_active = true
	menu_panel.visible = false
	hud.visible = false
	tour_ui.visible = true
	auto_orbit = true
	_cam_tween_to(yaw, TOUR_PITCH, TOUR_DIST, 1.0, TOUR_LOOK_Y, TOUR_FOV)
	_tour_dragon_action()

func _hide_arena_tour() -> void:
	tour_active = false
	tour_ui.visible = false
	_cam_tween_to(0.0, 0.72, 23.6, 0.8)
	_show_menu()

func _tour_dragon_action() -> void:
	if not dragons.is_empty():
		sfx("dragon_roar", 0.8)
		sfx("dragon_flyby", 0.5)
		for d in dragons:
			d.breathe(2.2)

func _cam_tween_to(yaw_t: float, pitch_t: float, dist_t: float, dur := 0.45,
		look_y_t := 0.7, fov_t := 46.0, target_t := Vector3.ZERO) -> void:
	if cam_tween and cam_tween.is_valid():
		cam_tween.kill()
	cam_tween = create_tween().set_parallel(true)
	# Shortest arc: never spin the long way round to reach a framing yaw.
	var yaw_goal = yaw + wrapf(yaw_t - yaw, -PI, PI)
	cam_tween.tween_property(self, "yaw", yaw_goal, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	cam_tween.tween_property(self, "pitch", clampf(pitch_t, 0.18, 1.25), dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	cam_tween.tween_property(self, "distance", clampf(dist_t, 8.0, 48.0), dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	cam_tween.tween_property(self, "cam_target", Vector3(target_t.x, look_y_t, target_t.z), dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if camera:
		cam_tween.tween_property(camera, "fov", fov_t, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

func cam_zoom(factor: float) -> void:
	auto_orbit = false
	_cam_tween_to(yaw, pitch, distance * factor)

func cam_pitch_by(delta_pitch: float) -> void:
	auto_orbit = false
	_cam_tween_to(yaw, pitch + delta_pitch, distance)

func cam_yaw_by(delta_yaw: float) -> void:
	auto_orbit = false
	_cam_tween_to(yaw + delta_yaw, pitch, distance)

func cam_reset() -> void:
	var home_yaw = 0.0
	if game_active and mode == "ai" and human_color == -1:
		home_yaw = PI
	auto_orbit = not game_active
	_cam_tween_to(home_yaw, 0.72, 23.6, 0.6)

func _on_cam_button(key: String) -> void:
	if busy or _cinematic_active:
		return # cinematic capture owns the camera while it runs
	sfx("ui_click", 0.6)
	match key:
		"zoom_in": cam_zoom(0.82)
		"zoom_out": cam_zoom(1.22)
		"cam_up": cam_pitch_by(0.16)
		"cam_down": cam_pitch_by(-0.16)
		"cam_left": cam_yaw_by(0.45)
		"cam_right": cam_yaw_by(-0.45)
		"cam_reset": cam_reset()

func _on_hud_button(key: String) -> void:
	if not game_active or busy: return
	match key:
		"pause": pause_panel.visible = true
		"resign":
			var loser = engine.turn if mode == "pass" else human_color
			_end_game(-loser, tr_key("resigned"))
		"draw":
			if mode == "pass":
				_end_game(0, tr_key("drawn"))
			elif engine.evaluate() * human_color >= -50:
				_end_game(0, tr_key("drawn"))
			else:
				sfx("check")

func _on_pause_button(key: String) -> void:
	match key:
		"resume": pause_panel.visible = false
		"restart":
			pause_panel.visible = false
			_start_game(mode)
		"settings": _open_settings()
		"menu":
			pause_panel.visible = false
			_show_menu()

func _on_over_button(key: String) -> void:
	over_panel.visible = false
	if key == "restart":
		_start_game(mode)
	else:
		_show_menu()

func _on_promo_button(key: String) -> void:
	var promo = {"queen": 5, "rook": 4, "bishop": 3, "knight": 2}[key]
	for m in pending_promo:
		if m.promo == promo:
			promo_panel.visible = false
			pending_promo.clear()
			_execute_move(m)
			return

# ---------- game flow ----------
func _start_game(m: String) -> void:
	mode = m
	engine = ChessEngine.new()
	clocks = {1: 600.0, -1: 600.0}
	san_list.clear()
	selected = -1
	busy = false
	game_active = true
	_cinematic_active = false
	auto_orbit = false
	menu_panel.visible = false
	over_panel.visible = false
	hud.visible = true
	_epic_clear_ground_damage() # fresh board, no old battle scars
	_spawn_all_pieces()
	_clear_highlights()
	last_move_from = -1
	last_move_to = -1
	check_square = -1
	_refresh_persistent_indicators()
	var home_yaw = 0.0 if (mode == "pass" or human_color == 1) else PI
	cam_expanded = false
	moves_expanded = false
	if cam_grid: cam_grid.visible = false
	if moves_label: moves_label.visible = false
	# Smooth glide from menu/tour framing into the match view (no snap).
	_cam_tween_to(home_yaw, 0.72, 23.6, 0.9)
	_update_camera()
	_refresh_texts()
	_update_status()
	_update_moves_label()
	_play_music("match")
	if mode == "ai" and human_color == -1:
		_ai_turn()

func _update_status() -> void:
	if status_label == null or engine == null: return
	if not game_active:
		status_label.text = ""
		return
	var s = tr_key("white_turn") if engine.turn == 1 else tr_key("black_turn")
	if engine.in_check(engine.turn):
		s += tr_key("check")
	status_label.text = s

func _update_moves_label() -> void:
	var lines = []
	for i in range(0, san_list.size(), 2):
		var line = str(i / 2 + 1) + ". " + san_list[i]
		if i + 1 < san_list.size():
			line += "  " + san_list[i + 1]
		lines.append(line)
	moves_label.text = "\n".join(lines)
	moves_label.scroll_to_line(100000)

func _fmt_clock(sec: float) -> String:
	sec = maxf(sec, 0.0)
	return "%d:%02d" % [int(sec) / 60, int(sec) % 60]

func _end_game(winner: int, reason: String) -> void:
	_haptic(120)
	game_active = false
	busy = false
	var text = reason + "\n"
	if winner == 1:
		text += tr_key("light_wins")
	elif winner == -1:
		text += tr_key("shadow_wins")
	over_label.text = text
	over_panel.visible = true
	if winner == 0:
		sfx("check")
	elif mode == "pass" or winner == human_color:
		sfx("victory_fanfare")
	else:
		sfx("defeat")
	if winner != 0:
		for sq in piece_nodes:
			if sign(engine.board[sq]) == winner and is_instance_valid(piece_nodes[sq]):
				var n = piece_nodes[sq]
				_set_state(n, "victory") # pose + bob driven in _process
				var tw = create_tween()
				tw.tween_interval(2.6 + randf() * 0.4)
				# Capture the instance id, not the node: restarting a game
				# within the interval frees the pieces, and a lambda that
				# captured the node itself errors ("Lambda capture freed")
				# before its is_instance_valid guard can run.
				var nid = n.get_instance_id()
				var home_sq = sq
				tw.tween_callback(func():
					var node = instance_from_id(nid)
					if node != null and is_instance_valid(node):
						node.position.y = piece_base_y.get(home_sq, 0.12)
						_set_state(node, "idle"))

func _after_move() -> void:
	_update_status()
	_update_moves_label()
	var st = engine.game_status()
	if st.over:
		if st.reason == "checkmate":
			# Kingdom-collapse cinematic, exclusively from this real
			# engine checkmate result; then the normal end panel.
			var winner = -engine.turn
			await _epic_checkmate_scene(winner)
			_end_game(winner, tr_key("mate"))
		elif st.reason == "stalemate":
			_end_game(0, tr_key("stalemate"))
		else:
			_end_game(0, tr_key("drawn"))
		return
	if engine.in_check(engine.turn):
		sfx("check")
	if mode == "ai" and engine.turn != human_color:
		_ai_turn()

func _ai_turn() -> void:
	busy = true
	status_label.text = tr_key("thinking")
	await get_tree().create_timer(0.35).timeout
	var m = engine.best_move(difficulty)
	busy = false
	if not m.is_empty() and game_active:
		_execute_move(m)

func _execute_move(m: Dictionary) -> void:
	if busy or not game_active: return
	busy = true
	_clear_highlights()
	selected = -1
	var is_capture = m.capture != 0 or m.ep
	var attacker = piece_nodes.get(m.from)
	var victim_sq = m.to
	if m.ep:
		victim_sq = m.to - sign(m.piece) * 8
	var victim = piece_nodes.get(victim_sq) if is_capture else null
	var san = engine.make_move(m)
	san_list.append(san)
	last_move_from = m.from
	last_move_to = m.to
	check_square = engine.king_square(engine.turn) if engine.in_check(engine.turn) else -1
	_refresh_persistent_indicators()
	# update node registry
	piece_nodes.erase(m.from)
	if is_capture:
		piece_nodes.erase(victim_sq)
	piece_nodes[m.to] = attacker
	if piece_profile.has(m.from):
		piece_profile[m.to] = piece_profile[m.from]
		piece_profile.erase(m.from)
	if m.castle != "":
		var home = 0 if sign(m.piece) == 1 else 56
		var rook_from = home + 7 if m.to == home + 6 else home + 0
		var rook_to = home + 5 if m.to == home + 6 else home + 3
		var rook = piece_nodes.get(rook_from)
		piece_nodes.erase(rook_from)
		piece_nodes[rook_to] = rook
		if piece_profile.has(rook_from):
			piece_profile[rook_to] = piece_profile[rook_from]
			piece_profile.erase(rook_from)
		if rook:
			sfx("castle")
			_tween_to(rook, sq_to_pos(rook_to), 0.6)
	if is_capture and victim:
		await _cinematic_capture(attacker, victim, m)
	else:
		await _animate_move(attacker, m)
	if m.promo != 0 and attacker:
		# swap regalia for promoted type
		var pos = attacker.position
		attacker.queue_free()
		_spawn_piece(m.to, engine.board[m.to])
		piece_nodes[m.to].position = pos
		sfx("promote")
		_burst(pos + Vector3(0, 1.0, 0), Color(0.9, 0.75, 0.3))
	busy = false
	_after_move()

func _animate_move(node: Node3D, m: Dictionary) -> void:
	if node == null: return
	var is_knight = absi(m.piece) == 2
	var target = sq_to_pos(m.to)
	node.look_at(Vector3(target.x, node.position.y, target.z), Vector3.UP)
	node.rotate_y(PI)
	var start = node.position
	var dist_m = start.distance_to(target)
	# Run for knights and long moves, walk otherwise (state machine states).
	var state = "run" if (is_knight or dist_m >= 6.0) else "walk"
	_set_state(node, state)
	var dur = 0.85 if is_knight else clampf(dist_m / (9.0 if state == "run" else 5.5), 0.45, 1.35)
	var cls: String = node.get_meta("anim_class", "armored")
	var speed = AP.STATE_MOTION[state].speed
	var bob = AP.STATE_MOTION[state].bob
	var t = 0.0
	var ph = 0.0
	var step_mark = 0.0
	while t < dur:
		var delta = get_process_delta_time()
		t += delta
		ph += delta * speed
		var k = clampf(t / dur, 0.0, 1.0)
		node.position = start.lerp(target, k)
		node.position.y = start.y + (sin(k * PI) * 0.55 if is_knight else absf(sin(ph)) * bob)
		node.rotation.z = sin(ph) * 0.04
		if is_knight: # airborne tuck pose over the leap arc
			_apply_pose(node, AP.state_pose("jump", k * PI, cls))
		else:
			_apply_pose(node, AP.state_pose(state, ph, cls)) # safe joint limits
		if ph - step_mark >= PI:
			step_mark = ph
			sfx("move_step", 0.35)
		await get_tree().process_frame
	node.position = target
	node.rotation = Vector3(0, deg_to_rad(0.0 if sign(m.piece) == 1 else 180.0), 0)
	_set_state(node, "idle")
	sfx("move_step", 0.7)
	_haptic(25)

# ---------- automatic duel framing ----------
# Root cause of the disappearing edge attacks (measured on the pre-fix
# build, tools-master/evidence/probe-before-old-formula.log): the old
# cinematic camera orbited the BOARD CENTRE (fixed look target) with
# yaw=atan2(mid.x,mid.z)+0.6, so 13/15 edge/corner/ranged duels projected
# outside the viewport (corner melee screen_x [-0.81,0.23], y up to 1.66).
# Fix: the look target moves to the duel midpoint and yaw/pitch/distance
# are solved by projecting attacker+victim bound points (body+weapon
# height, strike position, projectile path) until every point sits inside
# the viewport with margin, whatever the player's camera was before.
const DUEL_MARGIN_X := 0.80 # |NDC| limit -> >=10% screen margin each side (queen sky-cloud duel measured x=0.027 at 0.86)
const DUEL_MARGIN_Y := 0.80 # |NDC| limit -> >=10% top/bottom (HUD clearance)
const DUEL_HALF_W := 0.85 # billboard half-width + weapon swing, metres
const DUEL_TOP := 3.25 # tallest piece (shadow king 2.86m) + leap/weapon raise

func _duel_points(a_pos: Vector3, v_pos: Vector3, ranged: bool, arc: float) -> Array:
	var pts: Array = []
	var centres: Array = [a_pos, v_pos]
	if not ranged:
		var dir = a_pos - v_pos
		dir.y = 0.0
		if dir.length() > 0.01:
			centres.append(v_pos + dir.normalized() * 0.85) # strike position
	for c in centres:
		for dx in [-DUEL_HALF_W, DUEL_HALF_W]:
			for dz in [-DUEL_HALF_W, DUEL_HALF_W]:
				for y in [0.05, DUEL_TOP]:
					pts.append(Vector3(c.x + dx, y, c.z + dz))
	if ranged:
		for k in [0.25, 0.5, 0.75]: # projectile path samples (launch->impact)
			var pp = a_pos.lerp(v_pos, k)
			pp.y = lerpf(2.05, 0.95, k) + sin(k * PI) * arc
			pts.append(pp + Vector3(0, 0.4, 0))
			pts.append(pp + Vector3(0, -0.4, 0))
	return pts

## Camera world position for an orbit state, with the backdrop guard on the
## ABSOLUTE horizontal radius (the look target may sit at a board edge).
func _camera_pos_for(target: Vector3, yaw_v: float, pitch_v: float, dist_v: float) -> Vector3:
	var offset = Vector3(sin(yaw_v) * cos(pitch_v), sin(pitch_v), cos(yaw_v) * cos(pitch_v)) * dist_v
	var t2 = Vector2(target.x, target.z)
	var o2 = Vector2(offset.x, offset.z)
	if (t2 + o2).length() > 30.5 and o2.length() > 0.001:
		# Solve |t + s*o| = 30.5 for s in (0,1]: pull in along the offset.
		var qa = o2.dot(o2)
		var qb = 2.0 * t2.dot(o2)
		var qc = t2.dot(t2) - 30.5 * 30.5
		var disc = maxf(qb * qb - 4.0 * qa * qc, 0.0)
		var sc = clampf((-qb + sqrt(disc)) / (2.0 * qa), 0.15, 1.0)
		offset.x *= sc
		offset.z *= sc
	return target + offset

## Project bound points to NDC for a candidate camera; ok = all inside margin.
func _ndc_extents(points: Array, cam_pos: Vector3, target: Vector3, fov_deg: float, aspect: float) -> Dictionary:
	var forward = (target - cam_pos).normalized()
	var right = forward.cross(Vector3.UP).normalized()
	var up2 = right.cross(forward)
	var tan_v = tan(deg_to_rad(fov_deg) * 0.5)
	var tan_h = tan_v * aspect
	var max_x := 0.0
	var max_y := 0.0
	var min_depth := 999.0
	for pt in points:
		var rel: Vector3 = pt - cam_pos
		var depth = rel.dot(forward)
		min_depth = minf(min_depth, depth)
		if depth < 0.3:
			return {"ok": false, "max_x": 9.0, "max_y": 9.0, "min_depth": depth}
		max_x = maxf(max_x, absf(rel.dot(right)) / (depth * tan_h))
		max_y = maxf(max_y, absf(rel.dot(up2)) / (depth * tan_v))
	return {"ok": max_x <= DUEL_MARGIN_X and max_y <= DUEL_MARGIN_Y,
		"max_x": max_x, "max_y": max_y, "min_depth": min_depth}

## Solve a framing that contains the whole duel with margin. Yaw is
## perpendicular to the duel axis (both fighters side by side), on the
## side nearest the player's current camera, tilted 0.28 rad for depth;
## distance grows from a cinematic minimum until the projection fits.
func _frame_duel(a_pos: Vector3, v_pos: Vector3, ranged: bool, arc := 0.6) -> Dictionary:
	var mid = (a_pos + v_pos) * 0.5
	var target = Vector3(mid.x, 1.35, mid.z)
	var axis = v_pos - a_pos
	axis.y = 0.0
	var duel = axis.length()
	axis = axis.normalized() if duel > 0.01 else Vector3(0, 0, -1)
	var best_yaw: float = yaw
	var best_diff := 999.0
	for perp in [Vector2(axis.z, -axis.x), Vector2(-axis.z, axis.x)]:
		var cand = atan2(perp.x, perp.y)
		var diff = absf(wrapf(cand - yaw, -PI, PI))
		if diff < best_diff:
			best_diff = diff
			best_yaw = cand
	var tilt = 0.28 if wrapf(yaw - best_yaw, -PI, PI) >= 0.0 else -0.28
	var yaw_goal = best_yaw + tilt
	# Slightly higher than the first master framing (0.48-0.60): at low
	# pitch the sky/void showed under the board edge in corner duels.
	var pitch_goal = clampf(0.52 + duel * 0.010, 0.54, 0.66)
	var fov_goal := 46.0
	var vp_size = get_viewport().get_visible_rect().size
	var aspect = vp_size.x / vp_size.y if vp_size.y > 1.0 else 16.0 / 9.0
	var points = _duel_points(a_pos, v_pos, ranged, arc)
	var dist = clampf(duel * 0.72 + 6.5, 10.5, 27.0)
	var ext := {}
	for i in 48:
		var pos = _camera_pos_for(target, yaw_goal, pitch_goal, dist)
		ext = _ndc_extents(points, pos, target, fov_goal, aspect)
		if ext.ok or dist >= 31.0:
			break
		var ratio = maxf(ext.max_x / DUEL_MARGIN_X, ext.max_y / DUEL_MARGIN_Y)
		dist = minf(dist * maxf(ratio * 1.02, 1.03), 31.0)
	return {"target": target, "yaw": yaw_goal, "pitch": pitch_goal,
		"distance": dist, "fov": fov_goal, "extents": ext, "points": points.size()}

func _cinematic_capture(attacker: Node3D, victim: Node3D, m: Dictionary) -> void:
	if attacker == null or victim == null:
		return
	fx_nodes.append(victim) # keep its SubViewport rendering through hit/death
	var saved_yaw = yaw
	var saved_pitch = pitch
	var saved_dist = distance
	var saved_target = cam_target
	var saved_fov = camera.fov if camera else 46.0
	var profile = piece_profile.get(m.to, "slash")
	_victim_weight = _weight_of(m.capture if m.capture != 0 else 1)
	var ranged = AP.is_ranged(profile)
	var arc = float(AP.projectile_for(profile).get("arc", 0.6)) if ranged else 0.0
	# Epic attacks: knight spear / rook bomb / bishop / queen all strike
	# from their own square with a travelling effect, so frame the path.
	var epic_kind: String = EPIC_POSES.get(attacker.get_meta("tex_name", ""), "")
	if epic_kind != "" and profile in EPIC_PROFILES:
		ranged = profile != "king"
		arc = {"lance": 0.75, "rook": 1.35, "magic": 0.85,
			"queen": 0.0, "king": 0.0}[profile]
	# Automatic framing: look target glides to the duel midpoint and the
	# orbit is solved so attacker+victim+weapon+projectile path all stay
	# inside the viewport with margin, from any prior player camera.
	_cinematic_active = true
	if cam_tween and cam_tween.is_valid(): cam_tween.kill()
	var frame = _frame_duel(attacker.position, victim.position, ranged, arc)
	if epic_kind != "" and profile in EPIC_PROFILES:
		# Review fix: epic duels were framed too far/high (effects read
		# tiny, queen cloud cropped behind the board/HUD). Lower pitch
		# gives sky above the board; closer distance makes the drawn
		# effects readable. Queen framing explicitly contains queen +
		# victim + storm cloud (cloud centre y=4.55, top ~4.9).
		frame.pitch = 0.23 if profile == "queen" else 0.34
		frame.distance = frame.distance * (0.88 if profile == "queen" else 0.84)
		if profile == "queen":
			frame.target.y = 2.75
			frame.distance = clampf(frame.distance, 10.5, 17.5)
	_duel_base_target = frame.target
	var tw = create_tween()
	tw.set_parallel(true)
	tw.tween_property(self, "yaw", yaw + wrapf(frame.yaw - yaw, -PI, PI), 0.55).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(self, "pitch", frame.pitch, 0.55).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(self, "distance", frame.distance, 0.55).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(self, "cam_target", frame.target, 0.55).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if camera:
		tw.tween_property(camera, "fov", frame.fov, 0.55).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await tw.finished
	attacker.look_at(Vector3(victim.position.x, attacker.position.y, victim.position.z), Vector3.UP)
	attacker.rotate_y(PI)
	if epic_kind != "" and profile in EPIC_PROFILES:
		pass # epic: prep/throw/bomb/lightning from own square, king lunges inside
	elif ranged:
		pass # queen/bishop/bow/crossbow/spear strike FROM their own square
	elif profile == "slash" and PROOF_POSES.has(attacker.get_meta("tex_name", "")):
		pass # sword pawn proof: raise/coil here, dash inside the attack
	elif profile in COMPLETE_PROFILES and COMPLETE_POSES.has(attacker.get_meta("tex_name", "")):
		pass # pawn-complete melee: prep here, lunge inside the attack
	elif profile == "lance":
		# Knight leaps (horse jump) to striking range
		var strike_pos = victim.position + (attacker.position - victim.position).normalized() * 0.85
		strike_pos.y = attacker.position.y
		await _jump_to(attacker, strike_pos, 0.55, 1.15)
	else:
		var strike_pos2 = victim.position + (attacker.position - victim.position).normalized() * 0.85
		strike_pos2.y = attacker.position.y
		sfx("sword_draw", 0.7)
		await _tween_to(attacker, strike_pos2, 0.45)
	var faction_color = Color(0.35, 0.6, 1.0) if sign(m.piece) == 1 else Color(0.9, 0.2, 0.25)
	await _attack_animation(attacker, victim, profile, faction_color)
	# Victim hit reaction (safe-angle pose), then terminal death. Pawn-proof
	# attacks start the victim's fall AT the impact instant (knockback ->
	# death fall -> sink -> removal runs while the spear returns / the
	# sword recovers); here we only wait for that removal to finish before
	# the attacker advances. Order stays prep -> attack -> impact ->
	# removal -> advance for every capture.
	var proof_fall: bool = profile in ["spear", "slash", "axe", "fast", "crossbow", "mace", "halberd", "lance", "rook", "king", "magic", "queen"] \
		and bool(proof_last.get("fall_started", false)) \
		and (not is_instance_valid(victim)
			or victim.has_meta("proof_fall_started"))
	if proof_fall:
		proof_last["fall_started"] = false
		var guard := 0
		while is_instance_valid(victim) and guard < 900:
			guard += 1
			await get_tree().process_frame
		if is_instance_valid(victim):
			fx_nodes.erase(victim)
			victim.queue_free()
		if true: # removal done (or forced above): attacker advances now
			if profile in ["spear", "slash", "axe", "fast", "crossbow", "mace", "halberd", "lance", "rook", "king", "magic", "queen"]:
				_proof_event("advance")
			var ptarget = sq_to_pos(m.to)
			if profile == "lance":
				await _jump_to(attacker, ptarget, 0.55, 1.05) # horse leap onto the square
			elif profile == "king":
				await _tween_to(attacker, ptarget, 0.5, "run")
			else:
				await _tween_to(attacker, ptarget, 0.45)
			attacker.rotation_degrees.y = 0.0 if sign(m.piece) == 1 else 180.0
			sfx("move_step", 0.7)
			var ptw = create_tween()
			ptw.set_parallel(true)
			ptw.tween_property(self, "yaw", yaw + wrapf(saved_yaw - yaw, -PI, PI), 0.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			ptw.tween_property(self, "pitch", saved_pitch, 0.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			ptw.tween_property(self, "distance", saved_dist, 0.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			ptw.tween_property(self, "cam_target", saved_target, 0.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			if camera:
				ptw.tween_property(camera, "fov", saved_fov, 0.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			await ptw.finished
			_cinematic_active = false
			return
	if victim.has_meta("proof_hit_done"):
		victim.remove_meta("proof_hit_done")
	else:
		await _proof_victim_hit(victim, attacker)
	await get_tree().create_timer(0.30).timeout
	# Fall sound by victim weight, exactly once per victim (meta guard +
	# manager cooldown); capture-complete lands after the body settles.
	if not victim.has_meta("death_sfx_played"):
		victim.set_meta("death_sfx_played", true)
		sfx("fall_" + _victim_weight)
		_haptic(80 if _victim_weight == "heavy" else 55)
		var cap_tw = create_tween()
		cap_tw.tween_interval(0.42)
		cap_tw.tween_callback(func() -> void: sfx("capture_complete", 0.85))
	_set_state(victim, "death")
	_pose_bones(victim, AP.state_pose("death", 0.0, victim.get_meta("anim_class", "armored")), 0.5)
	var fall = create_tween()
	fall.tween_property(victim, "rotation:x", -PI / 2.0, 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_burst(victim.position + Vector3(0, 0.6, 0), faction_color)
	var dust_pos = victim.position
	var dust_tw = create_tween()
	dust_tw.tween_interval(0.52)  # body reaches the ground
	dust_tw.tween_callback(func() -> void: _dust_burst(dust_pos))
	var dtw = create_tween()
	dtw.tween_interval(0.82)
	dtw.tween_property(victim, "position:y", victim.position.y - 0.9, 0.45)
	await dtw.finished
	fx_nodes.erase(victim)
	victim.queue_free()
	# Attacker now moves legally onto the captured square
	if profile in ["spear", "slash", "axe", "fast", "crossbow", "mace", "halberd", "lance", "rook", "king", "magic", "queen"]:
		_proof_event("advance")
	var target = sq_to_pos(m.to)
	await _tween_to(attacker, target, 0.45)
	attacker.rotation_degrees.y = 0.0 if sign(m.piece) == 1 else 180.0
	sfx("move_step", 0.7)
	var tw2 = create_tween()
	tw2.set_parallel(true)
	tw2.tween_property(self, "yaw", yaw + wrapf(saved_yaw - yaw, -PI, PI), 0.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw2.tween_property(self, "pitch", saved_pitch, 0.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw2.tween_property(self, "distance", saved_dist, 0.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw2.tween_property(self, "cam_target", saved_target, 0.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if camera:
		tw2.tween_property(camera, "fov", saved_fov, 0.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await tw2.finished
	_cinematic_active = false

## Real travelling projectile: kind/speed/arc/colour from anim_profiles.
## Lightning is a jagged branching bolt (regenerated segments, never a
## ball); arrow/bolt are detailed models (metal head, shaft, fletching)
## oriented along flight; arcane orb keeps its glowing sphere + trail.
## Cosmetic only — the move was already legal.
var last_projectile_parts := 0 # segment/part count, asserted by tests

func _projectile_typed(spec: Dictionary, from: Vector3, to: Vector3) -> void:
	var kind: String = spec.get("kind", "arcane_orb")
	if kind == "lightning_bolt":
		await _lightning_bolt(spec, from, to)
		return
	var color: Color = spec.get("color", Color.WHITE)
	var radius: float = spec.get("radius", 0.12)
	var arc: float = spec.get("arc", 0.4)
	var speed: float = spec.get("speed", 8.0)
	var bolt = Node3D.new()
	bolt.position = from
	fx_root.add_child(bolt)
	if kind == "thrown_spear":
		_build_thrown_spear(bolt, false)
	elif kind == "arrow" or kind == "bolt":
		_build_arrow(bolt, kind)
	else:
		var core = MeshInstance3D.new()
		var sm3 = SphereMesh.new()
		sm3.radius = radius
		sm3.height = radius * 2.0
		sm3.material = mat(color, 0.2, 0.0, color, 4.0)
		core.mesh = sm3
		bolt.add_child(core)
		last_projectile_parts = 1
	if quality > 0:
		var trail = GPUParticles3D.new()
		trail.amount = [0, 28, 48][quality]
		trail.lifetime = 0.35
		trail.local_coords = false
		var pm = ParticleProcessMaterial.new()
		pm.direction = Vector3(0, 1, 0)
		pm.spread = 40.0
		pm.initial_velocity_min = 0.15
		pm.initial_velocity_max = 0.5
		pm.gravity = Vector3(0, -0.6, 0)
		pm.scale_min = 0.02
		pm.scale_max = 0.05
		trail.process_material = pm
		var quad = QuadMesh.new()
		quad.size = Vector2(0.09, 0.09)
		var qm = StandardMaterial3D.new()
		qm.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
		qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		qm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		qm.albedo_color = color
		qm.albedo_texture = load("res://assets/epic/soft_dot.png")
		qm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		quad.material = qm
		trail.draw_pass_1 = quad
		bolt.add_child(trail)
	if kind == "arcane_orb":
		var glow = OmniLight3D.new()
		glow.light_color = color
		glow.light_energy = 1.3
		glow.omni_range = 4.5
		bolt.add_child(glow)
	projectile_in_flight = true
	last_projectile_kind = kind
	match kind:
		"thrown_spear": sfx("arrow_fly", 0.85)
		"arrow": sfx("arrow_fly", 0.85)
		"bolt": sfx("bolt_fly", 0.85)
		"arcane_orb": sfx("magic_travel", 0.8)
	var dur = clampf(from.distance_to(to) / speed, 0.18, 2.5)
	var bt = 0.0
	var prev = from
	var vel_dir = (to - from).normalized()
	while bt < dur:
		bt += get_process_delta_time()
		var k = clampf(bt / dur, 0.0, 1.0)
		bolt.position = from.lerp(to, k) + Vector3(0, sin(k * PI) * arc, 0)
		if bolt.position.distance_to(prev) > 0.001:
			vel_dir = (bolt.position - prev).normalized()
			bolt.look_at(bolt.position + vel_dir, Vector3.UP)
			if kind == "arrow" or kind == "bolt":
				bolt.rotate_object_local(Vector3(0, 0, 1), bt * 9.0) # fletching spin
		_track_duel_target(bolt.position, from, to, k)
		prev = bolt.position
		await get_tree().process_frame
	if kind == "arrow" or kind == "bolt":
		# Leave the shaft stuck in the victim briefly (visual only).
		var stuck = bolt.duplicate()
		for ch in stuck.get_children():
			if ch is GPUParticles3D or ch is OmniLight3D:
				ch.queue_free()
		fx_root.add_child(stuck)
		stuck.position = to - vel_dir * 0.30
		var stw = create_tween()
		stw.tween_property(stuck, "position", stuck.position + vel_dir * 0.12, 0.10)
		stw.tween_interval(0.45)
		stw.tween_callback(stuck.queue_free)
	projectile_in_flight = false
	if _cinematic_active:
		cam_target = _duel_base_target
	bolt.queue_free()

## Gentle look-target tracking toward the travelling projectile, blended
## by sin(k*PI) so it eases out and back with no jump; amplitude is small
## enough (<=12% of the half-span) to stay inside the framing margin.
func _track_duel_target(pos: Vector3, from: Vector3, to: Vector3, k: float) -> void:
	if not _cinematic_active:
		return
	var shift = pos - (from + to) * 0.5
	shift.y = 0.0
	cam_target = _duel_base_target + shift * 0.12 * sin(k * PI)

## Detailed arrow (bow) / bolt (crossbow): metal head, wooden shaft,
## three fletching fins. Local -Z is the flight direction (look_at).
func _build_arrow(root_node: Node3D, kind: String) -> void:
	var is_bolt = kind == "bolt"
	var shaft_len = 0.62 if is_bolt else 0.88
	var shaft = MeshInstance3D.new()
	var sm = CylinderMesh.new()
	sm.top_radius = 0.040 if is_bolt else 0.028
	sm.bottom_radius = sm.top_radius
	sm.height = shaft_len
	sm.radial_segments = 8
	sm.material = mat(Color(0.42, 0.28, 0.14), 0.85)
	shaft.mesh = sm
	shaft.rotation_degrees.x = 90.0 # cylinder Y axis -> local Z
	root_node.add_child(shaft)
	var head = MeshInstance3D.new()
	var hm = CylinderMesh.new()
	hm.top_radius = 0.0
	hm.bottom_radius = 0.085 if is_bolt else 0.070
	hm.height = 0.20 if is_bolt else 0.24
	hm.radial_segments = 8
	hm.material = mat(Color(0.85, 0.88, 0.93), 0.25, 0.9)
	head.mesh = hm
	head.rotation_degrees.x = -90.0 # cone tip -> local -Z (flight direction)
	head.position.z = -(shaft_len * 0.5 + hm.height * 0.5 - 0.02)
	root_node.add_child(head)
	var fin_color = Color(0.30, 0.45, 0.80) if is_bolt else Color(0.78, 0.16, 0.16)
	for i in 3:
		var holder = Node3D.new()
		holder.rotation.z = TAU * float(i) / 3.0
		var fin = MeshInstance3D.new()
		var fm = BoxMesh.new()
		fm.size = Vector3(0.012, 0.15, 0.24 if not is_bolt else 0.18)
		fm.material = mat(fin_color, 0.7)
		fin.mesh = fm
		fin.position = Vector3(0, 0.075, shaft_len * 0.5 - 0.13)
		holder.add_child(fin)
		root_node.add_child(holder)
	last_projectile_parts = 5 # shaft + head + 3 fins

## Jagged branching lightning: a bright core + translucent glow sleeve per
## segment, midpoints re-jittered every ~45ms, side branches, flickering
## light at the strike head. The head races attacker->victim, the full
## bolt then crackles and fades. Never a travelling ball.
func _lightning_bolt(spec: Dictionary, from: Vector3, to: Vector3) -> void:
	var color: Color = spec.get("color", Color(0.65, 0.85, 1.0))
	var arc: float = spec.get("arc", 0.55)
	var root_node = Node3D.new()
	fx_root.add_child(root_node)
	var core_m = mat(Color(0.94, 0.98, 1.0), 0.2, 0.0, color, 6.0)
	core_m.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
	core_m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var glow_m = mat(Color(color.r, color.g, color.b, 0.35), 0.2, 0.0, color, 3.0)
	glow_m.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
	glow_m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow_m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	var segs: Array = [] # [core_mi, glow_mi] pairs, main then branches
	var mk_seg = func(r_core: float, r_glow: float) -> Array:
		var pair: Array = []
		for cfg in [[r_core, core_m], [r_glow, glow_m]]:
			var mi = MeshInstance3D.new()
			var cm = CylinderMesh.new()
			cm.top_radius = cfg[0]
			cm.bottom_radius = cfg[0]
			cm.height = 1.0
			cm.radial_segments = 6
			cm.material = cfg[1]
			mi.mesh = cm
			mi.visible = false
			root_node.add_child(mi)
			pair.append(mi)
		return pair
	for i in 12:
		segs.append(mk_seg.call(0.035, 0.105))
	for i in 8:
		segs.append(mk_seg.call(0.020, 0.060))
	var head_glow = MeshInstance3D.new()
	var hsm = SphereMesh.new()
	hsm.radius = 0.17
	hsm.height = 0.34
	hsm.material = glow_m
	head_glow.mesh = hsm
	root_node.add_child(head_glow)
	var light = OmniLight3D.new()
	light.light_color = color
	light.light_energy = 2.4
	light.omni_range = 7.0
	light.visible = fx_effects > 0
	root_node.add_child(light)
	projectile_in_flight = true
	last_projectile_kind = "lightning_bolt"
	_env_flash(color)
	last_projectile_parts = segs.size()
	sfx("lightning_travel", 0.75)
	var dur = clampf(from.distance_to(to) / 11.0, 0.40, 1.30)
	var bt = 0.0
	var regen_t = 0.0
	var main_pts: Array = []
	while bt < dur:
		var delta = get_process_delta_time()
		bt += delta
		regen_t -= delta
		var k = clampf(bt / dur, 0.0, 1.0)
		var head_k = clampf(bt / (dur * 0.45), 0.0, 1.0)
		var head_pos = from.lerp(to, head_k) + Vector3(0, sin(head_k * PI) * arc * 0.4, 0)
		head_glow.position = head_pos
		light.position = head_pos
		light.light_energy = randf_range(1.7, 3.2)
		core_m.emission_energy_multiplier = randf_range(4.5, 7.5)
		var fade = clampf((1.0 - k) / 0.25, 0.0, 1.0)
		core_m.albedo_color.a = fade
		glow_m.albedo_color.a = 0.35 * fade * randf_range(0.7, 1.15)
		if regen_t <= 0.0:
			regen_t = 0.045
			main_pts.clear()
			for i in 13:
				var t = float(i) / 12.0
				var tt = t * head_k
				var base = from.lerp(to, tt) + Vector3(0, sin(tt * PI) * arc * 0.4, 0)
				if i > 0 and i < 12:
					var mag = 0.34 * sin(t * PI)
					base += Vector3(randf_range(-1, 1), randf_range(-0.6, 0.6), randf_range(-1, 1)) * mag
				main_pts.append(base)
			for i in 12:
				_place_segment(segs[i], main_pts[i], main_pts[i + 1])
			var bi = 12
			for b in 4: # side branches: 2 tapering segments each
				var src: Vector3 = main_pts[randi_range(2, 10)]
				var dir = (Vector3(randf_range(-1, 1), randf_range(-0.8, 0.4), randf_range(-1, 1))).normalized()
				var mid_b = src + dir * randf_range(0.45, 0.85)
				var end_b = mid_b + (dir + Vector3(randf_range(-0.7, 0.7), randf_range(-0.5, 0.2), randf_range(-0.7, 0.7))).normalized() * randf_range(0.35, 0.7)
				_place_segment(segs[bi], src, mid_b)
				_place_segment(segs[bi + 1], mid_b, end_b)
				bi += 2
		_track_duel_target(head_pos, from, to, k)
		await get_tree().process_frame
	projectile_in_flight = false
	if _cinematic_active:
		cam_target = _duel_base_target
	root_node.queue_free()

func _place_segment(pair: Array, a: Vector3, b: Vector3) -> void:
	var dir = b - a
	var len = dir.length()
	for mi in pair:
		if len < 0.001:
			mi.visible = false
			continue
		mi.visible = true
		mi.transform = Transform3D(Basis(Quaternion(Vector3.UP, dir / len)).scaled(Vector3(1, len, 1)), (a + b) * 0.5)

## Staged attack audio, synced to anim_profiles steps:
## windup ("") -> weapon swing / crossbow mechanism / charge;
## "magic" -> charge (no projectile yet) or launch/strike (projectile);
## "slash" -> swing, bow draw, bow/crossbow release at launch;
## "hit" -> weapon impact + armour layer by victim weight, arrow/bolt
## impact, lightning impact + after-sparks, magic impact.
const PROFILE_WEAPON = {"slash": "sword", "spear": "spear", "axe": "axe",
	"fast": "dagger", "mace": "mace", "halberd": "halberd", "king": "king",
	"rook": "rook", "lance": "lance"}

func _attack_sfx(profile: String, step_sfx: String, has_projectile: bool) -> void:
	var weapon: String = PROFILE_WEAPON.get(profile, "")
	match step_sfx:
		"":
			# Windup step: audible preparation per weapon.
			if profile == "crossbow":
				sfx("crossbow_mechanism", 0.9)
			elif weapon != "":
				sfx(weapon + "_swing", 0.45)
		"magic":
			if has_projectile and profile == "queen":
				sfx("lightning_strike")
				_haptic(45)
			elif has_projectile:
				sfx("magic_launch")
			elif profile == "queen":
				sfx("lightning_charge", 0.9)
			else:
				sfx("magic_charge", 0.9)
		"slash":
			match profile:
				"bow":
					# First slash step is the draw, launch step releases.
					if has_projectile:
						sfx("bow_release")
					else:
						sfx("bow_draw", 0.95)
				"crossbow":
					sfx("crossbow_release")
				_:
					if weapon != "":
						sfx(weapon + "_swing")
					else:
						sfx("sword_swing")
		"hit":
			match profile:
				"bow":
					sfx("arrow_impact")
					sfx("armor_hit_light", 0.6)
				"crossbow":
					sfx("bolt_impact")
					sfx("armor_hit_light", 0.6)
				"queen":
					sfx("lightning_impact")
					var sp_tw = create_tween()
					sp_tw.tween_interval(0.30)
					sp_tw.tween_callback(func() -> void:
						sfx("lightning_sparks_after", 0.8))
					_haptic(60)
				"magic", "mage":
					sfx("magic_impact")
					sfx("armor_hit_" + ("heavy" if _victim_weight == "heavy" else "light"), 0.55)
				_:
					if weapon != "":
						sfx(weapon + "_impact")
					else:
						sfx("sword_impact")
					sfx("armor_hit_" + ("heavy" if _victim_weight == "heavy" else "light"), 0.6)
					if profile in ["king", "rook", "axe", "mace"]:
						_haptic(65)

## Distinct attack per profile from anim_profiles sequences: safe joint
## poses + node motion (lunge/leap/spin/squash). Ranged profiles enter the
## cast state and launch a real projectile from their own square; the
## impact step (fx + hit sound) runs only after the projectile arrives.
func _attack_animation(attacker: Node3D, victim: Node3D, profile: String, faction_color: Color) -> void:
	if not is_instance_valid(attacker) or not is_instance_valid(victim):
		return
	# Pawn proof: spear-throw / sword-slash pose-frame choreography.
	if profile in ["spear", "slash"] and victim != attacker \
			and PROOF_POSES.has(attacker.get_meta("tex_name", "")):
		await _proof_attack(attacker, victim, profile, faction_color)
		return
	# Pawn complete: crossbow/axe/dagger/mace/halberd pose choreography.
	# Kind must match the profile, and the pose choreography (which
	# fells the victim at impact) runs only inside a real cinematic
	# capture; standalone profile execution in tests/showcase keeps
	# the rig fallback sequence and never kills the test victim.
	if profile in COMPLETE_PROFILES and victim != attacker \
			and _cinematic_active \
			and COMPLETE_POSES.get(attacker.get_meta("tex_name", ""), "") \
				.ends_with({"axe": "axe", "fast": "dagger",
					"crossbow": "crossbow", "mace": "mace",
					"halberd": "halberd"}[profile]):
		await _complete_attack(attacker, victim, profile, faction_color)
		return
	# Epic cinematic attacks (knight/rook/king/bishop/queen), real
	# captures only; standalone/showcase keeps the rig fallback.
	if profile in EPIC_PROFILES and victim != attacker and _cinematic_active \
			and EPIC_POSES.has(attacker.get_meta("tex_name", "")):
		await _epic_attack(attacker, victim, profile, faction_color)
		return
	var ranged = AP.is_ranged(profile)
	_set_state(attacker, "attack")
	if ranged:
		_set_state(attacker, "cast")
	var base_rot = attacker.rotation.y
	var base_pos = attacker.position
	var base_scale = attacker.scale
	var dir = victim.position - attacker.position
	dir.y = 0.0
	dir = dir.normalized() if dir.length() > 0.01 else Vector3(0, 0, -1)
	var hit_pos = victim.position + Vector3(0, 0.9, 0)
	for step in AP.attack_sequence(profile):
		if not is_instance_valid(attacker):
			return
		var dur: float = step.dur
		_pose_bones(attacker, step.pose, dur)
		var nd: Dictionary = step.node
		var ntw = create_tween().set_parallel(true)
		var trans = Tween.TRANS_SINE
		var ease = Tween.EASE_IN_OUT
		match step.ease:
			"sine_out": ease = Tween.EASE_OUT
			"quad_in": trans = Tween.TRANS_QUAD; ease = Tween.EASE_IN
			"quad_out": trans = Tween.TRANS_QUAD; ease = Tween.EASE_OUT
		var dest = base_pos + dir * float(nd.forward) + Vector3(0, float(nd.up), 0)
		ntw.tween_property(attacker, "position", dest, dur).set_trans(trans).set_ease(ease)
		ntw.tween_property(attacker, "rotation:x", float(nd.pitch), dur).set_trans(trans).set_ease(ease)
		ntw.tween_property(attacker, "rotation:y", base_rot + float(nd.yaw), dur).set_trans(trans).set_ease(ease)
		ntw.tween_property(attacker, "scale", base_scale * Vector3(1.0, float(nd.squash), 1.0), dur).set_trans(trans).set_ease(ease)
		var proj: Dictionary = step.projectile
		_attack_sfx(profile, step.sfx, not proj.is_empty())
		match step.fx:
			"burst":
				_burst(hit_pos, faction_color)
				if not ranged: _spark_burst(hit_pos)
			"shockwave": _shockwave(victim.position, faction_color); _camera_shake(0.07)
			"both":
				_burst(hit_pos, faction_color)
				if not ranged: _spark_burst(hit_pos)
				_shockwave(victim.position, faction_color)
				_camera_shake(0.08)
			"shake": _camera_shake(0.07)
		if not proj.is_empty():
			_set_state(attacker, "attack") # cast -> attack at launch
			var from = base_pos + Vector3(0, float(proj.from_height), 0)
			var travel = clampf(from.distance_to(hit_pos) / float(proj.speed), 0.18, 2.5)
			await _projectile_typed(proj, from, hit_pos)
			if dur > travel:
				await get_tree().create_timer(dur - travel).timeout
		else:
			await get_tree().create_timer(dur).timeout
	if is_instance_valid(attacker):
		attacker.position = base_pos
		attacker.rotation = Vector3(0, base_rot, 0)
		attacker.scale = base_scale
		_set_state(attacker, "idle")

# ---------- pawn proof: spear throw + sword slash ----------
## Cinematic proof choreography for the spear and sword pawns ONLY (both
## factions). The rig's spatial-slab layers cannot raise/throw a weapon
## (measured safe joint limits tear the sprite), so the attack is played
## with identity-matched pose frames (assets/pawn_proof/, generated from
## the original sprites) on a billboard overlay + node motion + real FX:
## a detailed thrown spear that flies, impacts, and returns to the hand,
## and a dash slash with a drawn pixel-art arc. The rig sprite is hidden
## only during the attack and restored after; idle/walk/other pawns and
## the bow pawn are untouched. Cosmetic only: order is always
## prep -> attack/projectile -> impact -> victim removal -> advance.
const PROOF_POSES = {"light_pawn_1": "light_spear",
	"shadow_pawn_1": "shadow_spear", "light_pawn_0": "light_sword",
	"shadow_pawn_0": "shadow_sword"}
const PROOF_PIXEL = {"light_spear": 0.00230, "shadow_spear": 0.00246,
	"light_sword": 0.00241, "shadow_sword": 0.00224}
# body-centre x fraction per pose (weapon/cloth extend past the body)
const PROOF_ANCHOR = {
	"light_spear": [0.60, 0.58, 0.55, 0.48],
	"shadow_spear": [0.58, 0.55, 0.55, 0.50],
	"light_sword": [0.45, 0.50, 0.45, 0.50],
	"shadow_sword": [0.42, 0.50, 0.45, 0.50]}
var proof_events: Array = [] # ordered scene events, asserted by tests
var proof_last := {}

func _proof_event(ev: String) -> void:
	proof_events.append({"ev": ev, "t": Time.get_ticks_msec()})

func _proof_attack(attacker: Node3D, victim: Node3D, profile: String,
		faction_color: Color) -> void:
	var kind: String = PROOF_POSES[attacker.get_meta("tex_name", "")]
	var shadow := kind.begins_with("shadow")
	# screen side of the victim decides the pose flip (poses face right)
	var flip := false
	if camera and not camera.is_position_behind(attacker.position) \
			and not camera.is_position_behind(victim.position):
		flip = camera.unproject_position(victim.position).x \
			< camera.unproject_position(attacker.position).x
	var rig: Sprite3D = null
	for ch in attacker.get_children():
		if ch is Sprite3D:
			rig = ch
	var overlay := Sprite3D.new()
	overlay.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	overlay.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	overlay.flip_h = flip
	attacker.add_child(overlay)
	if rig:
		rig.visible = false
	var ctx := {"kind": kind, "shadow": shadow, "flip": flip,
		"overlay": overlay, "rig": rig}
	_set_state(attacker, "attack")
	proof_last = {"profile": profile, "kind": kind, "arc_parts": 0}
	if profile == "spear":
		await _proof_spear(attacker, victim, ctx, faction_color)
	else:
		await _proof_sword(attacker, victim, ctx, faction_color)
	overlay.queue_free()
	if rig and is_instance_valid(rig):
		rig.visible = true
	_set_state(attacker, "idle")

func _proof_pose(ctx: Dictionary, idx: int) -> void:
	var overlay: Sprite3D = ctx.overlay
	var tex: Texture2D = load("res://assets/pawn_proof/%s_%d.png"
		% [ctx.kind, idx])
	# No ghost smear: the semi-transparent previous pose read as a detached
	# white leg during the sword dash and as a double figure on advance
	# (independent visual review). Pose swaps are clean cuts; speed is sold
	# by dash streaks + the slash arc instead.
	overlay.texture = tex
	overlay.pixel_size = PROOF_PIXEL[ctx.kind]
	var anchor: float = PROOF_ANCHOR[ctx.kind][idx - 1]
	overlay.offset = Vector2((0.5 - anchor) * tex.get_width()
		* (-1.0 if ctx.flip else 1.0), 0)
	overlay.position = Vector3(0, tex.get_height() * overlay.pixel_size * 0.5, 0)

## Node-motion keyframe: position + squash (overlay scale) in parallel.
func _proof_move(attacker: Node3D, ctx: Dictionary, dest: Vector3,
		dur: float, squash: float, trans := Tween.TRANS_SINE,
		ease := Tween.EASE_IN_OUT) -> Tween:
	var tw := create_tween().set_parallel(true)
	tw.tween_property(attacker, "position", dest, dur) \
		.set_trans(trans).set_ease(ease)
	tw.tween_property(ctx.overlay, "scale",
		Vector3(1.0 + (1.0 - squash) * 0.55, squash, 1.0), dur) \
		.set_trans(trans).set_ease(ease)
	return tw

func _proof_hit_stop(secs: float) -> void:
	Engine.time_scale = 0.07
	await get_tree().create_timer(secs, true, false, true).timeout
	Engine.time_scale = 1.0

## Victim hit reaction. Default = the original in-place shake (all other
## captures unchanged). Knockback variant is used at proof impact only.
func _proof_victim_hit(victim: Node3D, attacker: Node3D,
		knockback := false) -> void:
	if not is_instance_valid(victim):
		return
	_set_state(victim, "hit")
	_pose_bones(victim, AP.state_pose("hit", 0.0,
		victim.get_meta("anim_class", "armored")), 0.12)
	var v_start := victim.position
	if knockback and is_instance_valid(attacker):
		var dir := victim.position - attacker.position
		dir.y = 0.0
		dir = dir.normalized() if dir.length() > 0.01 else Vector3(0, 0, -1)
		var tw := create_tween()
		tw.tween_property(victim, "position",
			v_start + dir * 0.22 + Vector3(0, 0.06, 0), 0.09) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(victim, "position", v_start, 0.26) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		await tw.finished
	else:
		for i in 6:
			if not is_instance_valid(victim):
				return
			victim.position = v_start + Vector3(
				randf_range(-0.05, 0.05), 0, randf_range(-0.05, 0.05))
			await get_tree().create_timer(0.04).timeout
		if is_instance_valid(victim):
			victim.position = v_start

## Proof impact FX: elongated sparks aligned to their velocity (thin
## glowing streaks, not square billboard blocks) + small round embers in
## the faction colour. Replaces _burst/_spark_burst squares at proof
## impacts only; other captures keep their original FX.
func _proof_impact_fx(pos: Vector3, faction_color: Color,
		big := true) -> void:
	if fx_particles == 0:
		return
	var sparks := GPUParticles3D.new()
	sparks.amount = [0, 26, 42][fx_particles] if big else [0, 12, 20][fx_particles]
	sparks.one_shot = true
	sparks.explosiveness = 0.95
	sparks.lifetime = 0.38
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 180.0
	pm.initial_velocity_min = 2.4
	pm.initial_velocity_max = 5.2
	pm.gravity = Vector3(0, -7.5, 0)
	pm.damping_min = 1.5
	pm.damping_max = 3.0
	pm.scale_min = 0.7
	pm.scale_max = 1.3
	pm.particle_flag_align_y = true
	sparks.process_material = pm
	var streak := BoxMesh.new()
	streak.size = Vector3(0.016, 0.20, 0.016)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
	sm.albedo_color = Color(1.0, 0.90, 0.62)
	sm.emission_enabled = true
	sm.emission = Color(1.0, 0.66, 0.22)
	sm.emission_energy_multiplier = 2.2
	streak.material = sm
	sparks.draw_pass_1 = streak
	sparks.position = pos
	fx_root.add_child(sparks)
	sparks.emitting = true
	get_tree().create_timer(0.9).timeout.connect(sparks.queue_free)
	var embers := GPUParticles3D.new()
	embers.amount = [0, 14, 24][fx_particles] if big else [0, 7, 12][fx_particles]
	embers.one_shot = true
	embers.explosiveness = 0.9
	embers.lifetime = 0.5
	var em := ParticleProcessMaterial.new()
	em.direction = Vector3(0, 1, 0)
	em.spread = 180.0
	em.initial_velocity_min = 0.9
	em.initial_velocity_max = 2.3
	em.gravity = Vector3(0, -3.2, 0)
	em.scale_min = 0.7
	em.scale_max = 1.2
	embers.process_material = em
	var dot := SphereMesh.new()
	dot.radius = 0.022
	dot.height = 0.044
	dot.radial_segments = 8
	dot.rings = 4
	var dm := StandardMaterial3D.new()
	dm.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
	dm.albedo_color = faction_color.lightened(0.45)
	dm.emission_enabled = true
	dm.emission = faction_color
	dm.emission_energy_multiplier = 2.4
	dot.material = dm
	embers.draw_pass_1 = dot
	embers.position = pos
	fx_root.add_child(embers)
	embers.emitting = true
	get_tree().create_timer(1.0).timeout.connect(embers.queue_free)

## Proof victim fall, started AT the impact instant: knockback, death
## pose, body falls, dust, sinks and is removed while the spear returns
## to the hand / the sword follows through. The victim is never left
## standing alive after the hit. _cinematic_capture waits for this
## removal, then advances the attacker (legal order preserved).
func _proof_victim_fall(victim: Node3D, attacker: Node3D,
		faction_color: Color, organic := false) -> void:
	# organic (pawn-complete): two-phase topple with overshoot/settle,
	# landing squash and a short slide, so the body reads as a falling
	# fighter rather than a rigid tilting board (independent review).
	if not is_instance_valid(victim) or victim.has_meta("proof_fall_started"):
		return
	victim.set_meta("proof_fall_started", true)
	victim.set_meta("proof_hit_done", true)
	proof_last["fall_started"] = true
	_set_state(victim, "hit")
	_pose_bones(victim, AP.state_pose("hit", 0.0,
		victim.get_meta("anim_class", "armored")), 0.12)
	var v_start := victim.position
	var dir := victim.position - attacker.position \
		if is_instance_valid(attacker) else Vector3(0, 0, -1)
	dir.y = 0.0
	dir = dir.normalized() if dir.length() > 0.01 else Vector3(0, 0, -1)
	var kb := create_tween().bind_node(victim)
	kb.tween_property(victim, "position",
		v_start + dir * 0.24 + Vector3(0, 0.07, 0), 0.10) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	await kb.finished
	if not is_instance_valid(victim):
		return
	if not victim.has_meta("death_sfx_played"):
		victim.set_meta("death_sfx_played", true)
		sfx("fall_" + _victim_weight)
		_haptic(80 if _victim_weight == "heavy" else 55)
		var cap_tw = create_tween()
		cap_tw.tween_interval(0.42)
		cap_tw.tween_callback(func() -> void: sfx("capture_complete", 0.85))
	_set_state(victim, "death")
	# The rig is a billboard sprite: rotating the victim node does NOT
	# topple it on screen (billboard overrides orientation), which left
	# the victim standing upright through follow/recover in review.
	# Topple a non-billboard copy of the rig sprite around its feet,
	# away from the attacker, instead. No death bone pose: it tore a
	# detached arm layer in the recover shot; the hit pose topples whole.
	var rig: Sprite3D = null
	for ch in victim.get_children():
		if ch is Sprite3D:
			rig = ch
	var fall_sprite: Sprite3D = null
	var fall_axis := Vector3.RIGHT
	if rig and rig.texture:
		fall_sprite = Sprite3D.new()
		fall_sprite.texture = rig.texture
		fall_sprite.pixel_size = rig.pixel_size
		fall_sprite.texture_filter = rig.texture_filter
		fall_sprite.flip_h = rig.flip_h
		fall_sprite.offset = Vector2(rig.offset.x,
			rig.texture.get_height() * 0.5)
		fall_sprite.position = Vector3(0, 0.02, 0)
		victim.add_child(fall_sprite)
		rig.visible = false
		if camera:
			fall_sprite.look_at(camera.global_position, Vector3.UP)
			fall_sprite.rotate_object_local(Vector3(0, 1, 0), PI)
		# topple away from attacker: rotate around the horizontal axis
		# perpendicular to the knockback direction, in victim-local space
		fall_axis = Vector3(-dir.z, 0, dir.x).normalized()
		fall_axis = victim.global_transform.basis.inverse() * fall_axis
	var fall_pos := victim.position
	var fall_dur := 0.56 if organic else 0.48
	var fall := create_tween().bind_node(victim).set_parallel(true)
	fall.tween_property(victim, "rotation:x", -PI / 2.0, fall_dur) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	fall.tween_property(victim, "position:y", fall_pos.y - 0.05, fall_dur)
	if organic:
		# slide away from the attacker as the body goes down
		fall.tween_property(victim, "position:x",
			fall_pos.x + dir.x * 0.30, fall_dur) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		fall.tween_property(victim, "position:z",
			fall_pos.z + dir.z * 0.30, fall_dur) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if fall_sprite:
		var fs_basis := fall_sprite.transform.basis
		if organic:
			# accelerate down, overshoot past flat, settle back: the
			# angle curve is manual so the landing has weight + bounce
			fall.tween_method(func(k: float) -> void:
				if not is_instance_valid(fall_sprite):
					return
				var a: float
				if k < 0.68:
					a = -1.18 * pow(k / 0.68, 1.7)
				elif k < 0.86:
					a = lerpf(-1.18, -1.52, (k - 0.68) / 0.18)
				else:
					a = lerpf(-1.52, -1.42, (k - 0.86) / 0.14)
				var squash := 1.0
				if k > 0.68 and k < 0.92:
					squash = 1.0 - 0.10 * sin((k - 0.68) / 0.24 * PI)
				fall_sprite.transform.basis = Basis(fall_axis, a) \
					* fs_basis.scaled(Vector3(1.0 / squash, squash, 1.0)),
				0.0, 1.0, fall_dur).set_trans(Tween.TRANS_LINEAR)
		else:
			fall.tween_method(func(a: float) -> void:
				if is_instance_valid(fall_sprite):
					fall_sprite.transform.basis = Basis(fall_axis, a) * fs_basis,
				0.0, -1.42, 0.48).set_trans(Tween.TRANS_QUAD) \
				.set_ease(Tween.EASE_IN)
	await fall.finished
	if not is_instance_valid(victim):
		return
	_dust_burst(victim.position)
	_proof_impact_fx(victim.position + Vector3(0, 0.25, 0),
		faction_color, false)
	var sink := create_tween().bind_node(victim)
	sink.tween_property(victim, "position:y",
		victim.position.y - 0.9, 0.34).set_trans(Tween.TRANS_SINE) \
		.set_ease(Tween.EASE_IN)
	await sink.finished
	fx_nodes.erase(victim)
	if is_instance_valid(victim):
		victim.queue_free()

## Detailed thrown spear: shaft, leaf head, collar, tassel, wraps, butt.
## Local -Z is the flight direction (look_at). Returns part count.
func _build_thrown_spear(root_node: Node3D, shadow: bool) -> int:
	# Fix round (visual review): NO gold trim and NO spherical butt (the
	# old gold collar/wraps/butt read as a big orange ball = a mace), a
	# clear bright leaf blade, a slim consistent shaft, and a large
	# fluttering tassel that is actually visible in flight.
	var shaft_m := mat(Color(0.20, 0.15, 0.17) if shadow
		else Color(0.56, 0.37, 0.19), 0.8)
	var head_m := mat(Color(0.62, 0.66, 0.74) if shadow
		else Color(0.93, 0.96, 1.0), 0.28, 0.15,
		Color(0.55, 0.08, 0.10) if shadow else Color(0.45, 0.62, 0.90),
		0.55 if shadow else 0.35)
	var steel_m := mat(Color(0.34, 0.34, 0.40) if shadow
		else Color(0.58, 0.63, 0.70), 0.35, 0.35)
	var leather_m := mat(Color(0.30, 0.08, 0.10) if shadow
		else Color(0.30, 0.19, 0.11), 0.85)
	var tassel_m := mat(Color(0.85, 0.12, 0.16) if shadow
		else Color(0.16, 0.42, 0.95), 0.65, 0.0,
		Color(0.75, 0.08, 0.10) if shadow else Color(0.10, 0.30, 0.85),
		0.5)
	var add_part := func(mesh: Mesh, pos: Vector3,
			rot := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.position = pos
		mi.rotation_degrees = rot
		mi.scale = scl
		root_node.add_child(mi)
		return mi
	var shaft := CylinderMesh.new()
	shaft.top_radius = 0.021
	shaft.bottom_radius = 0.025
	shaft.height = 1.55
	shaft.radial_segments = 10
	shaft.material = shaft_m
	add_part.call(shaft, Vector3.ZERO, Vector3(90, 0, 0))
	var head := CylinderMesh.new()
	head.top_radius = 0.0
	head.bottom_radius = 0.115
	head.height = 0.48
	head.radial_segments = 12
	head.material = head_m
	# leaf blade: flattened cone (thin in X, tall in Y), tip toward -Z
	add_part.call(head, Vector3(0, 0, -0.98), Vector3(-90, 0, 0),
		Vector3(0.30, 1.0, 1.0))
	var ridge := BoxMesh.new() # bright central ridge down the leaf
	ridge.size = Vector3(0.020, 0.030, 0.42)
	ridge.material = head_m
	add_part.call(ridge, Vector3(0, 0, -0.96))
	var collar := CylinderMesh.new()
	collar.top_radius = 0.042
	collar.bottom_radius = 0.042
	collar.height = 0.10
	collar.radial_segments = 10
	collar.material = steel_m
	add_part.call(collar, Vector3(0, 0, -0.70), Vector3(90, 0, 0))
	for i in 5: # tassel: five long strands, flutter animated in flight
		var strand := BoxMesh.new()
		strand.size = Vector3(0.048, 0.46, 0.020)
		strand.material = tassel_m
		var holder := Node3D.new()
		holder.name = "Tassel%d" % i
		holder.position = Vector3(0, -0.02, -0.63)
		holder.rotation_degrees.z = -30.0 + 15.0 * i
		root_node.add_child(holder)
		var mi := MeshInstance3D.new()
		mi.mesh = strand
		mi.position = Vector3(0, -0.23, 0)
		holder.add_child(mi)
	for z in [0.10, 0.40]: # dark leather grip wraps (never gold)
		var wrap := CylinderMesh.new()
		wrap.top_radius = 0.034
		wrap.bottom_radius = 0.034
		wrap.height = 0.07
		wrap.radial_segments = 10
		wrap.material = leather_m
		add_part.call(wrap, Vector3(0, 0, z), Vector3(90, 0, 0))
	var butt := CylinderMesh.new() # flat steel cap, NOT a sphere
	butt.top_radius = 0.032
	butt.bottom_radius = 0.032
	butt.height = 0.09
	butt.radial_segments = 10
	butt.material = steel_m
	add_part.call(butt, Vector3(0, 0, 0.79), Vector3(90, 0, 0))
	# shaft + head + ridge + collar + 5 tassel + 2 wraps + butt cap = 12
	var parts := 12
	last_projectile_parts = parts
	return parts

## Spear flight along an arc, oriented to velocity, tassel flutter,
## streak trail. Emits the mid-flight event once (evidence/tests).
func _proof_spear_flight(spear: Node3D, from: Vector3, to: Vector3,
		dur: float, arc: float, returning: bool) -> void:
	var bt := 0.0
	var prev := from
	var mid_sent := false
	while bt < dur and is_instance_valid(spear):
		bt += get_process_delta_time()
		var k := clampf(bt / dur, 0.0, 1.0)
		# ease: fast launch, slight hang, hard arrival (return: smooth catch)
		var ek := k if returning else pow(k, 0.82)
		spear.position = from.lerp(to, ek) \
			+ Vector3(0, sin(ek * PI) * arc, 0)
		var vel := spear.position - prev
		if vel.length() > 0.001:
			spear.look_at(spear.position + vel.normalized(), Vector3.UP)
			spear.rotate_object_local(Vector3(0, 0, 1),
				sin(bt * 22.0) * 0.07 + (bt * 9.0 if returning else 0.0))
		for i in 5:
			var holder := spear.get_node_or_null("Tassel%d" % i)
			if holder:
				holder.rotation_degrees.x = -38.0 + sin(bt * 26.0 + i * 1.7) * 16.0
		if not returning:
			_track_duel_target(spear.position, from, to, k)
		# outbound mid-flight fires early (k=0.32) so the evidence shot is a
		# clean spear in flight BEFORE impact, not already through the victim
		if k >= (0.5 if returning else 0.32) and not mid_sent:
			mid_sent = true
			_proof_event("spear_return_mid" if returning else "spear_flight_mid")
		prev = spear.position
		await get_tree().process_frame
	if is_instance_valid(spear):
		spear.position = to

func _proof_spear(attacker: Node3D, victim: Node3D, ctx: Dictionary,
		faction_color: Color) -> void:
	var base := attacker.position
	var dir := victim.position - attacker.position
	dir.y = 0.0
	dir = dir.normalized() if dir.length() > 0.01 else Vector3(0, 0, -1)
	var hit_pos := victim.position + Vector3(0, 1.05, 0)
	# 1) ready / raise the spear on his own square
	_proof_event("spear_raise")
	_proof_pose(ctx, 1)
	sfx("spear_swing", 0.5)
	await _proof_move(attacker, ctx, base - dir * 0.06, 0.30, 0.97,
		Tween.TRANS_SINE, Tween.EASE_OUT).finished
	# 2) full-body anticipation: arm pulled back, weight back, coil hold
	_proof_event("spear_coil")
	_proof_pose(ctx, 2)
	sfx("spear_swing", 0.35)
	await _proof_move(attacker, ctx, base - dir * 0.20, 0.42, 0.94,
		Tween.TRANS_SINE, Tween.EASE_OUT).finished
	await get_tree().create_timer(0.08).timeout # anticipation hold
	# 3) release: empty hand, lunge, detailed spear flies from his square
	_proof_event("spear_release")
	_proof_pose(ctx, 3)
	sfx("spear_thrust")
	sfx("arrow_fly", 0.8)
	var spear := Node3D.new()
	var hand := base + dir * 0.32 + Vector3(0, 1.58, 0)
	spear.position = hand
	fx_root.add_child(spear)
	_build_thrown_spear(spear, ctx.shadow)
	# motion trail: three thin streaks streaming behind the butt
	var streak_mat := mat(Color(0.75, 0.86, 1.0, 0.34) if not ctx.shadow
		else Color(1.0, 0.34, 0.30, 0.34), 0.2, 0.0,
		Color(0.55, 0.72, 1.0) if not ctx.shadow else Color(1.0, 0.25, 0.2), 2.0)
	streak_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	streak_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	streak_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	for off in [Vector3(0, 0, 1.38), Vector3(0.07, 0.05, 1.22),
			Vector3(-0.07, -0.05, 1.22)]:
		var streak := MeshInstance3D.new()
		var streak_mesh := BoxMesh.new()
		streak_mesh.size = Vector3(0.018, 0.018,
			1.05 if off.x == 0.0 else 0.72)
		streak_mesh.material = streak_mat
		streak.mesh = streak_mesh
		streak.position = off
		spear.add_child(streak)
	last_projectile_parts += 3
	projectile_in_flight = true
	last_projectile_kind = "thrown_spear"
	var lunge := _proof_move(attacker, ctx, base + dir * 0.24, 0.12, 1.02,
		Tween.TRANS_QUAD, Tween.EASE_IN)
	await _proof_spear_flight(spear, hand, hit_pos, 0.42, 0.48, false)
	if lunge.is_running():
		await lunge.finished
	projectile_in_flight = false
	if _cinematic_active:
		cam_target = _duel_base_target
	# 4) impact: hit-stop, sparks, victim FALLS from this instant (not
	# after the catch); spear stays stuck in the falling body briefly
	_proof_event("spear_impact")
	sfx("spear_impact")
	sfx("armor_hit_" + ("heavy" if _victim_weight == "heavy" else "light"), 0.6)
	_haptic(55)
	_proof_impact_fx(hit_pos, faction_color)
	_shockwave(victim.position, faction_color)
	_camera_shake(0.06)
	_proof_victim_fall(victim, attacker, faction_color) # async, from impact
	await _proof_hit_stop(0.07)
	spear.position = hit_pos - dir * 0.30
	var stuck_tw := create_tween()
	stuck_tw.tween_property(spear, "position",
		hit_pos - dir * 0.05 + Vector3(0, -0.42, 0), 0.30) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await _proof_move(attacker, ctx, base + dir * 0.10, 0.30, 0.98).finished
	# 5) spear returns to the raised empty hand; catch flash; rig restored
	_proof_event("spear_return_start")
	_proof_pose(ctx, 4)
	sfx("arrow_fly", 0.6)
	var catch_pos := base + dir * 0.26 + Vector3(0, 1.52, 0)
	projectile_in_flight = true
	await _proof_spear_flight(spear, spear.position, catch_pos, 0.48, 0.62, true)
	projectile_in_flight = false
	# catch: the flying spear vanishes INTO the hand and pose 1 (spear
	# held upright, identity-matched) takes over the same frame, so the
	# hand is never empty after the catch and nothing pops in later
	spear.queue_free()
	_proof_pose(ctx, 1)
	_proof_event("spear_catch")
	sfx("spear_swing", 0.7)
	_proof_impact_fx(catch_pos, faction_color, false)
	await _proof_move(attacker, ctx, base, 0.20, 1.0).finished
	attacker.position = base

## Drawn pixel-art slash arc IN FRONT of the blade, crossing toward the
## victim (fix round: the old quad was mirrored by look_at, so its
## crescent bulged behind the attacker around his back/legs like a
## bubble). The quad is turned to face the camera properly, mirrored
## only when the victim is screen-left, and sweeps down-forward in sync
## with the dash/impact. Main crescent + one trailing echo offset along
## the sweep (never concentric).
func _proof_slash_arc(pos: Vector3, shadow: bool, flip: bool) -> void:
	proof_last["arc_parts"] = 2
	var side := -1.0 if flip else 1.0 # victim screen side
	for layer in 2:
		var quad := MeshInstance3D.new()
		var mesh := QuadMesh.new()
		var size := 2.55 - layer * 0.45
		mesh.size = Vector2(size, size)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.albedo_texture = load("res://assets/pawn_proof/slash_arc_%s.png"
			% ("shadow" if shadow else "light"))
		m.albedo_color = Color(1, 1, 1, 0.98 - layer * 0.52)
		m.no_depth_test = false
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		mesh.material = m
		quad.mesh = mesh
		quad.position = pos
		fx_root.add_child(quad)
		if camera:
			quad.look_at(camera.global_position, Vector3.UP)
			quad.rotate_object_local(Vector3(0, 1, 0), PI) # front to camera
		# sweep: starts high/back (+0.55 rad), ends low/forward (-0.50 rad);
		# trailing layer lags the sweep. scale.x mirrors for screen-left.
		var a_from := 0.55 + layer * 0.38
		var a_to := -0.50 + layer * 0.38
		var base_basis := quad.transform.basis
		var apply_arc := func(a: float) -> void:
			if not is_instance_valid(quad):
				return
			var k := clampf((a_from - a) / (a_from - a_to), 0.0, 1.0)
			var sc := 0.86 + 0.20 * k
			quad.transform.basis = base_basis * Basis(Vector3(0, 0, 1), a) \
				* Basis.from_scale(Vector3(side * sc, sc, 1.0))
		apply_arc.call(a_from)
		var tw := create_tween().bind_node(quad).set_parallel(true)
		tw.tween_method(apply_arc, a_from, a_to, 0.15) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(m, "albedo_color:a", 0.0, 0.24) \
			.set_delay(0.08 + layer * 0.05)
		tw.chain().tween_callback(quad.queue_free)

## Dash speed streaks behind the sword pawn (replaces the ghost pose).
func _proof_dash_streaks(attacker: Node3D, dir: Vector3,
		shadow: bool) -> void:
	var m := mat(Color(1.0, 0.42, 0.38, 0.40) if shadow
		else Color(0.72, 0.86, 1.0, 0.40), 0.2, 0.0,
		Color(1.0, 0.3, 0.25) if shadow else Color(0.5, 0.7, 1.0), 2.0)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	for i in 4:
		var streak := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.022, 0.022, 0.85 - i * 0.13)
		mesh.material = m
		streak.mesh = mesh
		var side_off := Vector3(-dir.z, 0, dir.x) * (0.22 - i * 0.15)
		streak.position = attacker.position - dir * (0.35 + i * 0.10) \
			+ side_off + Vector3(0, 0.55 + i * 0.30, 0)
		fx_root.add_child(streak)
		streak.look_at(streak.position + dir, Vector3.UP)
		var tw := create_tween().set_parallel(true)
		tw.tween_property(streak, "position",
			streak.position + dir * 1.15, 0.17) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_property(streak, "scale", Vector3(1, 1, 0.25), 0.17)
		tw.chain().tween_callback(streak.queue_free)

func _proof_sword(attacker: Node3D, victim: Node3D, ctx: Dictionary,
		faction_color: Color) -> void:
	var base := attacker.position
	var dir := victim.position - attacker.position
	dir.y = 0.0
	dir = dir.normalized() if dir.length() > 0.01 else Vector3(0, 0, -1)
	var hit_pos := victim.position + Vector3(0, 1.05, 0)
	var strike := victim.position - dir * 0.95
	strike.y = base.y
	# 1) raise the sword high on his own square
	_proof_event("sword_raise")
	_proof_pose(ctx, 1)
	sfx("sword_draw", 0.85)
	await _proof_move(attacker, ctx, base - dir * 0.05, 0.28, 0.97,
		Tween.TRANS_SINE, Tween.EASE_OUT).finished
	# 2) short anticipation coil
	_proof_event("sword_coil")
	_proof_pose(ctx, 2)
	await _proof_move(attacker, ctx, base - dir * 0.16, 0.20, 0.94,
		Tween.TRANS_SINE, Tween.EASE_OUT).finished
	await get_tree().create_timer(0.06).timeout
	# 3) lightning dash into strike range; slash pose + arc sweep across
	# the blade toward the victim, landing exactly with the impact
	_proof_event("sword_dash")
	sfx("sword_swing")
	_proof_dash_streaks(attacker, dir, ctx.shadow)
	var dash := _proof_move(attacker, ctx, strike, 0.17, 1.02,
		Tween.TRANS_QUAD, Tween.EASE_IN)
	await get_tree().create_timer(0.06).timeout
	_proof_event("sword_slash")
	_proof_pose(ctx, 3)
	# arc centre ahead of the blade, between attacker and victim chest:
	# its convex edge crosses the victim, never wraps the attacker's back
	var arc_pos := strike.lerp(victim.position, 0.58) \
		+ Vector3(0, 1.12, 0)
	_proof_slash_arc(arc_pos, ctx.shadow, ctx.flip)
	if dash.is_running():
		await dash.finished
	# 4) impact: hit-stop, sparks, victim FALLS from this instant while
	# the sword follows through and recovers
	_proof_event("sword_impact")
	sfx("sword_impact")
	sfx("armor_hit_" + ("heavy" if _victim_weight == "heavy" else "light"), 0.6)
	_haptic(55)
	_proof_impact_fx(hit_pos, faction_color)
	_shockwave(victim.position, faction_color)
	_camera_shake(0.06)
	_proof_victim_fall(victim, attacker, faction_color) # async, from impact
	await _proof_hit_stop(0.06)
	# 5) follow-through step, then recoil recover (advance comes later,
	# after the victim is removed, in _cinematic_capture)
	_proof_event("sword_follow")
	_proof_pose(ctx, 4)
	await _proof_move(attacker, ctx, strike + dir * 0.18, 0.22, 0.96,
		Tween.TRANS_QUAD, Tween.EASE_OUT).finished
	_proof_event("sword_recover")
	await _proof_move(attacker, ctx, strike - dir * 0.20, 0.28, 1.0).finished

# ---------- pawn complete: crossbow / axe / dagger / mace / halberd ----------
## Same approved method as the spear/sword proof (Johnson approved the
## proof 2026-12-20 and ordered the remaining pawns completed to the same
## level): identity-matched pose frames (assets/pawn_complete/, generated
## from the original sprites) on a billboard overlay during the attack
## only + node motion + weapon arcs / detailed bolt + hit-stop + victim
## fall starting AT the impact instant. The bow pawn is untouched.
## Cosmetic only: order is always prep -> attack/projectile -> impact ->
## victim removal -> advance. Each weapon has its own poses, path,
## timing and impact: crossbow loads/draws/aims and shoots a real bolt
## from his own square; axe heavy overhead chop; dagger three blink
## strikes; mace windmill ground slam with ground ring; halberd long
## braced thrust from long reach (never thrown).
const COMPLETE_POSES = {"light_pawn_2": "light_axe",
	"shadow_pawn_2": "shadow_axe", "light_pawn_4": "light_dagger",
	"shadow_pawn_4": "shadow_dagger", "light_pawn_5": "light_crossbow",
	"shadow_pawn_5": "shadow_crossbow", "light_pawn_6": "light_mace",
	"shadow_pawn_6": "shadow_mace", "light_pawn_7": "light_halberd",
	"shadow_pawn_7": "shadow_halberd"}
const COMPLETE_PROFILES = ["axe", "fast", "crossbow", "mace", "halberd"]
# pixel size per kind: standing pose body height ~= 1.75 m (rig height)
const COMPLETE_PIXEL = {"light_crossbow": 0.00284, "shadow_crossbow": 0.00294,
	"light_axe": 0.00282, "shadow_axe": 0.00286,
	"light_dagger": 0.00294, "shadow_dagger": 0.00363,
	"light_mace": 0.00259, "shadow_mace": 0.00342,
	"light_halberd": 0.00347, "shadow_halberd": 0.00277}
# body-centre x fraction per pose (from measured alpha centroids,
# pulled back where the weapon extends far right of the body)
const COMPLETE_ANCHOR = {
	"light_crossbow": [0.44, 0.40, 0.36, 0.39],
	"shadow_crossbow": [0.42, 0.42, 0.34, 0.40],
	"light_axe": [0.46, 0.48, 0.40, 0.50],
	"shadow_axe": [0.48, 0.52, 0.39, 0.49],
	"light_dagger": [0.47, 0.44, 0.38, 0.36],
	"shadow_dagger": [0.44, 0.42, 0.38, 0.36],
	"light_mace": [0.50, 0.52, 0.44, 0.43],
	"shadow_mace": [0.53, 0.49, 0.42, 0.52],
	"light_halberd": [0.34, 0.42, 0.34, 0.35],
	"shadow_halberd": [0.39, 0.42, 0.32, 0.39]}

func _complete_attack(attacker: Node3D, victim: Node3D, profile: String,
		faction_color: Color) -> void:
	var kind: String = COMPLETE_POSES[attacker.get_meta("tex_name", "")]
	var shadow := kind.begins_with("shadow")
	var flip := false
	if camera and not camera.is_position_behind(attacker.position) \
			and not camera.is_position_behind(victim.position):
		flip = camera.unproject_position(victim.position).x \
			< camera.unproject_position(attacker.position).x
	var rig: Sprite3D = null
	for ch in attacker.get_children():
		if ch is Sprite3D:
			rig = ch
	var overlay := Sprite3D.new()
	overlay.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	overlay.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	overlay.flip_h = flip
	attacker.add_child(overlay)
	if rig:
		rig.visible = false
	var ctx := {"kind": kind, "shadow": shadow, "flip": flip,
		"overlay": overlay, "rig": rig}
	_set_state(attacker, "attack")
	proof_last = {"profile": profile, "kind": kind, "arc_parts": 0,
		"bolt_parts": 0}
	match profile:
		"crossbow":
			await _complete_crossbow(attacker, victim, ctx, faction_color)
		"axe":
			await _complete_axe(attacker, victim, ctx, faction_color)
		"fast":
			await _complete_dagger(attacker, victim, ctx, faction_color)
		"mace":
			await _complete_mace(attacker, victim, ctx, faction_color)
		"halberd":
			await _complete_halberd(attacker, victim, ctx, faction_color)
	overlay.queue_free()
	if rig and is_instance_valid(rig):
		rig.visible = true
	_set_state(attacker, "idle")

func _complete_pose(ctx: Dictionary, idx: int) -> void:
	var overlay: Sprite3D = ctx.overlay
	var tex: Texture2D = load("res://assets/pawn_complete/%s_%d.png"
		% [ctx.kind, idx])
	overlay.texture = tex
	overlay.pixel_size = COMPLETE_PIXEL[ctx.kind]
	var anchor: float = COMPLETE_ANCHOR[ctx.kind][idx - 1]
	overlay.offset = Vector2((0.5 - anchor) * tex.get_width()
		* (-1.0 if ctx.flip else 1.0), 0)
	overlay.position = Vector3(0, tex.get_height() * overlay.pixel_size * 0.5, 0)

## Weapon arc in front of the weapon, convex edge toward the victim,
## sweeping down-forward in sync with the strike (same construction as
## the approved sword arc; texture/size/sweep differ per weapon so the
## axe reads broad and heavy, the dagger thin and short, the mace a
## thick blunt band). Main crescent + trailing echo along the sweep.
func _complete_weapon_arc(pos: Vector3, shadow: bool, flip: bool,
		weapon: String, size: float, a_from: float, a_to: float,
		dur: float) -> void:
	proof_last["arc_parts"] = 2
	var side := -1.0 if flip else 1.0
	for layer in 2:
		var quad := MeshInstance3D.new()
		var mesh := QuadMesh.new()
		var sz := size - layer * size * 0.19
		mesh.size = Vector2(sz, sz)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.albedo_texture = load("res://assets/pawn_complete/%s_arc_%s.png"
			% [weapon, "shadow" if shadow else "light"])
		m.albedo_color = Color(1, 1, 1, 0.98 - layer * 0.52)
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		mesh.material = m
		quad.mesh = mesh
		quad.position = pos
		fx_root.add_child(quad)
		if camera:
			quad.look_at(camera.global_position, Vector3.UP)
			quad.rotate_object_local(Vector3(0, 1, 0), PI)
		var af := a_from + layer * 0.38
		var at := a_to + layer * 0.38
		var base_basis := quad.transform.basis
		var apply_arc := func(a: float) -> void:
			if not is_instance_valid(quad):
				return
			var k := clampf((af - a) / (af - at), 0.0, 1.0)
			var sc := 0.86 + 0.20 * k
			quad.transform.basis = base_basis * Basis(Vector3(0, 0, 1), a) \
				* Basis.from_scale(Vector3(side * sc, sc, 1.0))
		apply_arc.call(af)
		var tw := create_tween().bind_node(quad).set_parallel(true)
		tw.tween_method(apply_arc, af, at, dur) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(m, "albedo_color:a", 0.0, dur + 0.09) \
			.set_delay(0.06 + layer * 0.05)
		tw.chain().tween_callback(quad.queue_free)

## Expanding ground ring + dust for the mace slam (flat disc on the
## board, faction-tinted, fades as it expands past the victim).
func _complete_ground_ring(pos: Vector3, faction_color: Color) -> void:
	var disc := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.55
	cm.bottom_radius = 0.55
	cm.height = 0.03
	cm.radial_segments = 40
	var m := mat(Color(faction_color.r, faction_color.g, faction_color.b, 0.55),
		0.4, 0.0, faction_color, 1.6)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	cm.material = m
	disc.mesh = cm
	disc.position = pos + Vector3(0, 0.05, 0)
	fx_root.add_child(disc)
	var tw := create_tween().bind_node(disc).set_parallel(true)
	tw.tween_property(disc, "scale", Vector3(3.4, 1.0, 3.4), 0.42) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(m, "albedo_color:a", 0.0, 0.42)
	tw.chain().tween_callback(disc.queue_free)
	_dust_burst(pos + Vector3(0, 0.10, 0))

## Victim flinch for non-lethal dagger strikes: hit pose + short
## knockback that returns to the exact start position, so the final
## strike and fall start from the legal square.
func _complete_victim_flinch(victim: Node3D, attacker: Node3D) -> void:
	if not is_instance_valid(victim):
		return
	_set_state(victim, "hit")
	_pose_bones(victim, AP.state_pose("hit", 0.0,
		victim.get_meta("anim_class", "armored")), 0.08)
	var v_start := victim.position
	var dir := victim.position - attacker.position
	dir.y = 0.0
	dir = dir.normalized() if dir.length() > 0.01 else Vector3(0, 0, -1)
	var tw := create_tween().bind_node(victim)
	tw.tween_property(victim, "position",
		v_start + dir * 0.13 + Vector3(0, 0.04, 0), 0.06) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(victim, "position", v_start, 0.14) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

## Detailed crossbow bolt (crossbow pawn only; the bow pawn's arrow
## builder is untouched): slim shaft, flattened leaf head with ridge,
## steel collar, leather wrap, three two-tone fletching fins, nock.
## Local -Z is the flight direction. Returns part count.
func _build_detailed_bolt(root_node: Node3D, shadow: bool) -> int:
	var shaft_m := mat(Color(0.24, 0.17, 0.18) if shadow
		else Color(0.52, 0.35, 0.18), 0.8)
	var head_m := mat(Color(0.66, 0.70, 0.78) if shadow
		else Color(0.94, 0.96, 1.0), 0.25, 0.2,
		Color(0.55, 0.08, 0.10) if shadow else Color(0.45, 0.62, 0.90), 0.4)
	var steel_m := mat(Color(0.36, 0.36, 0.42) if shadow
		else Color(0.60, 0.65, 0.72), 0.35, 0.35)
	var fin_m := mat(Color(0.80, 0.14, 0.16) if shadow
		else Color(0.18, 0.44, 0.95), 0.65, 0.0,
		Color(0.70, 0.08, 0.10) if shadow else Color(0.10, 0.32, 0.85), 0.45)
	var fin2_m := mat(Color(0.92, 0.90, 0.86), 0.7)
	var add_part := func(mesh: Mesh, pos: Vector3,
			rot := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.position = pos
		mi.rotation_degrees = rot
		mi.scale = scl
		root_node.add_child(mi)
		return mi
	var shaft := CylinderMesh.new()
	shaft.top_radius = 0.026
	shaft.bottom_radius = 0.030
	shaft.height = 0.72
	shaft.radial_segments = 10
	shaft.material = shaft_m
	add_part.call(shaft, Vector3.ZERO, Vector3(90, 0, 0))
	var head := CylinderMesh.new()
	head.top_radius = 0.0
	head.bottom_radius = 0.085
	head.height = 0.30
	head.radial_segments = 12
	head.material = head_m
	add_part.call(head, Vector3(0, 0, -0.49), Vector3(-90, 0, 0),
		Vector3(0.32, 1.0, 1.0)) # flattened leaf blade, tip toward -Z
	var ridge := BoxMesh.new()
	ridge.size = Vector3(0.016, 0.024, 0.26)
	ridge.material = head_m
	add_part.call(ridge, Vector3(0, 0, -0.47))
	var collar := CylinderMesh.new()
	collar.top_radius = 0.040
	collar.bottom_radius = 0.040
	collar.height = 0.07
	collar.radial_segments = 10
	collar.material = steel_m
	add_part.call(collar, Vector3(0, 0, -0.32), Vector3(90, 0, 0))
	var wrap := CylinderMesh.new()
	wrap.top_radius = 0.036
	wrap.bottom_radius = 0.036
	wrap.height = 0.06
	wrap.radial_segments = 10
	wrap.material = mat(Color(0.30, 0.19, 0.11), 0.85)
	add_part.call(wrap, Vector3(0, 0, 0.16), Vector3(90, 0, 0))
	for i in 3: # two-tone fletching fins
		var holder := Node3D.new()
		holder.rotation.z = TAU * float(i) / 3.0
		root_node.add_child(holder)
		var fin := MeshInstance3D.new()
		var fm := BoxMesh.new()
		fm.size = Vector3(0.012, 0.15, 0.20)
		fm.material = fin_m
		fin.mesh = fm
		fin.position = Vector3(0, 0.080, 0.26)
		holder.add_child(fin)
		var tip := MeshInstance3D.new()
		var tm := BoxMesh.new()
		tm.size = Vector3(0.013, 0.05, 0.20)
		tm.material = fin2_m
		tip.mesh = tm
		tip.position = Vector3(0, 0.145, 0.26)
		holder.add_child(tip)
	var nock := CylinderMesh.new()
	nock.top_radius = 0.034
	nock.bottom_radius = 0.028
	nock.height = 0.05
	nock.radial_segments = 8
	nock.material = steel_m
	add_part.call(nock, Vector3(0, 0, 0.38), Vector3(90, 0, 0))
	# shaft + head + ridge + collar + wrap + 3x2 fins + nock = 12
	var parts := 12
	last_projectile_parts = parts
	proof_last["bolt_parts"] = parts
	return parts

## Bolt flight: near-flat fast trajectory, oriented to velocity, slight
## roll, streak trail attached by the caller. Mid-flight event once.
func _complete_bolt_flight(bolt: Node3D, from: Vector3, to: Vector3,
		dur: float) -> void:
	var bt := 0.0
	var prev := from
	var mid_sent := false
	while bt < dur and is_instance_valid(bolt):
		bt += get_process_delta_time()
		var k := clampf(bt / dur, 0.0, 1.0)
		bolt.position = from.lerp(to, k) + Vector3(0, sin(k * PI) * 0.05, 0)
		var vel := bolt.position - prev
		if vel.length() > 0.001:
			_epic_orient_screen(bolt, prev, bolt.position + vel)
			bolt.rotate_object_local(Vector3(0, 0, 1), bt * 7.0)
		_track_duel_target(bolt.position, from, to, k)
		if k >= 0.38 and not mid_sent:
			mid_sent = true
			_proof_event("crossbow_flight_mid")
		prev = bolt.position
		await get_tree().process_frame
	if is_instance_valid(bolt):
		bolt.position = to

func _complete_crossbow(attacker: Node3D, victim: Node3D, ctx: Dictionary,
		faction_color: Color) -> void:
	var base := attacker.position
	var dir := victim.position - attacker.position
	dir.y = 0.0
	dir = dir.normalized() if dir.length() > 0.01 else Vector3(0, 0, -1)
	var hit_pos := victim.position + Vector3(0, 1.05, 0)
	# 1) load: kneel, crank the mechanism on his own square
	_proof_event("crossbow_load")
	_complete_pose(ctx, 1)
	sfx("crossbow_mechanism", 0.95)
	await _proof_move(attacker, ctx, base - dir * 0.05, 0.44, 0.95,
		Tween.TRANS_SINE, Tween.EASE_OUT).finished
	# 2) draw the string with full-body effort
	_proof_event("crossbow_draw")
	_complete_pose(ctx, 2)
	sfx("crossbow_mechanism", 0.7)
	await _proof_move(attacker, ctx, base - dir * 0.14, 0.40, 0.96,
		Tween.TRANS_SINE, Tween.EASE_OUT).finished
	# 3) shoulder and aim, steady hold
	_proof_event("crossbow_aim")
	_complete_pose(ctx, 3)
	await _proof_move(attacker, ctx, base - dir * 0.08, 0.30, 0.99,
		Tween.TRANS_SINE, Tween.EASE_OUT).finished
	await get_tree().create_timer(0.10).timeout # aim hold
	# 4) release: recoil pose, detailed bolt flies FROM his own square
	_proof_event("crossbow_release")
	_complete_pose(ctx, 4)
	sfx("crossbow_release")
	sfx("bolt_fly", 0.85)
	var bolt := Node3D.new()
	var muzzle := base + dir * 0.55 + Vector3(0, 1.38, 0)
	bolt.position = muzzle
	bolt.scale = Vector3.ONE * 1.18
	fx_root.add_child(bolt)
	_build_detailed_bolt(bolt, ctx.shadow)
	var streak_mat := mat(Color(1.0, 0.42, 0.38, 0.36) if ctx.shadow
		else Color(0.72, 0.86, 1.0, 0.36), 0.2, 0.0,
		Color(1.0, 0.3, 0.25) if ctx.shadow else Color(0.5, 0.7, 1.0), 2.0)
	streak_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	streak_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	streak_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	for off in [Vector3(0, 0, 0.85), Vector3(0.05, 0.04, 0.72),
			Vector3(-0.05, -0.04, 0.72)]:
		var streak := MeshInstance3D.new()
		var streak_mesh := BoxMesh.new()
		streak_mesh.size = Vector3(0.014, 0.014,
			0.80 if off.x == 0.0 else 0.55)
		streak_mesh.material = streak_mat
		streak.mesh = streak_mesh
		streak.position = off
		bolt.add_child(streak)
	last_projectile_parts += 3
	projectile_in_flight = true
	last_projectile_kind = "bolt"
	var recoil := _proof_move(attacker, ctx, base - dir * 0.20, 0.14, 0.98,
		Tween.TRANS_QUAD, Tween.EASE_OUT)
	await _complete_bolt_flight(bolt, muzzle, hit_pos, 0.34)
	if recoil.is_running():
		await recoil.finished
	projectile_in_flight = false
	if _cinematic_active:
		cam_target = _duel_base_target
	# 5) impact: hit-stop, bolt stuck in the falling victim briefly
	_proof_event("crossbow_impact")
	sfx("bolt_impact")
	sfx("armor_hit_" + ("heavy" if _victim_weight == "heavy" else "light"), 0.6)
	_haptic(55)
	_proof_impact_fx(hit_pos, faction_color)
	_camera_shake(0.05)
	_proof_victim_fall(victim, attacker, faction_color, true)
	await _proof_hit_stop(0.06)
	bolt.position = hit_pos - dir * 0.28
	var stuck_tw := create_tween()
	stuck_tw.tween_property(bolt, "position",
		hit_pos - dir * 0.05 + Vector3(0, -0.40, 0), 0.34) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	stuck_tw.tween_callback(bolt.queue_free)
	# 6) recover to his square (advance after removal, in capture flow)
	_proof_event("crossbow_recover")
	_complete_pose(ctx, 3)
	await _proof_move(attacker, ctx, base, 0.34, 1.0).finished
	attacker.position = base

func _complete_axe(attacker: Node3D, victim: Node3D, ctx: Dictionary,
		faction_color: Color) -> void:
	var base := attacker.position
	var dir := victim.position - attacker.position
	dir.y = 0.0
	dir = dir.normalized() if dir.length() > 0.01 else Vector3(0, 0, -1)
	var hit_pos := victim.position + Vector3(0, 1.05, 0)
	var strike := victim.position - dir * 0.98
	strike.y = base.y
	# 1) grip and step in on his own square
	_proof_event("axe_grip")
	_complete_pose(ctx, 1)
	sfx("axe_swing", 0.45)
	await _proof_move(attacker, ctx, base - dir * 0.05, 0.28, 0.97,
		Tween.TRANS_SINE, Tween.EASE_OUT).finished
	# 2) heavy overhead raise, full-body anticipation
	_proof_event("axe_raise")
	_complete_pose(ctx, 2)
	sfx("axe_swing", 0.6)
	await _proof_move(attacker, ctx, base - dir * 0.16, 0.52, 0.95,
		Tween.TRANS_SINE, Tween.EASE_OUT).finished
	_proof_event("axe_hold")
	await _proof_move(attacker, ctx, base - dir * 0.18, 0.09, 0.94).finished
	await _proof_move(attacker, ctx, base - dir * 0.16, 0.09, 0.955).finished
	# 3) chop: lunge into range, broad arc crossing to the victim
	_proof_event("axe_chop")
	sfx("axe_swing")
	_proof_dash_streaks(attacker, dir, ctx.shadow)
	var dash := _proof_move(attacker, ctx, strike, 0.20, 1.02,
		Tween.TRANS_QUAD, Tween.EASE_IN)
	await get_tree().create_timer(0.07).timeout
	_complete_pose(ctx, 3)
	var arc_pos := strike.lerp(victim.position, 0.46) + Vector3(0, 1.12, 0)
	_complete_weapon_arc(arc_pos, ctx.shadow, ctx.flip, "axe", 2.10,
		0.72, -0.62, 0.17)
	if dash.is_running():
		await dash.finished
	# 4) heavy impact: longer hit-stop, victim falls from this instant
	_proof_event("axe_impact")
	sfx("axe_impact")
	sfx("armor_hit_" + ("heavy" if _victim_weight == "heavy" else "light"), 0.65)
	_haptic(70)
	_proof_impact_fx(hit_pos, faction_color)
	_complete_ground_ring(victim.position, faction_color)
	_camera_shake(0.09)
	_proof_victim_fall(victim, attacker, faction_color, true)
	await _proof_hit_stop(0.085)
	# 5) follow-through past the front leg, then recoil recover
	_proof_event("axe_follow")
	_complete_pose(ctx, 4)
	await _proof_move(attacker, ctx, strike + dir * 0.16, 0.30, 0.95,
		Tween.TRANS_QUAD, Tween.EASE_OUT).finished
	_proof_event("axe_recover")
	await _proof_move(attacker, ctx, strike - dir * 0.22, 0.34, 1.0).finished

func _complete_dagger(attacker: Node3D, victim: Node3D, ctx: Dictionary,
		faction_color: Color) -> void:
	var base := attacker.position
	var dir := victim.position - attacker.position
	dir.y = 0.0
	dir = dir.normalized() if dir.length() > 0.01 else Vector3(0, 0, -1)
	var side := Vector3(-dir.z, 0, dir.x)
	var hit_pos := victim.position + Vector3(0, 1.05, 0)
	var strike := victim.position - dir * 0.88
	strike.y = base.y
	# 1) low crouch on his own square
	_proof_event("dagger_crouch")
	_complete_pose(ctx, 1)
	sfx("dagger_swing", 0.4)
	await _proof_move(attacker, ctx, base - dir * 0.10, 0.22, 0.92,
		Tween.TRANS_SINE, Tween.EASE_OUT).finished
	await get_tree().create_timer(0.05).timeout
	# 2) blink dash + first slash (victim flinches, does not fall yet)
	_proof_event("dagger_dash")
	sfx("dagger_swing", 0.8)
	_proof_dash_streaks(attacker, dir, ctx.shadow)
	var dash := _proof_move(attacker, ctx, strike + side * 0.30, 0.14, 1.02,
		Tween.TRANS_QUAD, Tween.EASE_IN)
	await get_tree().create_timer(0.05).timeout
	_proof_event("dagger_strike1")
	_complete_pose(ctx, 2)
	_complete_weapon_arc(strike.lerp(victim.position, 0.55)
		+ side * 0.22 + Vector3(0, 1.10, 0), ctx.shadow, ctx.flip,
		"dagger", 1.72, 0.55, -0.55, 0.13)
	if dash.is_running():
		await dash.finished
	sfx("dagger_impact", 0.7)
	_proof_impact_fx(hit_pos + side * 0.18, faction_color, false)
	_complete_victim_flinch(victim, attacker)
	await get_tree().create_timer(0.14).timeout
	# 3) sidestep to the other side + backhand slash, faster rhythm
	_proof_event("dagger_strike2")
	sfx("dagger_swing", 0.9)
	_complete_pose(ctx, 3)
	var hop := _proof_move(attacker, ctx, strike - side * 0.34, 0.12, 1.0,
		Tween.TRANS_QUAD, Tween.EASE_OUT)
	_complete_weapon_arc(strike.lerp(victim.position, 0.55)
		- side * 0.22 + Vector3(0, 1.22, 0), ctx.shadow, ctx.flip,
		"dagger", 1.62, -0.55, 0.55, 0.12)
	await hop.finished
	sfx("dagger_impact", 0.8)
	_proof_impact_fx(hit_pos - side * 0.18 + Vector3(0, 0.16, 0),
		faction_color, false)
	_complete_victim_flinch(victim, attacker)
	await get_tree().create_timer(0.12).timeout
	# 4) final thrust to centre: the killing impact, victim falls now
	_proof_event("dagger_strike3")
	sfx("dagger_swing")
	_proof_dash_streaks(attacker, dir, ctx.shadow)
	var thrust := _proof_move(attacker, ctx, strike + dir * 0.10, 0.12, 1.02,
		Tween.TRANS_QUAD, Tween.EASE_IN)
	await get_tree().create_timer(0.04).timeout
	_complete_pose(ctx, 4)
	_complete_weapon_arc(strike.lerp(victim.position, 0.60)
		+ Vector3(0, 1.08, 0), ctx.shadow, ctx.flip,
		"dagger", 1.82, 0.42, -0.42, 0.12)
	if thrust.is_running():
		await thrust.finished
	_proof_event("dagger_impact")
	sfx("dagger_impact")
	sfx("armor_hit_" + ("heavy" if _victim_weight == "heavy" else "light"), 0.6)
	_haptic(55)
	_proof_impact_fx(hit_pos, faction_color)
	_camera_shake(0.06)
	_proof_victim_fall(victim, attacker, faction_color, true)
	await _proof_hit_stop(0.06)
	# 5) spring back out of range, recover in crouch
	_proof_event("dagger_recover")
	_complete_pose(ctx, 1)
	await _proof_move(attacker, ctx, strike - dir * 0.45,
		0.24, 0.96, Tween.TRANS_QUAD, Tween.EASE_OUT).finished

func _complete_mace(attacker: Node3D, victim: Node3D, ctx: Dictionary,
		faction_color: Color) -> void:
	var base := attacker.position
	var dir := victim.position - attacker.position
	dir.y = 0.0
	dir = dir.normalized() if dir.length() > 0.01 else Vector3(0, 0, -1)
	var hit_pos := victim.position + Vector3(0, 0.95, 0)
	var strike := victim.position - dir * 1.02
	strike.y = base.y
	# 1) deep crouch grip on his own square
	_proof_event("mace_crouch")
	_complete_pose(ctx, 1)
	sfx("mace_swing", 0.45)
	await _proof_move(attacker, ctx, base - dir * 0.06, 0.30, 0.92,
		Tween.TRANS_SINE, Tween.EASE_OUT).finished
	# 2) windmill windup: mace up and behind the head, body coiled
	_proof_event("mace_windup")
	_complete_pose(ctx, 2)
	sfx("mace_swing", 0.65)
	await _proof_move(attacker, ctx, base - dir * 0.18, 0.44, 0.96,
		Tween.TRANS_SINE, Tween.EASE_OUT).finished
	_proof_event("mace_hold")
	await get_tree().create_timer(0.07).timeout # heavy hold
	# 3) spin-slam: lunge in, thick blunt arc down to the ground
	_proof_event("mace_slam")
	sfx("mace_swing")
	_proof_dash_streaks(attacker, dir, ctx.shadow)
	var dash := _proof_move(attacker, ctx, strike, 0.22, 1.02,
		Tween.TRANS_QUAD, Tween.EASE_IN)
	await get_tree().create_timer(0.08).timeout
	_complete_pose(ctx, 3)
	var arc_pos := strike.lerp(victim.position, 0.44) + Vector3(0, 1.00, 0)
	_complete_weapon_arc(arc_pos, ctx.shadow, ctx.flip, "mace", 2.15,
		0.95, -0.85, 0.19)
	if dash.is_running():
		await dash.finished
	# 4) crushing impact: ground ring, dust, longest hit-stop, fall
	_proof_event("mace_impact")
	sfx("mace_impact")
	sfx("armor_hit_" + ("heavy" if _victim_weight == "heavy" else "light"), 0.65)
	_haptic(80)
	_proof_impact_fx(hit_pos, faction_color)
	_complete_ground_ring(victim.position, faction_color)
	_camera_shake(0.11)
	_proof_victim_fall(victim, attacker, faction_color, true)
	await _proof_hit_stop(0.09)
	# 5) recover with the mace low, rising out of the slam
	_proof_event("mace_recover")
	_complete_pose(ctx, 4)
	await _proof_move(attacker, ctx, strike + dir * 0.10, 0.34, 0.94,
		Tween.TRANS_QUAD, Tween.EASE_OUT).finished
	await _proof_move(attacker, ctx, strike - dir * 0.20, 0.32, 1.0).finished

func _complete_halberd(attacker: Node3D, victim: Node3D, ctx: Dictionary,
		faction_color: Color) -> void:
	var base := attacker.position
	var dir := victim.position - attacker.position
	dir.y = 0.0
	dir = dir.normalized() if dir.length() > 0.01 else Vector3(0, 0, -1)
	var hit_pos := victim.position + Vector3(0, 1.05, 0)
	# long reach: he strikes from much farther than any melee pawn and
	# never throws the halberd
	var strike := victim.position - dir * 1.58
	strike.y = base.y
	# 1) brace: butt planted, point aimed at the victim
	_proof_event("halberd_brace")
	_complete_pose(ctx, 1)
	sfx("halberd_swing", 0.45)
	await _proof_move(attacker, ctx, base - dir * 0.05, 0.32, 0.97,
		Tween.TRANS_SINE, Tween.EASE_OUT).finished
	# 2) pull-back anticipation, coiled along the shaft
	_proof_event("halberd_pull")
	_complete_pose(ctx, 2)
	sfx("halberd_swing", 0.6)
	await _proof_move(attacker, ctx, base - dir * 0.20, 0.40, 0.95,
		Tween.TRANS_SINE, Tween.EASE_OUT).finished
	_proof_event("halberd_hold")
	await get_tree().create_timer(0.07).timeout
	# 3) long thrust: lunge to long reach, point drives to the victim
	_proof_event("halberd_thrust")
	sfx("halberd_swing")
	_proof_dash_streaks(attacker, dir, ctx.shadow)
	var dash := _proof_move(attacker, ctx, strike, 0.18, 1.02,
		Tween.TRANS_QUAD, Tween.EASE_IN)
	await get_tree().create_timer(0.06).timeout
	_complete_pose(ctx, 3)
	if dash.is_running():
		await dash.finished
	# 4) impact at the point, victim falls from this instant
	_proof_event("halberd_impact")
	sfx("halberd_impact")
	sfx("armor_hit_" + ("heavy" if _victim_weight == "heavy" else "light"), 0.6)
	_haptic(60)
	_proof_impact_fx(hit_pos, faction_color)
	_camera_shake(0.07)
	_proof_victim_fall(victim, attacker, faction_color, true)
	await _proof_hit_stop(0.07)
	# 5) recoil along the shaft back to guard, then recover
	_proof_event("halberd_recoil")
	_complete_pose(ctx, 4)
	await _proof_move(attacker, ctx, strike - dir * 0.38, 0.34, 0.97,
		Tween.TRANS_QUAD, Tween.EASE_OUT).finished
	_proof_event("halberd_recover")
	await _proof_move(attacker, ctx, strike - dir * 0.55, 0.28, 1.0).finished


func _burst(pos: Vector3, color: Color) -> void:
	var particles = GPUParticles3D.new()
	particles.amount = [6, 36, 60][fx_particles]
	particles.one_shot = true
	particles.explosiveness = 0.92
	particles.lifetime = 0.8
	var pm = ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 180.0
	pm.initial_velocity_min = 1.2
	pm.initial_velocity_max = 3.2
	pm.gravity = Vector3(0, -4.5, 0)
	pm.scale_min = 0.02
	pm.scale_max = 0.05
	particles.process_material = pm
	var quad = QuadMesh.new()
	quad.size = Vector2(0.07, 0.07)
	var qm = StandardMaterial3D.new()
	qm.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	qm.albedo_color = color
	qm.albedo_texture = load("res://assets/epic/soft_dot.png")
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	quad.material = qm
	particles.draw_pass_1 = quad
	particles.position = pos
	fx_root.add_child(particles)
	particles.emitting = true
	get_tree().create_timer(1.2).timeout.connect(particles.queue_free)

## Weapon-clash sparks: fast bright streaks with gravity, melee impacts.
func _spark_burst(pos: Vector3) -> void:
	if fx_particles == 0:
		return
	var particles = GPUParticles3D.new()
	particles.amount = [0, 22, 40][fx_particles]
	particles.one_shot = true
	particles.explosiveness = 0.95
	particles.lifetime = 0.45
	var pm = ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 180.0
	pm.initial_velocity_min = 2.2
	pm.initial_velocity_max = 5.0
	pm.gravity = Vector3(0, -9.0, 0)
	pm.scale_min = 0.015
	pm.scale_max = 0.04
	particles.process_material = pm
	var quad = QuadMesh.new()
	quad.size = Vector2(0.09, 0.09)
	var qm = StandardMaterial3D.new()
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	qm.albedo_color = Color(1.0, 0.82, 0.42)
	qm.albedo_texture = load("res://assets/epic/soft_dot.png")
	qm.emission_enabled = true
	qm.emission = Color(1.0, 0.62, 0.18)
	qm.emission_energy_multiplier = 3.0
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	quad.material = qm
	particles.draw_pass_1 = quad
	particles.position = pos
	fx_root.add_child(particles)
	particles.emitting = true
	get_tree().create_timer(0.9).timeout.connect(particles.queue_free)

## Ground dust when a fallen piece hits the board: slow tan cloud that
## billows outward and settles.
func _dust_burst(pos: Vector3) -> void:
	var particles = GPUParticles3D.new()
	particles.amount = [10, 26, 44][fx_particles]
	particles.one_shot = true
	particles.explosiveness = 0.85
	particles.lifetime = 1.1
	var pm = ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 180.0
	pm.initial_velocity_min = 0.5
	pm.initial_velocity_max = 1.6
	pm.gravity = Vector3(0, -0.55, 0)
	pm.damping_min = 1.2
	pm.damping_max = 2.2
	pm.scale_min = 0.5
	pm.scale_max = 1.3
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(0.55, 0.08, 0.55)
	particles.process_material = pm
	var quad = QuadMesh.new()
	quad.size = Vector2(0.55, 0.55)
	var qm = StandardMaterial3D.new()
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.albedo_color = Color(0.78, 0.70, 0.58, 0.34)
	qm.albedo_texture = load("res://assets/epic/soft_dot.png")
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	quad.material = qm
	particles.draw_pass_1 = quad
	particles.position = pos + Vector3(0, 0.18, 0)
	fx_root.add_child(particles)
	particles.emitting = true
	get_tree().create_timer(1.6).timeout.connect(particles.queue_free)

var _env_flash_tw: Tween
var _env_flash_base := -1.0
## Lightning flash: ambient light spikes and decays, so the whole arena
## (walls, statues, dragon) lights up for a beat, not just the bolt.
func _env_flash(color: Color) -> void:
	if env_ref == null or fx_effects == 0:
		return
	if _env_flash_base < 0.0:
		_env_flash_base = env_ref.ambient_light_energy
	if _env_flash_tw and _env_flash_tw.is_valid():
		_env_flash_tw.kill()
	env_ref.ambient_light_energy = _env_flash_base + 0.85
	_env_flash_tw = create_tween()
	_env_flash_tw.tween_property(env_ref, "ambient_light_energy",
		_env_flash_base, 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_env_flash_tw.tween_callback(func() -> void: _env_flash_base = -1.0)

func _tween_to(node: Node3D, target: Vector3, dur: float, state := "walk") -> void:
	if node == null or not is_instance_valid(node):
		return
	_set_state(node, state)
	var start = node.position
	var cls: String = node.get_meta("anim_class", "armored")
	var speed = AP.STATE_MOTION[state].speed
	var t = 0.0
	var ph = 0.0
	while t < dur and is_instance_valid(node):
		var delta = get_process_delta_time()
		t += delta
		ph += delta * speed
		var k = clampf(t / dur, 0.0, 1.0)
		node.position = start.lerp(target, k)
		node.position.y = start.y + absf(sin(ph)) * AP.STATE_MOTION[state].bob
		_apply_pose(node, AP.state_pose(state, ph, cls))
		await get_tree().process_frame
	if is_instance_valid(node):
		node.position = target
		_set_state(node, "idle")

func _jump_to(node: Node3D, target: Vector3, dur: float, height: float) -> void:
	if node == null or not is_instance_valid(node):
		return
	_set_state(node, "run")
	var start = node.position
	var cls: String = node.get_meta("anim_class", "armored")
	var t = 0.0
	var ph = 0.0
	while t < dur and is_instance_valid(node):
		var delta = get_process_delta_time()
		t += delta
		ph += delta * AP.STATE_MOTION["run"].speed
		var k = clampf(t / dur, 0.0, 1.0)
		node.position = start.lerp(target, k)
		node.position.y = start.y + sin(k * PI) * height
		_apply_pose(node, AP.state_pose("jump", k * PI, cls))
		await get_tree().process_frame
	if is_instance_valid(node):
		node.position = target
		_set_state(node, "idle")

# ---------- input ----------
func _clear_highlights() -> void:
	for h in highlights:
		h.queue_free()
	highlights.clear()

func _add_indicator(kind: String, sq: int, arr: Array) -> void:
	var ind = BB.make_indicator(kind)
	ind.position += sq_to_pos(sq) # keep the builder's small y offset
	fx_root.add_child(ind)
	arr.append(ind)

## selected (amber frame) + legal (emerald disc) + capture (crimson ring),
## de-duplicated by destination (promotion moves share a square).
func _show_highlights(moves: Array, from_sq := -1) -> void:
	_clear_highlights()
	if from_sq >= 0:
		_add_indicator("selected", from_sq, highlights)
	var dests := {}
	for m in moves:
		dests[m.to] = dests.get(m.to, false) or m.capture != 0 or m.ep
	for to_sq in dests:
		_add_indicator("capture" if dests[to_sq] else "legal", to_sq, highlights)

## last_move (violet plates) + check (magenta) persist across selection.
func _refresh_persistent_indicators() -> void:
	for h in persistent_indicators:
		h.queue_free()
	persistent_indicators.clear()
	if last_move_from >= 0:
		_add_indicator("last_move", last_move_from, persistent_indicators)
		_add_indicator("last_move", last_move_to, persistent_indicators)
	if check_square >= 0:
		_add_indicator("check", check_square, persistent_indicators)

func _pick_square(screen_pos: Vector2) -> int:
	var from = camera.project_ray_origin(screen_pos)
	var dir = camera.project_ray_normal(screen_pos)
	if absf(dir.y) < 0.0001:
		return -1
	var t = (0.12 - from.y) / dir.y
	if t < 0:
		return -1
	var hit = from + dir * t
	var f = int(round(hit.x / SQ + 3.5))
	var r = int(round(3.5 - hit.z / SQ))
	if f < 0 or f > 7 or r < 0 or r > 7:
		return -1
	return r * 8 + f

func _on_tap(screen_pos: Vector2) -> void:
	if not game_active or busy or pause_panel.visible or promo_panel.visible:
		return
	if mode == "ai" and engine.turn != human_color:
		return
	var sq = _pick_square(screen_pos)
	if sq < 0:
		return
	if selected >= 0:
		var options = []
		for m in legal_cache:
			if m.from == selected and m.to == sq:
				options.append(m)
		if options.size() > 1:
			pending_promo = options
			promo_panel.visible = true
			return
		if options.size() == 1:
			_execute_move(options[0])
			return
	var p = engine.board[sq]
	if p != 0 and sign(p) == engine.turn:
		selected = sq
		legal_cache = engine.legal_moves()
		var mine = []
		for m in legal_cache:
			if m.from == sq:
				mine.append(m)
		_show_highlights(mine, sq)
		sfx("select")
		_haptic(15)
	else:
		selected = -1
		_clear_highlights()

## Settings drag scrolling. Root cause of "bottom settings buttons are
## unreachable": Godot's ScrollContainer only scrolls via wheel, its
## scrollbar, or focus -- never by dragging its content -- and this
## project disables touch<->mouse emulation (pinch), so on a phone there
## was no way to drag the list at all. This _input pass (which runs
## before the GUI pass) watches presses inside the settings scroll area;
## a mostly-vertical drag past 14 px becomes scrolling and is consumed
## so the button/slider under the finger does not fire and the camera
## behind the panel does not rotate. Taps and horizontal slider drags
## pass through untouched.
func _input(event: InputEvent) -> void:
	if settings_panel == null or not settings_panel.visible \
			or settings_scroll == null:
		return
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			_settings_drag_begin(st.position, st.index)
		else:
			_settings_drag_end(st.index)
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		_settings_drag_move(sd.position, sd.index)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_settings_drag_begin(mb.position, -1)
			else:
				_settings_drag_end(-1)
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if mm.button_mask & MOUSE_BUTTON_MASK_LEFT:
			_settings_drag_move(mm.position, -1)

func _settings_drag_begin(pos: Vector2, index: int) -> void:
	if _set_drag_active:
		# Second finger: this is a pinch/other gesture, never a scroll.
		_set_drag_active = false
		_set_drag_scrolling = false
		_set_drag_slider = null
		_set_drag_slider_active = false
		return
	if not settings_scroll.get_global_rect().has_point(pos):
		return
	_set_drag_active = true
	_set_drag_scrolling = false
	_set_drag_start = pos
	_set_drag_last = pos
	_set_drag_index = index
	_set_drag_slider = null
	_set_drag_slider_active = false
	for child in settings_list.get_children():
		if child is HSlider and child.get_global_rect().has_point(pos):
			_set_drag_slider = child
			break

func _settings_drag_move(pos: Vector2, index: int) -> void:
	if not _set_drag_active or index != _set_drag_index:
		return
	var total := pos - _set_drag_start
	# Horizontal drag on a slider adjusts it: Range only drags via mouse
	# motion, and touch->mouse emulation is off, so without this a phone
	# could only tap-to-set a volume, never drag it.
	if _set_drag_slider != null and not _set_drag_scrolling:
		if _set_drag_slider_active or (absf(total.x) > 10.0
				and absf(total.x) >= absf(total.y)):
			_set_drag_slider_active = true
			var rect := _set_drag_slider.get_global_rect()
			var frac := clampf((pos.x - rect.position.x) / rect.size.x,
				0.0, 1.0)
			if _set_drag_slider.get_layout_direction() \
					== Control.LAYOUT_DIRECTION_RTL:
				frac = 1.0 - frac
			_set_drag_slider.value = lerpf(_set_drag_slider.min_value,
				_set_drag_slider.max_value, frac)
			_set_drag_last = pos
			get_viewport().set_input_as_handled()
			return
	if not _set_drag_scrolling:
		if absf(total.y) <= 14.0 or absf(total.y) <= absf(total.x) * 1.2:
			_set_drag_last = pos
			return
		_set_drag_scrolling = true
		# The press may have reached the camera tracker (empty/label
		# area); cancel it so the board does not rotate or tap.
		dragging = false
		_tap_candidate = false
		if index >= 0:
			_touches.erase(index)
	settings_scroll.scroll_vertical -= int(round(pos.y - _set_drag_last.y))
	_set_drag_last = pos
	get_viewport().set_input_as_handled()

func _settings_drag_end(index: int) -> void:
	if not _set_drag_active or index != _set_drag_index:
		return
	var was_scrolling := _set_drag_scrolling or _set_drag_slider_active
	_set_drag_active = false
	_set_drag_scrolling = false
	_set_drag_slider = null
	_set_drag_slider_active = false
	_set_drag_index = -2
	if not was_scrolling:
		return
	# A button that received the press must not fire on the synthetic
	# release below: disable pressed buttons for this one event, then
	# re-enable them next frame (also clears their pressed visual).
	for child in settings_list.get_children():
		if child is Button and child.is_pressed():
			child.disabled = true
			child.set_pressed_no_signal(false)
			get_tree().create_timer(0.05).timeout.connect(
				func() -> void:
					if is_instance_valid(child):
						child.disabled = false)
	# Consume the release so the control under the finger never fires,
	# then deliver a synthetic release far outside the panel so a button
	# or slider that received the original press resets its pressed /
	# dragging visual state instead of sticking.
	get_viewport().set_input_as_handled()
	if index >= 0:
		var rel := InputEventScreenTouch.new()
		rel.index = index
		rel.position = Vector2(-100, -100)
		rel.pressed = false
		get_viewport().push_input(rel, true)
	else:
		var rel := InputEventMouseButton.new()
		rel.button_index = MOUSE_BUTTON_LEFT
		rel.position = Vector2(-100, -100)
		rel.pressed = false
		get_viewport().push_input(rel, true)

## Camera/tap input. This is _unhandled_input, so HUD Buttons (which
## consume their own touch/mouse in the GUI pass) never reach here.
## Touch is tracked per finger index: 1 finger = drag/tap, 2 fingers =
## pinch zoom by distance ratio with the baseline re-taken whenever the
## finger set changes, so starting/ending a pinch never jumps. Mouse is
## the desktop path; project.godot disables touch<->mouse emulation so
## no event is ever delivered twice. During a cinematic capture the
## touches are still tracked (no stuck state) but not applied.
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb = event as InputEventMouseButton
		if not _touches.is_empty():
			return # real fingers own the gesture; ignore any stray mouse
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				dragging = true
				drag_moved = 0.0
				if not _cinematic_active and cam_tween and cam_tween.is_valid(): cam_tween.kill()
			else:
				if dragging and drag_moved < 8.0:
					_on_tap(mb.position)
				dragging = false
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			if not _cinematic_active:
				auto_orbit = false
				if cam_tween and cam_tween.is_valid(): cam_tween.kill()
				distance = clampf(distance - 1.6, 8.0, 48.0)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			if not _cinematic_active:
				auto_orbit = false
				if cam_tween and cam_tween.is_valid(): cam_tween.kill()
				distance = clampf(distance + 1.6, 8.0, 48.0)
	elif event is InputEventMouseMotion and dragging and _touches.is_empty():
		var mm = event as InputEventMouseMotion
		drag_moved += mm.relative.length()
		if drag_moved >= 8.0 and not _cinematic_active:
			auto_orbit = false
			yaw -= mm.relative.x * 0.005
			pitch = clampf(pitch + mm.relative.y * 0.004, 0.18, 1.25)
	elif event is InputEventScreenTouch:
		var st = event as InputEventScreenTouch
		if st.pressed:
			_touches[st.index] = st.position
			if _touches.size() == 1:
				dragging = true
				drag_moved = 0.0
				_tap_candidate = true
				_touch_drag_index = st.index
				if not _cinematic_active and cam_tween and cam_tween.is_valid(): cam_tween.kill()
			elif _touches.size() == 2:
				# Second finger: pinch begins. Baseline = current distance,
				# so the first pinch movement zooms from exactly here.
				_pinch_active = true
				_pinch_pair = _touches.keys()
				_pinch_dist = _touches[_pinch_pair[0]].distance_to(_touches[_pinch_pair[1]])
				_tap_candidate = false
				drag_moved = 999.0 # a pinch can never end as a tap
				auto_orbit = false
				if not _cinematic_active and cam_tween and cam_tween.is_valid(): cam_tween.kill()
		else:
			var was_pinch_finger = _pinch_active and st.index in _pinch_pair
			_touches.erase(st.index)
			if _touches.size() >= 2 and was_pinch_finger:
				# A third finger remains: re-baseline the new pair, no jump.
				_pinch_pair = [_touches.keys()[0], _touches.keys()[1]]
				_pinch_dist = _touches[_pinch_pair[0]].distance_to(_touches[_pinch_pair[1]])
			elif _touches.size() == 1:
				# Pinch ends, one finger stays: it becomes the drag finger.
				# ScreenDrag.relative is per-finger, so dragging resumes
				# from its current position with no jump and no zoom.
				_pinch_active = false
				_pinch_pair = [-1, -1]
				_touch_drag_index = _touches.keys()[0]
				dragging = true
			elif _touches.is_empty():
				if _tap_candidate and drag_moved < 14.0:
					_on_tap(st.position)
				_pinch_active = false
				_pinch_pair = [-1, -1]
				_tap_candidate = false
				_touch_drag_index = -1
				dragging = false
	elif event is InputEventScreenDrag:
		var sd = event as InputEventScreenDrag
		if not _touches.has(sd.index):
			return
		_touches[sd.index] = sd.position
		if _pinch_active and sd.index in _pinch_pair:
			var new_dist = _touches[_pinch_pair[0]].distance_to(_touches[_pinch_pair[1]])
			if _pinch_dist > 1.0 and new_dist > 1.0 and not _cinematic_active:
				# Fingers apart -> factor > 1 -> distance shrinks (zoom in).
				distance = clampf(distance * _pinch_dist / new_dist, 8.0, 48.0)
			_pinch_dist = new_dist
		elif _touches.size() == 1 and sd.index == _touch_drag_index:
			drag_moved += sd.relative.length()
			if drag_moved >= 14.0 and not _cinematic_active:
				auto_orbit = false
				yaw -= sd.relative.x * 0.006
				pitch = clampf(pitch + sd.relative.y * 0.005, 0.18, 1.25)
	elif event is InputEventMagnifyGesture:
		# Trackpad pinch (desktop); Android touch pinch is handled above.
		var mg = event as InputEventMagnifyGesture
		if not _cinematic_active:
			auto_orbit = false
			distance = clampf(distance / mg.factor, 8.0, 48.0)

func _update_camera() -> void:
	if cam_look_y != cam_target.y:
		cam_look_y = cam_target.y # keep the legacy look-height in sync
	# Hard guard (in _camera_pos_for): never let the camera cross the
	# backdrop layers (new-arena mid planes r32.5, legacy walls r34),
	# measured on the absolute radius since cam_target moves to the duel.
	camera.global_position = _camera_pos_for(cam_target, yaw, pitch, distance)
	camera.look_at(cam_target, Vector3.UP)

## SubViewport budget: pieces in walk/attack/hit/death render every frame;
## idle pieces render round-robin, 6 per frame (~11 fps idle sway at 60 fps),
## instead of all 32 rendering every frame. Idle pose is applied ONLY to
## the pieces rendered this frame (master audio fix: posing all 32 every
## frame cost ~0.82 ms of main-thread CPU per frame in the dev env and
## starved the audio buffer on the phone during camera drags).
func _refresh_viewports() -> void:
	var idle_nodes: Array = []
	for sq in piece_nodes:
		var n = piece_nodes[sq]
		if not is_instance_valid(n) or not n.has_meta("viewport"):
			continue
		if n.get_meta("anim_state", "idle") == "idle":
			idle_nodes.append(n)
		else:
			n.get_meta("viewport").render_target_update_mode = SubViewport.UPDATE_ONCE
			vp_render_requests += 1
	for n in fx_nodes:
		if is_instance_valid(n) and n.has_meta("viewport"):
			n.get_meta("viewport").render_target_update_mode = SubViewport.UPDATE_ONCE
			vp_render_requests += 1
	if idle_nodes.is_empty():
		return
	for k in mini(6, idle_nodes.size()):
		_vp_rr = (_vp_rr + 1) % idle_nodes.size()
		var n = idle_nodes[_vp_rr]
		var ph = time * AP.STATE_MOTION["idle"].speed + n.get_meta("idle_phase", 0.0)
		n.position.y = n.get_meta("base_y", 0.12) # grounded: no idle float
		_apply_pose(n, AP.state_pose("idle", ph, n.get_meta("anim_class", "armored")))
		n.get_meta("viewport").render_target_update_mode = SubViewport.UPDATE_ONCE
		vp_render_requests += 1

func _process(delta: float) -> void:
	time += delta
	if auto_orbit and not dragging:
		yaw += delta * 0.07
	_update_camera()
	if shake_amount > 0.001:
		camera.position += Vector3(randf_range(-shake_amount, shake_amount), randf_range(-shake_amount, shake_amount), 0)
		shake_amount *= pow(0.001, delta)
	if game_active and clock_enabled and not pause_panel.visible and not busy:
		clocks[engine.turn] -= delta
		if clocks[engine.turn] <= 0.0:
			_end_game(-engine.turn, tr_key("timeout"))
	# Idle breathing pose is applied in _refresh_viewports, only to the
	# 6 pieces rendered this frame. Victory (few pieces, end of game)
	# still poses every frame here.
	for sq in piece_nodes:
		var n2 = piece_nodes[sq]
		if not is_instance_valid(n2) or not n2.has_meta("bones"):
			continue
		var st: String = n2.get_meta("anim_state", "")
		if st == "victory":
			var ph3 = time * AP.STATE_MOTION["victory"].speed + n2.get_meta("idle_phase", 0.0)
			_apply_pose(n2, AP.state_pose("victory", ph3, n2.get_meta("anim_class", "armored")))
			n2.position.y = piece_base_y.get(sq, 0.12) + absf(sin(ph3)) * 0.30
	# Gentle indicator pulse
	var pulse_phase = fmod(time / 0.7, 1.0)
	for i in highlights.size():
		if is_instance_valid(highlights[i]):
			BB.set_pulse(highlights[i], fmod(pulse_phase + i * 0.03, 1.0))
	for i in persistent_indicators.size():
		if is_instance_valid(persistent_indicators[i]):
			BB.set_pulse(persistent_indicators[i], pulse_phase)
	# Dragon ambience: occasional roar / wing flaps (breath via signal).
	# Dragons sweep the far arc relative to the camera azimuth, so they
	# stay visible behind the board and never cross in front of it.
	for d in dragons:
		if is_instance_valid(d) and d.has_method("set_camera_azimuth"):
			d.set_camera_azimuth(yaw)
	if not dragons.is_empty():
		_dragon_roar_t -= delta
		_dragon_wing_t -= delta
		if _dragon_roar_t <= 0.0:
			_dragon_roar_t = randf_range(18.0, 30.0)
			sfx("dragon_roar", 0.5)
		if _dragon_wing_t <= 0.0:
			_dragon_wing_t = randf_range(6.0, 9.0)
			var d0 = dragons[0]
			if not d0.has_method("is_flying") or d0.is_flying():
				sfx("dragon_wing_flap", 0.3)
				if randf() < 0.22:
					sfx("dragon_flyby", 0.35)
	_refresh_viewports()
	if hud.visible:
		var clock_text = "♔ " + _fmt_clock(clocks[1]) + "    ♚ " + _fmt_clock(clocks[-1])
		if clock_text != _clock_shown:
			_clock_shown = clock_text
			clock_label.text = clock_text


# ---------- Character Showcase ----------
var showcase_ui: HBoxContainer
func _show_showcase() -> void:
	showcase_active = true
	menu_panel.visible = false
	hud.visible = false
	for c in pieces_root.get_children(): c.queue_free()
	piece_nodes.clear()
	if showcase_root: showcase_root.queue_free()
	showcase_root = Node3D.new()
	add_child(showcase_root)
	showcase_nodes.clear()
	var ids = []
	for faction in ["light", "shadow"]:
		for t in ["king","queen","bishop","knight","rook"]:
			ids.append(faction + "_" + t)
		for v in PAWN_VARIANTS:
			ids.append(faction + "_pawn_" + v)
	for i in ids.size():
		var node = Node3D.new()
		var spr = Sprite3D.new()
		var pawn_idx = PAWN_VARIANTS.find(ids[i].split("_pawn_")[1]) if ids[i].contains("_pawn_") else -1
		var tex_name = ids[i].split("_pawn_")[0] + "_pawn_" + str(pawn_idx) if pawn_idx >= 0 else ids[i] + "_sprite"
		spr.texture = load("res://assets/" + tex_name + ".png")
		spr.pixel_size = 0.0026
		spr.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		spr.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		spr.position = Vector3(0, 1.0, 0)
		node.add_child(spr)
		var col = i % 13
		var row = i / 13
		node.position = Vector3((col - 6) * 0.98, 0.12, (row - 0.5) * 2.4)
		node.rotation_degrees.y = 0.0 if row == 0 else 180.0
		node.scale = Vector3.ONE * 0.78
		showcase_root.add_child(node)
		showcase_nodes.append(node)
		var label = Label3D.new()
		label.text = ids[i]
		label.font_size = 42
		label.pixel_size = 0.0028
		label.position = node.position + Vector3(0, 1.55, 0)
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.modulate = Color(0.95, 0.85, 0.55)
		showcase_root.add_child(label)
	auto_orbit = false
	_cam_tween_to(0.0, 0.38, 22.0, 0.8) # smooth glide into the showcase
	if showcase_ui == null:
		showcase_ui = HBoxContainer.new()
		showcase_ui.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
		showcase_ui.position = Vector2(-200, -64)
		showcase_ui.add_theme_constant_override("separation", 12)
		ui.add_child(showcase_ui)
		var back_b = _style_btn(Button.new())
		back_b.name = "back"
		back_b.pressed.connect(_hide_showcase)
		showcase_ui.add_child(back_b)
		var atk_b = _style_btn(Button.new())
		atk_b.name = "attack"
		atk_b.pressed.connect(_showcase_attack_demo)
		showcase_ui.add_child(atk_b)
	showcase_ui.get_node("back").text = tr_key("back")
	showcase_ui.get_node("attack").text = tr_key("attack_demo")
	showcase_ui.visible = true

func _hide_showcase() -> void:
	showcase_active = false
	if showcase_root: showcase_root.queue_free()
	showcase_nodes.clear()
	if showcase_ui: showcase_ui.visible = false
	engine = ChessEngine.new()
	_spawn_all_pieces()
	_show_menu()

func _showcase_attack_demo() -> void:
	if busy: return
	busy = true
	var profiles = ["king","queen","magic","lance","rook","slash","spear","axe","bow","fast","crossbow","mace","halberd","mage"]
	for i in showcase_nodes.size():
		var node = showcase_nodes[i]
		if is_instance_valid(node):
			_attack_animation(node, node, profiles[i % profiles.size()], Color(0.9, 0.75, 0.3))
		await get_tree().create_timer(0.18).timeout
	await get_tree().create_timer(1.2).timeout
	busy = false


func _shockwave(pos: Vector3, color: Color) -> void:
	var ring = MeshInstance3D.new()
	var torus = TorusMesh.new()
	torus.inner_radius = 0.28
	torus.outer_radius = 0.36
	torus.rings = 40
	torus.ring_segments = 6
	var m = mat(color, 0.4, 0.0, color, 2.5)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	torus.material = m
	ring.mesh = torus
	ring.position = pos + Vector3(0, 0.15, 0)
	fx_root.add_child(ring)
	var tw = create_tween()
	tw.set_parallel(true)
	tw.tween_property(ring, "scale", Vector3(6, 1, 6), 0.55)
	tw.tween_property(m, "albedo_color:a", 0.0, 0.55)
	tw.chain().tween_callback(ring.queue_free)

var shake_amount := 0.0
func _camera_shake(amount: float) -> void:
	shake_amount = amount



# ---------- epic cinematic upgrade (v3.4.0) ----------
## Knight spear-throw, rook bomb, king heavy greatsword, bishop magic,
## queen sky-lightning, dynamic ground damage, checkmate kingdom
## collapse, 40 s cinematic intro. Same approved method as the pawn
## proof/complete: identity-matched pose frames (assets/epic/, generated
## from the original sprites) on a billboard overlay during the attack
## only + node motion + real travelling effects + hit-stop + victim fall
## starting AT the impact instant. Cosmetic only; legal order is always
## prep -> attack/projectile -> impact -> victim removal -> advance.
## The bow pawn and all eight pawns are untouched by this section.
const EPIC_POSES = {"light_knight_sprite": "light_knight",
	"shadow_knight_sprite": "shadow_knight",
	"light_rook_sprite": "light_rook", "shadow_rook_sprite": "shadow_rook",
	"light_king_sprite": "light_king", "shadow_king_sprite": "shadow_king",
	"light_bishop_sprite": "light_bishop",
	"shadow_bishop_sprite": "shadow_bishop",
	"light_queen_sprite": "light_queen",
	"shadow_queen_sprite": "shadow_queen"}
const EPIC_PROFILES = ["lance", "rook", "king", "magic", "queen"]
# pixel_size per pose (measured: pose-1 height = rig height, sheet scale
# consistent across the 4 poses of a kind; see tools-epic/pose_meta.json)
const EPIC_PIXEL = {
	"light_knight": [0.003406, 0.003335, 0.002680, 0.002891],
	"shadow_knight": [0.003406, 0.002879, 0.002307, 0.002581],
	"light_rook": [0.003562, 0.004026, 0.003786, 0.003662],
	"shadow_rook": [0.003562, 0.003708, 0.004148, 0.004044],
	"light_king": [0.003801, 0.004354, 0.003801, 0.003801],
	"shadow_king": [0.004406, 0.005161, 0.004106, 0.004385],
	"light_bishop": [0.003375, 0.003875, 0.003293, 0.003477],
	"shadow_bishop": [0.003375, 0.004179, 0.003548, 0.003585],
	"light_queen": [0.003438, 0.004206, 0.004327, 0.004264],
	"shadow_queen": [0.003438, 0.004305, 0.004297, 0.003429]}
# body-centre x fraction per pose (alpha centroids, pulled toward the
# body where weapon/beam/magic extends far past it)
const EPIC_ANCHOR = {
	"light_knight": [0.48, 0.50, 0.52, 0.52],
	"shadow_knight": [0.49, 0.48, 0.52, 0.50],
	"light_rook": [0.46, 0.48, 0.51, 0.46],
	"shadow_rook": [0.50, 0.49, 0.46, 0.50],
	"light_king": [0.53, 0.53, 0.45, 0.46],
	"shadow_king": [0.48, 0.51, 0.46, 0.46],
	"light_bishop": [0.46, 0.47, 0.40, 0.47],
	"shadow_bishop": [0.47, 0.45, 0.45, 0.58],
	"light_queen": [0.54, 0.46, 0.50, 0.49],
	"shadow_queen": [0.48, 0.45, 0.51, 0.51]}

func _epic_attack(attacker: Node3D, victim: Node3D, profile: String,
		faction_color: Color) -> void:
	var kind: String = EPIC_POSES[attacker.get_meta("tex_name", "")]
	var shadow := kind.begins_with("shadow")
	var flip := false
	if camera and not camera.is_position_behind(attacker.position) \
			and not camera.is_position_behind(victim.position):
		flip = camera.unproject_position(victim.position).x \
			< camera.unproject_position(attacker.position).x
	var rig: Sprite3D = null
	for ch in attacker.get_children():
		if ch is Sprite3D:
			rig = ch
	var overlay := Sprite3D.new()
	overlay.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	overlay.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	overlay.flip_h = flip
	attacker.add_child(overlay)
	if rig:
		rig.visible = false
	var ctx := {"kind": kind, "shadow": shadow, "flip": flip,
		"overlay": overlay, "rig": rig}
	_set_state(attacker, "attack")
	proof_last = {"profile": profile, "kind": kind, "arc_parts": 0}
	epic_last = {"profile": profile, "kind": kind}
	match profile:
		"lance": await _epic_knight(attacker, victim, ctx, faction_color)
		"rook": await _epic_rook(attacker, victim, ctx, faction_color)
		"king": await _epic_king(attacker, victim, ctx, faction_color)
		"magic": await _epic_bishop(attacker, victim, ctx, faction_color)
		"queen": await _epic_queen(attacker, victim, ctx, faction_color)
	overlay.queue_free()
	if rig and is_instance_valid(rig):
		rig.visible = true
	_set_state(attacker, "idle")

func _epic_pose(ctx: Dictionary, idx: int) -> void:
	var overlay: Sprite3D = ctx.overlay
	var tex: Texture2D = load("res://assets/epic/%s_%d.png" % [ctx.kind, idx])
	overlay.texture = tex
	overlay.pixel_size = EPIC_PIXEL[ctx.kind][idx - 1]
	var anchor: float = EPIC_ANCHOR[ctx.kind][idx - 1]
	overlay.offset = Vector2((0.5 - anchor) * tex.get_width()
		* (-1.0 if ctx.flip else 1.0), 0)
	overlay.position = Vector3(0, tex.get_height() * overlay.pixel_size * 0.5, 0)

func _epic_dir(attacker: Node3D, victim: Node3D) -> Vector3:
	var dir := victim.position - attacker.position
	dir.y = 0.0
	return dir.normalized() if dir.length() > 0.01 else Vector3(0, 0, -1)

## Camera-facing drawn sprite quad (bomb / crystal / fireball / sword).
## Drawn art stays readable from any orbit angle; never a bare primitive.
func _epic_sprite_quad(tex_path: String, size: Vector2,
		additive := false) -> MeshInstance3D:
	var quad := MeshInstance3D.new()
	var mesh := QuadMesh.new()
	mesh.size = size
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if additive:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_texture = load(tex_path)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.material = m
	quad.mesh = mesh
	return quad

func _epic_face_camera(node: Node3D) -> void:
	if camera and is_instance_valid(node):
		node.look_at(camera.global_position, Vector3.UP)
		node.rotate_object_local(Vector3(0, 1, 0), PI)

## Orient a camera-facing quad so its local +X (drawn tip direction)
## points along the on-screen direction from->to.
func _epic_orient_screen(node: Node3D, from: Vector3, to: Vector3) -> void:
	if camera == null or not is_instance_valid(node):
		return
	_epic_face_camera(node)
	if camera.is_position_behind(from) or camera.is_position_behind(to):
		return
	var a := camera.unproject_position(from)
	var b := camera.unproject_position(to)
	var ang := atan2(-(b.y - a.y), b.x - a.x)
	node.rotate_object_local(Vector3(0, 0, 1), ang)

# ----- knight: real spear throw from the rider's hand -----
func _epic_knight(attacker: Node3D, victim: Node3D, ctx: Dictionary,
		faction_color: Color) -> void:
	var base := attacker.position
	var dir := _epic_dir(attacker, victim)
	var hit_pos := victim.position + Vector3(0, 1.10, 0)
	# 1) ready on his own square, lance upright, horse alert
	_proof_event("knight_ready")
	_epic_pose(ctx, 1)
	sfx("lance_swing", 0.45)
	await _proof_move(attacker, ctx, base - dir * 0.05, 0.34, 0.98,
		Tween.TRANS_SINE, Tween.EASE_OUT).finished
	# 2) pull the lance back over the shoulder, horse rears, coil hold
	_proof_event("knight_coil")
	_epic_pose(ctx, 2)
	sfx("lance_swing", 0.6)
	await _proof_move(attacker, ctx, base - dir * 0.22 + Vector3(0, 0.10, 0),
		0.46, 0.95, Tween.TRANS_SINE, Tween.EASE_OUT).finished
	await get_tree().create_timer(0.10).timeout
	# 3) throw: empty hand follow-through, banner lance flies from the hand
	_proof_event("knight_release")
	_epic_pose(ctx, 3)
	sfx("spear_throw")
	var spear := Node3D.new()
	var hand := base + dir * 0.45 + Vector3(0, 1.95, 0)
	spear.position = hand
	fx_root.add_child(spear)
	_build_thrown_spear(spear, ctx.shadow)
	_epic_lance_banner(spear, ctx.shadow)
	projectile_in_flight = true
	last_projectile_kind = "knight_lance"
	var lunge := _proof_move(attacker, ctx, base + dir * 0.30, 0.16, 1.02,
		Tween.TRANS_QUAD, Tween.EASE_IN)
	var dist := hand.distance_to(hit_pos)
	await _proof_spear_flight(spear, hand, hit_pos,
		clampf(dist / 13.0, 0.34, 0.85), 0.55, false)
	if lunge.is_running():
		await lunge.finished
	projectile_in_flight = false
	if _cinematic_active:
		cam_target = _duel_base_target
	# 4) impact: victim falls from this instant, spear stuck briefly
	_proof_event("knight_impact")
	sfx("lance_impact")
	sfx("armor_hit_" + ("heavy" if _victim_weight == "heavy" else "light"), 0.6)
	_haptic(60)
	_proof_impact_fx(hit_pos, faction_color)
	_epic_ground_damage(victim.position, "spear", ctx.shadow)
	_camera_shake(0.06)
	_proof_victim_fall(victim, attacker, faction_color, true)
	await _proof_hit_stop(0.07)
	spear.position = hit_pos - dir * 0.32
	var stuck := create_tween()
	stuck.tween_property(spear, "position",
		hit_pos - dir * 0.05 + Vector3(0, -0.5, 0), 0.34) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	stuck.tween_callback(spear.queue_free)
	# 5) recover upright; the horse then leaps onto the square (advance)
	_proof_event("knight_recover")
	_epic_pose(ctx, 4)
	await _proof_move(attacker, ctx, base + dir * 0.08, 0.40, 1.0).finished

## Knight's banner on the thrown lance (white/blue cross light,
## tattered purple shadow), fluttering behind the head.
func _epic_lance_banner(spear: Node3D, shadow: bool) -> void:
	var banner := MeshInstance3D.new()
	var mesh := QuadMesh.new()
	mesh.size = Vector2(0.34, 0.22)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0.30, 0.10, 0.42) if shadow else Color(0.94, 0.95, 0.98)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.material = m
	banner.mesh = mesh
	banner.name = "Banner"
	banner.rotation_degrees.y = 90.0 # hangs along the shaft (flight axis)
	banner.position = Vector3(0, -0.14, -0.30)
	spear.add_child(banner)
	var cross_m := mat(Color(0.85, 0.20, 0.85) if shadow
		else Color(0.85, 0.62, 0.15), 0.6, 0.0,
		Color(0.6, 0.1, 0.7) if shadow else Color(0.7, 0.5, 0.1), 0.4)
	cross_m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for side_x in [-0.012, 0.012]:
		for sz in [Vector3(0.012, 0.05, 0.20), Vector3(0.012, 0.16, 0.05)]:
			var bar := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = sz
			bm.material = cross_m
			bar.mesh = bm
			bar.position = Vector3(side_x, -0.14, -0.30)
			spear.add_child(bar)
	last_projectile_parts += 3

# ----- rook: charge, mortar bomb, cinematic explosion -----
func _epic_rook(attacker: Node3D, victim: Node3D, ctx: Dictionary,
		faction_color: Color) -> void:
	var base := attacker.position
	var dir := _epic_dir(attacker, victim)
	# 1) brace ready
	_proof_event("rook_ready")
	_epic_pose(ctx, 1)
	sfx("rook_swing", 0.5)
	await _proof_move(attacker, ctx, base - dir * 0.04, 0.36, 0.98,
		Tween.TRANS_SINE, Tween.EASE_OUT).finished
	# 2) charge: hatch opens, energy core glows, ground trembles lightly
	_proof_event("rook_charge")
	_epic_pose(ctx, 2)
	sfx("storm_charge", 0.55)
	var charge_light := OmniLight3D.new()
	charge_light.light_color = Color(1.0, 0.45, 0.15)
	charge_light.light_energy = 0.0
	charge_light.omni_range = 5.0
	charge_light.position = base + Vector3(0, 2.45, 0)
	charge_light.visible = fx_effects > 0
	fx_root.add_child(charge_light)
	var cl_tw := create_tween()
	cl_tw.tween_property(charge_light, "light_energy", 2.4, 0.55)
	await _proof_move(attacker, ctx, base - dir * 0.10, 0.55, 0.94,
		Tween.TRANS_SINE, Tween.EASE_OUT).finished
	_camera_shake(0.025)
	await get_tree().create_timer(0.12).timeout
	# 3) launch: heavy bomb arcs from the hatch to the target square
	_proof_event("rook_launch")
	_epic_pose(ctx, 3)
	sfx("bomb_launch")
	sfx("bomb_whistle", 0.8)
	charge_light.queue_free()
	var bomb := Node3D.new()
	var muzzle := base + dir * 0.15 + Vector3(0, 2.55, 0)
	bomb.position = muzzle
	fx_root.add_child(bomb)
	_epic_build_bomb(bomb, ctx.shadow)
	projectile_in_flight = true
	last_projectile_kind = "rook_bomb"
	var target := victim.position + Vector3(0, 0.55, 0)
	var recoil := _proof_move(attacker, ctx, base - dir * 0.30, 0.20, 1.03,
		Tween.TRANS_QUAD, Tween.EASE_OUT)
	var dist := muzzle.distance_to(target)
	await _epic_bomb_flight(bomb, muzzle, target,
		clampf(dist / 10.5, 0.55, 1.15))
	if recoil.is_running():
		await recoil.finished
	projectile_in_flight = false
	if _cinematic_active:
		cam_target = _duel_base_target
	bomb.queue_free()
	# 4) explosion on the target square BEFORE any advance
	_proof_event("rook_impact")
	_epic_explosion(victim.position, ctx.shadow)
	sfx("explosion_big")
	sfx("ground_crack", 0.9)
	_haptic(90)
	_epic_ground_damage(victim.position, "bomb", ctx.shadow)
	_camera_shake(0.13)
	_proof_victim_fall(victim, attacker, faction_color, true)
	await _proof_hit_stop(0.09)
	# 5) recover, hatch closes, smoke drifts
	_proof_event("rook_recover")
	_epic_pose(ctx, 4)
	_dust_burst(base + Vector3(0, 2.2, 0))
	await _proof_move(attacker, ctx, base, 0.48, 1.0).finished

## Heavy drawn bomb (review fix: NOT a smooth sphere): painted iron
## shell with riveted bands/straps, skull emblem, glowing cracks,
## mortar fins and a lit rope fuse, as a camera-facing sprite with
## spark + smoke particles and a faction light.
func _epic_build_bomb(root_node: Node3D, shadow: bool) -> int:
	var parts := 0
	var sprite := _epic_sprite_quad("res://assets/epic/bomb_%s.png"
		% ("shadow" if shadow else "light"), Vector2(1.18, 1.18))
	sprite.name = "BombSprite"
	root_node.add_child(sprite)
	parts += 1
	var glow := _epic_sprite_quad("res://assets/epic/soft_dot.png",
		Vector2(1.7, 1.7), true)
	var gm := (glow.mesh as QuadMesh).material as StandardMaterial3D
	gm.albedo_color = Color(1.0, 0.42, 0.12, 0.34) if shadow \
		else Color(1.0, 0.58, 0.18, 0.30)
	glow.position.z = 0.06
	root_node.add_child(glow)
	parts += 1
	if fx_particles > 0:
		var sparks := GPUParticles3D.new()
		sparks.amount = [0, 26, 40][fx_particles]
		sparks.lifetime = 0.38
		sparks.local_coords = false
		var pm := ParticleProcessMaterial.new()
		pm.direction = Vector3(0.4, 1, 0)
		pm.spread = 60.0
		pm.initial_velocity_min = 0.8
		pm.initial_velocity_max = 1.9
		pm.gravity = Vector3(0, -3.4, 0)
		pm.scale_min = 0.5
		pm.scale_max = 1.0
		sparks.process_material = pm
		var dot := SphereMesh.new()
		dot.radius = 0.022
		dot.height = 0.044
		dot.radial_segments = 6
		dot.rings = 3
		var dm := StandardMaterial3D.new()
		dm.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
		dm.albedo_color = Color(1.0, 0.82, 0.36)
		dm.emission_enabled = true
		dm.emission = Color(1.0, 0.55, 0.12)
		dm.emission_energy_multiplier = 3.4
		dot.material = dm
		sparks.draw_pass_1 = dot
		sparks.position = Vector3(0.30, 0.52, 0)
		root_node.add_child(sparks)
		parts += 1
		var smoke := GPUParticles3D.new()
		smoke.amount = [0, 30, 46][fx_particles]
		smoke.lifetime = 0.62
		smoke.local_coords = false
		var sm2 := ParticleProcessMaterial.new()
		sm2.direction = Vector3(0, 1, 0)
		sm2.spread = 26.0
		sm2.initial_velocity_min = 0.25
		sm2.initial_velocity_max = 0.7
		sm2.gravity = Vector3(0, 0.9, 0)
		sm2.scale_min = 0.7
		sm2.scale_max = 1.5
		var ramp := Gradient.new()
		ramp.set_color(0, Color(0.32, 0.30, 0.34, 0.55))
		ramp.set_color(1, Color(0.32, 0.30, 0.34, 0.0))
		var ramp_tex := GradientTexture1D.new()
		ramp_tex.gradient = ramp
		sm2.color_ramp = ramp_tex
		smoke.process_material = sm2
		var quad := QuadMesh.new()
		quad.size = Vector2(0.42, 0.42)
		var qm := StandardMaterial3D.new()
		qm.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
		qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		qm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		qm.vertex_color_use_as_albedo = true
		qm.albedo_texture = load("res://assets/epic/soft_dot.png")
		quad.material = qm
		smoke.draw_pass_1 = quad
		root_node.add_child(smoke)
		parts += 1
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.48, 0.16)
	light.light_energy = 1.6
	light.omni_range = 4.5
	light.visible = fx_effects > 0
	root_node.add_child(light)
	parts += 1
	parts += 2 # drawn riveted bands + lit fuse (painted layers)
	last_projectile_parts = parts
	epic_last["bomb_parts"] = parts
	return parts

func _epic_bomb_flight(bomb: Node3D, from: Vector3, to: Vector3,
		dur: float) -> void:
	var bt := 0.0
	var mid_sent := false
	while bt < dur and is_instance_valid(bomb):
		bt += get_process_delta_time()
		var k := clampf(bt / dur, 0.0, 1.0)
		bomb.position = from.lerp(to, k) + Vector3(0, sin(k * PI) * 1.55, 0)
		_epic_face_camera(bomb)
		bomb.rotate_object_local(Vector3(0, 0, 1), sin(bt * 7.0) * 0.16)
		if k >= 0.45 and not mid_sent:
			mid_sent = true
			_proof_event("rook_bomb_mid")
		_track_duel_target(bomb.position, from, to, k)
		await get_tree().process_frame
	if is_instance_valid(bomb):
		bomb.position = to

## Cinematic explosion (review fix): drawn orange fireball sprite
## expanding + fading, orange shockwave, flame/dust/debris particles,
## warm light. Never a blue-white flash, for either faction.
func _epic_explosion(pos: Vector3, shadow: bool) -> void:
	var core_color := Color(1.0, 0.46, 0.13) if shadow else Color(1.0, 0.56, 0.16)
	_env_flash(core_color)
	_shockwave(pos, core_color)
	_shockwave(pos + Vector3(0, 0.35, 0), Color(1.0, 0.72, 0.32))
	var ball := _epic_sprite_quad("res://assets/epic/fireball%s.png"
		% ("_shadow" if shadow else ""), Vector2(1.5, 1.5))
	ball.position = pos + Vector3(0, 0.85, 0)
	fx_root.add_child(ball)
	_epic_face_camera(ball)
	var bmat := (ball.mesh as QuadMesh).material as StandardMaterial3D
	var btw := create_tween().set_parallel(true)
	btw.tween_property(ball, "scale", Vector3(3.1, 2.8, 1.0), 0.42) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	btw.tween_property(ball, "position:y", pos.y + 1.45, 0.55) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	btw.tween_property(bmat, "albedo_color:a", 0.0, 0.62).set_delay(0.14)
	btw.chain().tween_callback(ball.queue_free)
	var light := OmniLight3D.new()
	light.light_color = core_color
	light.light_energy = 4.4
	light.omni_range = 9.5
	light.position = pos + Vector3(0, 1.1, 0)
	light.visible = fx_effects > 0
	fx_root.add_child(light)
	var ltw := create_tween()
	ltw.tween_property(light, "light_energy", 0.0, 0.7)
	ltw.tween_callback(light.queue_free)
	if fx_particles > 0:
		var flame := GPUParticles3D.new()
		flame.amount = [0, 64, 104][fx_particles]
		flame.one_shot = true
		flame.explosiveness = 0.92
		flame.lifetime = 0.8
		var pm := ParticleProcessMaterial.new()
		pm.direction = Vector3(0, 1, 0)
		pm.spread = 46.0
		pm.initial_velocity_min = 3.0
		pm.initial_velocity_max = 6.4
		pm.gravity = Vector3(0, 1.8, 0)
		pm.damping_min = 1.4
		pm.damping_max = 2.6
		pm.scale_min = 0.8
		pm.scale_max = 1.9
		var ramp := Gradient.new()
		ramp.set_color(0, Color(1.0, 0.92, 0.66, 0.95))
		ramp.set_color(1, Color(0.72, 0.22, 0.05, 0.0))
		ramp.add_point(0.45, Color(1.0, 0.52, 0.14, 0.88))
		var ramp_tex := GradientTexture1D.new()
		ramp_tex.gradient = ramp
		pm.color_ramp = ramp_tex
		flame.process_material = pm
		var quad := QuadMesh.new()
		quad.size = Vector2(0.62, 0.62)
		var qm := StandardMaterial3D.new()
		qm.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
		qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		qm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		qm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		qm.vertex_color_use_as_albedo = true
		qm.albedo_texture = load("res://assets/epic/soft_dot.png")
		quad.material = qm
		flame.draw_pass_1 = quad
		flame.position = pos + Vector3(0, 0.45, 0)
		fx_root.add_child(flame)
		flame.emitting = true
		get_tree().create_timer(1.5).timeout.connect(flame.queue_free)
		var debris := GPUParticles3D.new()
		debris.amount = [0, 28, 44][fx_particles]
		debris.one_shot = true
		debris.explosiveness = 0.95
		debris.lifetime = 0.95
		var dm2 := ParticleProcessMaterial.new()
		dm2.direction = Vector3(0, 1, 0)
		dm2.spread = 58.0
		dm2.initial_velocity_min = 3.0
		dm2.initial_velocity_max = 6.8
		dm2.gravity = Vector3(0, -10.5, 0)
		dm2.angular_velocity_min = -320.0
		dm2.angular_velocity_max = 320.0
		dm2.scale_min = 0.7
		dm2.scale_max = 1.5
		debris.process_material = dm2
		var chunk := BoxMesh.new()
		chunk.size = Vector3(0.14, 0.11, 0.13)
		chunk.material = mat(Color(0.34, 0.29, 0.26), 0.95)
		debris.draw_pass_1 = chunk
		debris.position = pos + Vector3(0, 0.35, 0)
		fx_root.add_child(debris)
		debris.emitting = true
		get_tree().create_timer(1.7).timeout.connect(debris.queue_free)
	_dust_burst(pos + Vector3(0, 0.25, 0))
	_proof_impact_fx(pos + Vector3(0, 0.8, 0), core_color)

# ----- king: heavy royal greatsword (his own sword, unchanged shape) -----
func _epic_king(attacker: Node3D, victim: Node3D, ctx: Dictionary,
		faction_color: Color) -> void:
	var base := attacker.position
	var dir := _epic_dir(attacker, victim)
	var hit_pos := victim.position + Vector3(0, 1.05, 0)
	var strike := victim.position - dir * 0.95
	strike.y = base.y
	# 1) regal ready, cape flowing, sword low
	_proof_event("king_ready")
	_epic_pose(ctx, 1)
	sfx("king_swing", 0.4)
	await _proof_move(attacker, ctx, base - dir * 0.05, 0.42, 0.99,
		Tween.TRANS_SINE, Tween.EASE_OUT).finished
	# 2) raise the greatsword overhead, coil back, trembling hold
	_proof_event("king_raise")
	_epic_pose(ctx, 2)
	sfx("king_heavy_swing", 0.7)
	await _proof_move(attacker, ctx, base - dir * 0.24, 0.58, 0.96,
		Tween.TRANS_SINE, Tween.EASE_OUT).finished
	_proof_event("king_hold")
	await get_tree().create_timer(0.16).timeout
	# 3) lunging cleave: dash to strike range, sword crashes down
	_proof_event("king_cleave")
	_epic_pose(ctx, 3)
	sfx("king_heavy_swing")
	_proof_dash_streaks(attacker, dir, ctx.shadow)
	var dash := _proof_move(attacker, ctx, strike, 0.30, 1.02,
		Tween.TRANS_QUAD, Tween.EASE_IN)
	await get_tree().create_timer(0.16).timeout
	# blade arc centred between king and victim so it visibly reaches
	# the victim; victim flinches (hit pose + shake) as it lands
	_proof_slash_arc(hit_pos - dir * 0.30 + Vector3(0, 0.30, 0),
		ctx.shadow, ctx.flip)
	_set_state(victim, "hit")
	var vpos := victim.position
	var flinch := create_tween().bind_node(victim)
	flinch.tween_property(victim, "position",
		vpos + dir * 0.13 + Vector3(0, 0.05, 0), 0.09) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	flinch.tween_property(victim, "position", vpos, 0.16)
	if dash.is_running():
		await dash.finished
	# 4) impact: heavy hit-stop, ground cracks, victim falls now
	_proof_event("king_impact")
	sfx("king_impact")
	sfx("armor_hit_heavy", 0.75)
	sfx("ground_crack", 0.7)
	_haptic(85)
	_proof_impact_fx(hit_pos, faction_color)
	_shockwave(victim.position, faction_color)
	_epic_ground_damage(victim.position, "sword", ctx.shadow)
	_camera_shake(0.10)
	_proof_victim_fall(victim, attacker, faction_color, true)
	await _proof_hit_stop(0.10)
	# 5) follow-through, then rise back to regal stance
	_proof_event("king_recover")
	_epic_pose(ctx, 4)
	await _proof_move(attacker, ctx, strike - dir * 0.22, 0.46, 0.97,
		Tween.TRANS_QUAD, Tween.EASE_OUT).finished
	await _proof_move(attacker, ctx, strike - dir * 0.38, 0.36, 1.0).finished

# ----- bishop: faction magic (holy light / shadow violet) -----
func _epic_bishop(attacker: Node3D, victim: Node3D, ctx: Dictionary,
		faction_color: Color) -> void:
	var base := attacker.position
	var dir := _epic_dir(attacker, victim)
	var hit_pos := victim.position + Vector3(0, 1.05, 0)
	var magic_color := Color(0.66, 0.28, 1.0) if ctx.shadow \
		else Color(1.0, 0.70, 0.14)
	# 1) ready, staff/book held, faint aura
	_proof_event("bishop_ready")
	_epic_pose(ctx, 1)
	await _proof_move(attacker, ctx, base - dir * 0.04, 0.36, 0.99,
		Tween.TRANS_SINE, Tween.EASE_OUT).finished
	# 2) raise staff, gather energy: swirling runes + light, robe billows
	_proof_event("bishop_gather")
	_set_state(attacker, "cast")
	_epic_pose(ctx, 2)
	sfx("shadow_cast" if ctx.shadow else "holy_cast")
	sfx("magic_charge", 0.8)
	var gather := _epic_magic_gather(base + Vector3(0, 1.9, 0), magic_color)
	await _proof_move(attacker, ctx, base - dir * 0.10 + Vector3(0, 0.08, 0),
		0.62, 0.97, Tween.TRANS_SINE, Tween.EASE_OUT).finished
	await get_tree().create_timer(0.14).timeout
	# 3) cast: a rune-streaming bolt of faction magic (never a plain ball)
	_proof_event("bishop_cast")
	_set_state(attacker, "attack")
	_epic_pose(ctx, 3)
	sfx("magic_launch")
	if is_instance_valid(gather):
		gather.queue_free()
	var bolt := Node3D.new()
	var from := base + dir * 0.42 + Vector3(0, 1.85, 0)
	bolt.position = from
	fx_root.add_child(bolt)
	_epic_build_magic_bolt(bolt, ctx.shadow, magic_color)
	projectile_in_flight = true
	last_projectile_kind = "bishop_magic"
	var dist := from.distance_to(hit_pos)
	await _epic_magic_flight(bolt, from, hit_pos,
		clampf(dist / 11.0, 0.38, 0.95))
	projectile_in_flight = false
	if _cinematic_active:
		cam_target = _duel_base_target
	bolt.queue_free()
	# 4) impact: magic burst, rune circle burns into the ground, fall
	_proof_event("bishop_impact")
	sfx("magic_impact")
	_haptic(60)
	_proof_impact_fx(hit_pos, magic_color)
	_epic_rune_ring(victim.position, ctx.shadow)
	_epic_ground_damage(victim.position, "magic", ctx.shadow)
	_camera_shake(0.06)
	_proof_victim_fall(victim, attacker, faction_color, true)
	await _proof_hit_stop(0.07)
	# 5) recover, energy fades
	_proof_event("bishop_recover")
	_epic_pose(ctx, 4)
	await _proof_move(attacker, ctx, base, 0.46, 1.0).finished

## Swirling gather FX: orbiting crystal shards (drawn cones, faction
## colour) + soft round motes + light. No square particles.
func _epic_magic_gather(pos: Vector3, color: Color) -> Node3D:
	var root_node := Node3D.new()
	root_node.position = pos
	fx_root.add_child(root_node)
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = 1.9
	light.omni_range = 5.0
	light.visible = fx_effects > 0
	root_node.add_child(light)
	for i in 7:
		var holder := Node3D.new()
		holder.name = "GatherShard%d" % i
		root_node.add_child(holder)
		var shard := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.0
		cm.bottom_radius = 0.075
		cm.height = 0.46
		cm.radial_segments = 6
		cm.material = mat(color, 0.25, 0.0, color, 2.6)
		shard.mesh = cm
		shard.position = Vector3(0.62, 0, 0)
		shard.rotation_degrees.z = -90.0
		holder.add_child(shard)
	var spin := create_tween().bind_node(root_node)
	spin.tween_method(func(a: float) -> void:
		if not is_instance_valid(root_node):
			return
		for i in 7:
			var h := root_node.get_node_or_null("GatherShard%d" % i)
			if h:
				h.rotation.y = a + i * TAU / 7.0
				h.position.y = sin(a * 2.0 + i) * 0.16,
		0.0, TAU * 2.0, 1.7)
	if fx_particles > 0:
		var swirl := GPUParticles3D.new()
		swirl.amount = [0, 42, 64][fx_particles]
		swirl.lifetime = 0.85
		swirl.local_coords = false
		var pm := ParticleProcessMaterial.new()
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		pm.emission_sphere_radius = 0.55
		pm.direction = Vector3(0, 1, 0)
		pm.spread = 35.0
		pm.initial_velocity_min = 0.5
		pm.initial_velocity_max = 1.2
		pm.gravity = Vector3(0, 1.4, 0)
		pm.orbit_velocity_min = 1.6
		pm.orbit_velocity_max = 2.6
		pm.scale_min = 0.6
		pm.scale_max = 1.2
		swirl.process_material = pm
		var quad := QuadMesh.new()
		quad.size = Vector2(0.16, 0.16)
		var qm := StandardMaterial3D.new()
		qm.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
		qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		qm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		qm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		qm.albedo_color = Color(color.r, color.g, color.b, 0.85)
		qm.albedo_texture = load("res://assets/epic/soft_dot.png")
		quad.material = qm
		swirl.draw_pass_1 = quad
		root_node.add_child(swirl)
	var tw := create_tween().bind_node(root_node)
	tw.tween_interval(1.8)
	tw.tween_callback(root_node.queue_free)
	return root_node

## Expanding rune ring on the ground at magic impact.
func _epic_rune_ring(pos: Vector3, shadow: bool) -> void:
	var ring := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(1.6, 1.6)
	quad.orientation = PlaneMesh.FACE_Y
	var m := StandardMaterial3D.new()
	m.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_texture = load("res://assets/epic/ground_circle_%s.png"
		% ("shadow" if shadow else "holy"))
	quad.material = m
	ring.mesh = quad
	ring.position = Vector3(pos.x, 0.20, pos.z)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fx_root.add_child(ring)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(ring, "scale", Vector3(2.6, 1.0, 2.6), 0.55) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(m, "albedo_color:a", 0.0, 0.65).set_delay(0.15)
	tw.chain().tween_callback(ring.queue_free)

## Bishop magic bolt (review fix): large drawn faceted crystal with
## side shards + runes (camera-facing, tip oriented along on-screen
## flight), orbiting crystal shards and a soft round-particle trail.
## Saturated faction colour; never a white ball/line/square.
func _epic_build_magic_bolt(root_node: Node3D, shadow: bool,
		color: Color) -> int:
	var parts := 0
	var sprite := _epic_sprite_quad("res://assets/epic/crystal_bolt_%s.png"
		% ("shadow" if shadow else "light"), Vector2(2.55, 0.98))
	sprite.name = "CrystalSprite"
	root_node.add_child(sprite)
	parts += 1
	var glow := _epic_sprite_quad("res://assets/epic/soft_dot.png",
		Vector2(1.9, 0.95), true)
	var gm := (glow.mesh as QuadMesh).material as StandardMaterial3D
	gm.albedo_color = Color(color.r, color.g, color.b, 0.20)
	glow.position.z = 0.08
	root_node.add_child(glow)
	parts += 1
	for i in 6:
		var holder := Node3D.new()
		holder.name = "Rune%d" % i
		root_node.add_child(holder)
		var shard := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.0
		cm.bottom_radius = 0.085
		cm.height = 0.52
		cm.radial_segments = 6
		cm.material = mat(color.darkened(0.08), 0.25, 0.0, color, 1.7)
		shard.mesh = cm
		shard.position = Vector3(0.58, 0, 0.10 * i - 0.25)
		shard.rotation_degrees.x = 90.0
		holder.add_child(shard)
		parts += 1
	if fx_particles > 0:
		var trail := GPUParticles3D.new()
		trail.amount = [0, 40, 60][fx_particles]
		trail.lifetime = 0.45
		trail.local_coords = false
		var pm := ParticleProcessMaterial.new()
		pm.direction = Vector3(0, 0, 1)
		pm.spread = 30.0
		pm.initial_velocity_min = 0.4
		pm.initial_velocity_max = 1.0
		pm.gravity = Vector3(0, -0.8, 0)
		pm.scale_min = 0.5
		pm.scale_max = 1.1
		trail.process_material = pm
		var quad := QuadMesh.new()
		quad.size = Vector2(0.34, 0.34)
		var qm := StandardMaterial3D.new()
		qm.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
		qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		qm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		qm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		qm.albedo_color = Color(color.r, color.g, color.b, 0.75)
		qm.albedo_texture = load("res://assets/epic/soft_dot.png")
		quad.material = qm
		trail.draw_pass_1 = quad
		root_node.add_child(trail)
		parts += 1
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = 1.8
	light.omni_range = 5.0
	light.visible = fx_effects > 0
	root_node.add_child(light)
	parts += 1
	last_projectile_parts = parts
	epic_last["bolt_parts"] = parts
	return parts

func _epic_magic_flight(bolt: Node3D, from: Vector3, to: Vector3,
		dur: float) -> void:
	var bt := 0.0
	var prev := from
	var mid_sent := false
	while bt < dur and is_instance_valid(bolt):
		var delta := get_process_delta_time()
		bt += delta
		var k := clampf(bt / dur, 0.0, 1.0)
		bolt.position = from.lerp(to, pow(k, 0.9)) \
			+ Vector3(0, sin(k * PI) * 0.65, 0)
		var vel := bolt.position - prev
		if vel.length() > 0.001:
			bolt.look_at(bolt.position + vel.normalized(), Vector3.UP)
		for i in 6:
			var holder := bolt.get_node_or_null("Rune%d" % i)
			if holder:
				holder.rotation.z = bt * 9.0 + i * TAU / 6.0
		if k >= 0.45 and not mid_sent:
			mid_sent = true
			_proof_event("bishop_magic_mid")
		_track_duel_target(bolt.position, from, to, k)
		prev = bolt.position
		await get_tree().process_frame
	if is_instance_valid(bolt):
		bolt.position = to

# ----- queen: storm cloud above the victim, sky lightning -----
func _epic_queen(attacker: Node3D, victim: Node3D, ctx: Dictionary,
		faction_color: Color) -> void:
	var base := attacker.position
	var dir := _epic_dir(attacker, victim)
	var bolt_color := Color(0.78, 0.45, 1.0) if ctx.shadow \
		else Color(0.62, 0.82, 1.0)
	# 1) regal ready
	_proof_event("queen_ready")
	_epic_pose(ctx, 1)
	await _proof_move(attacker, ctx, base - dir * 0.04, 0.38, 0.99,
		Tween.TRANS_SINE, Tween.EASE_OUT).finished
	# 2) summon: staff to the sky, energy gathers, storm cloud forms
	#    ABOVE THE VICTIM (never lightning from her hand)
	_proof_event("queen_summon")
	_set_state(attacker, "cast")
	_epic_pose(ctx, 2)
	sfx("storm_charge")
	sfx("cloud_rumble", 0.9)
	var gather := _epic_magic_gather(base + Vector3(0, 2.35, 0), bolt_color)
	var cloud := _epic_storm_cloud(victim.position, ctx.shadow)
	await _proof_move(attacker, ctx, base - dir * 0.04 + Vector3(0, 0.10, 0),
		0.85, 0.97, Tween.TRANS_SINE, Tween.EASE_OUT).finished
	_proof_event("queen_cloud_ready")
	await get_tree().create_timer(0.35).timeout
	# 3) command: branching lightning strikes DOWN from the cloud
	_proof_event("queen_strike")
	_set_state(attacker, "attack")
	_epic_pose(ctx, 3)
	if is_instance_valid(gather):
		gather.queue_free()
	sfx("thunder_crack")
	sfx("lightning_impact", 0.85)
	projectile_in_flight = true
	last_projectile_kind = "lightning_bolt"
	epic_last["projectile_kind"] = "sky_lightning"
	_haptic(75)
	_env_flash(bolt_color)
	await _epic_sky_lightning(cloud, victim.position, bolt_color)
	projectile_in_flight = false
	# 4) impact: sparks, glowing electric cracks, victim falls
	_proof_event("queen_impact")
	_proof_impact_fx(victim.position + Vector3(0, 0.9, 0), bolt_color)
	_epic_ground_damage(victim.position, "lightning", ctx.shadow)
	_camera_shake(0.09)
	_proof_victim_fall(victim, attacker, faction_color, true)
	await _proof_hit_stop(0.08)
	# 5) recover; cloud dissipates
	_proof_event("queen_recover")
	_epic_pose(ctx, 4)
	_epic_dissipate_cloud(cloud)
	await _proof_move(attacker, ctx, base, 0.52, 1.0).finished

## Storm cloud ABOVE THE TARGET in the sky (review fix): one wide
## drawn storm shelf (dark underside, faction rim, inner glow cracks)
## + a smaller back layer, drifting; inner mini-bolt flashes + light
## flicker. Centre y=4.55 so queen framing contains it fully.
func _epic_storm_cloud(target_pos: Vector3, shadow: bool) -> Node3D:
	var root_node := Node3D.new()
	root_node.position = target_pos + Vector3(0, 4.55, 0)
	fx_root.add_child(root_node)
	var tex_path := "res://assets/epic/storm_cloud_%s.png" \
		% ("shadow" if shadow else "light")
	for layer in 2:
		var spr := Sprite3D.new()
		spr.texture = load(tex_path)
		spr.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		spr.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
		# 1024x420 texture: main layer 5.7m wide, back layer 4.4m
		spr.pixel_size = 0.0064 if layer == 0 else 0.0049
		spr.position = Vector3(0, 0, 0) if layer == 0 \
			else Vector3(-0.9, 0.55, -0.7)
		spr.modulate = Color(1, 1, 1, 0)
		spr.name = "CloudLayer%d" % layer
		root_node.add_child(spr)
		var tw := create_tween().bind_node(spr)
		tw.tween_property(spr, "modulate:a",
			0.98 if layer == 0 else 0.75, 0.75).set_delay(layer * 0.16)
		var drift := create_tween().bind_node(spr).set_loops()
		drift.tween_property(spr, "position:x",
			spr.position.x + 0.42, 1.9 + layer * 0.5) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		drift.tween_property(spr, "position:x",
			spr.position.x - 0.42, 1.9 + layer * 0.5) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	# inner lightning flashes inside the cloud
	for i in 3:
		var mb := Sprite3D.new()
		mb.texture = load("res://assets/epic/mini_bolt_%s.png"
			% ("shadow" if shadow else "light"))
		mb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		mb.pixel_size = 0.0026
		mb.position = Vector3(-1.5 + i * 1.5, -0.15, 0.25)
		mb.modulate.a = 0.0
		mb.name = "CloudBolt%d" % i
		root_node.add_child(mb)
		var ftw := create_tween().bind_node(mb).set_loops()
		ftw.tween_interval(0.34 + i * 0.23)
		ftw.tween_property(mb, "modulate:a", 0.95, 0.05)
		ftw.tween_property(mb, "modulate:a", 0.0, 0.16)
		ftw.tween_interval(0.55)
	var light := OmniLight3D.new()
	light.name = "CloudLight"
	light.light_color = Color(0.78, 0.45, 1.0) if shadow else Color(0.62, 0.82, 1.0)
	light.light_energy = 0.0
	light.omni_range = 8.0
	light.visible = fx_effects > 0
	root_node.add_child(light)
	var flicker := create_tween().bind_node(root_node).set_loops()
	flicker.tween_callback(func() -> void:
		if is_instance_valid(light):
			light.light_energy = randf_range(0.6, 2.8))
	flicker.tween_interval(0.13)
	flicker.tween_callback(func() -> void:
		if is_instance_valid(light):
			light.light_energy = randf_range(0.0, 0.5))
	flicker.tween_interval(0.21)
	root_node.set_meta("flicker_tween", flicker)
	epic_last["cloud_height"] = 4.55
	return root_node

func _epic_dissipate_cloud(cloud: Node3D) -> void:
	if not is_instance_valid(cloud):
		return
	if cloud.has_meta("flicker_tween"):
		var ft = cloud.get_meta("flicker_tween")
		if ft is Tween and ft.is_valid():
			ft.kill()
	var tw := create_tween().set_parallel(true)
	for ch in cloud.get_children():
		if ch is Sprite3D:
			tw.tween_property(ch, "modulate:a", 0.0, 0.9)
	tw.tween_property(cloud, "position:y", cloud.position.y + 1.3, 0.95)
	tw.chain().tween_callback(cloud.queue_free)

## Jagged branching bolt from the cloud straight down to the victim,
## regenerated every ~40 ms, with ground flash light. Never from hand.
func _epic_sky_lightning(cloud: Node3D, target_pos: Vector3,
		color: Color) -> void:
	var from := target_pos + Vector3(0, 3.70, 0)
	if is_instance_valid(cloud):
		from = cloud.position + Vector3(0, -0.25, 0)
	var to := target_pos + Vector3(0, 0.85, 0)
	epic_last["bolt_from_y"] = from.y
	epic_last["bolt_to_y"] = to.y
	var root_node := Node3D.new()
	fx_root.add_child(root_node)
	var core_m := mat(Color(0.96, 0.98, 1.0), 0.2, 0.0, color, 6.5)
	core_m.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
	core_m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var glow_m := mat(Color(color.r, color.g, color.b, 0.24), 0.2, 0.0, color, 2.6)
	glow_m.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
	glow_m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow_m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	var segs: Array = []
	var mk_seg := func(r_core: float, r_glow: float) -> Array:
		var pair: Array = []
		for cfg in [[r_core, core_m], [r_glow, glow_m]]:
			var mi := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = cfg[0]
			cm.bottom_radius = cfg[0]
			cm.height = 1.0
			cm.radial_segments = 6
			cm.material = cfg[1]
			mi.mesh = cm
			mi.visible = false
			root_node.add_child(mi)
			pair.append(mi)
		return pair
	for i in 14:
		segs.append(mk_seg.call(0.062, 0.20))
	for i in 10:
		segs.append(mk_seg.call(0.034, 0.11))
	last_projectile_parts = segs.size()
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = 3.6
	light.omni_range = 9.0
	light.position = to + Vector3(0, 0.6, 0)
	light.visible = fx_effects > 0
	root_node.add_child(light)
	# ground flash disc (momentary ground illumination)
	var disc := MeshInstance3D.new()
	var dcm := CylinderMesh.new()
	dcm.top_radius = 0.85
	dcm.bottom_radius = 0.85
	dcm.height = 0.03
	dcm.radial_segments = 36
	var dmat := mat(Color(color.r, color.g, color.b, 0.30), 0.3, 0.0, color, 2.2)
	dmat.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
	dmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	dcm.material = dmat
	disc.mesh = dcm
	disc.position = target_pos + Vector3(0, 0.06, 0)
	root_node.add_child(disc)
	var dur := 0.78
	var bt := 0.0
	var regen_t := 0.0
	var main_pts: Array = []
	while bt < dur:
		var delta := get_process_delta_time()
		bt += delta
		regen_t -= delta
		var k := clampf(bt / dur, 0.0, 1.0)
		var fade := clampf((1.0 - k) / 0.30, 0.0, 1.0)
		core_m.albedo_color.a = fade
		glow_m.albedo_color.a = 0.24 * fade * randf_range(0.7, 1.2)
		light.light_energy = randf_range(2.2, 4.4) * fade
		dmat.albedo_color.a = 0.30 * fade
		if regen_t <= 0.0:
			regen_t = 0.04
			main_pts.clear()
			for i in 15:
				var t := float(i) / 14.0
				var p := from.lerp(to, t)
				if i > 0 and i < 14:
					var mag := 0.52 * sin(t * PI)
					p += Vector3(randf_range(-1, 1), 0,
						randf_range(-1, 1)) * mag
				main_pts.append(p)
			for i in 14:
				_place_segment(segs[i], main_pts[i], main_pts[i + 1])
			var bi := 14
			for b in 5: # branches reaching outward/downward
				var src: Vector3 = main_pts[randi_range(3, 11)]
				var dir := Vector3(randf_range(-1, 1),
					randf_range(-0.9, -0.2), randf_range(-1, 1)).normalized()
				var mid_b := src + dir * randf_range(0.55, 1.0)
				var end_b := mid_b + (dir + Vector3(randf_range(-0.6, 0.6),
					randf_range(-0.5, 0.1), randf_range(-0.6, 0.6))).normalized() \
					* randf_range(0.4, 0.8)
				_place_segment(segs[bi], src, mid_b)
				_place_segment(segs[bi + 1], mid_b, end_b)
				bi += 2
		await get_tree().process_frame
	root_node.queue_free()

# ----- dynamic ground damage (cosmetic, per attack type) -----
## Decals + debris on the board surface. Never changes squares/rules.
## Cleared on new game / arena change. Capped so the board never fills.
const EPIC_GROUND_MAX := 14
func _epic_ground_damage(pos: Vector3, kind: String, shadow: bool) -> void:
	var tex_name := ""
	var size := 2.6
	match kind:
		"bomb":
			tex_name = "ground_crack_bomb"
			size = 4.6
		"lightning":
			tex_name = "ground_crack_shadow" if shadow else "ground_crack_lightning"
			size = 3.8
		"magic":
			tex_name = "ground_circle_shadow" if shadow else "ground_circle_holy"
			size = 3.4
		"sword":
			tex_name = "ground_crack_sword"
			size = 2.9
		"spear":
			tex_name = "ground_crack_sword"
			size = 1.9
		_:
			tex_name = "ground_crack_sword"
			size = 2.4
	var decal := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	quad.orientation = PlaneMesh.FACE_Y
	var m := StandardMaterial3D.new()
	m.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = load("res://assets/epic/%s.png" % tex_name)
	m.albedo_color = Color(1, 1, 1, 0.0)
	quad.material = m
	decal.mesh = quad
	decal.position = Vector3(pos.x, 0.145 + ground_damage.size() * 0.0012, pos.z)
	decal.rotation_degrees.y = randf_range(0.0, 360.0)
	decal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fx_root.add_child(decal)
	ground_damage.append(decal)
	var tw := create_tween()
	tw.tween_property(m, "albedo_color:a", 0.94, 0.22)
	if kind in ["bomb", "lightning", "sword"]:
		_epic_ground_debris(pos, kind == "bomb")
	while ground_damage.size() > EPIC_GROUND_MAX:
		var old = ground_damage.pop_front()
		if is_instance_valid(old):
			old.queue_free()
	epic_last["ground_kind"] = kind
	epic_last["ground_count"] = ground_damage.size()

## Flying stones + dust where the ground breaks (strong attacks only).
func _epic_ground_debris(pos: Vector3, big: bool) -> void:
	if fx_particles == 0:
		return
	var stones := GPUParticles3D.new()
	stones.amount = [0, 18, 30][fx_particles] if big else [0, 10, 16][fx_particles]
	stones.one_shot = true
	stones.explosiveness = 0.94
	stones.lifetime = 0.85
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 52.0
	pm.initial_velocity_min = 2.0
	pm.initial_velocity_max = 4.6 if big else 3.2
	pm.gravity = Vector3(0, -10.0, 0)
	pm.angular_velocity_min = -300.0
	pm.angular_velocity_max = 300.0
	pm.scale_min = 0.6
	pm.scale_max = 1.4
	stones.process_material = pm
	var chunk := BoxMesh.new()
	chunk.size = Vector3(0.11, 0.08, 0.10)
	chunk.material = mat(Color(0.36, 0.32, 0.30), 0.95)
	stones.draw_pass_1 = chunk
	stones.position = pos + Vector3(0, 0.18, 0)
	fx_root.add_child(stones)
	stones.emitting = true
	get_tree().create_timer(1.5).timeout.connect(stones.queue_free)
	_dust_burst(pos + Vector3(0, 0.15, 0))

func _epic_clear_ground_damage() -> void:
	for d in ground_damage:
		if is_instance_valid(d):
			d.queue_free()
	ground_damage.clear()

# ----- checkmate: kingdom collapse (real engine result only) -----
## Called exclusively from _after_move when engine.game_status() reports
## checkmate. Camera to the defeated king, final blow, king falls,
## ground splits, kingdom towers collapse, winner's light/shadow.
## Skippable at any moment.
func _epic_wait(sec: float) -> void:
	var t := 0.0
	while t < sec and not _checkmate_skip:
		await get_tree().process_frame
		t += get_process_delta_time()

func _epic_checkmate_scene(winner: int) -> void:
	if engine == null:
		return
	checkmate_active = true
	_checkmate_skip = false
	check_square = -1 # abyss replaces the check disc in this scene
	_refresh_persistent_indicators()
	_proof_event("checkmate_start")
	epic_last["checkmate_winner"] = winner
	var loser := -winner
	var king_sq: int = engine.king_square(loser)
	var king_node: Node3D = piece_nodes.get(king_sq)
	var winner_king_sq: int = engine.king_square(winner)
	var winner_node: Node3D = piece_nodes.get(winner_king_sq)
	var light_wins := winner == 1
	var glow_color := Color(1.0, 0.80, 0.36) if light_wins else Color(0.82, 0.16, 0.12)
	# skip button
	if checkmate_skip_btn == null:
		checkmate_skip_btn = _style_btn(Button.new())
		checkmate_skip_btn.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		checkmate_skip_btn.position = Vector2(-210, -84)
		checkmate_skip_btn.custom_minimum_size = Vector2(180, 56)
		checkmate_skip_btn.pressed.connect(func() -> void:
			_checkmate_skip = true)
		ui.add_child(checkmate_skip_btn)
	checkmate_skip_btn.text = tr_key("skip")
	checkmate_skip_btn.visible = true
	_cinematic_active = true
	# 1) camera glides to the defeated king
	if king_node and is_instance_valid(king_node):
		var kp := king_node.position
		var frame := _frame_duel(kp, kp + Vector3(1.5, 0, 0), false)
		var tw := create_tween().set_parallel(true)
		tw.tween_property(self, "yaw",
			yaw + wrapf(frame.yaw - yaw, -PI, PI), 1.1) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tw.tween_property(self, "pitch", 0.40, 1.1) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tw.tween_property(self, "distance", 8.4, 1.1) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tw.tween_property(self, "cam_target",
			Vector3(kp.x, 1.25, kp.z), 1.1) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		await _epic_wait(1.25)
	# 2) final blow: pillar of light / shadow vortex on the fallen king
	_proof_event("checkmate_blow")
	if king_node and is_instance_valid(king_node):
		_epic_final_blow(king_node.position, light_wins, glow_color)
	sfx("thunder_crack" if light_wins else "explosion_big")
	sfx("castle_collapse", 0.9)
	_haptic(120)
	_camera_shake(0.16)
	await _epic_wait(0.55)
	# 3) the king and his sword fall; ground splits into an abyss
	_proof_event("checkmate_king_fall")
	if king_node and is_instance_valid(king_node):
		_epic_abyss(king_node.position, not light_wins)
		sfx("ground_crack")
		_epic_king_fall(king_node, not light_wins, glow_color)
	await _epic_wait(1.15)
	# 4) kingdom towers collapse around the board
	_proof_event("checkmate_collapse")
	_epic_collapsing_towers(loser, glow_color)
	await _epic_wait(1.9)
	# 5) winner's radiance: gold-blue light fades in / red-black smoke
	_proof_event("checkmate_victory")
	_env_flash(glow_color)
	if winner_node and is_instance_valid(winner_node):
		_set_state(winner_node, "victory")
		_burst(winner_node.position + Vector3(0, 1.6, 0), glow_color)
		var wlight := OmniLight3D.new()
		wlight.light_color = glow_color
		wlight.light_energy = 2.6
		wlight.omni_range = 8.0
		wlight.position = winner_node.position + Vector3(0, 2.4, 0)
		wlight.visible = fx_effects > 0
		fx_root.add_child(wlight)
		var ltw := create_tween()
		ltw.tween_property(wlight, "light_energy", 0.0, 2.2)
		ltw.tween_callback(wlight.queue_free)
	sfx("dragon_roar", 0.65)
	await _epic_wait(1.6)
	checkmate_skip_btn.visible = false
	_cinematic_active = false
	checkmate_active = false
	check_square = king_sq # restore check indicator after the scene
	_refresh_persistent_indicators()
	_proof_event("checkmate_end")

## Final blow pillar: gold-blue light column (light wins) or red-black
## shadow vortex (shadow wins), with rising/falling particles.
func _epic_final_blow(pos: Vector3, light_wins: bool, color: Color) -> void:
	var pillar := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.62 if light_wins else 0.88
	cm.bottom_radius = 1.05 if light_wins else 0.72
	cm.height = 11.0
	cm.radial_segments = 24
	var m := StandardMaterial3D.new()
	m.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = Color(color.r, color.g, color.b, 0.17 if light_wins else 0.13)
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = 3.2
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	cm.material = m
	pillar.mesh = cm
	pillar.position = pos + Vector3(0, 5.5, 0)
	fx_root.add_child(pillar)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(pillar, "scale", Vector3(1.45, 1.0, 1.45), 1.5) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(m, "albedo_color:a", 0.0, 1.9)
	tw.chain().tween_callback(pillar.queue_free)
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = 4.5
	light.omni_range = 12.0
	light.position = pos + Vector3(0, 2.2, 0)
	light.visible = fx_effects > 0
	fx_root.add_child(light)
	var ltw := create_tween()
	ltw.tween_property(light, "light_energy", 0.0, 2.0)
	ltw.tween_callback(light.queue_free)
	_env_flash(color)
	_shockwave(pos, color)
	if fx_particles > 0:
		var motes := GPUParticles3D.new()
		motes.amount = [0, 70, 110][fx_particles]
		motes.one_shot = true
		motes.explosiveness = 0.85
		motes.lifetime = 1.6
		var pm := ParticleProcessMaterial.new()
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		pm.emission_sphere_radius = 1.1
		pm.direction = Vector3(0, 1, 0) if light_wins else Vector3(0, -1, 0)
		pm.spread = 38.0
		pm.initial_velocity_min = 2.2
		pm.initial_velocity_max = 4.6
		pm.gravity = Vector3(0, 1.2, 0) if light_wins else Vector3(0, -2.4, 0)
		pm.scale_min = 0.6
		pm.scale_max = 1.4
		motes.process_material = pm
		var quad := QuadMesh.new()
		quad.size = Vector2(0.34, 0.34)
		var qm := StandardMaterial3D.new()
		qm.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
		qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		qm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		qm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		qm.albedo_color = Color(color.r, color.g, color.b, 0.8)
		qm.albedo_texture = load("res://assets/epic/soft_dot.png")
		quad.material = qm
		motes.draw_pass_1 = quad
		motes.position = pos + Vector3(0, 1.0, 0)
		fx_root.add_child(motes)
		motes.emitting = true
		get_tree().create_timer(2.4).timeout.connect(motes.queue_free)
	_dust_burst(pos + Vector3(0, 0.3, 0))
	_epic_ground_debris(pos, true)

## Jagged dark abyss decal with cracked rim stones under the fallen
## king (review fix: no pink disc/rim). Faction ember cracks only.
func _epic_abyss(pos: Vector3, shadow: bool) -> void:
	var decal := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(4.3, 4.3)
	quad.orientation = PlaneMesh.FACE_Y
	var m := StandardMaterial3D.new()
	m.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = load("res://assets/epic/abyss_%s.png"
		% ("shadow" if shadow else "light"))
	m.albedo_color = Color(1, 1, 1, 0.0)
	quad.material = m
	decal.mesh = quad
	decal.position = Vector3(pos.x, 0.16, pos.z)
	decal.rotation_degrees.y = randf_range(0.0, 360.0)
	decal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fx_root.add_child(decal)
	ground_damage.append(decal)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(m, "albedo_color:a", 0.98, 0.5)
	decal.scale = Vector3(0.55, 1, 0.55)
	tw.tween_property(decal, "scale", Vector3.ONE, 0.8) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

## The defeated king topples and STAYS fallen (readable), his drawn
## sword clattering to the ground beside him. No sink/removal.
func _epic_king_fall(king_node: Node3D, shadow: bool, color: Color) -> void:
	_set_state(king_node, "hit")
	var rig: Sprite3D = null
	for ch in king_node.get_children():
		if ch is Sprite3D:
			rig = ch
	var fall_sprite: Sprite3D = null
	var fall_axis := Vector3.RIGHT
	if rig and rig.texture:
		fall_sprite = Sprite3D.new()
		fall_sprite.texture = rig.texture
		fall_sprite.pixel_size = rig.pixel_size
		fall_sprite.texture_filter = rig.texture_filter
		fall_sprite.flip_h = rig.flip_h
		fall_sprite.offset = Vector2(rig.offset.x,
			rig.texture.get_height() * 0.5)
		fall_sprite.position = Vector3(0, 0.02, 0)
		king_node.add_child(fall_sprite)
		rig.visible = false
		if camera:
			fall_sprite.look_at(camera.global_position, Vector3.UP)
			fall_sprite.rotate_object_local(Vector3(0, 1, 0), PI)
			var fwd := camera.global_position - king_node.position
			fwd.y = 0.0
			fwd = fwd.normalized()
			fall_axis = Vector3(-fwd.z, 0, fwd.x)
			fall_axis = king_node.global_transform.basis.inverse() * fall_axis
	# sword drops from his hand, bounces once, lies on the board
	var sword := _epic_sprite_quad("res://assets/epic/king_sword_%s.png"
		% ("shadow" if shadow else "light"), Vector2(0.62, 1.86))
	sword.position = king_node.position + Vector3(0.75, 1.75, 0.25)
	fx_root.add_child(sword)
	_epic_face_camera(sword)
	var sw_basis := sword.transform.basis
	var stw := create_tween().set_parallel(true)
	stw.tween_property(sword, "position:y", 0.42, 0.62) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	stw.tween_method(func(a: float) -> void:
		if is_instance_valid(sword):
			sword.transform.basis = sw_basis * Basis(Vector3(0, 0, 1), a),
		0.0, 1.35, 0.62).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	stw.chain().tween_callback(func() -> void:
		sfx("sword_clash", 0.8)
		_dust_burst(sword.position + Vector3(0, -0.25, 0)))
	if fall_sprite:
		var fs_basis := fall_sprite.transform.basis
		var ftw := create_tween().bind_node(king_node)
		ftw.tween_interval(0.22) # stagger, then fall
		ftw.tween_method(func(k: float) -> void:
			if not is_instance_valid(fall_sprite):
				return
			var a: float
			if k < 0.7:
				a = -1.22 * pow(k / 0.7, 1.8)
			elif k < 0.88:
				a = lerpf(-1.22, -1.50, (k - 0.7) / 0.18)
			else:
				a = lerpf(-1.50, -1.40, (k - 0.88) / 0.12)
			fall_sprite.transform.basis = Basis(fall_axis, a) * fs_basis,
			0.0, 1.0, 0.95).set_trans(Tween.TRANS_LINEAR)
		ftw.tween_callback(func() -> void:
			sfx("fall_heavy")
			_dust_burst(king_node.position + Vector3(0, 0.15, 0))
			_proof_impact_fx(king_node.position + Vector3(0, 0.3, 0),
				color, false)
			_camera_shake(0.07))

## Kingdom towers + walls collapse BEHIND the fallen king (review
## fix: placed on the far side from the camera, modest scale, so they
## never loom in the foreground hiding the board). Rook-art towers
## topple/sink with dust; wall segments crumble down.
func _epic_collapsing_towers(loser: int, color: Color) -> void:
	var king_sq: int = engine.king_square(loser)
	var kp: Vector3 = sq_to_pos(king_sq)
	var back := Vector3(0, 0, -1)
	if camera:
		back = kp - camera.global_position
		back.y = 0.0
		back = back.normalized() if back.length() > 0.01 else Vector3(0, 0, -1)
	var side := Vector3(-back.z, 0, back.x)
	var tex_name := "light_rook_1" if loser == 1 else "shadow_rook_1"
	var wall_name := "castle_wall_light" if loser == 1 else "castle_wall_shadow"
	for i in 4:
		var off := -5.4 + i * 3.6
		var tower := Sprite3D.new()
		tower.texture = load("res://assets/epic/%s.png" % tex_name)
		tower.pixel_size = 0.0046 # ~2.9 m tall
		tower.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
		tower.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tower.position = kp + back * 7.6 + side * off + Vector3(0, 1.45, 0)
		tower.modulate = Color(0.88, 0.88, 0.94, 0.97)
		fx_root.add_child(tower)
		var delay := i * 0.30
		var tw := create_tween().bind_node(tower)
		tw.tween_interval(delay)
		tw.tween_callback(func() -> void:
			if is_instance_valid(tower):
				_dust_burst(tower.position + Vector3(0, -1.25, 0))
				_epic_ground_debris(
					Vector3(tower.position.x, 0.2, tower.position.z), true))
		tw.set_parallel(true)
		tw.tween_property(tower, "rotation:z",
			(0.62 if i % 2 == 0 else -0.58), 1.6) \
			.set_delay(delay).set_trans(Tween.TRANS_QUAD) \
			.set_ease(Tween.EASE_IN)
		tw.tween_property(tower, "position:y", 0.30, 1.8) \
			.set_delay(delay).set_trans(Tween.TRANS_QUAD) \
			.set_ease(Tween.EASE_IN)
		tw.tween_property(tower, "modulate:a", 0.0, 0.9) \
			.set_delay(delay + 1.3)
		tw.chain().tween_callback(tower.queue_free)
	for i in 3:
		var off := -3.6 + i * 3.6
		var wall := Sprite3D.new()
		wall.texture = load("res://assets/epic/%s.png" % wall_name)
		wall.pixel_size = 0.0052 # 3.3 m wide, 2.2 m tall
		wall.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
		wall.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		wall.position = kp + back * 8.4 + side * off + Vector3(0, 1.05, 0)
		wall.modulate = Color(0.9, 0.9, 0.96, 0.96)
		fx_root.add_child(wall)
		var wdelay := 0.18 + i * 0.34
		var wtw := create_tween().bind_node(wall)
		wtw.tween_interval(wdelay)
		wtw.tween_callback(func() -> void:
			if is_instance_valid(wall):
				_dust_burst(wall.position + Vector3(0, -0.85, 0)))
		wtw.set_parallel(true)
		wtw.tween_property(wall, "position:y", 0.12, 1.7) \
			.set_delay(wdelay).set_trans(Tween.TRANS_QUAD) \
			.set_ease(Tween.EASE_IN)
		wtw.tween_property(wall, "rotation:z",
			(0.20 if i % 2 == 0 else -0.18), 1.7) \
			.set_delay(wdelay).set_trans(Tween.TRANS_QUAD) \
			.set_ease(Tween.EASE_IN)
		wtw.tween_property(wall, "modulate:a", 0.0, 0.9) \
			.set_delay(wdelay + 1.25)
		wtw.chain().tween_callback(wall.queue_free)
	_camera_shake(0.08)

# ----- cinematic intro (~40 s, 5 scenes, skippable) -----
## Original pixel-art scenes with real animation: camera pans/zooms,
## characters enter and move, dragons fly and breathe, particles,
## crossfades. Skip button visible throughout; seen flag saved;
## replayable from settings.
const INTRO_DURATION := 40.0
var _intro_finished := false

func _epic_play_intro() -> void:
	if intro_active:
		return
	intro_active = true
	_intro_finished = false
	intro_battle_stats = {}
	# Preload the battle pose frames in the background during scenes
	# 1-3 so scene 4 does not hitch on 56 synchronous texture loads.
	for spec in [["pawn_complete", "light_axe"], ["pawn_complete", "shadow_mace"],
			["pawn_complete", "light_crossbow"],
			["pawn_complete", "shadow_crossbow"],
			["pawn_complete", "light_dagger"],
			["pawn_complete", "shadow_dagger"],
			["pawn_proof", "light_spear"], ["pawn_proof", "shadow_spear"],
			["pawn_proof", "light_sword"], ["pawn_proof", "shadow_sword"],
			["epic", "light_bishop"], ["epic", "shadow_bishop"],
			["epic", "light_king"], ["epic", "shadow_king"]]:
		for i in range(1, 5):
			var p := "res://assets/%s/%s_%d.png" % [spec[0], spec[1], i]
			_intro_preload_paths.append(p)
			ResourceLoader.load_threaded_request(p)
	intro_scene = -1
	_proof_event("intro_start")
	if audio:
		audio.play_music("intro", 0.8)
	intro_root = CanvasLayer.new()
	intro_root.layer = 90
	add_child(intro_root)
	var black := ColorRect.new()
	black.color = Color(0.01, 0.01, 0.03)
	black.set_anchors_preset(Control.PRESET_FULL_RECT)
	intro_root.add_child(black)
	var stage := Control.new()
	stage.set_anchors_preset(Control.PRESET_FULL_RECT)
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	intro_root.add_child(stage)
	intro_skip_btn = _style_btn(Button.new())
	intro_skip_btn.text = tr_key("skip")
	intro_skip_btn.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	intro_skip_btn.position = Vector2(-220, -92)
	intro_skip_btn.custom_minimum_size = Vector2(190, 60)
	intro_skip_btn.add_theme_font_size_override("font_size", 26)
	intro_skip_btn.pressed.connect(_epic_skip_intro)
	intro_root.add_child(intro_skip_btn)
	_intro_run(stage)

func _epic_skip_intro() -> void:
	if not intro_active or _intro_finished:
		return
	_proof_event("intro_skip")
	_epic_finish_intro()

func _epic_finish_intro() -> void:
	if _intro_finished:
		return
	_intro_finished = true
	intro_active = false
	intro_scene = 5
	intro_seen = true
	_save_settings()
	_proof_event("intro_end")
	if _intro_tween and _intro_tween.is_valid():
		_intro_tween.kill()
	if intro_root and is_instance_valid(intro_root):
		intro_root.queue_free()
	intro_root = null
	_release_intro_preloads()
	_show_menu()

## Threaded preloads that are never retrieved stay in ResourceLoader's
## cache for the whole session (56 battle textures). Retrieve and drop
## each one; still-loading paths are polled on a timer so skipping the
## intro early never blocks on load_threaded_get.
func _release_intro_preloads() -> void:
	var pending: Array = []
	for p in _intro_preload_paths:
		var status := ResourceLoader.load_threaded_get_status(p)
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			ResourceLoader.load_threaded_get(p) # discard: frees cache ref
		elif status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			pending.append(p)
	_intro_preload_paths = pending
	if not pending.is_empty():
		var t := get_tree().create_timer(0.5)
		t.timeout.connect(_release_intro_preloads)

func _intro_bg(stage: Control, path: String) -> TextureRect:
	var tr := TextureRect.new()
	tr.texture = load(path)
	tr.set_anchors_preset(Control.PRESET_FULL_RECT)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(tr)
	return tr

func _intro_sprite(stage: Control, path: String, pos: Vector2,
		height_px: float, flip := false) -> TextureRect:
	var tr := TextureRect.new()
	var tex: Texture2D = load(path)
	tr.texture = tex
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var w := height_px * float(tex.get_width()) / float(tex.get_height())
	tr.size = Vector2(w, height_px)
	tr.position = pos - Vector2(w * 0.5, height_px)
	tr.flip_h = flip
	stage.add_child(tr)
	return tr

func _intro_label(stage: Control, text: String, size: int, color: Color,
		y_frac: float) -> Label:
	# dark backing panel so text stays readable on bright/dark scenes
	var backing := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.02, 0.03, 0.08, 0.62)
	sb.border_color = Color(0.85, 0.66, 0.30, 0.85)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(14)
	backing.add_theme_stylebox_override("panel", sb)
	var bw := clampf(float(text.length()) * size * 0.62, 300.0, 1060.0)
	backing.position = Vector2(640.0 - bw * 0.5, -8)
	backing.size = Vector2(bw, size + 40)
	backing.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backing.show_behind_parent = true
	var lab := Label.new()
	lab.add_child(backing) # modulate fades backing with the label
	lab.text = text
	lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lab.add_theme_font_size_override("font_size", size)
	lab.add_theme_color_override("font_color", color)
	lab.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	lab.add_theme_constant_override("shadow_offset_x", 3)
	lab.add_theme_constant_override("shadow_offset_y", 3)
	lab.set_anchors_preset(Control.PRESET_CENTER_TOP)
	lab.position = Vector2(-640, 720.0 * y_frac)
	lab.size = Vector2(1280, size + 24)
	lab.modulate.a = 0.0
	stage.add_child(lab)
	return lab

func _intro_particles(stage: Control, color: Color, amount: int,
		rise: bool) -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.amount = amount
	p.lifetime = 5.0
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = Vector2(660, 360)
	p.position = Vector2(640, 360)
	p.direction = Vector2(0.25, -1) if rise else Vector2(-0.2, 1)
	p.spread = 32.0
	p.initial_velocity_min = 14.0
	p.initial_velocity_max = 42.0
	p.gravity = Vector2(0, -9) if rise else Vector2(0, 16)
	p.scale_amount_min = 0.10
	p.scale_amount_max = 0.26
	p.color = color
	p.texture = load("res://assets/epic/soft_dot.png")
	stage.add_child(p)
	return p

func _intro_scene_mark(idx: int) -> void:
	intro_scene = idx
	_proof_event("intro_scene_%d" % idx)


## --- intro battle helpers (scene 4: the two armies) ---
## Fighters are existing pose-frame sets (pawn_proof / pawn_complete /
## epic) cycled as real frame animation on a holder that marches,
## lunges and falls; the inner sprite bobs and leans so limbs/body never
## read as a static enlarged picture. No new assets.
func _intro_fighter(stage: Control, frame_paths: Array, feet: Vector2,
		height_px: float, flip: bool) -> Dictionary:
	var frames: Array = []
	for path in frame_paths:
		frames.append(load(path))
	var aspect := clampf(float(frames[0].get_width())
		/ float(frames[0].get_height()), 0.42, 1.05)
	var w := height_px * aspect
	var holder := Control.new()
	holder.size = Vector2(w, height_px)
	holder.pivot_offset = Vector2(w * 0.5, height_px) # rotate around feet
	holder.position = feet - Vector2(w * 0.5, height_px)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(holder)
	var inner := TextureRect.new()
	inner.texture = frames[0]
	inner.set_anchors_preset(Control.PRESET_FULL_RECT)
	inner.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	inner.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	inner.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	inner.flip_h = flip
	inner.pivot_offset = Vector2(w * 0.5, height_px)
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(inner)
	var f := {"holder": holder, "inner": inner, "frames": frames, "idx": 0,
		"flip": flip, "cycle": null, "bob": null, "lean": null,
		"lunge": null, "feet": feet, "height": height_px}
	_intro_fighter_cycle(f, 0.16)
	_intro_fighter_bob(f)
	intro_battle_stats["fighters"] = int(
		intro_battle_stats.get("fighters", 0)) + 1
	return f

func _intro_fighter_cycle(f: Dictionary, interval: float) -> void:
	if f.cycle != null and f.cycle.is_valid():
		f.cycle.kill()
	var tw := create_tween().bind_node(f.holder).set_loops()
	tw.tween_callback(func() -> void:
		if is_instance_valid(f.inner):
			f.idx = (int(f.idx) + 1) % f.frames.size()
			f.inner.texture = f.frames[f.idx]
			intro_battle_stats["frame_swaps"] = int(
				intro_battle_stats.get("frame_swaps", 0)) + 1)
	tw.tween_interval(interval)
	f.cycle = tw

func _intro_fighter_bob(f: Dictionary) -> void:
	var inner: TextureRect = f.inner
	var bob := create_tween().bind_node(f.holder).set_loops()
	bob.tween_interval(randf_range(0.0, 0.25))
	bob.tween_property(inner, "position:y", -8.0, 0.21) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	bob.tween_property(inner, "position:y", 0.0, 0.21) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	f.bob = bob
	var lean := create_tween().bind_node(f.holder).set_loops()
	var dir := -1.0 if f.flip else 1.0
	lean.tween_property(inner, "rotation", 0.035 * dir, 0.42) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	lean.tween_property(inner, "rotation", -0.02 * dir, 0.42) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	f.lean = lean

func _intro_fighter_lunge(f: Dictionary, dir: float, amp: float,
		period: float, delay: float) -> void:
	if f.lunge != null and f.lunge.is_valid():
		f.lunge.kill()
	var base_x: float = f.holder.position.x
	var tw := create_tween().bind_node(f.holder).set_loops()
	tw.tween_interval(delay)
	tw.tween_property(f.holder, "position:x", base_x + dir * amp,
		period * 0.40).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(f.holder, "position:x", base_x - dir * amp * 0.35,
		period * 0.60).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	f.lunge = tw

func _intro_fighter_fall(f: Dictionary, dir: float) -> void:
	for key in ["cycle", "bob", "lean", "lunge"]:
		if f[key] != null and f[key].is_valid():
			f[key].kill()
	f.inner.texture = f.frames[f.frames.size() - 1]
	f.inner.position.y = 0.0
	f.inner.rotation = 0.0
	var tw := create_tween().bind_node(f.holder).set_parallel(true)
	tw.tween_property(f.holder, "rotation", dir * 1.42, 0.55) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(f.holder, "position:y",
		f.holder.position.y + 10.0, 0.55)
	tw.tween_property(f.inner, "modulate", Color(0.52, 0.52, 0.60, 0.94), 0.6)
	intro_battle_stats["falls"] = int(intro_battle_stats.get("falls", 0)) + 1
	sfx("death_fall", 0.7)

func _intro_flash(stage: Control, pos: Vector2, size_px: float,
		color: Color, dur := 0.38) -> void:
	var tr := TextureRect.new()
	tr.texture = load("res://assets/epic/soft_dot.png")
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.size = Vector2(size_px, size_px)
	tr.position = pos - Vector2(size_px, size_px) * 0.5
	tr.pivot_offset = Vector2(size_px, size_px) * 0.5
	tr.scale = Vector2(0.35, 0.35)
	tr.modulate = color
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(tr)
	var tw := create_tween().bind_node(tr).set_parallel(true)
	tw.tween_property(tr, "scale", Vector2(1.3, 1.3), dur) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(tr, "modulate:a", 0.0, dur)
	tw.chain().tween_callback(tr.queue_free)

func _intro_slash(stage: Control, pos: Vector2, tex_path: String,
		flip: bool) -> void:
	var tr := TextureRect.new()
	tr.texture = load(tex_path)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	tr.size = Vector2(200, 200)
	tr.position = pos - Vector2(100, 100)
	tr.pivot_offset = Vector2(100, 100)
	tr.flip_h = flip
	var dir := -1.0 if flip else 1.0
	tr.rotation = -0.95 * dir
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(tr)
	var tw := create_tween().bind_node(tr).set_parallel(true)
	tw.tween_property(tr, "rotation", 0.75 * dir, 0.30) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(tr, "modulate:a", 0.0, 0.34).set_delay(0.08)
	tw.chain().tween_callback(tr.queue_free)
	intro_battle_stats["clashes"] = int(
		intro_battle_stats.get("clashes", 0)) + 1

## Arrow/bolt flight on a quadratic arc, oriented along its velocity,
## ending in an impact flash. Arrows are a drawn shaft+head+fletching
## polygon (no arrow texture exists in the project); magic uses the
## existing crystal-bolt textures.
func _intro_arrow(stage: Control, from: Vector2, to: Vector2,
		arc: float, dur: float) -> void:
	var arrow := Polygon2D.new()
	arrow.polygon = PackedVector2Array([Vector2(20, 0), Vector2(7, -3.5),
		Vector2(7, -1.2), Vector2(-13, -1.2), Vector2(-19, -6),
		Vector2(-15, 0), Vector2(-19, 6), Vector2(-13, 1.2),
		Vector2(7, 1.2), Vector2(7, 3.5)])
	arrow.color = Color(0.92, 0.82, 0.62)
	arrow.position = from
	stage.add_child(arrow)
	intro_battle_stats["arrows"] = int(
		intro_battle_stats.get("arrows", 0)) + 1
	_intro_arc_flight(stage, arrow, Vector2.ZERO, from, to, arc, dur,
		Color(1.0, 0.85, 0.55, 0.9))

func _intro_magic_bolt(stage: Control, tex_path: String, from: Vector2,
		to: Vector2, arc: float, dur: float, color: Color) -> void:
	var bolt := TextureRect.new()
	bolt.texture = load(tex_path)
	bolt.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bolt.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	bolt.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	bolt.size = Vector2(110, 44)
	bolt.pivot_offset = Vector2(55, 22)
	bolt.position = from - Vector2(55, 22)
	bolt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(bolt)
	intro_battle_stats["magic"] = int(intro_battle_stats.get("magic", 0)) + 1
	_intro_arc_flight(stage, bolt, Vector2(55, 22), from, to, arc, dur, color)

func _intro_arc_flight(stage: Control, node, center_off: Vector2,
		from: Vector2, to: Vector2, arc: float, dur: float,
		flash_color: Color) -> void:
	var ctrl := (from + to) * 0.5 + Vector2(0, -arc)
	var apply := func(t: float) -> void:
		if not is_instance_valid(node):
			return
		var pos := from.lerp(ctrl, t).lerp(ctrl.lerp(to, t), t)
		var ahead_t := minf(t + 0.03, 1.0)
		var ahead := from.lerp(ctrl, ahead_t).lerp(ctrl.lerp(to, ahead_t),
			ahead_t)
		node.position = pos - center_off
		if ahead.distance_squared_to(pos) > 0.01:
			node.rotation = (ahead - pos).angle()
	apply.call(0.0)
	var tw := create_tween().bind_node(node)
	tw.tween_method(apply, 0.0, 1.0, dur) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void:
		_intro_flash(stage, to, 120.0, flash_color, 0.42)
		if is_instance_valid(node):
			node.queue_free())

func _intro_run(stage: Control) -> void:
	var vp := Vector2(1280, 720)
	# --- Scene 1 (0-8): Shadow kingdom ---
	_intro_scene_mark(0)
	var bg1 := _intro_bg(stage, "res://assets/epic/intro_shadow_bg.jpg")
	bg1.pivot_offset = vp * 0.5
	bg1.scale = Vector2(1.16, 1.16)
	bg1.modulate.a = 0.0
	var embers := _intro_particles(stage, Color(1.0, 0.45, 0.15, 0.8), 90, true)
	var shadow_king := _intro_sprite(stage,
		"res://assets/epic/intro_shadow_king.png", Vector2(1010, 800), 560)
	shadow_king.modulate = Color(0.55, 0.5, 0.62, 1)
	var lab1 := _intro_label(stage, tr_key("shadow"), 54,
		Color(0.98, 0.42, 0.36), 0.10)
	var t1 := create_tween().set_parallel(true)
	t1.tween_property(bg1, "modulate:a", 1.0, 1.6)
	t1.tween_property(bg1, "scale", Vector2(1.03, 1.03), 8.0) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t1.tween_property(bg1, "position:x", -46.0, 8.0) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t1.tween_property(shadow_king, "position:y", 720.0 - 560.0, 3.2) \
		.set_delay(1.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	t1.tween_property(shadow_king, "modulate", Color(1, 1, 1, 1), 3.4) \
		.set_delay(1.2)
	t1.tween_property(lab1, "modulate:a", 1.0, 1.2).set_delay(2.6)
	# main timeline: strictly sequential 8+8+9+9+6 = 40 s
	var tw := create_tween()
	_intro_tween = tw
	tw.tween_interval(8.0)
	# --- Scene 2 (8-16): Kingdom of Light ---
	tw.tween_callback(func() -> void:
		if not intro_active: return
		_intro_scene_mark(1)
		var bg2 := _intro_bg(stage, "res://assets/epic/intro_light_bg.jpg")
		bg2.pivot_offset = vp * 0.5
		bg2.scale = Vector2(1.03, 1.03)
		bg2.modulate.a = 0.0
		var motes := _intro_particles(stage,
			Color(1.0, 0.88, 0.55, 0.75), 80, true)
		var light_king := _intro_sprite(stage,
			"res://assets/epic/intro_light_king.png", Vector2(-190, 724), 545)
		var light_queen := _intro_sprite(stage,
			"res://assets/epic/intro_light_queen.png", Vector2(-60, 724), 505)
		var lab2 := _intro_label(stage, tr_key("light"), 54,
			Color(1.0, 0.88, 0.52), 0.10)
		var t2 := create_tween().set_parallel(true)
		t2.tween_property(bg2, "modulate:a", 1.0, 1.8)
		t2.tween_property(bg2, "scale", Vector2(1.15, 1.15), 8.0) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		t2.tween_property(bg2, "position:x", 40.0, 8.0) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		t2.tween_property(light_king, "position:x", 235.0, 3.4) \
			.set_delay(0.8).set_trans(Tween.TRANS_SINE) \
			.set_ease(Tween.EASE_OUT)
		t2.tween_property(light_queen, "position:x", 470.0, 3.8) \
			.set_delay(1.1).set_trans(Tween.TRANS_SINE) \
			.set_ease(Tween.EASE_OUT)
		t2.tween_property(lab2, "modulate:a", 1.0, 1.2).set_delay(2.4)
		# gentle idle bob for both royals
		for node in [light_king, light_queen]:
			var bob := create_tween().bind_node(node).set_loops()
			bob.tween_property(node, "position:y",
				node.position.y - 9.0, 1.5) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			bob.tween_property(node, "position:y",
				node.position.y, 1.5) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		stage.set_meta("bg2", bg2)
		stage.set_meta("motes", motes))
	tw.tween_interval(8.0)
	# --- Scene 3 (16-25): dragons over both kingdoms ---
	tw.tween_callback(func() -> void:
		if not intro_active: return
		_intro_scene_mark(2)
		var bg3 := _intro_bg(stage, "res://assets/arena_dragon.webp")
		bg3.pivot_offset = vp * 0.5
		bg3.scale = Vector2(1.10, 1.10)
		bg3.modulate.a = 0.0
		# same-style full dragons (royal light vs arcane shadow), equal
		# height, fully in frame, facing each other
		var royal := _intro_sprite(stage,
			"res://assets/epic/intro_dragon_royal.png",
			Vector2(-300, 470), 340)
		var arcane := _intro_sprite(stage,
			"res://assets/epic/intro_dragon_arcane.png",
			Vector2(1580, 470), 340, true)
		var t3 := create_tween().set_parallel(true)
		t3.tween_property(bg3, "modulate:a", 1.0, 1.6)
		t3.tween_property(bg3, "scale", Vector2(1.02, 1.02), 9.0) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		t3.tween_property(royal, "position:x", 70.0, 4.0) \
			.set_delay(0.4).set_trans(Tween.TRANS_SINE) \
			.set_ease(Tween.EASE_OUT)
		t3.tween_property(arcane, "position:x", 760.0, 4.0) \
			.set_delay(0.7).set_trans(Tween.TRANS_SINE) \
			.set_ease(Tween.EASE_OUT)
		for node in [royal, arcane]:
			var flap := create_tween().bind_node(node).set_loops()
			flap.tween_property(node, "position:y",
				node.position.y - 24.0, 0.85) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			flap.tween_property(node, "position:y",
				node.position.y, 0.85) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		# drawn breath cones from the mouths, clashing in the middle
		var breath_ice := TextureRect.new()
		breath_ice.texture = load("res://assets/epic/breath_ice.png")
		breath_ice.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		breath_ice.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		breath_ice.size = Vector2(330, 138)
		breath_ice.position = Vector2(468, 196)
		breath_ice.pivot_offset = Vector2(0, 69)
		breath_ice.scale = Vector2(0.05, 0.4)
		breath_ice.modulate.a = 0.0
		breath_ice.mouse_filter = Control.MOUSE_FILTER_IGNORE
		stage.add_child(breath_ice)
		var breath_arc := TextureRect.new()
		breath_arc.texture = load("res://assets/epic/breath_arcane.png")
		breath_arc.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		breath_arc.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		breath_arc.size = Vector2(330, 138)
		breath_arc.position = Vector2(482, 196)
		breath_arc.pivot_offset = Vector2(330, 69)
		breath_arc.flip_h = true
		breath_arc.scale = Vector2(0.05, 0.4)
		breath_arc.modulate.a = 0.0
		breath_arc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		stage.add_child(breath_arc)
		var clash := TextureRect.new()
		clash.texture = load("res://assets/epic/soft_dot.png")
		clash.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		clash.size = Vector2(190, 190)
		clash.position = Vector2(640 - 95, 265 - 95)
		clash.modulate = Color(0.85, 0.80, 1.0, 0.0)
		clash.mouse_filter = Control.MOUSE_FILTER_IGNORE
		stage.add_child(clash)
		var bt := create_tween()
		bt.tween_interval(4.6)
		bt.tween_callback(func() -> void:
			if is_instance_valid(breath_ice):
				sfx("dragon_breath_ice", 0.75)
				var b1 := create_tween().set_parallel(true)
				b1.tween_property(breath_ice, "scale", Vector2.ONE, 0.45) \
					.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
				b1.tween_property(breath_ice, "modulate:a", 0.96, 0.3))
		bt.tween_interval(0.9)
		bt.tween_callback(func() -> void:
			if is_instance_valid(breath_arc):
				sfx("dragon_breath_fire", 0.8)
				var b2 := create_tween().set_parallel(true)
				b2.tween_property(breath_arc, "scale", Vector2.ONE, 0.45) \
					.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
				b2.tween_property(breath_arc, "modulate:a", 0.96, 0.3)
				b2.tween_property(clash, "modulate:a", 0.85, 0.5))
		bt.tween_interval(2.2)
		bt.tween_callback(func() -> void:
			var b3 := create_tween().set_parallel(true)
			if is_instance_valid(breath_ice):
				b3.tween_property(breath_ice, "modulate:a", 0.0, 0.7)
			if is_instance_valid(breath_arc):
				b3.tween_property(breath_arc, "modulate:a", 0.0, 0.7)
			if is_instance_valid(clash):
				b3.tween_property(clash, "modulate:a", 0.0, 0.7))
		sfx("dragon_roar", 0.6))
	tw.tween_interval(9.0)
	# --- Scene 4 (25-34): the two armies march, clash and fall ---
	tw.tween_callback(func() -> void:
		if not intro_active: return
		_intro_scene_mark(3)
		intro_battle_stats = {"fighters": 0, "frame_swaps": 0, "arrows": 0,
			"magic": 0, "clashes": 0, "falls": 0, "dragon_breaths": 0}
		_proof_event("intro_battle_march")
		# Scenes 1-3 are fully covered by the battle background; freeing
		# them stops three stacked scenes rendering under the battle.
		for child in stage.get_children():
			child.queue_free()
		var bg4 := _intro_bg(stage, "res://assets/arena_castle.webp")
		bg4.pivot_offset = vp * 0.5
		bg4.scale = Vector2(1.10, 1.10)
		bg4.modulate = Color(0.78, 0.78, 0.90, 0.0)
		var ground := ColorRect.new()
		ground.color = Color(0.02, 0.02, 0.05, 0.38)
		ground.position = Vector2(0, 505)
		ground.size = Vector2(1280, 215)
		ground.mouse_filter = Control.MOUSE_FILTER_IGNORE
		stage.add_child(ground)
		var t4 := create_tween().set_parallel(true)
		t4.tween_property(bg4, "modulate:a", 1.0, 1.6)
		t4.tween_property(bg4, "scale", Vector2(1.02, 1.02), 9.0) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		var frames_for := func(dir_name: String, kind: String) -> Array:
			var a: Array = []
			for i in range(1, 5):
				a.append("res://assets/%s/%s_%d.png" % [dir_name, kind, i])
			return a
		# Three duel pairs (back/mid/front rows) + crossbow, bishop and
		# dagger support per side: 12 fighters marching in from the edges.
		var duel_specs := [
			["pawn_complete", "light_axe", "shadow_mace", 552.0, 212.0],
			["pawn_proof", "light_spear", "shadow_spear", 622.0, 248.0],
			["pawn_proof", "light_sword", "shadow_sword", 692.0, 288.0]]
		var duels: Array = []
		var marchers: Array = []
		for spec in duel_specs:
			var lf := _intro_fighter(stage, frames_for.call(spec[0], spec[1]),
				Vector2(560.0 - 580.0, spec[3]), spec[4], false)
			var sf := _intro_fighter(stage, frames_for.call(spec[0], spec[2]),
				Vector2(720.0 + 580.0, spec[3]), spec[4], true)
			duels.append([lf, sf, spec[3], spec[4]])
			marchers.append([lf, 560.0])
			marchers.append([sf, 720.0])
		var l_cross := _intro_fighter(stage,
			frames_for.call("pawn_complete", "light_crossbow"),
			Vector2(170.0 - 580.0, 566), 205, false)
		var s_cross := _intro_fighter(stage,
			frames_for.call("pawn_complete", "shadow_crossbow"),
			Vector2(1110.0 + 580.0, 566), 205, true)
		var l_mage := _intro_fighter(stage,
			frames_for.call("epic", "light_bishop"),
			Vector2(285.0 - 580.0, 512), 188, false)
		var s_mage := _intro_fighter(stage,
			frames_for.call("epic", "shadow_bishop"),
			Vector2(995.0 + 580.0, 512), 188, true)
		var l_dagger := _intro_fighter(stage,
			frames_for.call("pawn_complete", "light_dagger"),
			Vector2(360.0 - 580.0, 648), 238, false)
		var s_dagger := _intro_fighter(stage,
			frames_for.call("pawn_complete", "shadow_dagger"),
			Vector2(920.0 + 580.0, 648), 238, true)
		marchers.append_array([[l_cross, 170.0], [s_cross, 1110.0],
			[l_mage, 285.0], [s_mage, 995.0], [l_dagger, 360.0],
			[s_dagger, 920.0]])
		for i in marchers.size():
			var f: Dictionary = marchers[i][0]
			var target_x: float = marchers[i][1] - f.holder.size.x * 0.5
			t4.tween_property(f.holder, "position:x", target_x, 2.35) \
				.set_delay(0.10 + i * 0.09) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		var sparks := _intro_particles(stage,
			Color(1.0, 0.80, 0.45, 0.55), 40, true)
		sfx("castle", 0.6)
		# Battle timeline inside the same 9 s scene.
		var bt := create_tween()
		bt.tween_interval(2.55)
		bt.tween_callback(func() -> void:
			if not intro_active: return
			_proof_event("intro_battle_clash")
			for i in duels.size():
				var lf: Dictionary = duels[i][0]
				var sf: Dictionary = duels[i][1]
				_intro_fighter_cycle(lf, 0.11)
				_intro_fighter_cycle(sf, 0.11)
				_intro_fighter_lunge(lf, 1.0, 30.0, 0.62, i * 0.17)
				_intro_fighter_lunge(sf, -1.0, 30.0, 0.62, i * 0.17 + 0.31)
			for pair in [[l_dagger, 1.0, 468.0], [s_dagger, -1.0, 812.0]]:
				var f: Dictionary = pair[0]
				_intro_fighter_cycle(f, 0.12)
				var adv := create_tween().bind_node(f.holder)
				adv.tween_property(f.holder, "position:x",
					pair[2] - f.holder.size.x * 0.5, 0.75) \
					.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
				adv.tween_callback(func() -> void:
					_intro_fighter_lunge(f, pair[1], 20.0, 0.5, 0.0))
			_intro_fighter_cycle(l_cross, 0.24)
			_intro_fighter_cycle(s_cross, 0.24)
			_intro_fighter_cycle(l_mage, 0.22)
			_intro_fighter_cycle(s_mage, 0.22)
			sfx("sword_draw", 0.7))
		bt.tween_interval(0.55)
		bt.tween_callback(func() -> void:
			if not intro_active: return
			_proof_event("intro_battle_arrows")
			_intro_arrow(stage, Vector2(215, 448), Vector2(812, 528), 95, 0.85)
			_intro_arrow(stage, Vector2(1065, 448), Vector2(468, 528), 95, 0.85)
			sfx("crossbow_shoot", 0.65)
			sfx("arrow_fly", 0.5))
		bt.tween_interval(0.95)
		bt.tween_callback(func() -> void:
			if not intro_active: return
			var arcs := ["res://assets/pawn_complete/axe_arc_light.png",
				"res://assets/pawn_proof/slash_arc_shadow.png",
				"res://assets/pawn_proof/slash_arc_light.png"]
			var sounds := ["axe_heavy", "spear_thrust", "sword_clash"]
			for i in duels.size():
				var mid := Vector2(640, duels[i][2] - duels[i][3] * 0.58)
				_intro_slash(stage, mid, arcs[i], i == 1)
				_intro_flash(stage, mid, 150.0,
					Color(1.0, 0.90, 0.60, 0.95))
				sfx(sounds[i], 0.7))
		bt.tween_interval(0.75)
		bt.tween_callback(func() -> void:
			if not intro_active: return
			_proof_event("intro_battle_magic")
			_intro_magic_bolt(stage, "res://assets/epic/crystal_bolt_light.png",
				Vector2(330, 408), Vector2(700, 540), 70, 0.8,
				Color(0.65, 0.85, 1.0, 0.95))
			_intro_magic_bolt(stage, "res://assets/epic/crystal_bolt_shadow.png",
				Vector2(950, 408), Vector2(580, 478), 70, 0.8,
				Color(0.80, 0.55, 1.0, 0.95))
			sfx("magic_launch", 0.7))
		bt.tween_interval(0.85)
		bt.tween_callback(func() -> void:
			if not intro_active: return
			_intro_arrow(stage, Vector2(215, 448), Vector2(468, 545), 80, 0.8)
			_intro_arrow(stage, Vector2(1065, 448), Vector2(700, 545), 80, 0.8)
			sfx("crossbow_shoot", 0.6)
			_proof_event("intro_battle_fall")
			_intro_fighter_fall(l_dagger, -1.0))
		bt.tween_interval(0.95)
		bt.tween_callback(func() -> void:
			if not intro_active: return
			for i in duels.size():
				var mid := Vector2(640, duels[i][2] - duels[i][3] * 0.58)
				_intro_slash(stage, mid,
					"res://assets/pawn_proof/slash_arc_%s.png"
					% ("shadow" if i % 2 == 0 else "light"), i % 2 == 0)
				_intro_flash(stage, mid, 170.0,
					Color(1.0, 0.82, 0.45, 0.95))
			sfx("sword_clash", 0.8)
			sfx("axe_heavy", 0.8)
			_intro_fighter_fall(duels[0][1], 1.0)) # shadow mace falls
		bt.tween_interval(0.85)
		bt.tween_callback(func() -> void:
			if not intro_active: return
			_proof_event("intro_battle_dragons")
			# Dragons sweep in over the clash and breathe at the centre
			# while both kings march to the front line: the climax.
			var royal := _intro_sprite(stage,
				"res://assets/epic/intro_dragon_royal.png",
				Vector2(-280, 315), 235)
			var arcane := _intro_sprite(stage,
				"res://assets/epic/intro_dragon_arcane.png",
				Vector2(1560, 315), 235, true)
			var dt := create_tween().set_parallel(true)
			dt.tween_property(royal, "position:x", 95.0, 1.15) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			dt.tween_property(arcane, "position:x", 835.0, 1.15) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			for node in [royal, arcane]:
				var flap := create_tween().bind_node(node).set_loops()
				flap.tween_property(node, "position:y",
					node.position.y - 20.0, 0.7) \
					.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
				flap.tween_property(node, "position:y",
					node.position.y, 0.7) \
					.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			var breath_l := TextureRect.new()
			breath_l.texture = load("res://assets/epic/breath_ice.png")
			breath_l.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			breath_l.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			breath_l.size = Vector2(300, 126)
			breath_l.position = Vector2(400, 150)
			breath_l.pivot_offset = Vector2(0, 63)
			breath_l.scale = Vector2(0.05, 0.4)
			breath_l.modulate.a = 0.0
			breath_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
			stage.add_child(breath_l)
			var breath_r := TextureRect.new()
			breath_r.texture = load("res://assets/epic/breath_arcane.png")
			breath_r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			breath_r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			breath_r.size = Vector2(300, 126)
			breath_r.position = Vector2(580, 150)
			breath_r.pivot_offset = Vector2(300, 63)
			breath_r.flip_h = true
			breath_r.scale = Vector2(0.05, 0.4)
			breath_r.modulate.a = 0.0
			breath_r.mouse_filter = Control.MOUSE_FILTER_IGNORE
			stage.add_child(breath_r)
			var kings: Array = []
			for spec in [["light_king", 452.0, false],
					["shadow_king", 828.0, true]]:
				var start_x: float = spec[1] + (-620.0 if not spec[2] else 620.0)
				var king := _intro_fighter(stage,
					frames_for.call("epic", spec[0]),
					Vector2(start_x, 726), 302, spec[2])
				kings.append(king)
				dt.tween_property(king.holder, "position:x",
					spec[1] - king.holder.size.x * 0.5, 1.5) \
					.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			sfx("dragon_roar", 0.65)
			var breath_tw := create_tween()
			breath_tw.tween_interval(1.05)
			breath_tw.tween_callback(func() -> void:
				intro_battle_stats["dragon_breaths"] = 2
				sfx("dragon_breath_ice", 0.7)
				sfx("dragon_breath_fire", 0.7)
				var b := create_tween().set_parallel(true)
				if is_instance_valid(breath_l):
					b.tween_property(breath_l, "scale", Vector2.ONE, 0.4)
					b.tween_property(breath_l, "modulate:a", 0.96, 0.3)
				if is_instance_valid(breath_r):
					b.tween_property(breath_r, "scale", Vector2.ONE, 0.4)
					b.tween_property(breath_r, "modulate:a", 0.96, 0.3)
				_intro_flash(stage, Vector2(640, 215), 300.0,
					Color(0.90, 0.85, 1.0, 0.95), 0.7)
				for king in kings:
					_intro_fighter_cycle(king, 0.30))
			_proof_event("intro_battle_climax"))
		bt.tween_interval(1.55)
		bt.tween_callback(func() -> void:
			if not intro_active: return
			var lab4 := _intro_label(stage, tr_key("title"), 46,
				Color(1.0, 0.88, 0.55), 0.045)
			var lt := create_tween()
			lt.tween_property(lab4, "modulate:a", 1.0, 0.9)
			_intro_flash(stage, Vector2(640, 360), 900.0,
				Color(1.0, 0.92, 0.70, 0.55), 0.9)
			sfx("sword_clash", 0.85))
	)
	tw.tween_interval(9.0)
	# --- Scene 5 (34-40): logo ---
	tw.tween_callback(func() -> void:
		if not intro_active: return
		_intro_scene_mark(4)
		# The battle resolves onto the board, then the logo over it.
		var board := _intro_bg(stage, "res://assets/epic/intro_board.png")
		board.modulate.a = 0.0
		var shade := ColorRect.new()
		shade.color = Color(0.015, 0.02, 0.05, 0.0)
		shade.set_anchors_preset(Control.PRESET_FULL_RECT)
		shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		stage.add_child(shade)
		# kings flank the title low in frame; title above their heads,
		# never covering faces
		var lk := _intro_sprite(stage, "res://assets/epic/intro_light_king.png",
			Vector2(185, 726), 468)
		lk.modulate.a = 0.0
		var sk := _intro_sprite(stage, "res://assets/epic/intro_shadow_king.png",
			Vector2(1095, 726), 488, true)
		sk.modulate.a = 0.0
		var title := _intro_label(stage, "FANTASY BATTLE CHESS", 76,
			Color(1.0, 0.84, 0.42), 0.055)
		title.pivot_offset = Vector2(640, 50)
		title.scale = Vector2(0.82, 0.82)
		var sub := _intro_label(stage, tr_key("title"), 40,
			Color(0.92, 0.94, 1.0), 0.235)
		var t5 := create_tween().set_parallel(true)
		t5.tween_property(board, "modulate:a", 0.85, 1.8).set_delay(0.2)
		t5.tween_property(shade, "color:a", 0.48, 1.4)
		t5.tween_property(lk, "modulate:a", 1.0, 1.6).set_delay(0.5)
		t5.tween_property(sk, "modulate:a", 1.0, 1.6).set_delay(0.5)
		t5.tween_property(title, "modulate:a", 1.0, 1.5).set_delay(1.1)
		t5.tween_property(title, "scale", Vector2.ONE, 2.6) \
			.set_delay(1.1).set_trans(Tween.TRANS_SINE) \
			.set_ease(Tween.EASE_OUT)
		t5.tween_property(sub, "modulate:a", 1.0, 1.3).set_delay(2.2)
		var motes := _intro_particles(stage,
			Color(1.0, 0.86, 0.52, 0.8), 90, true)
		sfx("victory_fanfare", 0.7))
	tw.tween_interval(6.0)
	tw.tween_callback(_epic_finish_intro)
