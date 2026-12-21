extends Node3D
## Layered Pixel Art dragon for Fantasy Battle Chess (v3.2.0 generalize).
##
## Replaces the rejected geometric dragon (preserved verbatim as
## ultimate/dragon_geometric_legacy.gd, excluded from export). Same public
## interface as v3.1 so arenas.gd/main.gd are unchanged in contract:
##   var d = preload("res://ultimate/dragon.gd").create("frost")
##   d.set_flying(true/false); d.breathe(2.0); d.set_camera_azimuth(yaw)
##   signals breath_started(kind)/breath_ended/landed/took_off
##
## Art: independently generated sprite sheets per kind (fire = approved
## pilot as-is; frost/nature/royal/arcane/sky generated per kind with
## distinct horns/wings/tails), magenta-keyed + despilled, body-aligned
## 3 wing frames (up/mid/down) for fly and perch, head/tail/front-leg
## layers separated with diffusion underpaint (tools-dragon-generalize/
## process_dragons.py). Flap = real frame cycle + small layer rotations
## (head/tail/leg independent), glide holds a frame on dives.
##
## Flight keeps the measured v3.1 sweep arc: far side of the arena
## relative to camera azimuth, radius 16.2-21.1 m, behind the board,
## never crossing r<15.6, periodic perch on the arena landmark.
## The sprite plane billboards around Y toward the camera and flips
## with screen-space travel direction, so the side profile always reads.

signal breath_started(kind: String)
signal breath_ended(kind: String)
signal landed
signal took_off

const BREATH := {
	"fire":   {"c1": Color(1.0, 0.85, 0.35), "c2": Color(1.0, 0.45, 0.10), "gravity": -1.6},
	"frost":  {"c1": Color(0.95, 1.0, 1.0), "c2": Color(0.55, 0.90, 1.0), "gravity": 2.2},
	"nature": {"c1": Color(0.90, 1.0, 0.60), "c2": Color(0.45, 1.0, 0.45), "gravity": 0.6},
	"sky":    {"c1": Color(1.0, 1.0, 1.0), "c2": Color(0.70, 0.88, 1.0), "gravity": 0.2},
	"royal":  {"c1": Color(1.0, 0.90, 0.45), "c2": Color(1.0, 0.55, 0.15), "gravity": -1.4},
	"arcane": {"c1": Color(0.85, 0.95, 1.0), "c2": Color(0.65, 0.45, 1.0), "gravity": 0.4},
}
const ARENA_ALIAS := {"dragon": "royal", "frozen": "frost", "infernal": "fire",
	"forest": "nature", "sky": "sky"}
const SPRITE_W := 8.0  # metres at scale 1 (arenas apply 1.28 / 1.6)

var kind: String = "fire"
var flying: bool = true
var auto_breathe: bool = true
var auto_perch: bool = true
var flight_radius: float = 18.5
var flight_height: float = 4.4
var flight_speed: float = 7.8
var arc_radius_offset: float = 0.0
var arc_height_offset: float = 0.0
var perch_position: Vector3 = Vector3(20.0, 17.9, -20.0)
var phase_offset: float = 0.0

var _t: float = 0.0
var _angle: float = 0.0
var _state: String = "fly"  # fly | to_perch | perched | takeoff
var _state_t: float = 0.0
var _breath_left: float = 0.0
var _next_breath: float = 7.0
var _rng := RandomNumberGenerator.new()
var _camera_azimuth: float = 0.0
var _focus_azimuth: float = PI
var _focus_snapped: bool = false
var _vel: Vector3 = Vector3.ZERO
var _waypoints: Array = []
var _wp_index: int = 0
var _sweep_dir: float = 1.0
var _bank: float = 0.0
var _roll_t: float = -1.0
var _glide: float = 0.0
var _cycle_t: float = 40.0
var _perch_stay: float = 10.0
var _manual_perch: bool = false
var _transit_from: Vector3
var _transit_to: Vector3
var _transit_dur: float = 4.0
var landings: int = 0
var takeoffs: int = 0
var breaths: int = 0
var rolls: int = 0
var frames_seen := {}  # evidence counters for tests

var _meta: Dictionary = {}
var _visual: Node3D
var _sets := {}  # "fly_up" -> {root, head, tail, leg}
var _cur_set: String = ""
var _flap_phase: float = 0.0
var _flip: float = 1.0
var _breath_fx: GPUParticles3D
var _breath_pm: ParticleProcessMaterial
var _breath_light: OmniLight3D
var _shadow: MeshInstance3D

