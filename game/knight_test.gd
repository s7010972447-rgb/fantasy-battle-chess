extends Node3D
# Independent knight test: horse + rider, real skeletal clips, keys 1-7 switch.
var horse_player: AnimationPlayer
var rider_player: AnimationPlayer
var label: Label3D
var seq = [
	["Idle", "AnimalArmature|Idle", "HumanArmature|Idle_swordRight"],
	["Walk", "AnimalArmature|Walk", "HumanArmature|Idle_swordRight"],
	["Gallop", "AnimalArmature|Gallop", "HumanArmature|Run_swordRight"],
	["Charge/Attack", "AnimalArmature|Attack_Headbutt", "HumanArmature|Run_swordAttack"],
	["Hit", "AnimalArmature|Idle_HitReact_Left", "HumanArmature|Idle"],
	["Death", "AnimalArmature|Death", "HumanArmature|Death"],
]
var idx = 0
var timer = 0.0
var auto = true

func _ready() -> void:
	var env = WorldEnvironment.new()
	var e = Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.08, 0.09, 0.14)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.55, 0.6, 0.75)
	e.ambient_light_energy = 0.9
	env.environment = e
	add_child(env)
	var sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -35, 0)
	sun.shadow_enabled = true
	add_child(sun)
	var ground = MeshInstance3D.new()
	var plane = PlaneMesh.new()
	plane.size = Vector2(30, 30)
	var gm = StandardMaterial3D.new()
	gm.albedo_color = Color(0.16, 0.17, 0.22)
	plane.material = gm
	ground.mesh = plane
	add_child(ground)
	var horse: Node3D = load("res://assets/models/quaternius/Horse_White.glb").instantiate()
	horse.scale = Vector3.ONE * 0.55
	horse.rotation_degrees.y = 90.0
	add_child(horse)
	var rider: Node3D = load("res://assets/models/quaternius/KnightCharacter.glb").instantiate()
	rider.scale = Vector3.ONE * 0.42
	rider.position = Vector3(0, 0.95, 0)
	rider.rotation_degrees.y = 90.0
	add_child(rider)
	# sword in rider hand bone
	var skel = _find_skel(rider)
	if skel:
		var attach = BoneAttachment3D.new()
		attach.bone_name = "Palm.R"
		skel.add_child(attach)
		var sword: Node3D = load("res://assets/models/quaternius/Sword_Golden.glb").instantiate()
		sword.scale = Vector3.ONE * 0.008
		sword.rotation_degrees = Vector3(90, 0, 0)
		attach.add_child(sword)
	horse_player = _find(horse)
	rider_player = _find(rider)
	label = Label3D.new()
	label.font_size = 64
	label.pixel_size = 0.004
	label.position = Vector3(0, 2.6, 0)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_child(label)
	var cam = Camera3D.new()
	cam.position = Vector3(3.6, 1.9, 4.6)
	cam.look_at(Vector3(0, 1.0, 0))
	add_child(cam)
	_play(0)

func _find_skel(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node
	for c in node.get_children():
		var f = _find_skel(c)
		if f: return f
	return null

func _find(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node
	for c in node.get_children():
		var f = _find(c)
		if f: return f
	return null

func _play(i: int) -> void:
	idx = i % seq.size()
	label.text = seq[idx][0] + "  (keys 1-6)"
	horse_player.play(seq[idx][1])
	rider_player.play(seq[idx][2])
	timer = 0.0

func _process(delta: float) -> void:
	timer += delta
	if auto and timer > 2.6:
		_play(idx + 1)
	for k in 6:
		if Input.is_key_pressed(KEY_1 + k):
			auto = false
			if idx != k:
				_play(k)
