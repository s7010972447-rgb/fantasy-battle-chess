extends RefCounted
## Five new living arenas for Fantasy Battle Chess (Ultimate upgrade).
##
## Interface (world coordinates, board is 16x16 m centred at origin, y=0 top):
##   var info = preload("res://ultimate/arenas.gd").build_arena("dragon", parent)
##   # keys: dragon | frozen | infernal | forest | sky
##   # info: {root, life, dragon, dragons, key,
##   #        sky_top, sky_horizon, fog, sun, sun_energy, accent, ambient}
## main.gd merges the returned colours into its Environment/DirectionalLight.
## Everything lives under info.root; queue_free() on root removes the arena
## (all motion is _process-driven, no Tweens, so nothing is orphaned).
## Backdrop walls at r=39 m, mid silhouette layer at r=32.5 m (parallax),
## architecture at r=20-28 m (walls/gate/statues), plaza r<=20 m. The
## dragon sweeps the far arc at r 16.2-21.1 m in the visible band behind
## the board (see dragon.gd header) and perches on a landmark. Cosmetic
## only. build_legacy() gives the 3 legacy arenas the same treatment.

const Dragon := preload("res://ultimate/dragon.gd")

const PALETTES := {
	"dragon": {"sky_top": Color(0.08, 0.10, 0.24), "sky_horizon": Color(0.85, 0.48, 0.29),
		"fog": Color(0.45, 0.30, 0.38), "sun": Color(1.0, 0.72, 0.45), "sun_energy": 1.15,
		"accent": Color(0.95, 0.62, 0.20), "ambient": Color(0.36, 0.32, 0.48)},
	"frozen": {"sky_top": Color(0.05, 0.14, 0.25), "sky_horizon": Color(0.52, 0.70, 0.84),
		"fog": Color(0.36, 0.54, 0.70), "sun": Color(0.85, 0.93, 1.0), "sun_energy": 0.95,
		"accent": Color(0.45, 0.90, 1.0), "ambient": Color(0.45, 0.58, 0.72)},
	"infernal": {"sky_top": Color(0.07, 0.02, 0.04), "sky_horizon": Color(0.72, 0.29, 0.12),
		"fog": Color(0.36, 0.14, 0.12), "sun": Color(1.0, 0.50, 0.24), "sun_energy": 1.0,
		"accent": Color(1.0, 0.48, 0.12), "ambient": Color(0.34, 0.18, 0.16)},
	"forest": {"sky_top": Color(0.05, 0.18, 0.16), "sky_horizon": Color(0.66, 0.78, 0.54),
		"fog": Color(0.42, 0.62, 0.48), "sun": Color(1.0, 0.92, 0.66), "sun_energy": 1.1,
		"accent": Color(0.54, 1.0, 0.72), "ambient": Color(0.34, 0.52, 0.40)},
	"sky": {"sky_top": Color(0.13, 0.32, 0.62), "sky_horizon": Color(0.60, 0.72, 0.88),
		"fog": Color(0.44, 0.60, 0.80), "sun": Color(1.0, 0.95, 0.82), "sun_energy": 1.05,
		"accent": Color(0.95, 0.78, 0.35), "ambient": Color(0.58, 0.68, 0.84)},
}

## Drives every animated arena element from one _process (no Tweens).
class ArenaLife:
	extends Node3D
	var banners: Array = []      # {node, phase}
	var bobbers: Array = []      # {node, base_y, amp, speed, phase}
	var pulsers: Array = []      # {mat, base, amp, speed, phase}
	var flickers: Array = []     # {light, base, phase}
	var drifters: Array = []     # {node, speed, range}
	var fliers: Array = []       # {node, wl, wr, center, radius, height, speed, phase, flap}
	var scroll_mats: Array = []  # materials whose uv1_offset.y scrolls (waterfalls)
	var scroll_x_mats: Array = [] # materials whose uv1_offset.x scrolls (lava)
	var swayers: Array = []      # {node, phase, amp} tree canopies / lanterns
	var _t := 0.0

	func _process(delta: float) -> void:
		_t += delta
		for b in banners:
			b.node.rotation.x = sin(_t * 2.1 + b.phase) * 0.16
			b.node.rotation.z = sin(_t * 1.6 + b.phase * 1.7) * 0.10
		for b in bobbers:
			b.node.position.y = b.base_y + sin(_t * b.speed + b.phase) * b.amp
			b.node.rotation.z = sin(_t * b.speed * 0.7 + b.phase) * 0.012
		for p in pulsers:
			p.mat.emission_energy_multiplier = p.base + sin(_t * p.speed + p.phase) * p.amp
		for f in flickers:
			f.light.light_energy = f.base * (0.82 + 0.18 * sin(_t * 11.0 + f.phase)
				+ 0.10 * sin(_t * 23.7 + f.phase * 2.0))
		for d in drifters:
			d.node.position.x += d.speed * delta
			if d.node.position.x > d.range:
				d.node.position.x = -d.range
		for m in scroll_mats:
			m.uv1_offset.y -= delta * 0.55
		for m in scroll_x_mats:
			m.uv1_offset.x -= delta * 0.045
		for s in swayers:
			s.node.rotation.z = sin(_t * 0.9 + s.phase) * s.amp
			s.node.rotation.x = cos(_t * 0.73 + s.phase * 1.3) * s.amp * 0.7
		for f in fliers:
			var a: float = _t * f.speed + f.phase
			var pos: Vector3 = f.center + Vector3(sin(a) * f.radius,
				f.height + sin(_t * 0.9 + f.phase) * 0.8, cos(a) * f.radius)
			var ahead: Vector3 = f.center + Vector3(sin(a + 0.05) * f.radius, pos.y,
				cos(a + 0.05) * f.radius)
			f.node.position = pos
			if pos.distance_to(ahead) > 0.001:
				f.node.look_at(ahead, Vector3.UP)
			var flap := sin(_t * f.flap + f.phase) * 0.85
			f.wl.rotation.z = flap
			f.wr.rotation.z = -flap

