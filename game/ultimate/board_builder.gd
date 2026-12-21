class_name BoardBuilder
extends RefCounted
## Ultimate Cinematic Upgrade — professional board + indicators (independent unit).
##
## COORDINATE CONTRACT (read before integrating):
## - Built directly in WORLD coordinates under a parent whose scale is 1.0.
##   Do NOT parent this under the legacy board_root (scale 2.0) or every
##   dimension doubles. main.gd should add it to a scale-1 Node3D.
## - Square size SQ = 2.0 m, playing field 16x16 m centred on origin.
## - Square centre matches main.gd sq_to_pos exactly:
##     x = (file - 3.5) * 2.0      file 0='a' .. 7='h'
##     z = (3.5 - rank) * 2.0      rank 0='1' (White home, z=+7, near the
##                                 default White camera) .. rank 7='8' (z=-7)
##     square top surface y = 0.12 (piece ground level, unchanged)
## - Colour rule: (file + rank) even = DARK, odd = LIGHT.
##   a1 (file0,rank0) is dark and h1 is light — correct chess orientation
##   ("white on right") from White's side (+z looking toward -z).
## - No dependency on main.gd nodes; all materials are built here.
##   Textures: res://assets/board_ivory.png / board_darkblue.png /
##   board_frame.png (procedural marble, subtle veins, uniform colour read;
##   no cyan grid lines). Missing texture falls back to flat colour.

const SQ := 2.0
const TOP_Y := 0.12
const FIELD_HALF := 8.0 # 16 m playing field
const IVORY := Color(0.918, 0.871, 0.769)
const DARK_BLUE := Color(0.106, 0.169, 0.310)
const GOLD := Color(0.83, 0.62, 0.25)

const INDICATOR_COLORS := {
	"selected": Color(1.00, 0.72, 0.00),   # amber frame
	"legal": Color(0.02, 0.72, 0.20),      # emerald disc
	"capture": Color(1.00, 0.06, 0.06),    # crimson ring
	"last_move": Color(0.48, 0.36, 1.00),  # violet plate
	"check": Color(0.85, 0.10, 0.08),      # deep crimson disc + ring
}

static func square_center(file: int, rank: int) -> Vector3:
	return Vector3((float(file) - 3.5) * SQ, TOP_Y, (3.5 - float(rank)) * SQ)

static func is_light(file: int, rank: int) -> bool:
	return (file + rank) % 2 == 1

# ---------------------------------------------------------------- materials
static func _mat(albedo: Color, roughness: float, metallic: float = 0.0,
		tex_path: String = "", uv_flip: Vector2 = Vector2.ONE) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = albedo
	m.roughness = roughness
	m.metallic = metallic
	if tex_path != "" and ResourceLoader.exists(tex_path):
		m.albedo_texture = load(tex_path)
		m.albedo_color = Color.WHITE
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		m.uv1_scale = Vector3(uv_flip.x, uv_flip.y, 1.0)
	return m