static func create(p_kind: String) -> Node3D:
	var d = load("res://ultimate/dragon.gd").new()
	d.kind = ARENA_ALIAS.get(p_kind, p_kind)
	if not BREATH.has(d.kind):
		d.kind = "fire"
	d._build()
	return d

func is_flying() -> bool:
	return _state == "fly" or _state == "takeoff"

func state_name() -> String:
	return _state

func debug_state() -> Dictionary:
	return {"kind": kind, "state": _state, "set": _cur_set, "flip": _flip,
		"pos": position, "radius": Vector2(position.x, position.z).length(),
		"breaths": breaths, "landings": landings, "takeoffs": takeoffs,
		"frames_seen": frames_seen.keys()}

func set_camera_azimuth(yaw_v: float) -> void:
	_camera_azimuth = yaw_v
	if not _focus_snapped:
		_focus_azimuth = yaw_v + PI
		_focus_snapped = true

func set_flying(on: bool) -> void:
	if on:
		_manual_perch = false
		if _state == "perched" or _state == "to_perch":
			_begin_takeoff()
	elif _state == "fly" or _state == "takeoff":
		_manual_perch = true
		_begin_to_perch()
	flying = on

func breathe(duration: float = 2.0) -> void:
	_breath_left = maxf(_breath_left, duration)
	if not _breath_fx.emitting:
		_breath_fx.emitting = true
		breaths += 1
		breath_started.emit(kind)

func _polar(p: Vector3) -> Vector3:
	return Vector3(atan2(p.x, p.z), Vector2(p.x, p.z).length(), p.y)

func _from_polar(pol: Vector3) -> Vector3:
	return Vector3(sin(pol.x) * pol.y, pol.z, cos(pol.x) * pol.y)

## Node position when perched: feet (perch frame) rest on perch_position.
func _perch_node_pos() -> Vector3:
	var m: Dictionary = _meta.modes.perch
	var ps: float = SPRITE_W / float(_meta.game_w)
	var feet_below: float = (float(m.feet_y) - float(m.origin[1])) * ps
	return perch_position + Vector3(0, feet_below * scale.y, 0)

func _begin_to_perch() -> void:
	_state = "to_perch"
	_state_t = 0.0
	_transit_from = _polar(position)
	_transit_to = _polar(_perch_node_pos())
	_transit_to.x = _transit_from.x + wrapf(_transit_to.x - _transit_from.x, -PI, PI)
	_transit_dur = clampf(2.6 + absf(_transit_to.x - _transit_from.x) * 1.6
		+ absf(_transit_to.z - _transit_from.z) * 0.12, 3.2, 6.5)

func _begin_takeoff() -> void:
	_state = "takeoff"
	_state_t = 0.0
	_transit_from = _polar(position)
	var rel := wrapf(_transit_from.x - _focus_azimuth, -PI, PI)
	var entry_off := clampf(rel, -1.15, 1.15)
	_transit_to = Vector3(_focus_azimuth + entry_off,
		flight_radius + arc_radius_offset, flight_height + arc_height_offset)
	_transit_to.x = _transit_from.x + wrapf(_transit_to.x - _transit_from.x, -PI, PI)
	_transit_dur = 3.4
	takeoffs += 1
	took_off.emit()
	_new_sweep(entry_off)

