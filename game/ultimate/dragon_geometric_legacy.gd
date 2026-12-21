extends Node3D
## Articulated procedural dragon for Fantasy Battle Chess (Ultimate upgrade).
##
## Interface:
##   var d = preload("res://ultimate/dragon.gd").create("fire")  # fire|frost|nature|sky|royal
##   d.set_flying(true/false)   # false -> glides to perch_position, folds wings
##   d.breathe(2.0)             # breath particles + flickering point light
##   d.breath_started.connect(...)  # optional hook for the audio axis
##
## Flight design (Master update, root-cause fix): the old circuit
## (radius ~30 m, height 13-20 m) sat ABOVE the play camera's frame --
## default play pitch 0.72 rad / FOV 46 puts the top ray 18 deg below
## horizontal, so a dragon at h16.5 behind the board projects above the
## screen (Johnson's phone report: distant/small/behind towers, and the
## before-probe measured it in frame only a small fraction of the time).
## New circuit: a cinematic sweep arc on the FAR side of the arena
## relative to the camera azimuth (main.gd feeds set_camera_azimuth),
## radius 16.5-20.5 m, height 3.4-6.5 m with dives/climbs/rolls, so the
## dragon crosses the visible band just above the far rank, big on
## screen, always BEHIND the board (never occludes pieces, never crosses
## the board cylinder r<15.5). Every ~45-80 s it climbs to its perch
## landmark, rests, and takes off again (polar interpolation, so the
## transit also never crosses the board). Purely cosmetic.
## No Tweens: all motion is driven from _process, so freeing the dragon can
## never leave orphan looping tweens behind.

signal breath_started(kind: String)
signal breath_ended(kind: String)
signal landed
signal took_off

const KINDS := {
	"fire":   {"body": Color(0.45, 0.10, 0.10), "belly": Color(0.85, 0.55, 0.30),
		"membrane": Color(0.62, 0.16, 0.12), "spike": Color(0.12, 0.08, 0.08),
		"eye": Color(1.0, 0.55, 0.10), "breath": Color(1.0, 0.45, 0.10),
		"breath2": Color(1.0, 0.85, 0.35), "gravity": -1.6},
	"frost":  {"body": Color(0.18, 0.46, 0.78), "belly": Color(0.90, 0.97, 1.0),
		"membrane": Color(0.32, 0.62, 0.95), "spike": Color(0.55, 0.80, 0.95),
		"eye": Color(0.45, 0.95, 1.0), "breath": Color(0.55, 0.90, 1.0),
		"breath2": Color(0.95, 1.0, 1.0), "gravity": 2.2},
	"nature": {"body": Color(0.16, 0.48, 0.26), "belly": Color(0.78, 0.85, 0.45),
		"membrane": Color(0.30, 0.72, 0.38), "spike": Color(0.85, 0.70, 0.30),
		"eye": Color(0.75, 1.0, 0.35), "breath": Color(0.45, 1.0, 0.45),
		"breath2": Color(0.90, 1.0, 0.60), "gravity": 0.6},
	"sky":    {"body": Color(0.30, 0.55, 0.92), "belly": Color(0.95, 0.97, 1.0),
		"membrane": Color(0.75, 0.88, 1.0), "spike": Color(0.95, 0.78, 0.35),
		"eye": Color(0.65, 0.90, 1.0), "breath": Color(0.70, 0.88, 1.0),
		"breath2": Color(1.0, 1.0, 1.0), "gravity": 0.2},
	"royal":  {"body": Color(0.23, 0.33, 0.68), "belly": Color(0.85, 0.70, 0.38),
		"membrane": Color(0.45, 0.20, 0.55), "spike": Color(0.95, 0.78, 0.35),
		"eye": Color(1.0, 0.80, 0.25), "breath": Color(1.0, 0.55, 0.15),
		"breath2": Color(1.0, 0.90, 0.45), "gravity": -1.4},
	"arcane": {"body": Color(0.34, 0.16, 0.55), "belly": Color(0.80, 0.72, 0.95),
		"membrane": Color(0.58, 0.22, 0.78), "spike": Color(0.55, 0.90, 1.0),
		"eye": Color(0.55, 0.95, 1.0), "breath": Color(0.65, 0.45, 1.0),
		"breath2": Color(0.85, 0.95, 1.0), "gravity": 0.4},
}
const ARENA_ALIAS := {"dragon": "royal", "frozen": "frost", "infernal": "fire",
	"forest": "nature", "sky": "sky"}