# ---------------------------------------------------------------- helpers
static func _mat(color: Color, rough: float = 0.8, emission: float = 0.0,
		tex: Texture2D = null, alpha: float = 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(color.r, color.g, color.b, alpha)
	m.roughness = rough
	if tex:
		m.albedo_texture = tex
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emission
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

# ------------------------------------------------ procedural textures
## Richer arena materials (Master update): generated 160x160 textures --
## ashlar stone, basalt, ice with cracks, lava rock with glowing seams,
## wood planks, marble veins. Cached; mirrored repeat hides seams.
static var _tex_cache := {}

static func _proc_tex(kind: String) -> Texture2D:
	if _tex_cache.has(kind):
		return _tex_cache[kind]
	var size := 160
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	var noise := FastNoiseLite.new()
	noise.seed = hash(kind) & 0xffff
	noise.frequency = 0.045
	noise.fractal_octaves = 4
	var noise2 := FastNoiseLite.new()
	noise2.seed = (hash(kind) >> 8) & 0xffff
	noise2.frequency = 0.012
	for y in size:
		for x in size:
			var n := noise.get_noise_2d(x, y) * 0.5 + 0.5
			var n2 := noise2.get_noise_2d(x, y) * 0.5 + 0.5
			var c := Color.WHITE
			match kind:
				"stone", "basalt":
					var row := y / 20
					var bx := (x + (row % 2) * 20) % 40
					var joint := bx < 2 or y % 20 < 2
					var block_tint := 0.86 + 0.22 * fmod(float(row * 7
						+ (x + (row % 2) * 20) / 40 * 13), 5.0) / 5.0
					var v := (0.55 + n * 0.55) * block_tint
					if joint:
						v *= 0.42
					c = Color(v, v, v * 1.04) if kind == "stone" \
						else Color(v * 0.62, v * 0.55, v * 0.66)
				"ice":
					var crack := absf(noise.get_noise_2d(x * 0.6, y * 0.6))
					var v := 0.78 + n * 0.30
					c = Color(v * 0.88, v * 0.96, v * 1.05)
					if crack < 0.035:
						c = Color(0.55, 0.78, 0.98)
					elif crack < 0.07:
						c = Color(1.05, 1.08, 1.10)
				"lava_rock":
					var seam := absf(noise2.get_noise_2d(x * 1.4, y * 1.4))
					var v := 0.10 + n * 0.20
					c = Color(v * 1.15, v * 0.8, v * 0.75)
					if seam < 0.045:
						c = Color(1.0, 0.42, 0.08)
					elif seam < 0.10:
						c = Color(0.55, 0.16, 0.05)
				"wood":
					var plank := y / 32
					var grain := 0.5 + 0.5 * sin(x * 0.55 + n * 9.0
						+ plank * 2.7)
					var v := 0.42 + grain * 0.30 + n * 0.18
					if y % 32 < 2:
						v *= 0.45
					c = Color(v * 1.12, v * 0.82, v * 0.55)
				"marble":
					var vein := absf(sin((x + y * 0.35) * 0.055 + n2 * 7.0))
					var v := 0.82 + n * 0.16
					c = Color(v, v, v * 1.03)
					if vein < 0.06:
						c = Color(0.42, 0.46, 0.58)
					elif vein < 0.13:
						c = Color(0.68, 0.72, 0.84)
				_:  # "tiles": plaza slabs
					var joint := x % 32 < 2 or y % 32 < 2
					var v := 0.62 + n * 0.34 + n2 * 0.12
					if joint:
						v *= 0.5
					c = Color(v, v * 0.99, v * 1.03)
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_tex_cache[kind] = tex
	return tex

static func _tmat(color: Color, kind: String, uv: float = 2.0,
		rough: float = 0.85, emission: float = 0.0) -> StandardMaterial3D:
	var m := _mat(color.darkened(0.20), rough, emission, _proc_tex(kind))
	m.uv1_scale = Vector3(uv, uv, uv)
	m.texture_repeat = 2  # TextureRepeat.MIRROR (enum name varies by build)
	if kind == "lava_rock" and emission > 0.0:
		m.emission_texture = _proc_tex(kind)
		m.emission = Color(1.0, 0.45, 0.10)
	return m

static func _mesh(parent: Node3D, mesh: Mesh, pos: Vector3,
		rot_deg: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.scale = scl
	parent.add_child(mi)
	return mi

static func _box(parent: Node3D, pos: Vector3, size: Vector3, mat: Material,
		rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var b := BoxMesh.new(); b.size = size; b.material = mat
	return _mesh(parent, b, pos, rot_deg)

static func _cyl(parent: Node3D, pos: Vector3, r_top: float, r_bot: float,
		h: float, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = r_top; c.bottom_radius = r_bot; c.height = h
	c.radial_segments = 14; c.material = mat
	return _mesh(parent, c, pos, rot_deg)

static func _sphere(parent: Node3D, pos: Vector3, r: float, mat: Material,
		scl: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var s := SphereMesh.new()
	s.radius = r; s.height = r * 2.0; s.radial_segments = 16; s.rings = 10
	s.material = mat
	return _mesh(parent, s, pos, Vector3.ZERO, scl)

static func _particles(parent: Node3D, pos: Vector3, amount: int, lifetime: float,
		dir: Vector3, vel: Vector2, gravity: Vector3, color: Color, size: float,
		extents: Vector3, spread: float = 25.0) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = lifetime
	p.position = pos
	var pm := ParticleProcessMaterial.new()
	pm.direction = dir
	pm.spread = spread
	pm.initial_velocity_min = vel.x
	pm.initial_velocity_max = vel.y
	pm.gravity = gravity
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = extents
	pm.scale_min = 0.6; pm.scale_max = 1.4
	pm.color = color
	p.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	var qm := StandardMaterial3D.new()
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	qm.vertex_color_use_as_albedo = true
	qm.albedo_texture = load("res://assets/epic/soft_dot.png")
	quad.material = qm
	p.draw_pass_1 = quad
	parent.add_child(p)
	return p

static func _banner(life: ArenaLife, parent: Node3D, pos: Vector3, yaw: float,
		color: Color, phase: float) -> void:
	var pivot := Node3D.new()
	pivot.position = pos
	pivot.rotation.y = yaw
	parent.add_child(pivot)
	var plane := PlaneMesh.new()
	plane.size = Vector2(1.15, 2.0)
	plane.orientation = PlaneMesh.FACE_Z
	var m := _mat(color, 0.85, 0.35, null, 0.96)
	plane.material = m
	_mesh(pivot, plane, Vector3(0, -1.0, 0))
	var gold := _mat(Color(0.95, 0.78, 0.35), 0.4, 0.8)
	_box(pivot, Vector3(0, -0.06, 0.02), Vector3(1.25, 0.09, 0.05), gold)
	_sphere(pivot, Vector3(0, -0.85, 0.04), 0.30, gold, Vector3(1, 1.25, 0.25))
	life.banners.append({"node": pivot, "phase": phase})

static func _tower(life: ArenaLife, parent: Node3D, pos: Vector3, h: float,
		r: float, body: Color, roof: Color, banner_color: Color, phase: float) -> void:
	var body_mat := _tmat(body.lightened(0.30), "stone", 3.0, 0.88)
	_cyl(parent, pos + Vector3(0, h / 2, 0), r * 0.88, r, h, body_mat)
	_cyl(parent, pos + Vector3(0, 0.55, 0), r * 1.16, r * 1.30, 1.1, body_mat)  # plinth
	for i in 4:  # buttresses
		var ba := phase + i * PI / 2.0 + 0.4
		_box(parent, pos + Vector3(sin(ba) * r * 1.02, h * 0.26, cos(ba) * r * 1.02),
			Vector3(0.55, h * 0.52, 0.8), body_mat, Vector3(0, rad_to_deg(ba), 0))
	var door_a := atan2(-pos.x, -pos.z)
	_box(parent, pos + Vector3(sin(door_a) * r * 0.99, 1.15, cos(door_a) * r * 0.99),
		Vector3(1.0, 2.3, 0.22), _tmat(Color(0.30, 0.22, 0.16), "wood", 1.0, 0.9),
		Vector3(0, rad_to_deg(door_a), 0))
	_cyl(parent, pos + Vector3(0, h + 0.25, 0), r * 1.12, r * 1.12, 0.5, body_mat)  # parapet
	for i in 8:  # battlements
		var a := i * TAU / 8.0
		_box(parent, pos + Vector3(sin(a) * r * 1.05, h + 0.75, cos(a) * r * 1.05),
			Vector3(0.42, 0.55, 0.42), body_mat, Vector3(0, rad_to_deg(a), 0))
	_cyl(parent, pos + Vector3(0, h + 0.5 + r * 0.85, 0), 0.0, r * 1.25, r * 1.7,
		_tmat(roof.lightened(0.12), "wood", 4.0, 0.75))  # shingled conical roof
	_cyl(parent, pos + Vector3(0, h + 0.5 + r * 1.7 + 0.5, 0), 0.03, 0.03, 1.1,
		_mat(Color(0.95, 0.78, 0.35), 0.4, 0.6))
	var win := _mat(Color(1.0, 0.82, 0.45), 0.3, 2.2)
	for i in 3:
		var a := phase + i * 2.1
		_box(parent, pos + Vector3(sin(a) * r * 0.94, h * (0.45 + i * 0.18), cos(a) * r * 0.94),
			Vector3(0.34, 0.55, 0.10), win, Vector3(0, rad_to_deg(a), 0))
	var to_center := atan2(-pos.x, -pos.z)
	_banner(life, parent, pos + Vector3(sin(to_center) * r * 1.02, h - 0.4,
		cos(to_center) * r * 1.02), to_center, banner_color, phase)

static func _pine(parent: Node3D, pos: Vector3, h: float, leaf: Color) -> void:
	_cyl(parent, pos + Vector3(0, h * 0.14, 0), 0.14, 0.22, h * 0.28,
		_mat(Color(0.25, 0.17, 0.11), 0.95))
	var leaf_mat := _mat(leaf, 0.9)
	for i in 3:
		var r := h * 0.30 * (1.0 - i * 0.24)
		_cyl(parent, pos + Vector3(0, h * (0.42 + i * 0.22), 0), 0.0, r, h * 0.42, leaf_mat)

static func _crystal(life: ArenaLife, parent: Node3D, pos: Vector3, h: float,
		color: Color, phase: float) -> void:
	var m := _mat(color, 0.25, 1.6, null, 0.92)
	var shard := _cyl(parent, pos + Vector3(0, h / 2, 0), 0.0, h * 0.16, h, m)
	shard.rotation_degrees = Vector3(sin(phase) * 9.0, phase * 40.0, cos(phase) * 9.0)
	_cyl(parent, pos + Vector3(h * 0.18, h * 0.28, h * 0.10), 0.0, h * 0.10, h * 0.56, m,
		Vector3(14, 0, -18))
	life.pulsers.append({"mat": m, "base": 1.6, "amp": 0.7, "speed": 1.7, "phase": phase})

static func _fog_planes(life: ArenaLife, parent: Node3D, color: Color,
		count: int, height: float, alpha: float) -> void:
	var tex: Texture2D = load("res://assets/epic/soft_dot.png")
	for i in count:
		var a := i * TAU / count + 0.4
		var pivot := Node3D.new()
		pivot.position = Vector3(sin(a) * 24.0, height + (i % 3) * 0.9, cos(a) * 24.0)
		pivot.rotation.y = a + PI / 2.0
		parent.add_child(pivot)
		var plane := PlaneMesh.new()
		plane.size = Vector2(20.0, 4.2)
		plane.orientation = PlaneMesh.FACE_Z
		var m := _mat(color, 1.0, 0.0, tex, alpha)
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		plane.material = m
		_mesh(pivot, plane, Vector3.ZERO)
		life.drifters.append({"node": pivot, "speed": 0.35 + (i % 3) * 0.16, "range": 26.0})

static func _flier(life: ArenaLife, parent: Node3D, center: Vector3, radius: float,
		height: float, speed: float, phase: float, color: Color, size: float,
		flap: float) -> void:
	var node := Node3D.new()
	parent.add_child(node)
	var m := _mat(color, 0.8, 0.4, null, 0.95)
	_sphere(node, Vector3.ZERO, size * 0.32, m, Vector3(0.8, 0.7, 1.5))
	var wings := []
	for side in [-1.0, 1.0]:
		var pivot := Node3D.new()
		node.add_child(pivot)
		var plane := PlaneMesh.new()
		plane.size = Vector2(size, size * 0.55)
		plane.orientation = PlaneMesh.FACE_Y
		plane.material = m
		_mesh(pivot, plane, Vector3(side * size * 0.52, 0, 0))
		wings.append(pivot)
	life.fliers.append({"node": node, "wl": wings[0], "wr": wings[1], "center": center,
		"radius": radius, "height": height, "speed": speed, "phase": phase, "flap": flap})

# ---------------------------------------------------------------- main entry
static func build_arena(arena_key: String, parent: Node3D) -> Dictionary:
	if not PALETTES.has(arena_key):
		arena_key = "dragon"
	var pal: Dictionary = PALETTES[arena_key]
	var root := Node3D.new()
	root.name = "Arena_" + arena_key
	parent.add_child(root)
	var life := ArenaLife.new()
	life.name = "ArenaLife"
	root.add_child(life)

	# Layered backdrop: far panorama wall + mid silhouette layer (parallax)
	var back_tex: Texture2D = load("res://assets/arena_" + arena_key + ".webp")
	var mid_tex: Texture2D = load("res://assets/arena_" + arena_key + "_mid.png")
	for i in 4:
		var ang := i * PI / 2.0
		var spr := Sprite3D.new()
		spr.texture = back_tex
		spr.pixel_size = 78.0 / 2288.0
		spr.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
		spr.shaded = false
		spr.flip_h = i % 2 == 1  # mirrored neighbours share an edge: seamless corners
		spr.position = Vector3(sin(ang) * 39.0, 13.5, -cos(ang) * 39.0)
		spr.rotation.y = ang
		root.add_child(spr)
		var mid := Sprite3D.new()
		mid.texture = mid_tex
		mid.pixel_size = 65.0 / 2288.0
		mid.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
		mid.shaded = false
		mid.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
		mid.alpha_scissor_threshold = 0.35
		mid.flip_h = i % 2 == 1
		mid.position = Vector3(sin(ang) * 32.5, 8.5, -cos(ang) * 32.5)
		mid.rotation.y = ang
		root.add_child(mid)

	# Ground plaza disc (radial texture) + glowing accent ring around the board
	var ground_tex: Texture2D = load("res://assets/arena_" + arena_key + "_ground.png")
	var ground := PlaneMesh.new()
	ground.size = Vector2(82, 82)
	var gm := _mat({"frozen": Color(0.60, 0.72, 0.88), "sky": Color(0.50, 0.62, 0.84)}.get(arena_key, Color.WHITE), 0.85, 0.0, ground_tex)
	ground.material = gm
	_mesh(root, ground, Vector3(0, -0.24, 0))
	var ring := TorusMesh.new()
	ring.inner_radius = 10.7
	ring.outer_radius = 11.05
	ring.rings = 64; ring.ring_segments = 6
	ring.material = _mat(pal.accent, 0.35, 1.5)
	_mesh(root, ring, Vector3(0, 0.02, 0))
	for i in 8:  # rune pillars just outside the board corners/edges
		var a := i * PI / 4.0 + PI / 8.0
		var p := Vector3(sin(a) * 12.3, 0, cos(a) * 12.3)
		_box(root, p + Vector3(0, 0.55, 0), Vector3(0.42, 1.1, 0.42),
			_mat(Color(0.22, 0.22, 0.28), 0.8), Vector3(0, rad_to_deg(a), 0))
		var orb_mat := _mat(pal.accent, 0.3, 2.0)
		_sphere(root, p + Vector3(0, 1.32, 0), 0.21, orb_mat)
		life.pulsers.append({"mat": orb_mat, "base": 2.0, "amp": 0.8,
			"speed": 2.2, "phase": a * 2.0})

	var dragons: Array = []
	match arena_key:
		"dragon": _build_dragon(life, root, pal)
		"frozen": _build_frozen(life, root, pal)
		"infernal": _build_infernal(life, root, pal)
		"forest": _build_forest(life, root, pal)
		"sky": _build_sky(life, root, pal)
	_architecture(life, root, arena_key, pal)
	var main_dragon = Dragon.create(arena_key)
	# Bigger on screen (Master update): the sweep arc brings it close
	# behind the far rank; scale makes the silhouette unmistakable.
	main_dragon.scale = Vector3.ONE * (1.6 if arena_key == "dragon" else 1.28)
	# Perch sits above each arena's landmark (tower roof apex / ruin arch /
	# gatehouse roof for sky, whose islands bob and cannot hold a perch)
	main_dragon.perch_position = {
		"dragon": Vector3(20.0, 17.9, -20.0), "frozen": Vector3(20.0, 16.9, -20.0),
		"infernal": Vector3(20.0, 17.9, -20.0), "forest": Vector3(0.0, 12.4, -22.5),
		"sky": Vector3(0.0, 11.3, -26.5)}[arena_key]
	root.add_child(main_dragon)
	dragons.append(main_dragon)
	if arena_key == "sky":  # a second dragon on a higher, wider arc
		var d2 = Dragon.create("sky")
		d2.scale = Vector3.ONE * 0.88
		d2.arc_radius_offset = 5.0
		d2.arc_height_offset = 5.5
		d2.phase_offset = 2.6
		d2.auto_breathe = false
		d2.auto_perch = false
		d2.set_meta("lod_dragon", true)  # hidden on low effects quality
		root.add_child(d2)
		dragons.append(d2)

	return {"root": root, "life": life, "dragon": main_dragon, "dragons": dragons,
		"key": arena_key, "sky_top": pal.sky_top, "sky_horizon": pal.sky_horizon,
		"fog": pal.fog, "sun": pal.sun, "sun_energy": pal.sun_energy,
		"accent": pal.accent, "ambient": pal.ambient}

# ---------------------------------------------------------------- per arena
static func _corner_towers(life: ArenaLife, root: Node3D, h: float, r: float,
		body: Color, roof: Color, banner: Color) -> void:
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_tower(life, root, Vector3(sx * 20.0, 0, sz * 20.0), h, r, body, roof,
				banner, sx * sz * 1.3 + sx)

static func _braziers(life: ArenaLife, root: Node3D, flame: Color, stone: Color) -> void:
	var idx := 0
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var p := Vector3(sx * 13.2, 0, sz * 13.2)
			_cyl(root, p + Vector3(0, 0.8, 0), 0.30, 0.42, 1.6, _mat(stone, 0.9))
			_cyl(root, p + Vector3(0, 1.72, 0), 0.62, 0.34, 0.35, _mat(Color(0.16, 0.14, 0.16), 0.6))
			_particles(root, p + Vector3(0, 1.95, 0), 42, 0.9, Vector3.UP,
				Vector2(0.9, 1.7), Vector3(0, 1.6, 0), flame, 0.42,
				Vector3(0.34, 0.1, 0.34), 18.0)
			if idx % 2 == 0:  # two real lights are enough for four braziers
				var omni := OmniLight3D.new()
				omni.light_color = flame
				omni.light_energy = 1.1
				omni.omni_range = 13.0
				omni.position = p + Vector3(0, 2.4, 0)
				root.add_child(omni)
				life.flickers.append({"light": omni, "base": 1.1, "phase": idx * 2.4})
			idx += 1

static func _build_dragon(life: ArenaLife, root: Node3D, pal: Dictionary) -> void:
	_corner_towers(life, root, 12.5, 2.6, Color(0.34, 0.33, 0.48),
		Color(0.48, 0.14, 0.24), Color(0.70, 0.19, 0.28))
	_braziers(life, root, Color(1.0, 0.58, 0.20), Color(0.30, 0.29, 0.40))
	for i in 10:  # pines + rock spires between towers
		var a := i * TAU / 10.0 + 0.31
		var p := Vector3(sin(a) * 24.5, 0, cos(a) * 24.5)
		if i % 2 == 0:
			_pine(root, p, 5.5 + (i % 3), Color(0.12, 0.24, 0.26))
		else:
			_cyl(root, p + Vector3(0, 2.6, 0), 0.0, 1.5, 5.2,
				_mat(Color(0.36, 0.32, 0.44), 0.95), Vector3(sin(a) * 6, 0, cos(a) * 6))
	_particles(root, Vector3(0, 1.2, 0), 130, 5.0, Vector3.UP, Vector2(0.25, 0.7),
		Vector3(0, 0.25, 0), Color(1.0, 0.78, 0.42, 0.8), 0.14, Vector3(15, 0.6, 15))
	_fog_planes(life, root, Color(0.85, 0.55, 0.45), 5, 3.2, 0.16)

static func _build_frozen(life: ArenaLife, root: Node3D, pal: Dictionary) -> void:
	_corner_towers(life, root, 12.0, 2.5, Color(0.56, 0.72, 0.88),
		Color(0.80, 0.89, 0.98), Color(0.16, 0.43, 0.66))
	_braziers(life, root, Color(0.55, 0.90, 1.0), Color(0.55, 0.70, 0.84))
	for i in 12:
		var a := i * TAU / 12.0 + 0.26
		var p := Vector3(sin(a) * 23.5, 0, cos(a) * 23.5)
		if i % 3 == 0:
			_crystal(life, root, p, 4.6 + (i % 4) * 0.9, Color(0.50, 0.85, 1.0), a)
		elif i % 3 == 1:
			_pine(root, p, 5.2 + (i % 3), Color(0.16, 0.36, 0.42))
		else:
			_cyl(root, p + Vector3(0, 1.7, 0), 0.0, 1.1, 3.4,
				_mat(Color(0.78, 0.90, 0.98), 0.35, 0.25), Vector3(sin(a) * 8, 0, cos(a) * 8))
	_particles(root, Vector3(0, 17, 0), 520, 7.0, Vector3(0.25, -1, 0.1),
		Vector2(1.1, 2.0), Vector3(0, -0.55, 0), Color(1, 1, 1, 0.9), 0.13,
		Vector3(30, 1.0, 30), 12.0)  # snowfall
	_fog_planes(life, root, Color(0.74, 0.86, 1.0), 7, 2.4, 0.15)

static func _build_infernal(life: ArenaLife, root: Node3D, pal: Dictionary) -> void:
	_corner_towers(life, root, 12.5, 2.6, Color(0.17, 0.09, 0.12),
		Color(0.07, 0.03, 0.05), Color(0.54, 0.10, 0.07))
	_braziers(life, root, Color(1.0, 0.45, 0.12), Color(0.14, 0.08, 0.10))
	var lava_mat := _mat(Color(1.0, 0.42, 0.08), 0.4, 2.4)
	life.pulsers.append({"mat": lava_mat, "base": 2.4, "amp": 0.7, "speed": 1.3, "phase": 0.0})
	for i in 8:  # lava pools + obsidian spikes
		var a := i * TAU / 8.0 + 0.39
		var p := Vector3(sin(a) * 21.5, 0, cos(a) * 21.5)
		if i % 2 == 0:
			_cyl(root, p + Vector3(0, 0.06, 0), 2.5, 2.8, 0.14, lava_mat)
			_cyl(root, p + Vector3(0, 0.10, 0), 1.5, 1.7, 0.10,
				_mat(Color(1.0, 0.78, 0.22), 0.4, 3.0))
			_particles(root, p + Vector3(0, 0.4, 0), 36, 1.6, Vector3.UP,
				Vector2(0.8, 1.8), Vector3(0, 1.2, 0), Color(1.0, 0.55, 0.15, 0.9),
				0.20, Vector3(1.8, 0.2, 1.8))
		else:
			_cyl(root, p + Vector3(0, 3.4, 0), 0.0, 1.3, 6.8,
				_mat(Color(0.10, 0.05, 0.08), 0.55), Vector3(sin(a) * 7, 0, cos(a) * 7))
	for i in 2:  # lava glow lights
		var omni := OmniLight3D.new()
		omni.light_color = Color(1.0, 0.45, 0.12)
		omni.light_energy = 1.4
		omni.omni_range = 20.0
		omni.position = Vector3(sin(i * PI + 0.39) * 19.0, 2.2, cos(i * PI + 0.39) * 19.0)
		root.add_child(omni)
		life.flickers.append({"light": omni, "base": 1.4, "phase": i * 3.1})
	_particles(root, Vector3(0, 0.8, 0), 340, 5.5, Vector3.UP, Vector2(0.5, 1.4),
		Vector3(0, 0.65, 0), Color(1.0, 0.55, 0.16, 0.9), 0.13, Vector3(24, 0.8, 24))  # embers
	_fog_planes(life, root, Color(0.30, 0.12, 0.12), 6, 4.0, 0.26)  # smoke

static func _build_forest(life: ArenaLife, root: Node3D, pal: Dictionary) -> void:
	var trunk := _mat(Color(0.23, 0.16, 0.11), 0.95)
	var greens := [Color(0.09, 0.30, 0.18), Color(0.12, 0.38, 0.21), Color(0.16, 0.46, 0.25)]
	var tree_tops: Array = []
	for i in 8:  # giant trees (r25: canopy inner edge ~20.5, clear of tour orbit)
		var a := i * TAU / 8.0 + 0.39
		var p := Vector3(sin(a) * 25.0, 0, cos(a) * 25.0)
		var h := 11.0 + (i % 3) * 1.8
		_cyl(root, p + Vector3(0, h * 0.32, 0), 0.55, 1.05, h * 0.64, trunk)
		var canopy := Node3D.new()  # sways in the wind (ArenaLife.swayers)
		canopy.position = p + Vector3(0, h * 0.60, 0)
		root.add_child(canopy)
		life.swayers.append({"node": canopy, "phase": a * 2.3, "amp": 0.022})
		for b in 4:
			var ba := a + b * 1.7
			_sphere(canopy, Vector3(sin(ba) * 1.9, h * (0.18 + (b % 2) * 0.16),
				cos(ba) * 1.9), 2.6 - (b % 2) * 0.5, _mat(greens[(i + b) % 3], 0.92),
				Vector3(1, 0.78, 1))
		_sphere(canopy, Vector3(0, h * 0.42, 0), 3.1, _mat(greens[i % 3], 0.92),
			Vector3(1, 0.8, 1))
		tree_tops.append(p + Vector3(0, h * 0.72, 0))
		for o in 3:  # hanging glow orbs
			var oa := a + o * 2.2
			var orb_mat := _mat(Color(0.72, 1.0, 0.62), 0.3, 2.2)
			_sphere(root, p + Vector3(sin(oa) * 2.6, h * 0.62, cos(oa) * 2.6), 0.17, orb_mat)
			life.pulsers.append({"mat": orb_mat, "base": 2.2, "amp": 0.9,
				"speed": 1.9, "phase": oa})
	# Rope bridge between two neighbouring trees (planks on a catenary)
	var p0: Vector3 = tree_tops[1]
	var p1: Vector3 = tree_tops[2]
	var plank := _mat(Color(0.43, 0.32, 0.21), 0.9)
	for i in 17:
		var t := i / 16.0
		var pos := p0.lerp(p1, t)
		pos.y -= sin(t * PI) * 1.5
		_box(root, pos, Vector3(0.62, 0.10, 1.15), plank,
			Vector3(0, rad_to_deg(atan2(p1.x - p0.x, p1.z - p0.z)) + 90.0, 0))
	# Ruin columns + broken arch (back side)
	var stone := _mat(Color(0.45, 0.50, 0.42), 0.9)
	for sx in [-1.0, 1.0]:
		_cyl(root, Vector3(sx * 6.5, 3.4, -22.5), 0.85, 0.95, 6.8, stone)
		_box(root, Vector3(sx * 6.5, 7.05, -22.5), Vector3(2.2, 0.5, 2.2), stone)
	for i in 9:
		var t := i / 8.0
		var ang := PI * (1.0 - t * 0.82)
		_box(root, Vector3(cos(ang) * 6.5, 7.3 + sin(ang) * 3.4, -22.5),
			Vector3(1.7, 0.85, 1.5), stone, Vector3(0, 0, rad_to_deg(ang) - 90.0))
	_crystal(life, root, Vector3(0, 0, -22.5), 2.6, Color(0.54, 1.0, 0.72), 0.7)
	for i in 14:  # glowing mushrooms
		var a := i * TAU / 14.0 + 0.2
		var p := Vector3(sin(a) * 16.5, 0, cos(a) * 16.5)
		_cyl(root, p + Vector3(0, 0.3, 0), 0.10, 0.14, 0.6, _mat(Color(0.88, 0.92, 0.82), 0.8))
		var cap_mat := _mat([Color(0.25, 0.85, 0.66), Color(0.54, 0.44, 0.94),
			Color(1.0, 0.70, 0.42)][i % 3], 0.5, 1.5)
		_cyl(root, p + Vector3(0, 0.72, 0), 0.02, 0.48, 0.34, cap_mat)
	_particles(root, Vector3(0, 2.6, 0), 260, 6.0, Vector3(1, 0.15, 0),
		Vector2(0.25, 0.65), Vector3.ZERO, Color(0.85, 1.0, 0.65, 0.95), 0.12,
		Vector3(20, 2.6, 20), 80.0)  # fireflies
	for i in 6:  # butterflies
		_flier(life, root, Vector3(sin(i * 2.4) * 13.0, 0, cos(i * 2.4) * 13.0),
			3.4, 2.6 + (i % 3) * 0.7, 0.55, i * 1.9,
			[Color(1.0, 0.62, 0.85), Color(0.55, 0.80, 1.0), Color(1.0, 0.85, 0.40)][i % 3],
			0.55, 13.0)
	_fog_planes(life, root, Color(0.72, 0.90, 0.72), 6, 2.2, 0.24)

static func _build_sky(life: ArenaLife, root: Node3D, pal: Dictionary) -> void:
	# Plaza floats: rock underside cone + cloud ring below the ground disc
	_cyl(root, Vector3(0, -6.5, 0), 30.0, 1.5, 12.5, _mat(Color(0.48, 0.42, 0.37), 0.95))
	# grass rim below the plaza disc (must not cover the ground texture)
	_cyl(root, Vector3(0, -1.05, 0), 31.5, 30.0, 0.7, _mat(Color(0.37, 0.66, 0.42), 0.9))
	var cloud_mat := _mat(Color(0.80, 0.87, 0.98), 1.0, 0.0, null, 0.88)
	for i in 14:
		var a := i * TAU / 14.0
		var puff := _sphere(root, Vector3(sin(a) * 30.0, -2.6 - (i % 3) * 0.8,
			cos(a) * 30.0), 4.6, cloud_mat, Vector3(1.5, 0.42, 1.1))
		life.bobbers.append({"node": puff, "base_y": puff.position.y, "amp": 0.5,
			"speed": 0.35, "phase": a * 2.0})
	# Floating islands with towers, pines and scrolling waterfalls
	var fall_tex: Texture2D = load("res://assets/arena_waterfall.png")
	var fall_mat := _mat(Color.WHITE, 1.0, 0.35, fall_tex, 0.85)
	fall_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fall_mat.texture_repeat = 1  # TextureRepeat.ENABLED (enum name varies by build)
	life.scroll_mats.append(fall_mat)
	var island_tops: Array = []
	for i in 6:
		var a := i * TAU / 6.0 + 0.52
		var r := 25.0 + (i % 2) * 4.0
		var base_y := 3.5 + (i % 3) * 2.6
		var island := Node3D.new()
		island.position = Vector3(sin(a) * r, base_y, cos(a) * r)
		root.add_child(island)
		var w := 4.6 - (i % 3) * 0.7
		_cyl(island, Vector3(0, -w * 0.62, 0), w, 0.4, w * 1.25,
			_mat(Color(0.50, 0.43, 0.38), 0.95))
		_cyl(island, Vector3(0, 0.12, 0), w * 1.04, w * 1.04, 0.35,
			_mat(Color(0.40, 0.70, 0.44), 0.9))
		if i % 2 == 0:
			_tower(life, island, Vector3(-w * 0.3, 0.3, 0), 4.6, 1.25,
				Color(0.76, 0.74, 0.70), Color(0.72, 0.26, 0.34), Color(0.84, 0.33, 0.41), a)
		else:
			_pine(island, Vector3(-w * 0.35, 0.3, 0.4), 3.6, Color(0.18, 0.43, 0.29))
			_pine(island, Vector3(w * 0.3, 0.3, -0.5), 2.8, Color(0.22, 0.52, 0.32))
		var fall := PlaneMesh.new()
		fall.size = Vector2(1.5, 8.5)
		fall.orientation = PlaneMesh.FACE_Z
		fall.material = fall_mat
		var to_center := atan2(-island.position.x, -island.position.z)
		var fall_node := _mesh(island, fall,
			Vector3(sin(to_center) * w * 0.82, -4.0, cos(to_center) * w * 0.82),
			Vector3(0, rad_to_deg(to_center), 0))
		fall_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		life.bobbers.append({"node": island, "base_y": base_y, "amp": 0.55,
			"speed": 0.42, "phase": a * 1.7})
		island_tops.append(island.position + Vector3(0, 1.2, 0))
	# Bridge between two islands
	var plank := _mat(Color(0.66, 0.51, 0.37), 0.9)
	var p0: Vector3 = island_tops[0]
	var p1: Vector3 = island_tops[1]
	for i in 19:
		var t := i / 18.0
		var pos := p0.lerp(p1, t)
		pos.y -= sin(t * PI) * 1.6
		_box(root, pos, Vector3(0.66, 0.10, 1.2), plank,
			Vector3(0, rad_to_deg(atan2(p1.x - p0.x, p1.z - p0.z)) + 90.0, 0))
	_braziers(life, root, Color(1.0, 0.80, 0.42), Color(0.64, 0.62, 0.56))
	for i in 7:  # birds circling high
		_flier(life, root, Vector3.ZERO, 26.0 + (i % 3) * 3.0, 13.0 + (i % 3) * 2.2,
			0.16, i * 1.35, Color(0.17, 0.29, 0.43), 0.85, 7.0)
	_particles(root, Vector3(0, 3.0, 0), 110, 6.0, Vector3(1, 0.1, 0),
		Vector2(0.4, 0.9), Vector3.ZERO, Color(1.0, 0.94, 0.72, 0.85), 0.13,
		Vector3(18, 2.0, 18), 60.0)  # golden motes
	_fog_planes(life, root, Color(0.78, 0.87, 1.0), 5, 1.2, 0.14)

# ------------------------------------------------ architecture layer
## Master update: real architecture around every arena -- perimeter walls
## with battlements, a back gatehouse, guardian statues, plaza steps and
## paths, plus per-arena identity pieces (siege engines, ice bridge, lava
## moat, standing stones, marble colonnade...). Small detail lives under a
## "DetailLOD" node so low effects quality can hide it in one traverse.
## Everything sits at r>=12.3 (plaza) / r>=20 (structures): the dragon's
## sweep arc (r 16.2-21.1, y>=3.55 local) and the board stay clear.

static func _detail(root: Node3D) -> Node3D:
	var d := Node3D.new()
	d.name = "DetailLOD"
	root.add_child(d)
	return d

## Detail scenery sits far from the board; its sun shadows land outside the
## play area, so skip the shadow pass for it (draw-call saving, no visible
## change from play/tour cameras). Called once the detail node is populated.
static func _detail_no_shadow(detail: Node3D) -> void:
	var stack: Array = [detail]
	while not stack.is_empty():
		var c = stack.pop_back()
		if c is GeometryInstance3D:
			c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for ch in c.get_children():
			stack.append(ch)

static func _plaza(root: Node3D, mat: Material, trim: Material) -> void:
	for spec in [[19.6, 20.1, 0.16, -0.17], [14.3, 14.8, 0.20, -0.10],
			[12.95, 13.3, 0.13, -0.045]]:
		var disc := _cyl(root, Vector3(0, spec[3], 0), spec[0], spec[1],
			spec[2], mat if spec[0] > 13.0 else trim)
		disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ring := TorusMesh.new()
	ring.inner_radius = 14.62
	ring.outer_radius = 14.82
	ring.rings = 72; ring.ring_segments = 6
	ring.material = trim
	_mesh(root, ring, Vector3(0, 0.01, 0)).cast_shadow = \
		GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in 4:  # slab paths to the four sides
		var a := i * PI / 2.0
		for s in 6:
			var r := 15.6 + s * 1.55
			var p := Vector3(sin(a) * r, -0.055, cos(a) * r)
			_box(root, p, Vector3(2.3, 0.07, 1.35), trim if s % 3 == 2 else mat,
				Vector3(0, rad_to_deg(a), 0))

static func _wall_ring(life: ArenaLife, root: Node3D, detail: Node3D,
		radius: float, height: float, mat: Material, trim: Material,
		banner: Color, cap: Color = Color.TRANSPARENT) -> void:
	var segs := 28
	for i in segs:
		var a := i * TAU / segs
		# gaps: corner towers (diagonals) and the back gatehouse (a = PI)
		var diag := fmod(absf(a - PI / 4.0), PI / 2.0)
		if minf(diag, PI / 2.0 - diag) < 0.30:
			continue
		if absf(wrapf(a - PI, -PI, PI)) < 0.27:
			continue
		var p := Vector3(sin(a) * radius, 0, cos(a) * radius)
		var seg_len := 2.0 * PI * radius / segs + 0.25
		var wall := _box(root, p + Vector3(0, height / 2 - 0.2, 0),
			Vector3(seg_len, height, 1.15), mat, Vector3(0, rad_to_deg(a), 0))
		wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		_box(root, p + Vector3(0, height - 0.05, 0),
			Vector3(seg_len, 0.32, 1.45), trim, Vector3(0, rad_to_deg(a), 0))
		if cap.a > 0.0:
			_box(detail, p + Vector3(0, height + 0.22, 0),
				Vector3(seg_len, 0.24, 1.55), _mat(cap, 0.95),
				Vector3(0, rad_to_deg(a), 0))
		for b in 4:  # battlements (detail LOD)
			var off := (b - 1.5) * seg_len / 4.0
			var bp := p + Vector3(cos(a) * off, height + 0.38, -sin(a) * off)
			var bm := _box(detail, bp, Vector3(0.62, 0.62, 0.5), mat,
				Vector3(0, rad_to_deg(a), 0))
			bm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			bm.visibility_range_end = 50.0  # distance LOD at max zoom-out
		if i % 4 == 2:  # hanging banner on the inner face
			var inward := Vector3(-sin(a), 0, -cos(a))
			_banner(life, root, p + inward * 0.72 + Vector3(0, height - 0.5, 0),
				a + PI, banner, a * 3.0)

static func _gatehouse(life: ArenaLife, root: Node3D, mat: Material,
		trim: Material, banner: Color, accent: Color, roof: Color) -> void:
	var base := Vector3(0, 0, -26.5)
	for sx in [-1.0, 1.0]:
		_cyl(root, base + Vector3(sx * 3.4, 4.4, 0), 1.25, 1.5, 8.8, mat)
		_cyl(root, base + Vector3(sx * 3.4, 9.35, 0), 0.0, 1.85, 2.3,
			_tmat(roof.lightened(0.12), "wood", 3.0, 0.8))
		_sphere(root, base + Vector3(sx * 3.4, 10.75, 0), 0.30,
			_mat(accent, 0.35, 1.4))
	_box(root, base + Vector3(0, 8.1, 0), Vector3(9.6, 1.7, 1.7), mat)
	_box(root, base + Vector3(0, 9.35, 0), Vector3(10.4, 0.5, 2.1), trim)
	for i in 7:  # portcullis bars
		_box(root, base + Vector3(-2.4 + i * 0.8, 3.1, 0.35),
			Vector3(0.14, 6.2, 0.14), _mat(Color(0.16, 0.16, 0.20), 0.5))
	_box(root, base + Vector3(0, 5.9, 0.35), Vector3(5.6, 0.22, 0.18),
		_mat(Color(0.16, 0.16, 0.20), 0.5))
	_banner(life, root, base + Vector3(0, 7.9, 1.05), PI, banner, 1.7)
	var omni := OmniLight3D.new()
	omni.light_color = accent
	omni.light_energy = 0.9
	omni.omni_range = 15.0
	omni.position = base + Vector3(0, 5.5, 2.5)
	root.add_child(omni)
	life.flickers.append({"light": omni, "base": 0.9, "phase": 0.8})

static func _statue(root: Node3D, pos: Vector3, stone: Material,
		accent: Color, winged: bool) -> void:
	var yaw := atan2(-pos.x, -pos.z)
	var holder := Node3D.new()
	holder.position = pos
	holder.rotation.y = yaw
	root.add_child(holder)
	_box(holder, Vector3(0, 0.35, 0), Vector3(1.7, 0.7, 1.7), stone)
	_box(holder, Vector3(0, 0.95, 0), Vector3(1.25, 0.55, 1.25), stone)
	_cyl(holder, Vector3(0, 2.15, 0), 0.42, 0.78, 1.9, stone)       # robe
	_cyl(holder, Vector3(0, 3.35, 0), 0.50, 0.44, 0.85, stone)      # torso
	_sphere(holder, Vector3(0, 4.05, 0), 0.34, stone)               # head
	_cyl(holder, Vector3(0, 4.42, 0), 0.0, 0.30, 0.42,
		_mat(accent, 0.4, 0.7))                                     # crown/helm
	_box(holder, Vector3(0, 2.35, 0.52), Vector3(0.13, 2.7, 0.30),
		_mat(Color(0.75, 0.78, 0.85), 0.35))                        # greatsword
	_box(holder, Vector3(0, 3.62, 0.52), Vector3(0.62, 0.11, 0.14),
		_mat(accent, 0.4, 0.5))
	_box(holder, Vector3(-0.66, 2.75, 0.18), Vector3(0.12, 1.5, 0.85),
		stone, Vector3(0, 0, 6))                                    # shield
	_sphere(holder, Vector3(0, 3.45, 0.48), 0.17, _mat(accent, 0.3, 1.8))
	if winged:
		for side in [-1.0, 1.0]:
			_box(holder, Vector3(side * 0.88, 3.62, -0.42),
				Vector3(1.25, 1.95, 0.15), stone, Vector3(-12, side * 22, side * 30))

static func _statues(root: Node3D, stone: Material, accent: Color,
		winged: bool) -> void:
	for i in 4:
		var a := PI / 4.0 + i * PI / 2.0 + 0.42
		_statue(root, Vector3(sin(a) * 22.3, -0.2, cos(a) * 22.3),
			stone, accent, winged)

static func _catapult(root: Node3D, pos: Vector3, yaw: float,
		wood: Material, accent: Color) -> void:
	var holder := Node3D.new()
	holder.position = pos
	holder.rotation.y = yaw
	root.add_child(holder)
	_box(holder, Vector3(0, 0.55, 0), Vector3(2.6, 0.35, 3.6), wood)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_cyl(holder, Vector3(sx * 1.35, 0.55, sz * 1.25), 0.55, 0.55,
				0.22, wood, Vector3(0, 0, 90))
		_box(holder, Vector3(sx * 1.05, 1.7, 0.4), Vector3(0.28, 2.6, 0.28),
			wood, Vector3(-24, 0, 0))
		_box(holder, Vector3(sx * 1.05, 1.7, -0.9), Vector3(0.28, 2.6, 0.28),
			wood, Vector3(24, 0, 0))
	_box(holder, Vector3(0, 2.85, -0.25), Vector3(2.4, 0.3, 0.3), wood)
	_box(holder, Vector3(0, 2.2, 0.55), Vector3(0.34, 3.4, 0.34), wood,
		Vector3(38, 0, 0))                                          # arm
	_sphere(holder, Vector3(0, 3.55, -0.75), 0.52,
		_mat(Color(0.30, 0.28, 0.30), 0.95))                        # stone shot
	_sphere(holder, Vector3(1.9, 0.45, 1.6), 0.45,
		_mat(Color(0.34, 0.32, 0.34), 0.95))
	_sphere(holder, Vector3(2.6, 0.4, 0.9), 0.4,
		_mat(Color(0.28, 0.26, 0.28), 0.95))
	_box(holder, Vector3(0, 1.15, 1.85), Vector3(1.8, 0.9, 0.16),
		_mat(accent, 0.7, 0.35))                                    # shield board

static func _architecture(life: ArenaLife, root: Node3D, key: String,
		pal: Dictionary) -> void:
	var detail := _detail(root)
	var accent: Color = pal.accent
	match key:
		"dragon":
			var stone := _tmat(Color(0.62, 0.60, 0.78), "stone", 2.2, 0.88)
			var trim := _tmat(Color(0.85, 0.62, 0.30), "marble", 1.4, 0.6)
			_plaza(root, _tmat(Color(0.70, 0.64, 0.82), "tiles", 7.0, 0.85), trim)
			_wall_ring(life, root, detail, 26.5, 5.6, stone, trim,
				Color(0.70, 0.19, 0.28))
			_gatehouse(life, root, stone, trim, Color(0.70, 0.19, 0.28), accent, Color(0.48, 0.14, 0.24))
			_statues(root, stone, accent, true)
			_catapult(root, Vector3(-23.5, -0.2, 6.0), 1.35,
				_tmat(Color(0.55, 0.42, 0.30), "wood", 1.2, 0.9), accent)
			_catapult(root, Vector3(23.5, -0.2, 6.0), -1.35,
				_tmat(Color(0.55, 0.42, 0.30), "wood", 1.2, 0.9), accent)
		"frozen":
			var ice := _tmat(Color(0.58, 0.76, 0.98), "ice", 2.0, 0.38)
			var trim := _tmat(Color(0.92, 0.97, 1.05), "marble", 1.2, 0.45)
			_plaza(root, _tmat(Color(0.62, 0.78, 0.98), "ice", 8.0, 0.32), trim)
			_wall_ring(life, root, detail, 26.5, 5.2, ice, trim,
				Color(0.16, 0.43, 0.66), Color(0.96, 0.98, 1.0))
			_gatehouse(life, root, ice, trim, Color(0.16, 0.43, 0.66), accent, Color(0.55, 0.72, 0.92))
			_statues(root, ice, accent, false)
			for i in 16:  # icicles under the wall trim
				var a := i * TAU / 16.0 + 0.2
				_cyl(detail, Vector3(sin(a) * 25.8, 4.35, cos(a) * 25.8),
					0.16, 0.0, 1.15, _mat(Color(0.80, 0.93, 1.0), 0.3, 0.35))
			# aurora ribbons high over the back wall (tour framing)
			for i in 3:
				var aur_mat := _mat([Color(0.35, 1.0, 0.65), Color(0.45, 0.75, 1.0),
					Color(0.70, 0.45, 1.0)][i], 1.0, 1.1, null, 0.24)
				aur_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				var plane := PlaneMesh.new()
				plane.size = Vector2(56.0 - i * 9.0, 5.5 - i * 0.9)
				plane.orientation = PlaneMesh.FACE_Z
				plane.material = aur_mat
				var rib := _mesh(detail, plane,
					Vector3((i - 1) * 6.0, 18.5 + i * 2.4, -33.0),
					Vector3(0, 0, (i - 1) * 7.0))
				rib.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				life.pulsers.append({"mat": aur_mat, "base": 1.1,
					"amp": 0.55, "speed": 0.5 + i * 0.23, "phase": i * 2.1})
		"infernal":
			var basalt := _tmat(Color(0.55, 0.42, 0.50), "basalt", 2.2, 0.9)
			var trim := _tmat(Color(0.85, 0.45, 0.25), "lava_rock", 1.6, 0.8, 0.9)
			_plaza(root, _tmat(Color(0.42, 0.30, 0.32), "basalt", 7.0, 0.92), trim)
			_wall_ring(life, root, detail, 26.5, 5.8, basalt, trim,
				Color(0.54, 0.10, 0.07))
			_gatehouse(life, root, basalt, trim, Color(0.54, 0.10, 0.07), accent, Color(0.10, 0.05, 0.08))
			_statues(root, basalt, accent, true)
			# lava moat ring with scrolling crust + stone bridges
			var moat_mat := _tmat(Color(1.0, 0.55, 0.20), "lava_rock", 9.0, 0.5, 1.6)
			life.scroll_x_mats.append(moat_mat)
			var moat := TorusMesh.new()
			moat.inner_radius = 23.1
			moat.outer_radius = 25.3
			moat.rings = 72; moat.ring_segments = 4
			moat.material = moat_mat
			var moat_node := _mesh(root, moat, Vector3(0, -0.16, 0))
			moat_node.scale.y = 0.16
			for i in 4:
				var a := i * PI / 2.0
				_box(root, Vector3(sin(a) * 24.2, 0.02, cos(a) * 24.2),
					Vector3(2.6, 0.34, 3.4), basalt, Vector3(0, rad_to_deg(a), 0))
			_catapult(root, Vector3(-23.5, -0.2, -7.0), 2.2,
				_tmat(Color(0.40, 0.30, 0.24), "wood", 1.2, 0.95), accent)
		"forest":
			var stone := _tmat(Color(0.66, 0.72, 0.60), "stone", 1.8, 0.92)
			var wood := _tmat(Color(0.55, 0.44, 0.32), "wood", 1.4, 0.92)
			_plaza(root, _tmat(Color(0.62, 0.70, 0.55), "tiles", 7.0, 0.9),
				_tmat(Color(0.80, 0.85, 0.62), "marble", 1.4, 0.7))
			# wooden palisade instead of a stone wall
			for i in 44:
				var a := i * TAU / 44.0
				if absf(wrapf(a - PI, -PI, PI)) < 0.24:
					continue
				var p := Vector3(sin(a) * 26.5, 0, cos(a) * 26.5)
				var log_h := 3.6 + fmod(i * 1.37, 1.1)
				_cyl(root, p + Vector3(0, log_h / 2 - 0.2, 0), 0.16, 0.34,
					log_h, wood)
			_gatehouse(life, root, stone, wood, Color(0.16, 0.45, 0.28), accent, Color(0.30, 0.48, 0.28))
			_statues(root, stone, accent, false)
			for i in 9:  # standing stones
				var a := i * TAU / 9.0 + 0.35
				if absf(wrapf(a - PI, -PI, PI)) < 0.4:
					continue
				var p := Vector3(sin(a) * 23.6, 0, cos(a) * 23.6)
				var h := 3.4 + fmod(i * 2.3, 1.8)
				_box(root, p + Vector3(0, h / 2 - 0.2, 0),
					Vector3(1.15, h, 0.7), stone,
					Vector3(sin(a * 3.0) * 4.0, rad_to_deg(a), cos(a * 2.0) * 4.0))
			for i in 8:  # lantern posts along the paths, swaying
				var a := i * PI / 4.0 + PI / 8.0
				var p := Vector3(sin(a) * 17.8, 0, cos(a) * 17.8)
				_cyl(root, p + Vector3(0, 1.5, 0), 0.07, 0.10, 3.0, wood)
				var lamp := Node3D.new()
				lamp.position = p + Vector3(0, 3.05, 0)
				root.add_child(lamp)
				life.swayers.append({"node": lamp, "phase": a * 4.0, "amp": 0.10})
				var lamp_mat := _mat(Color(0.85, 1.0, 0.60), 0.3, 2.2)
				_sphere(lamp, Vector3(0, -0.42, 0), 0.24, lamp_mat)
				_cyl(lamp, Vector3(0, -0.20, 0), 0.02, 0.02, 0.4, wood)
				life.pulsers.append({"mat": lamp_mat, "base": 2.2,
					"amp": 0.7, "speed": 2.4, "phase": a * 3.0})
		"sky":
			var marble := _tmat(Color(0.66, 0.72, 0.88), "marble", 1.6, 0.5)
			var trim := _tmat(Color(0.85, 0.66, 0.32), "marble", 1.2, 0.42)
			_plaza(root, _tmat(Color(0.64, 0.70, 0.86), "tiles", 9.0, 0.55), trim)
			# marble colonnade: columns + entablature arcs, open to the sky
			for i in 20:
				var a := i * TAU / 20.0
				if absf(wrapf(a - PI, -PI, PI)) < 0.20:
					continue
				var p := Vector3(sin(a) * 25.5, 0, cos(a) * 25.5)
				_box(root, p + Vector3(0, 0.3, 0), Vector3(1.15, 0.6, 1.15), marble)
				_cyl(root, p + Vector3(0, 3.9, 0), 0.42, 0.50, 6.6, marble)
				_box(root, p + Vector3(0, 7.45, 0), Vector3(1.2, 0.5, 1.2), trim)
				var mid_a := a + PI / 20.0
				if absf(wrapf(mid_a - PI, -PI, PI)) > 0.22:
					var mp := Vector3(sin(mid_a) * 25.5, 7.95, cos(mid_a) * 25.5)
					_box(root, mp, Vector3(8.2, 0.55, 1.05), marble,
						Vector3(0, rad_to_deg(mid_a), 0))
			_gatehouse(life, root, marble, trim, Color(0.84, 0.33, 0.41), accent, Color(0.72, 0.26, 0.34))
			_statues(root, marble, accent, true)
			for i in 7:  # bobbing rock shards beyond the colonnade
				var a := i * TAU / 7.0 + 0.5
				var shard := _cyl(detail,
					Vector3(sin(a) * 29.5, 6.5 + (i % 3) * 2.4, cos(a) * 29.5),
					0.9, 0.05, 3.2, _tmat(Color(0.62, 0.58, 0.55), "stone", 1.2, 0.95),
					Vector3(sin(a) * 12.0, 0, cos(a) * 12.0))
				life.bobbers.append({"node": shard, "base_y": shard.position.y,
					"amp": 0.7, "speed": 0.4, "phase": a * 2.0})
	_detail_no_shadow(detail)

# ------------------------------------------------ legacy arena extras
## The 3 legacy arenas keep their pixel-art backdrop walls (main.gd) and
## gain the same treatment as the new five: plaza, architecture, braziers
## and a dragon with a perch landmark, in world coordinates.
const LEGACY_PALETTES := {
	"castle": {"accent": Color(0.25, 0.55, 1.0)},
	"magic_hall": {"accent": Color(0.65, 0.25, 1.0)},
	"burning_siege": {"accent": Color(1.0, 0.32, 0.08)},
}

static func build_legacy(key: String, parent: Node3D) -> Dictionary:
	if not LEGACY_PALETTES.has(key):
		key = "castle"
	var pal: Dictionary = LEGACY_PALETTES[key]
	var root := Node3D.new()
	root.name = "ArenaLegacy_" + key
	parent.add_child(root)
	var life := ArenaLife.new()
	life.name = "ArenaLife"
	root.add_child(life)
	var detail := _detail(root)
	var accent: Color = pal.accent
	var dragon_kind := "royal"
	var perch := Vector3(20.0, 15.6, -20.0)
	match key:
		"castle":
			var stone := _tmat(Color(0.72, 0.72, 0.80), "stone", 2.2, 0.85)
			var trim := _tmat(Color(0.90, 0.78, 0.45), "marble", 1.4, 0.55)
			var ground := PlaneMesh.new()
			ground.size = Vector2(82, 82)
			ground.material = _tmat(Color(0.52, 0.48, 0.54), "tiles", 16.0, 0.8)
			_mesh(root, ground, Vector3(0, -0.24, 0))
			_plaza(root, _tmat(Color(0.60, 0.56, 0.64), "tiles", 7.0, 0.75), trim)
			_wall_ring(life, root, detail, 26.5, 5.8, stone, trim,
				Color(0.16, 0.32, 0.78))
			_gatehouse(life, root, stone, trim, Color(0.16, 0.32, 0.78),
				accent, Color(0.20, 0.34, 0.72))
			_statues(root, stone, accent, true)
			_corner_towers(life, root, 11.0, 2.5, Color(0.52, 0.54, 0.66),
				Color(0.20, 0.34, 0.72), Color(0.16, 0.32, 0.78))
			_braziers(life, root, Color(1.0, 0.58, 0.20), Color(0.42, 0.42, 0.52))
			dragon_kind = "royal"
			perch = Vector3(20.0, 15.9, -20.0)
		"magic_hall":
			var marble := _tmat(Color(0.62, 0.52, 0.86), "marble", 1.8, 0.5)
			var trim := _tmat(Color(0.85, 0.70, 1.0), "marble", 1.2, 0.45)
			var ground := PlaneMesh.new()
			ground.size = Vector2(82, 82)
			ground.material = _tmat(Color(0.28, 0.22, 0.48), "marble", 10.0, 0.45)
			_mesh(root, ground, Vector3(0, -0.24, 0))
			_plaza(root, _tmat(Color(0.40, 0.32, 0.64), "tiles", 7.0, 0.55), trim)
			# rune circle around the board, slowly pulsing
			var rune_mat := _mat(accent, 0.3, 2.0)
			var rune := TorusMesh.new()
			rune.inner_radius = 15.9
			rune.outer_radius = 16.25
			rune.rings = 72; rune.ring_segments = 6
			rune.material = rune_mat
			_mesh(root, rune, Vector3(0, 0.03, 0))
			life.pulsers.append({"mat": rune_mat, "base": 2.0, "amp": 0.8,
				"speed": 1.6, "phase": 0.0})
			for i in 12:  # rune stones on the circle
				var a := i * TAU / 12.0
				var rm := _mat(accent, 0.3, 1.6)
				_box(detail, Vector3(sin(a) * 16.1, 0.32, cos(a) * 16.1),
					Vector3(0.34, 0.62, 0.16), rm, Vector3(0, rad_to_deg(a), 0))
				life.pulsers.append({"mat": rm, "base": 1.6, "amp": 0.9,
					"speed": 2.0, "phase": a * 2.0})
			for i in 16:  # violet colonnade
				var a := i * TAU / 16.0
				if absf(wrapf(a - PI, -PI, PI)) < 0.22:
					continue
				var p := Vector3(sin(a) * 25.5, 0, cos(a) * 25.5)
				_box(root, p + Vector3(0, 0.3, 0), Vector3(1.15, 0.6, 1.15), marble)
				_cyl(root, p + Vector3(0, 3.9, 0), 0.42, 0.50, 6.6, marble)
				_box(root, p + Vector3(0, 7.45, 0), Vector3(1.2, 0.5, 1.2), trim)
				var orb_mat := _mat(Color(0.75, 0.55, 1.0), 0.3, 2.2)
				_sphere(root, p + Vector3(0, 8.15, 0), 0.30, orb_mat)
				life.pulsers.append({"mat": orb_mat, "base": 2.2, "amp": 0.9,
					"speed": 1.8, "phase": a * 2.0})
			_gatehouse(life, root, marble, trim, Color(0.42, 0.18, 0.72),
				accent, Color(0.30, 0.14, 0.55))
			_statues(root, marble, accent, true)
			for i in 8:  # floating crystals, bobbing
				var a := i * TAU / 8.0 + 0.39
				var cr := _cyl(detail,
					Vector3(sin(a) * 21.5, 5.2 + (i % 3) * 1.3, cos(a) * 21.5),
					0.0, 0.55, 2.6, _mat(Color(0.45, 0.22, 0.85), 0.25, 0.95, null, 0.94),
					Vector3(180, 0, 0))
				life.bobbers.append({"node": cr, "base_y": cr.position.y,
					"amp": 0.55, "speed": 0.6, "phase": a * 2.0})
			_braziers(life, root, Color(0.65, 0.40, 1.0), Color(0.38, 0.30, 0.58))
			# crystal spire perch at the back-right corner
			_cyl(root, Vector3(20.0, 5.5, -20.0), 0.4, 2.4, 11.0,
				_mat(Color(0.55, 0.35, 0.90), 0.3, 0.9, null, 0.95))
			_cyl(root, Vector3(20.0, 11.3, -20.0), 2.0, 1.4, 0.7, marble)
			dragon_kind = "arcane"
			perch = Vector3(20.0, 12.6, -20.0)
		"burning_siege":
			var basalt := _tmat(Color(0.52, 0.40, 0.42), "basalt", 2.2, 0.92)
			var trim := _tmat(Color(0.85, 0.48, 0.28), "lava_rock", 1.6, 0.85, 0.8)
			var wood := _tmat(Color(0.48, 0.36, 0.26), "wood", 1.4, 0.95)
			var ground := PlaneMesh.new()
			ground.size = Vector2(82, 82)
			ground.material = _tmat(Color(0.38, 0.27, 0.26), "lava_rock", 12.0, 0.9, 0.28)
			_mesh(root, ground, Vector3(0, -0.24, 0))
			_plaza(root, _tmat(Color(0.50, 0.38, 0.36), "basalt", 7.0, 0.92), trim)
			# broken palisade: gaps and leaning logs where the siege broke in
			for i in 44:
				var a := i * TAU / 44.0
				if absf(wrapf(a - PI, -PI, PI)) < 0.24:
					continue
				if i % 9 == 4:
					continue  # breach
				var p := Vector3(sin(a) * 26.5, 0, cos(a) * 26.5)
				var log_h := 3.4 + fmod(i * 1.37, 1.2)
				var lean := 9.0 if i % 7 == 3 else 0.0
				_cyl(root, p + Vector3(0, log_h / 2 - 0.2, 0), 0.16, 0.36,
					log_h, wood, Vector3(lean, 0, lean * 0.6))
			_gatehouse(life, root, basalt, trim, Color(0.62, 0.14, 0.06),
				accent, Color(0.12, 0.06, 0.06))
			_statues(root, basalt, accent, false)
			_catapult(root, Vector3(-23.0, -0.2, -6.0), 2.4, wood, accent)
			_catapult(root, Vector3(23.0, -0.2, -6.0), -2.4, wood, accent)
			_catapult(root, Vector3(-23.0, -0.2, 9.0), 1.1, wood, accent)
			for i in 3:  # war tents
				var tp := Vector3(-21.0 + i * 4.5, 0, 19.5 - (i % 2) * 2.0)
				_cyl(root, tp + Vector3(0, 1.6, 0), 0.0, 2.3, 3.2,
					_tmat(Color(0.62, 0.30, 0.22), "wood", 2.0, 0.95))
				_cyl(root, tp + Vector3(0, 3.6, 0), 0.04, 0.04, 1.0, wood)
				_banner(life, root, tp + Vector3(0, 4.0, 0), 0.6,
					Color(0.72, 0.20, 0.08), i * 1.9)
			# siege tower perch, back-right
			var st := Vector3(20.0, 0, -20.0)
			_box(root, st + Vector3(0, 5.0, 0), Vector3(4.6, 10.0, 4.6), wood)
			_box(root, st + Vector3(0, 10.35, 0), Vector3(5.4, 0.7, 5.4), wood)
			for band_y in [2.6, 5.4, 8.2]:
				_box(root, st + Vector3(0, band_y, 0), Vector3(4.85, 0.42, 4.85),
					_tmat(Color(0.36, 0.27, 0.20), "wood", 1.2, 0.95))
			for sx in [-1.0, 1.0]:
				for sz in [-1.0, 1.0]:
					_cyl(root, st + Vector3(sx * 2.0, 0.7, sz * 2.0),
						0.7, 0.7, 0.3, wood, Vector3(0, 0, 90))
			_banner(life, root, st + Vector3(0, 9.6, 2.45), 0.0,
				Color(0.72, 0.20, 0.08), 2.6)
			_braziers(life, root, Color(1.0, 0.45, 0.12), Color(0.30, 0.20, 0.20))
			dragon_kind = "fire"
			perch = Vector3(20.0, 11.9, -20.0)
	_detail_no_shadow(detail)
	var dragon = Dragon.create(dragon_kind)
	dragon.scale = Vector3.ONE * 1.28
	dragon.perch_position = perch
	root.add_child(dragon)
	return {"root": root, "life": life, "dragon": dragon,
		"dragons": [dragon], "key": key, "accent": accent}