# ------------------------------------------------------------------ build
func _build() -> void:
	_rng.seed = hash(kind) & 0xffffff
	var f := FileAccess.open("res://assets/dragons/%s/meta.json" % kind, FileAccess.READ)
	_meta = JSON.parse_string(f.get_as_text())
	var ps: float = SPRITE_W / float(_meta.game_w)
	_visual = Node3D.new()
	add_child(_visual)
	for mode in ["fly", "perch"]:
		var m: Dictionary = _meta.modes[mode]
		var origin := Vector2(float(m.origin[0]), float(m.origin[1]))
		var gw := float(_meta.game_w)
		var gh := float(m.game_h)
		for fr in ["up", "mid", "down"]:
			var root := Node3D.new()
			root.visible = false
			_visual.add_child(root)
			var parts := {"root": root}
			var order := [["base", 0.0], ["tail", 0.03], ["leg", 0.05], ["head", 0.09]]
			for entry in order:
				var part: String = entry[0]
				if part == "leg" and mode == "perch":
					continue
				var spr := Sprite3D.new()
				spr.texture = load("res://assets/dragons/%s/%s_%s_%s.png" % [kind, mode, fr, part])
				spr.pixel_size = ps
				spr.shaded = false
				spr.double_sided = true
				spr.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
				spr.alpha_scissor_threshold = 0.35
				spr.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
				if part == "base":
					spr.position = Vector3((gw * 0.5 - origin.x) * ps,
						-(gh * 0.5 - origin.y) * ps, entry[1])
					root.add_child(spr)
					parts[part] = spr
				else:
					var piv: Array = m.pivots[part]
					var pivot := Node3D.new()
					pivot.position = Vector3((float(piv[0]) - origin.x) * ps,
						-(float(piv[1]) - origin.y) * ps, entry[1])
					spr.position = Vector3((gw * 0.5 - float(piv[0])) * ps,
						-(gh * 0.5 - float(piv[1])) * ps, 0)
					pivot.add_child(spr)
					root.add_child(pivot)
					parts[part] = pivot
			_sets[mode + "_" + fr] = parts
	# Breath particles + light (world-space emission from the mouth)
	var pal: Dictionary = BREATH[kind]
	_breath_fx = GPUParticles3D.new()
	_breath_fx.amount = 280
	_breath_fx.lifetime = 0.9
	_breath_fx.emitting = false
	_breath_fx.local_coords = false
	_breath_pm = ParticleProcessMaterial.new()
	_breath_pm.direction = Vector3(1, -0.16, 0)
	_breath_pm.spread = 11.0
	_breath_pm.initial_velocity_min = 11.0
	_breath_pm.initial_velocity_max = 17.0
	_breath_pm.gravity = Vector3(0, pal.gravity, 0)
	_breath_pm.damping_min = 2.0
	_breath_pm.damping_max = 4.0
	_breath_pm.scale_min = 0.7
	_breath_pm.scale_max = 1.9
	var ramp := Gradient.new()
	ramp.set_color(0, Color(pal.c1.r, pal.c1.g, pal.c1.b, 0.95))
	ramp.set_color(1, Color(pal.c2.r, pal.c2.g, pal.c2.b, 0.0))
	ramp.add_point(0.45, Color(pal.c2.r, pal.c2.g, pal.c2.b, 0.85))
	var ramp_tex := GradientTexture1D.new()
	ramp_tex.gradient = ramp
	_breath_pm.color_ramp = ramp_tex
	_breath_fx.process_material = _breath_pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.8, 0.8)
	var qm := StandardMaterial3D.new()
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	qm.vertex_color_use_as_albedo = true
	qm.albedo_texture = load("res://assets/epic/soft_dot.png")
	quad.material = qm
	_breath_fx.draw_pass_1 = quad
	add_child(_breath_fx)
	_breath_light = OmniLight3D.new()
	_breath_light.light_color = pal.c2
	_breath_light.light_energy = 0.0
	_breath_light.omni_range = 16.0
	add_child(_breath_light)
	# Ground shadow blob (top-level, stays flat)
	_shadow = MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(10.0, 6.5)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.albedo_color = Color(0, 0, 0, 0.34)
	sm.albedo_texture = load("res://assets/epic/soft_dot.png")
	plane.material = sm
	_shadow.mesh = plane
	_shadow.top_level = true
	_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_shadow)
	_cycle_t = _rng.randf_range(34.0, 58.0) + phase_offset * 6.0
	_new_sweep(-1.05 + fmod(phase_offset, 1.6))
	var start := _from_polar(Vector3(_focus_azimuth - 1.05
		+ fmod(phase_offset, 1.6), flight_radius + arc_radius_offset,
		flight_height + arc_height_offset + 0.8))
	position = start
	_angle = atan2(start.x, start.z)
	_vel = Vector3(cos(_angle), 0, -sin(_angle)) * flight_speed * _sweep_dir