var kind: String = "fire"
var flying: bool = true
var auto_breathe: bool = true
var auto_perch: bool = true           # periodic perch/takeoff cycle
var flight_radius: float = 18.5       # sweep-arc base radius, see header
var flight_height: float = 3.6        # sweep-arc base height
var flight_speed: float = 7.8         # m/s cruise, dives faster
var arc_radius_offset: float = 0.0    # second dragon flies a wider arc
var arc_height_offset: float = 0.0    # ... and higher
var perch_position: Vector3 = Vector3(20.0, 17.9, -20.0)
var phase_offset: float = 0.0         # stagger multiple dragons

var _t: float = 0.0
var _angle: float = 0.0               # current azimuth (compat/readout)
var _prev_pos: Vector3
var _state: String = "fly"            # fly | to_perch | perched | takeoff
var _state_t: float = 0.0
var _from_pos: Vector3
var _fold: float = 0.0               # 0 = wings spread, 1 = folded
var _breath_left: float = 0.0
var _next_breath: float = 7.0
var _rng := RandomNumberGenerator.new()
# Sweep-arc flight state
var _camera_azimuth: float = 0.0
var _focus_azimuth: float = PI        # far-side centre azimuth
var _focus_snapped: bool = false
var _vel: Vector3 = Vector3.ZERO
var _waypoints: Array = []            # {az_off, radius, height, speed, act}
var _wp_index: int = 0
var _sweep_dir: float = 1.0
var _bank: float = 0.0
var _roll_t: float = -1.0             # >=0: barrel roll in progress (0..1)
var _glide: float = 0.0               # 0 flapping, 1 gliding (dive)
var _cycle_t: float = 40.0            # countdown to next auto-perch
var _perch_stay: float = 10.0
var _manual_perch: bool = false
var _transit_from: Vector3           # polar (azimuth, radius, height)
var _transit_to: Vector3
var _transit_dur: float = 4.0
var landings: int = 0                 # counters for tests/evidence
var takeoffs: int = 0
var breaths: int = 0
var rolls: int = 0

var _body: Node3D
var _neck1: Node3D
var _neck2: Node3D
var _head: Node3D
var _jaw: Node3D
var _shoulder := {}                   # side -> pivot
var _elbow := {}
var _wrist := {}
var _tail: Array[Node3D] = []
var _legs: Array[Node3D] = []
var _breath_fx: GPUParticles3D
var _breath_light: OmniLight3D
var _shadow: MeshInstance3D
var _palette: Dictionary

static func create(p_kind: String) -> Node3D:
	var d = load("res://ultimate/dragon.gd").new()
	d.kind = ARENA_ALIAS.get(p_kind, p_kind)
	if not KINDS.has(d.kind):
		d.kind = "fire"
	d._build()
	return d

func is_flying() -> bool:
	return _state == "fly" or _state == "takeoff"

func state_name() -> String:
	return _state

## Camera yaw (main.gd feeds this every frame). The sweep arc centres on
## the far side of the arena so the dragon stays in the visible band and
## behind the board from the player's current viewpoint.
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

func _begin_to_perch() -> void:
	_state = "to_perch"
	_state_t = 0.0
	_from_pos = position
	_transit_from = _polar(position)
	_transit_to = _polar(perch_position)
	# shortest angular way around, radius never below either endpoint
	_transit_to.x = _transit_from.x + wrapf(_transit_to.x - _transit_from.x, -PI, PI)
	_transit_dur = clampf(2.6 + absf(_transit_to.x - _transit_from.x) * 1.6
		+ absf(_transit_to.z - _transit_from.z) * 0.12, 3.2, 6.5)