static func _emissive(color: Color, energy: float, alpha: float = 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	var c := color
	c.a = alpha
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	m.roughness = 0.35
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m

# ---------------------------------------------------------------- primitives
static func _box(parent: Node3D, pos: Vector3, size: Vector3,
		mat: Material, node_name: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	mi.mesh = mesh
	mi.position = pos
	mi.name = node_name
	parent.add_child(mi)
	return mi

static func _cylinder(parent: Node3D, pos: Vector3, radius: float, height: float,
		mat: Material, node_name: String, sides: int = 40) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = sides
	mesh.material = mat
	mi.mesh = mesh
	mi.position = pos
	mi.name = node_name
	parent.add_child(mi)
	return mi

static func _sphere(parent: Node3D, pos: Vector3, radius: float,
		mat: Material, node_name: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 32
	mesh.rings = 16
	mesh.material = mat
	mi.mesh = mesh
	mi.position = pos
	mi.name = node_name
	parent.add_child(mi)
	return mi

## Flat square ring between inner_half and outer_half, top at y_top.
static func _ring(parent: Node3D, inner_half: float, outer_half: float,
		y_top: float, height: float, mat: Material, node_name: String) -> Node3D:
	var holder := Node3D.new()
	holder.name = node_name
	parent.add_child(holder)
	var w := outer_half - inner_half
	var mid := (inner_half + outer_half) * 0.5
	var cy := y_top - height * 0.5
	var long_len := outer_half * 2.0
	var short_len := inner_half * 2.0
	_box(holder, Vector3(0, cy, -mid), Vector3(long_len, height, w), mat, "North")
	_box(holder, Vector3(0, cy, mid), Vector3(long_len, height, w), mat, "South")
	_box(holder, Vector3(-mid, cy, 0), Vector3(w, height, short_len), mat, "West")
	_box(holder, Vector3(mid, cy, 0), Vector3(w, height, short_len), mat, "East")
	return holder

# ---------------------------------------------------------------- board
## Builds the full board under `parent` (scale must be 1.0).
## `accent` tints the emissive gems on the frame (arena accent colour).
## Returns {root, squares: Array[MeshInstance3D] indexed sq=rank*8+file,
##          frame: Node3D, labels: Array[Label3D]}.
static func build_board(parent: Node3D, accent: Color) -> Dictionary:
	var root := Node3D.new()
	root.name = "UltimateBoard"
	parent.add_child(root)

	# 4 UV-flip variants per colour break vein repetition between squares.
	var flips := [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]
	var light_mats: Array = []
	var dark_mats: Array = []
	for f in flips:
		light_mats.append(_mat(IVORY, 0.45, 0.0, "res://assets/board_ivory.png", f))
		dark_mats.append(_mat(DARK_BLUE, 0.40, 0.0, "res://assets/board_darkblue.png", f))
	var gold_mat := _mat(GOLD, 0.30, 1.0)
	var gold_dark := _mat(Color(0.62, 0.45, 0.18), 0.42, 1.0)
	var frame_mat := _mat(Color(0.07, 0.086, 0.14), 0.38, 0.05, "res://assets/board_frame.png")
	var plinth_mat := _mat(Color(0.05, 0.06, 0.10), 0.5, 0.05, "res://assets/board_frame.png")
	var gem_mat := _emissive(accent, 1.6)

	# --- 64 squares: exactly 2x2 m, top surface at y=0.12 ---
	var squares: Array = []
	squares.resize(64)
	var sq_holder := Node3D.new()
	sq_holder.name = "Squares"
	root.add_child(sq_holder)
	for rank in 8:
		for file in 8:
			var light := is_light(file, rank)
			var variant := (file * 3 + rank * 5) % 4
			var c := square_center(file, rank)
			var mi := _box(sq_holder, Vector3(c.x, TOP_Y - 0.12, c.z),
				Vector3(SQ, 0.24, SQ),
				light_mats[variant] if light else dark_mats[variant],
				"Square_" + "abcdefgh"[file] + str(rank + 1))
			mi.set_meta("file", file)
			mi.set_meta("rank", rank)
			mi.set_meta("is_light", light)
			squares[rank * 8 + file] = mi

	# --- royal frame: stepped marble + gold rings around the field ---
	var frame := Node3D.new()
	frame.name = "Frame"
	root.add_child(frame)
	_ring(frame, 8.00, 8.16, 0.15, 0.30, gold_mat, "InnerGoldInlay")
	_ring(frame, 8.16, 9.28, 0.22, 0.44, frame_mat, "MarbleBand")
	_ring(frame, 9.28, 9.46, 0.30, 0.60, gold_mat, "OuterGoldTrim")
	_ring(frame, 9.46, 9.86, 0.10, 0.70, frame_mat, "OuterMarbleStep")

	# gold diamond inlays at the four inner corners of the marble band
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var d := _box(frame, Vector3(sx * 8.72, 0.235, sz * 8.72),
				Vector3(0.34, 0.03, 0.34), gold_mat, "CornerDiamond")
			d.rotation.y = PI / 4.0
			var gem := _sphere(frame, Vector3(sx * 8.72, 0.30, sz * 8.72), 0.085,
				gem_mat, "CornerGem")
			gem.scale.y = 0.65

	# small gold studs along the marble band, between coordinate labels
	for side in 4:
		for i in 7:
			var t := -6.0 + float(i) * 2.0
			var p := Vector3.ZERO
			match side:
				0: p = Vector3(t, 0.235, 8.72)
				1: p = Vector3(t, 0.235, -8.72)
				2: p = Vector3(-8.72, 0.235, t)
				3: p = Vector3(8.72, 0.235, t)
			_cylinder(frame, p, 0.065, 0.03, gold_dark, "BandStud", 20)

	# corner pillars with gold finials (outside the coordinate band)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var cx: float = sx * 9.66
			var cz: float = sz * 9.66
			_cylinder(frame, Vector3(cx, 0.28, cz), 0.34, 0.56, frame_mat, "CornerPillar")
			_cylinder(frame, Vector3(cx, 0.58, cz), 0.40, 0.09, gold_mat, "PillarCollar")
			_sphere(frame, Vector3(cx, 0.88, cz), 0.27, gold_mat, "PillarFinial")
			_sphere(frame, Vector3(cx, 1.16, cz), 0.10, gem_mat, "PillarGem")

	# --- plinth: thick royal platform under everything ---
	_box(root, Vector3(0, -0.55, 0), Vector3(19.72, 0.86, 19.72), plinth_mat, "Plinth")
	_ring(root, 9.86, 9.94, -0.30, 0.10, gold_dark, "PlinthGoldLine")
	_box(root, Vector3(0, -1.06, 0), Vector3(20.5, 0.18, 20.5), frame_mat, "PlinthFoot")
	_ring(root, 10.25, 10.33, -0.97, 0.08, gold_mat, "FootGoldLine")

	# --- coordinates a-h / 1-8 on the marble band, oriented per player ---
	var labels: Array = []
	var label_mat_color := Color(0.95, 0.82, 0.52)
	for file in 8:
		var x := (float(file) - 3.5) * SQ
		labels.append(_coord_label(frame, "abcdefgh"[file], Vector3(x, 0.225, 8.72), 0.0, label_mat_color))
		labels.append(_coord_label(frame, "abcdefgh"[file], Vector3(x, 0.225, -8.72), PI, label_mat_color))
	for rank in 8:
		var z := (3.5 - float(rank)) * SQ
		labels.append(_coord_label(frame, str(rank + 1), Vector3(-8.72, 0.225, z), 0.0, label_mat_color))
		labels.append(_coord_label(frame, str(rank + 1), Vector3(8.72, 0.225, z), PI, label_mat_color))

	return {"root": root, "squares": squares, "frame": frame, "labels": labels}

static func _coord_label(parent: Node3D, text: String, pos: Vector3,
		yaw: float, color: Color) -> Label3D:
	var holder := Node3D.new()
	holder.name = "Coord_" + text
	holder.position = pos
	holder.rotation.y = yaw
	parent.add_child(holder)
	var lab := Label3D.new()
	lab.text = text
	lab.font_size = 128
	lab.pixel_size = 0.0038
	lab.modulate = color
	lab.outline_size = 10
	lab.outline_modulate = Color(0.05, 0.04, 0.02, 0.9)
	lab.rotation_degrees.x = -90.0 # lie flat on the frame band
	holder.add_child(lab)
	return lab

# ---------------------------------------------------------------- indicators
## One indicator mesh, origin at square centre, geometry just above y=0 so
## the caller places it exactly at sq_to_pos(sq) (y=0.12). Kinds:
## selected (amber raised frame), legal (emerald disc), capture (crimson
## ring), last_move (violet translucent plate), check (deep crimson disc+ring).
## Material is unique per instance; animate with set_pulse().
static func make_indicator(kind: String) -> MeshInstance3D:
	var color: Color = INDICATOR_COLORS.get(kind, Color.WHITE)
	var mi := MeshInstance3D.new()
	mi.name = "Indicator_" + kind
	mi.set_meta("kind", kind)
	mi.set_meta("color", color)
	match kind:
		"selected":
			mi.mesh = _frame_mesh(0.93, 0.14, 0.07)
			mi.material_override = _emissive(color, 0.9)
			mi.position.y = 0.035
		"legal":
			var disc := CylinderMesh.new()
			disc.top_radius = 0.34
			disc.bottom_radius = 0.38
			disc.height = 0.06
			disc.radial_segments = 36
			mi.mesh = disc
			mi.material_override = _emissive(color, 0.6)
			mi.position.y = 0.03
		"capture":
			var ring := TorusMesh.new()
			ring.inner_radius = 0.74
			ring.outer_radius = 0.92
			ring.rings = 48
			ring.ring_segments = 12
			mi.mesh = ring
			mi.material_override = _emissive(color, 1.5)
			mi.position.y = 0.05
		"last_move":
			var plate := BoxMesh.new()
			plate.size = Vector3(1.86, 0.025, 1.86)
			mi.mesh = plate
			mi.material_override = _emissive(color, 0.8, 0.34)
			mi.position.y = 0.016
		"check":
			mi.mesh = _check_mesh()
			mi.material_override = _emissive(color, 1.05, 0.72)
			mi.position.y = 0.03
		_:
			var disc2 := CylinderMesh.new()
			disc2.top_radius = 0.3
			disc2.bottom_radius = 0.3
			disc2.height = 0.05
			mi.mesh = disc2
			mi.material_override = _emissive(color, 1.0)
			mi.position.y = 0.025
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

## Optional pulse: phase 0..1 (e.g. fmod(Time.get_ticks_msec()/700.0, 1.0)).
static func set_pulse(indicator: MeshInstance3D, phase: float) -> void:
	var s := 0.5 + 0.5 * sin(phase * TAU)
	var mat := indicator.material_override as StandardMaterial3D
	if mat:
		mat.emission_energy_multiplier = 0.9 + 1.1 * s
	var base: float = indicator.get_meta("pulse_base_scale", 1.0)
	var k := base * (1.0 + 0.045 * s)
	indicator.scale = Vector3(k, indicator.scale.y, k)

static func _frame_mesh(half: float, bar: float, height: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var len_ := half * 2.0
	var off := half - bar * 0.5
	_append_box(st, Vector3(0, 0, -off), Vector3(len_, height, bar))
	_append_box(st, Vector3(0, 0, off), Vector3(len_, height, bar))
	_append_box(st, Vector3(-off, 0, 0), Vector3(bar, height, len_ - bar * 2.0))
	_append_box(st, Vector3(off, 0, 0), Vector3(bar, height, len_ - bar * 2.0))
	# corner posts slightly taller: reads as a raised bracket, not a drawn line
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_append_box(st, Vector3(sx * off, 0.035, sz * off),
				Vector3(bar * 1.5, height + 0.07, bar * 1.5))
	return st.commit()

static func _check_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var disc := CylinderMesh.new()
	disc.top_radius = 0.62
	disc.bottom_radius = 0.66
	disc.height = 0.05
	disc.radial_segments = 40
	st.append_from(disc, 0, Transform3D.IDENTITY)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.78
	ring.outer_radius = 0.94
	ring.rings = 48
	ring.ring_segments = 10
	var xf := Transform3D(Basis.IDENTITY, Vector3(0, 0.02, 0)) # TorusMesh is already flat (XZ)
	st.append_from(ring, 0, xf)
	return st.commit()

static func _append_box(st: SurfaceTool, pos: Vector3, size: Vector3) -> void:
	var b := BoxMesh.new()
	b.size = size
	st.append_from(b, 0, Transform3D(Basis.IDENTITY, pos))