func _new_sweep(from_off: float) -> void:
	_sweep_dir = 1.0 if from_off <= 0.0 else -1.0
	var d := _sweep_dir
	var variant := _rng.randi_range(0, 4)
	var r0 := flight_radius + arc_radius_offset
	var h0 := flight_height + arc_height_offset
	var j := func(v: float, amt: float) -> float:
		return v + _rng.randf_range(-amt, amt)
	var pts: Array = []
	pts.append({"az_off": d * -0.78, "radius": j.call(r0 - 1.2, 0.7),
		"height": j.call(h0 + 0.9, 0.5), "speed": 7.6, "act": ""})
	match variant:
		0: # low dive across the centre, breath at the bottom
			pts.append({"az_off": d * -0.38, "radius": r0 + 0.6,
				"height": h0 + 1.6, "speed": 8.4, "act": ""})
			pts.append({"az_off": 0.0, "radius": j.call(r0 + 1.3, 0.6),
				"height": maxf(h0 - 0.55, 3.9), "speed": 8.8, "act": "breath"})
			pts.append({"az_off": d * 0.42, "radius": r0 + 0.4,
				"height": h0 + 0.7, "speed": 8.8, "act": ""})
		1: # climb high over the centre, then stoop
			pts.append({"az_off": d * -0.40, "radius": r0 + 1.8,
				"height": h0 + 3.2, "speed": 7.4, "act": ""})
			pts.append({"az_off": d * 0.05, "radius": r0 + 1.2,
				"height": h0 + 4.1, "speed": 7.6, "act": "breath"})
			pts.append({"az_off": d * 0.48, "radius": r0 - 0.4,
				"height": maxf(h0 - 0.5, 3.95), "speed": 9.2, "act": ""})
		2: # barrel roll through the centre
			pts.append({"az_off": d * -0.35, "radius": r0 + 0.8,
				"height": h0 + 1.8, "speed": 8.8, "act": ""})
			pts.append({"az_off": d * 0.10, "radius": r0 + 1.0,
				"height": h0 + 3.6, "speed": 9.2, "act": "roll"})
			pts.append({"az_off": d * 0.55, "radius": r0 + 0.2,
				"height": h0 + 0.8, "speed": 8.4, "act": ""})
		3: # close pass: nearer and lower, big on screen
			pts.append({"az_off": d * -0.42, "radius": r0 - 2.0,
				"height": h0 + 0.2, "speed": 8.0, "act": ""})
			pts.append({"az_off": d * 0.02, "radius": j.call(r0 - 2.3, 0.4),
				"height": maxf(h0 - 0.45, 3.95), "speed": 9.2, "act": "breath"})
			pts.append({"az_off": d * 0.46, "radius": r0 - 1.4,
				"height": h0 + 0.5, "speed": 8.4, "act": ""})
		_: # high wide arc, slow and majestic
			pts.append({"az_off": d * -0.40, "radius": r0 + 2.2,
				"height": h0 + 2.7, "speed": 7.0, "act": ""})
			pts.append({"az_off": 0.0, "radius": r0 + 2.6,
				"height": h0 + 3.4, "speed": 7.0, "act": "breath"})
			pts.append({"az_off": d * 0.45, "radius": r0 + 1.6,
				"height": h0 + 2.6, "speed": 7.4, "act": ""})
	pts.append({"az_off": d * 0.82, "radius": j.call(r0 - 0.8, 0.7),
		"height": j.call(h0 + 1.1, 0.5), "speed": 7.6, "act": ""})
	pts.append({"az_off": d * 1.38, "radius": r0 + 1.6,
		"height": h0 + 2.4, "speed": 7.0, "act": ""})
	_waypoints = pts
	_wp_index = 0