func _begin_takeoff() -> void:
	_state = "takeoff"
	_state_t = 0.0
	_from_pos = position
	_transit_from = _polar(position)
	# rejoin the sweep arc near the perch azimuth, clamped to the far arc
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
func _mat(color: Color, rough: float = 0.55, emission: float = 0.0,
		tex: Texture2D = null, alpha: float = 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(color.r, color.g, color.b, alpha)
	m.roughness = rough
	m.metallic = 0.08
	if tex:
		m.albedo_texture = tex
		m.uv1_scale = Vector3(3.0, 3.0, 3.0)
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emission
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

func _add(parent: Node3D, mesh: Mesh, pos: Vector3,
		rot_deg: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.scale = scl
	parent.add_child(mi)
	return mi

func _sphere(r: float, mat: Material) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r; s.height = r * 2.0
	s.radial_segments = 14; s.rings = 8
	s.material = mat
	return s

func _cone(r: float, h: float, mat: Material) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = 0.0; c.bottom_radius = r; c.height = h
	c.radial_segments = 10
	c.material = mat
	return c

func _limb(r0: float, r1: float, len_: float, mat: Material) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r1; c.bottom_radius = r0; c.height = len_
	c.radial_segments = 10
	c.material = mat
	return c

func _membrane(points: Array, mat: Material) -> MeshInstance3D:
	# Triangle fan with scalloped trailing edge; points ordered around the rim.
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	for i in range(1, points.size() - 1):
		for p in [points[0], points[i], points[i + 1]]:
			verts.append(p)
			normals.append(Vector3.UP)
			uvs.append(Vector2(p.x * 0.2, p.z * 0.2))
			# bright at the arm, deepening toward the trailing edge
			var shade := clampf(1.15 - p.z * 0.22, 0.45, 1.15)
			colors.append(Color(shade, shade, shade))
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	return mi

func _build() -> void:
	_palette = KINDS[kind]
	_rng.seed = hash(kind) & 0xffffff
	var scales: Texture2D = load("res://assets/dragon_scales.png")
	var body_mat := _mat(_palette.body, 0.5, 0.0, scales)
	var belly_mat := _mat(_palette.belly, 0.65)
	var memb_mat := _mat(_palette.membrane, 0.7, 0.25, null, 0.94)
	memb_mat.vertex_color_use_as_albedo = true
	var spike_mat := _mat(_palette.spike, 0.4)
	var bone_mat := _mat(Color(0.92, 0.88, 0.78), 0.5)
	var eye_mat := _mat(_palette.eye, 0.2, 3.0)

	_body = Node3D.new()
	add_child(_body)
	# Torso: chest + hips + pale belly plate. Forward is -Z.
	_add(_body, _sphere(0.85, body_mat), Vector3(0, 0, -0.55), Vector3.ZERO, Vector3(0.95, 1.0, 1.45))
	_add(_body, _sphere(0.72, body_mat), Vector3(0, 0.05, 0.85), Vector3.ZERO, Vector3(0.9, 0.92, 1.25))
	_add(_body, _sphere(0.78, belly_mat), Vector3(0, -0.34, -0.1), Vector3.ZERO, Vector3(0.78, 0.72, 1.9))
	for i in 5:  # belly ridges
		_add(_body, _sphere(0.62, belly_mat), Vector3(0, -0.52, -1.15 + i * 0.52),
			Vector3.ZERO, Vector3(0.85, 0.38, 0.42))
	# Dorsal spikes along the spine
	for i in 7:
		var z := -1.35 + i * 0.48
		var h := 0.55 - absf(i - 2.0) * 0.06
		_add(_body, _cone(0.13, h, spike_mat), Vector3(0, 0.82, z), Vector3(-24, 0, 0))

	# Neck chain -> head
	_neck1 = Node3D.new(); _neck1.position = Vector3(0, 0.38, -1.55); _body.add_child(_neck1)
	_add(_neck1, _limb(0.46, 0.34, 1.15, body_mat), Vector3(0, 0.30, -0.42), Vector3(55, 0, 0))
	_add(_neck1, _cone(0.10, 0.42, spike_mat), Vector3(0, 0.55, -0.18), Vector3(-30, 0, 0))
	_neck2 = Node3D.new(); _neck2.position = Vector3(0, 0.62, -0.85); _neck1.add_child(_neck2)
	_add(_neck2, _limb(0.34, 0.26, 1.0, body_mat), Vector3(0, 0.22, -0.36), Vector3(58, 0, 0))
	_add(_neck2, _cone(0.09, 0.38, spike_mat), Vector3(0, 0.42, -0.14), Vector3(-30, 0, 0))
	_head = Node3D.new(); _head.position = Vector3(0, 0.48, -0.78); _neck2.add_child(_head)
	_add(_head, _sphere(0.42, body_mat), Vector3(0, 0.05, 0.05), Vector3.ZERO, Vector3(0.85, 0.9, 1.15))
	_add(_head, _sphere(0.30, body_mat), Vector3(0, -0.02, -0.52), Vector3.ZERO, Vector3(0.78, 0.66, 1.5))  # snout
	_add(_head, _sphere(0.16, belly_mat), Vector3(0, -0.14, -0.86), Vector3.ZERO, Vector3(0.9, 0.6, 1.0))
	for side in [-1.0, 1.0]:
		_add(_head, _sphere(0.085, eye_mat), Vector3(side * 0.27, 0.16, -0.34))          # eye
		_add(_head, _cone(0.11, 0.95, bone_mat), Vector3(side * 0.24, 0.38, 0.38),
			Vector3(118, 0, side * -14))                                                  # horn
		_add(_head, _cone(0.16, 0.55, memb_mat), Vector3(side * 0.40, 0.02, 0.22),
			Vector3(96, 0, side * -52), Vector3(1, 1, 0.28))                             # ear fin
		_add(_head, _cone(0.045, 0.30, spike_mat), Vector3(side * 0.16, 0.30, -0.55),
			Vector3(-38, 0, side * 10))                                                   # brow spike
		for i in 4:  # upper teeth
			_add(_head, _cone(0.035, 0.16, bone_mat),
				Vector3(side * 0.17, -0.20, -0.95 + i * 0.22), Vector3(180, 0, 0))
	_add(_head, _cone(0.07, 0.34, spike_mat), Vector3(0, 0.42, -0.28), Vector3(-42, 0, 0))  # nose horn
	_jaw = Node3D.new(); _jaw.position = Vector3(0, -0.16, -0.05); _head.add_child(_jaw)
	_add(_jaw, _sphere(0.24, body_mat), Vector3(0, -0.06, -0.48), Vector3.ZERO, Vector3(0.72, 0.5, 1.7))
	for side in [-1.0, 1.0]:
		for i in 3:
			_add(_jaw, _cone(0.03, 0.13, bone_mat),
				Vector3(side * 0.14, 0.04, -0.82 + i * 0.24))

	# Breath: particles + flickering light at the mouth
	_breath_fx = GPUParticles3D.new()
	_breath_fx.amount = 220
	_breath_fx.lifetime = 0.85
	_breath_fx.emitting = false
	_breath_fx.local_coords = false
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, -0.10, -1)
	pm.spread = 10.0
	pm.initial_velocity_min = 13.0
	pm.initial_velocity_max = 19.0
	pm.gravity = Vector3(0, _palette.gravity, 0)
	pm.damping_min = 2.0; pm.damping_max = 4.0
	pm.scale_min = 0.55; pm.scale_max = 1.5
	var ramp := Gradient.new()
	ramp.set_color(0, Color(_palette.breath2.r, _palette.breath2.g, _palette.breath2.b, 0.95))
	ramp.set_color(1, Color(_palette.breath.r, _palette.breath.g, _palette.breath.b, 0.0))
	ramp.add_point(0.45, Color(_palette.breath.r, _palette.breath.g, _palette.breath.b, 0.8))
	var ramp_tex := GradientTexture1D.new(); ramp_tex.gradient = ramp
	pm.color_ramp = ramp_tex
	_breath_fx.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.55, 0.55)
	var qm := StandardMaterial3D.new()
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	qm.vertex_color_use_as_albedo = true
	qm.albedo_texture = load("res://assets/arena_fog.png")
	quad.material = qm
	_breath_fx.draw_pass_1 = quad
	_breath_fx.position = Vector3(0, -0.08, -1.05)
	_head.add_child(_breath_fx)
	_breath_light = OmniLight3D.new()
	_breath_light.light_color = _palette.breath
	_breath_light.light_energy = 0.0
	_breath_light.omni_range = 16.0
	_breath_light.position = Vector3(0, -0.1, -1.6)
	_head.add_child(_breath_light)

	# Wings: shoulder -> elbow -> wrist, membrane fans with scalloped edge
	for side in [-1.0, 1.0]:
		var key := int(side)
		var sh := Node3D.new()
		sh.position = Vector3(side * 0.62, 0.48, -0.75)
		_body.add_child(sh)
		_shoulder[key] = sh
		_add(sh, _limb(0.17, 0.11, 2.3, body_mat), Vector3(side * 1.15, 0, 0),
			Vector3(0, 0, side * 90))
		_add(sh, _cone(0.09, 0.5, spike_mat), Vector3(side * 0.1, 0.22, 0), Vector3(-20, 0, 0))
		var el := Node3D.new(); el.position = Vector3(side * 2.3, 0, 0); sh.add_child(el)
		_elbow[key] = el
		_add(el, _limb(0.11, 0.06, 2.1, body_mat), Vector3(side * 1.05, 0, 0.12),
			Vector3(0, side * -7, side * 90))
		var wr := Node3D.new(); wr.position = Vector3(side * 2.1, 0, 0.26); el.add_child(wr)
		_wrist[key] = wr
		for f in 3:  # finger struts fanning back
			var ang := 18.0 + f * 26.0
			_add(wr, _limb(0.045, 0.015, 2.5 - f * 0.45, body_mat),
				Vector3(side * cos(deg_to_rad(ang)) * 1.1, 0, sin(deg_to_rad(ang)) * 1.1),
				Vector3(0, side * ang, side * 90))
		_add(wr, _cone(0.06, 0.42, bone_mat), Vector3(side * 0.12, 0.1, -0.1),
			Vector3(-50, 0, side * -30))  # wing claw
		# Inner membrane (shoulder space): arm -> scallops -> hip anchor
		var inner: Array = [Vector3(0, 0, 0), Vector3(side * 2.3, 0, 0),
			Vector3(side * 2.05, 0, 1.15), Vector3(side * 1.45, 0, 1.55),
			Vector3(side * 0.85, 0, 1.95), Vector3(side * 0.1, -0.1, 2.35)]
		sh.add_child(_membrane(inner, memb_mat))
		# Outer membrane (elbow space)
		var outer: Array = [Vector3(0, 0, 0), Vector3(side * 2.1, 0, 0.26),
			Vector3(side * 3.15, 0, 1.55), Vector3(side * 2.35, 0, 2.15),
			Vector3(side * 1.35, 0, 2.30), Vector3(side * 0.35, 0, 1.85),
			Vector3(side * -0.25, 0, 1.15)]
		el.add_child(_membrane(outer, memb_mat))

	# Legs: front pair slim, hind pair with thigh; tucked in flight
	for side in [-1.0, 1.0]:
		var fl := Node3D.new(); fl.position = Vector3(side * 0.55, -0.55, -1.05)
		_body.add_child(fl); _legs.append(fl)
		_add(fl, _limb(0.20, 0.12, 0.95, body_mat), Vector3(0, -0.42, 0.05), Vector3(14, 0, side * 6))
		_add(fl, _limb(0.11, 0.07, 0.85, body_mat), Vector3(0, -1.05, 0.28), Vector3(-32, 0, 0))
		for c in 3:
			_add(fl, _cone(0.045, 0.30, bone_mat),
				Vector3((c - 1) * 0.13, -1.38, 0.02), Vector3(115, (c - 1) * 18, 0))
		var hl := Node3D.new(); hl.position = Vector3(side * 0.62, -0.35, 1.05)
		_body.add_child(hl); _legs.append(hl)
		_add(hl, _sphere(0.46, body_mat), Vector3(side * 0.08, -0.30, 0.05),
			Vector3.ZERO, Vector3(0.72, 1.15, 1.25))
		_add(hl, _limb(0.15, 0.08, 0.95, body_mat), Vector3(0, -0.95, 0.30), Vector3(-28, 0, 0))
		for c in 3:
			_add(hl, _cone(0.05, 0.34, bone_mat),
				Vector3((c - 1) * 0.15, -1.30, 0.02), Vector3(115, (c - 1) * 18, 0))

	# Tail: 8 tapering segments, spade fin, spikes
	var parent: Node3D = _body
	var tail_pos := Vector3(0, 0.08, 1.55)
	for i in 8:
		var seg := Node3D.new()
		seg.position = tail_pos
		parent.add_child(seg)
		_tail.append(seg)
		var r := lerpf(0.42, 0.10, i / 7.0)
		_add(seg, _sphere(r, body_mat), Vector3(0, 0, 0.30), Vector3.ZERO, Vector3(0.9, 0.9, 1.5))
		if i < 6:
			_add(seg, _cone(0.09, lerpf(0.42, 0.18, i / 7.0), spike_mat),
				Vector3(0, r * 0.92, 0.30), Vector3(-26, 0, 0))
		parent = seg
		tail_pos = Vector3(0, 0, 0.58)
	_add(parent, _cone(0.30, 0.85, memb_mat), Vector3(0, 0, 0.75),
		Vector3(90, 0, 0), Vector3(1.5, 1, 0.22))  # spade fin

	# Moving ground shadow blob (top-level so it stays flat on the ground)
	_shadow = MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(9.0, 6.0)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.albedo_color = Color(0, 0, 0, 0.34)
	sm.albedo_texture = load("res://assets/arena_fog.png")
	plane.material = sm
	_shadow.mesh = plane
	_shadow.top_level = true
	_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_shadow)

	# Start on the far sweep arc, already in the visible band, heading
	# across the backdrop. phase_offset staggers extra dragons.
	_cycle_t = _rng.randf_range(34.0, 58.0) + phase_offset * 6.0
	_new_sweep(-1.05 + fmod(phase_offset, 1.6))
	var start := _from_polar(Vector3(_focus_azimuth - 1.05
		+ fmod(phase_offset, 1.6), flight_radius + arc_radius_offset,
		flight_height + arc_height_offset + 0.8))
	position = start
	_prev_pos = start
	_angle = atan2(start.x, start.z)
	_vel = Vector3(cos(_angle), 0, -sin(_angle)) * flight_speed * _sweep_dir

