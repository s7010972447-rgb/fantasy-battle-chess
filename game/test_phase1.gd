extends SceneTree
func _init() -> void:
	var scene: PackedScene = load("res://main.tscn")
	var inst = scene.instantiate()
	root.add_child(inst)
	await create_timer(1.0).timeout
	inst._start_game("pvp")
	await create_timer(1.0).timeout
	var ok = 0
	var fail = 0
	print("TEST pieces=", inst.piece_nodes.size())
	if inst.piece_nodes.size() == 32: ok += 1
	else: fail += 1
	var grounded = 0
	var centered = 0
	for sq in inst.piece_nodes:
		var n = inst.piece_nodes[sq]
		if absf(n.position.y - 0.12) < 0.01: grounded += 1
		var expect = inst.sq_to_pos(sq)
		if Vector2(n.position.x, n.position.z).distance_to(Vector2(expect.x, expect.z)) < 0.01: centered += 1
		if not n.has_meta("bones"): fail += 1
	print("TEST grounded=", grounded, " centered=", centered)
	if grounded == 32: ok += 1
	else: fail += 1
	if centered == 32: ok += 1
	else: fail += 1
	print("PHASE1 RESULT ok=", ok, " fail=", fail)
	quit()