# ------------------------------------------------------------------ motion
func _process(delta: float) -> void:
	delta = minf(delta, 0.05)
	_t += delta
	var focus_goal := _camera_azimuth + PI
	var focus_err := wrapf(focus_goal - _focus_azimuth, -PI, PI)
	_focus_azimuth += clampf(focus_err, -0.22 * delta, 0.22 * delta)
	match _state:
		"fly":
			_fly_step(delta)
			if auto_perch and not _manual_perch:
				_cycle_t -= delta
				if _cycle_t <= 0.0:
					_begin_to_perch()
		"to_perch", "takeoff":
			_state_t += delta / _transit_dur
			var k := smoothstep(0.0, 1.0, clampf(_state_t, 0.0, 1.0))
			var pol := _transit_from.lerp(_transit_to, k)
			pol.z += sin(k * PI) * (2.2 if _state == "to_perch" else 1.4)
			var p := _from_polar(pol)
			_vel = (p - position) / maxf(delta, 0.001)
			position = p
			if _state_t >= 1.0:
				if _state == "to_perch":
					_state = "perched"
					position = _perch_node_pos()
					_perch_stay = _rng.randf_range(8.0, 15.0)
					landings += 1
					landed.emit()
				else:
					_state = "fly"
					_cycle_t = _rng.randf_range(45.0, 80.0)
		"perched":
			position = _perch_node_pos()
			_vel = Vector3.ZERO
			if auto_perch and not _manual_perch:
				_perch_stay -= delta
				if _perch_stay <= 0.0:
					_begin_takeoff()
	_angle = atan2(position.x, position.z)
	_animate(delta)
	if is_inside_tree():
		var gp := global_position
		_shadow.global_position = Vector3(gp.x, -0.80, gp.z)
		_shadow.global_rotation = Vector3(0, _camera_azimuth, 0)
		var s := clampf(1.25 - gp.y * 0.022, 0.55, 1.25) * scale.x
		_shadow.scale = Vector3(s, 1, s)
	if _breath_left > 0.0:
		_breath_left -= delta
		_breath_light.light_energy = 2.6 + sin(_t * 47.0) * 0.9 + _rng.randf_range(-0.4, 0.4)
		if _breath_left <= 0.0:
			_breath_fx.emitting = false
			_breath_light.light_energy = 0.0
			breath_ended.emit(kind)
	elif auto_breathe and _state == "fly":
		_next_breath -= delta
		if _next_breath <= 0.0:
			var rel := absf(wrapf(_angle - _focus_azimuth, -PI, PI))
			if rel < 0.75:
				breathe(_rng.randf_range(1.6, 2.6))
				_next_breath = _rng.randf_range(11.0, 19.0)
			else:
				_next_breath = 1.5

func _fly_step(delta: float) -> void:
	if _waypoints.is_empty() or _wp_index >= _waypoints.size():
		_new_sweep(_sweep_dir * 1.38)
	var wp: Dictionary = _waypoints[_wp_index]
	var target := _from_polar(Vector3(_focus_azimuth + wp.az_off,
		wp.radius, wp.height))
	var to_wp := target - position
	if to_wp.length() < 2.4 or (_vel.length() > 1.0
			and to_wp.normalized().dot(_vel.normalized()) < -0.55):
		match wp.act:
			"breath":
				if auto_breathe and _rng.randf() < 0.55:
					breathe(_rng.randf_range(1.8, 2.8))
					_next_breath = _rng.randf_range(12.0, 20.0)
			"roll":
				if _roll_t < 0.0:
					_roll_t = 0.0
					rolls += 1
		_wp_index += 1
		if _wp_index >= _waypoints.size():
			_new_sweep(wp.az_off)
		wp = _waypoints[_wp_index]
		target = _from_polar(Vector3(_focus_azimuth + wp.az_off,
			wp.radius, wp.height))
		to_wp = target - position
	var speed_t: float = wp.speed
	if _vel.y < -1.2:
		speed_t += 2.5
	var desired := to_wp.normalized() * speed_t
	var steer := (desired - _vel) * 1.9
	var horiz := Vector2(position.x, position.z)
	var r := horiz.length()
	if r < 16.6 and r > 0.01:
		steer += Vector3(horiz.x, 0, horiz.y).normalized() * (16.6 - r) * 16.0
	elif r > 24.5:
		steer -= Vector3(horiz.x, 0, horiz.y).normalized() * (r - 24.5) * 3.0
	if position.y < 3.4:
		steer.y += (3.4 - position.y) * 8.0
	var prev_dir := _vel.normalized() if _vel.length() > 0.5 else Vector3.FORWARD
	_vel += steer * delta
	if _vel.length() > 16.0:
		_vel = _vel.normalized() * 16.0
	position += _vel * delta
	var hr := Vector2(position.x, position.z).length()
	if hr < 15.6 and hr > 0.01:
		var push := Vector2(position.x, position.z) / hr * 15.6
		position.x = push.x
		position.z = push.y
	var new_dir := _vel.normalized()
	var turn := prev_dir.signed_angle_to(new_dir, Vector3.UP) / maxf(delta, 0.001)
	var bank_goal := clampf(turn * 0.55, -0.95, 0.95)
	_bank = lerpf(_bank, bank_goal, clampf(delta * 2.6, 0.0, 1.0))
	_glide = lerpf(_glide, 1.0 if _vel.y < -1.6 else 0.0,
		clampf(delta * 1.8, 0.0, 1.0))
	if _roll_t >= 0.0:
		_roll_t += delta / 1.7
		if _roll_t >= 1.0:
			_roll_t = -1.0