## One sweep across the far arc and back is generated as waypoints with
## varied radius/height/speed and a centrepiece action (dive, climb+dive,
## barrel roll, breath pass, high arc) -- no two sweeps alike, no single
## repeating loop. Offsets are azimuth relative to the far-side centre.
func _new_sweep(from_off: float) -> void:
	_sweep_dir = 1.0 if from_off <= 0.0 else -1.0
	var d := _sweep_dir
	var variant := _rng.randi_range(0, 4)
	var r0 := flight_radius + arc_radius_offset
	var h0 := flight_height + arc_height_offset
	var j := func(v: float, amt: float) -> float:
		return v + _rng.randf_range(-amt, amt)
	var pts: Array = []
	# approach end (closer, mid height) -> centrepiece -> far end -> turn
	pts.append({"az_off": d * -0.78, "radius": j.call(r0 - 1.2, 0.7),
		"height": j.call(h0 + 0.9, 0.5), "speed": 7.6, "act": ""})
	match variant:
		0: # low dive across the centre, breath at the bottom
			pts.append({"az_off": d * -0.38, "radius": r0 + 0.6,
				"height": h0 + 1.6, "speed": 8.4, "act": ""})
			pts.append({"az_off": 0.0, "radius": j.call(r0 + 1.3, 0.6),
				"height": maxf(h0 - 0.55, 3.1), "speed": 8.8, "act": "breath"})
			pts.append({"az_off": d * 0.42, "radius": r0 + 0.4,
				"height": h0 + 0.7, "speed": 8.8, "act": ""})
		1: # climb high over the centre, then stoop
			pts.append({"az_off": d * -0.40, "radius": r0 + 1.8,
				"height": h0 + 3.2, "speed": 7.4, "act": ""})
			pts.append({"az_off": d * 0.05, "radius": r0 + 1.2,
				"height": h0 + 4.1, "speed": 7.6, "act": "breath"})
			pts.append({"az_off": d * 0.48, "radius": r0 - 0.4,
				"height": maxf(h0 - 0.5, 3.15), "speed": 9.2, "act": ""})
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
				"height": maxf(h0 - 0.45, 3.15), "speed": 9.2, "act": "breath"})
			pts.append({"az_off": d * 0.46, "radius": r0 - 1.4,
				"height": h0 + 0.5, "speed": 8.4, "act": ""})
		_: # high wide arc (tour/menu framing), slow and majestic
			pts.append({"az_off": d * -0.40, "radius": r0 + 2.2,
				"height": h0 + 2.7, "speed": 7.0, "act": ""})
			pts.append({"az_off": 0.0, "radius": r0 + 2.6,
				"height": h0 + 3.4, "speed": 7.0, "act": "breath"})
			pts.append({"az_off": d * 0.45, "radius": r0 + 1.6,
				"height": h0 + 2.6, "speed": 7.4, "act": ""})
	pts.append({"az_off": d * 0.82, "radius": j.call(r0 - 0.8, 0.7),
		"height": j.call(h0 + 1.1, 0.5), "speed": 7.6, "act": ""})
	# wide banking turn at the arc end, swinging out and back
	pts.append({"az_off": d * 1.38, "radius": r0 + 1.6,
		"height": h0 + 2.4, "speed": 7.0, "act": ""})
	_waypoints = pts
	_wp_index = 0

# ------------------------------------------------------------------ motion
func _process(delta: float) -> void:
	delta = minf(delta, 0.05)
	_t += delta
	# Far-side focus follows the camera azimuth slowly, so orbiting the
	# camera never swings the dragon across the board; it re-centres its
	# sweep over a few seconds instead.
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
			_orient(delta)
			_fold = move_toward(_fold,
				0.85 if _state == "to_perch" else 0.0, delta * 0.55)
			if _state_t >= 1.0:
				if _state == "to_perch":
					_state = "perched"
					_perch_stay = _rng.randf_range(8.0, 15.0)
					landings += 1
					landed.emit()
				else:
					_state = "fly"
					_cycle_t = _rng.randf_range(45.0, 80.0)
		"perched":
			position = perch_position
			_vel = Vector3.ZERO
			_fold = move_toward(_fold, 1.0, delta * 1.2)
			# face out over the arena, head scanning (in _animate)
			var face := atan2(perch_position.x, perch_position.z) + PI
			rotation.y = lerpf(rotation.y,
				rotation.y + wrapf(face + sin(_t * 0.13 + phase_offset) * 0.45
					- rotation.y, -PI, PI), delta * 1.2)
			rotation.x = lerpf(rotation.x, -0.06, delta * 2.0)
			rotation.z = lerpf(rotation.z, 0.0, delta * 2.0)
			if auto_perch and not _manual_perch:
				_perch_stay -= delta
				if _perch_stay <= 0.0:
					_begin_takeoff()
	_angle = atan2(position.x, position.z)
	_animate(delta)
	# Shadow blob follows on the ground, fading/shrinking with height
	if is_inside_tree():
		var gp := global_position
		_shadow.global_position = Vector3(gp.x, -0.80, gp.z)  # plaza top
		_shadow.global_rotation = Vector3(0, rotation.y, 0)
		var s := clampf(1.25 - gp.y * 0.022, 0.55, 1.25) * scale.x
		_shadow.scale = Vector3(s, 1, s)
	# Breath timing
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
			# only breathe where the player can see it: far arc, near centre
			var rel := absf(wrapf(_angle - _focus_azimuth, -PI, PI))
			if rel < 0.75:
				breathe(_rng.randf_range(1.6, 2.6))
				_next_breath = _rng.randf_range(11.0, 19.0)
			else:
				_next_breath = 1.5