## Sprite animation: frame flap + independent head/tail/leg layer sway,
## Y-billboard toward camera, flip with screen travel, bank/pitch tilt.
func _animate(delta: float) -> void:
	var perched := _state == "perched"
	var mode := "perch" if perched else "fly"
	# flap rate (cycles/sec): climb/transit powerful, dive glide, perch still
	var hz := 0.0
	if perched:
		hz = 0.0
	elif _state == "takeoff" or _state == "to_perch":
		hz = 1.55
	elif _glide > 0.6:
		hz = 0.0
	elif _vel.y > 1.0:
		hz = 1.45
	else:
		hz = 1.05 + 0.35 * sin(_t * 0.34 + phase_offset)
	_flap_phase += delta * hz
	var frame := "mid"
	if perched:
		# folded most of the time; slow wing stretch every ~9 s
		var cyc := fmod(_t + phase_offset * 3.0, 9.0)
		frame = "up" if cyc > 7.6 else ("mid" if cyc > 7.0 else "down")
	elif _roll_t >= 0.0:
		frame = "down"
	elif hz <= 0.01:
		frame = "up" if sin(_t * 0.7 + phase_offset) > 0.25 else "mid"
	else:
		frame = ["up", "mid", "down", "mid"][int(floor(_flap_phase * 4.0)) % 4]
	# landing flare just before touchdown
	if _state == "to_perch" and _state_t > 0.82:
		frame = "up"
	var set_name := mode + "_" + frame
	if set_name != _cur_set:
		for key in _sets:
			_sets[key]["root"].visible = key == set_name
		_cur_set = set_name
		frames_seen[set_name] = true
	var parts: Dictionary = _sets[set_name]
	# facing: screen-right vector for current camera azimuth
	var right := Vector3(cos(_camera_azimuth), 0, -sin(_camera_azimuth))
	if perched:
		var to_centre := (Vector3.ZERO - position)
		to_centre.y = 0
		_flip = 1.0 if to_centre.dot(right) >= 0.0 else -1.0
	elif absf(_vel.dot(right)) > 0.6:
		_flip = 1.0 if _vel.dot(right) > 0.0 else -1.0
	_visual.rotation.y = _camera_azimuth
	_visual.scale = Vector3(_flip, 1, 1)
	# pitch with climb/dive + bank tilt + roll; bob synced to downstroke
	var pitch := clampf(atan2(_vel.y, maxf(Vector2(_vel.x, _vel.z).length(), 0.1)),
		-0.42, 0.42) * 0.65
	var tilt := _flip * pitch + clampf(_bank, -0.5, 0.5) * 0.35 * _flip
	if _roll_t >= 0.0:
		tilt += _roll_t * TAU * _sweep_dir * _flip
	_visual.rotation.z = tilt + sin(_t * 0.8 + phase_offset) * 0.015
	_visual.position.y = sin(_flap_phase * TAU) * (0.16 if not perched else 0.03) \
		+ (0.05 * sin(_t * 1.7 + phase_offset) if perched else 0.0)
	# independent layers (small angles: seams measured safe <= ~3.5 deg)
	var breathing := _breath_left > 0.0
	parts["head"].rotation.z = deg_to_rad(
		3.0 * sin(_t * 0.9 + phase_offset) + (5.0 if breathing else 0.0)
		+ (2.2 * sin(_t * 0.42 + phase_offset) if perched else 0.0))
	parts["tail"].rotation.z = deg_to_rad(3.0 * sin(_t * 1.25 + 1.0 + phase_offset))
	if parts.has("leg"):
		parts["leg"].rotation.z = deg_to_rad(3.0 * sin(_t * 1.6 + 0.6 + phase_offset))
	# breath origin/direction from mouth, in world space
	var m: Dictionary = _meta.modes[mode]
	var ps: float = SPRITE_W / float(_meta.game_w)
	var mouth_local := Vector3((float(m.mouth[0]) - float(m.origin[0])) * ps * _flip,
		-(float(m.mouth[1]) - float(m.origin[1])) * ps, 0.35)
	var mouth_world := global_position + mouth_local.rotated(Vector3.UP, _camera_azimuth) * scale.x
	_breath_fx.global_position = mouth_world
	_breath_light.global_position = mouth_world + right * _flip * 1.6 * scale.x
	_breath_pm.direction = (right * _flip + Vector3(0, -0.20, 0)).normalized()