## Steering flight along the sweep waypoints: velocity turns toward the
## target with limited agility, banking from the actual turn rate, dive
## acceleration, a hard floor on horizontal radius so the board cylinder
## (r 11.3 half-diagonal + piece height) is never entered.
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
		speed_t += 2.5  # dive acceleration
	var desired := to_wp.normalized() * speed_t
	var steer := (desired - _vel) * 1.9
	# board-cylinder guard + outer bound (belt and braces; waypoints
	# already keep radius 16.2-21.1)
	var horiz := Vector2(position.x, position.z)
	var r := horiz.length()
	if r < 16.6 and r > 0.01:
		steer += Vector3(horiz.x, 0, horiz.y).normalized() * (16.6 - r) * 16.0
	elif r > 24.5:
		steer -= Vector3(horiz.x, 0, horiz.y).normalized() * (r - 24.5) * 3.0
	if position.y < 2.7:
		steer.y += (2.7 - position.y) * 8.0
	var prev_dir := _vel.normalized() if _vel.length() > 0.5 else Vector3.FORWARD
	_vel += steer * delta
	if _vel.length() > 16.0:
		_vel = _vel.normalized() * 16.0
	position += _vel * delta
	# hard floor: never inside r 15.6 (board half-diagonal 11.3 + margin),
	# whatever the steering overshoot at a banking turn
	var hr := Vector2(position.x, position.z).length()
	if hr < 15.6 and hr > 0.01:
		var push := Vector2(position.x, position.z) / hr * 15.6
		position.x = push.x
		position.z = push.y
	# banking from signed turn rate around Y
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
	# wings tuck for the roll (span shrinks, tips clear the plaza)
	_fold = move_toward(_fold, 0.55 if _roll_t >= 0.0 else 0.0, delta * 1.6)
	_orient(delta)

func _orient(delta: float) -> void:
	if _vel.length() < 0.3:
		return
	var fwd := _vel.normalized()
	var right := fwd.cross(Vector3.UP)
	if right.length() < 0.01:
		right = Vector3.RIGHT
	right = right.normalized()
	var true_up := right.cross(fwd).normalized()
	var basis := Basis(right, true_up, -fwd)
	var roll := _bank + sin(_t * 0.4 + phase_offset) * 0.05
	if _roll_t >= 0.0:
		roll += _roll_t * TAU * _sweep_dir
	basis = basis.rotated(fwd, roll)
	var q := Quaternion(basis)
	var cur := Quaternion(global_transform.basis.orthonormalized())
	global_transform.basis = Basis(cur.slerp(q,
		clampf(delta * 4.2, 0.0, 1.0))).scaled(scale)

func _animate(delta: float) -> void:
	var perched := _state == "perched"
	# Wing flap with glide envelope; folded when perched
	var envelope := 0.30 + 0.70 * pow(0.5 + 0.5 * sin(_t * 0.34 + phase_offset), 2.0)
	envelope *= 1.0 - _glide * 0.82          # dive: wings still, swept
	if not perched:
		# low swoop: shallower strokes so wingtips clear the plaza
		envelope *= clampf((position.y - 2.3) / 3.2, 0.38, 1.0)
	if _vel.y > 1.0:
		envelope = minf(envelope + 0.45, 1.15)  # climb: powerful strokes
	if perched:
		envelope = 0.0
	var flap := sin(_t * 4.6 + phase_offset) * 0.62 * envelope
	var flap_e := sin(_t * 4.6 - 0.65 + phase_offset) * 0.5 * envelope
	var flap_w := sin(_t * 4.6 - 1.15 + phase_offset) * 0.45 * envelope
	for side in [-1, 1]:
		var sh: Node3D = _shoulder[side]
		var el: Node3D = _elbow[side]
		var wr: Node3D = _wrist[side]
		var spread := lerpf(flap + 0.10 + _glide * 0.22, -0.95, _fold)
		sh.rotation.z = side * spread
		sh.rotation.y = side * lerpf(-0.06 + _glide * 0.38, 0.85, _fold)
		el.rotation.z = side * lerpf(flap_e - 0.08, 1.55, _fold)
		wr.rotation.z = side * lerpf(flap_w, 1.15, _fold)
	# Body bob + breathing; neck/head sway; jaw opens while breathing
	_body.position.y = sin(_t * 4.6 + phase_offset - 0.5) * 0.14 * envelope \
		+ (0.05 * sin(_t * 1.7) if perched else 0.0)
	_body.rotation.x = sin(_t * 4.6 + phase_offset - 0.9) * 0.045 * envelope
	var look := sin(_t * 0.42 + phase_offset) * (0.34 if perched else 0.13)
	_neck1.rotation.y = look * 0.6
	_neck1.rotation.x = lerpf(0.10, -0.28, _fold) + sin(_t * 0.8) * 0.04
	_neck2.rotation.y = look * 0.7
	_neck2.rotation.x = lerpf(0.06, -0.18, _fold)
	_head.rotation.y = look
	_head.rotation.x = lerpf(0.16, 0.02, _fold) + (0.10 if _breath_left > 0.0 else 0.0)
	_jaw.rotation.x = lerpf(_jaw.rotation.x, 0.42 if _breath_left > 0.0 else 0.03,
		clampf(delta * 6.0, 0.0, 1.0))
	# Tail wave, phase travelling down the chain
	for i in _tail.size():
		var seg := _tail[i]
		seg.rotation.y = sin(_t * 2.6 - i * 0.55 + phase_offset) * (0.10 + i * 0.022) \
			* (1.0 - _fold * 0.55)
		seg.rotation.x = sin(_t * 2.1 - i * 0.5 + phase_offset) * 0.05 + _fold * 0.05
	# Legs: tucked paddle in flight, planted when perched
	for i in _legs.size():
		var leg := _legs[i]
		leg.rotation.x = lerpf(sin(_t * 2.3 + i * 1.7) * 0.10 + 0.55, 0.02, _fold)
