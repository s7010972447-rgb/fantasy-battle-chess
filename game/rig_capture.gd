extends SceneTree

func part(tex: Texture2D, rect: Rect2, pos: Vector2, parent: Node) -> Sprite2D:
	var s = Sprite2D.new()
	s.texture = tex
	s.region_enabled = true
	s.region_rect = rect
	s.position = pos
	s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	parent.add_child(s)
	return s

func bone(nm: String, pos: Vector2, parent: Node) -> Bone2D:
	var b = Bone2D.new()
	b.name = nm
	b.position = pos
	parent.add_child(b)
	return b

func _init() -> void:
	var root2d = Node2D.new()
	root.add_child(root2d)
	var bg = ColorRect.new()
	bg.color = Color(0.05, 0.07, 0.12)
	bg.size = Vector2(1280, 720)
	root2d.add_child(bg)
	var tex: Texture2D = load("res://assets/light_king_sprite.png")
	var W = float(tex.get_width())
	var H = float(tex.get_height())
	var skel = Skeleton2D.new()
	skel.position = Vector2(640, 620)
	skel.scale = Vector2(0.85, 0.85)
	root2d.add_child(skel)
	# Bone hierarchy: hip -> torso -> head / shoulder->elbow->wrist ; hip->knee->ankle
	var hip = bone("hip", Vector2(0, -H * 0.32), skel)
	var torso = bone("torso", Vector2(0, -H * 0.20), hip)
	var head = bone("head", Vector2(0, -H * 0.20), torso)
	var sh_l = bone("shoulder_left", Vector2(-W * 0.22, -H * 0.14), torso)
	var el_l = bone("elbow_left", Vector2(-W * 0.06, H * 0.16), sh_l)
	var wr_l = bone("wrist_left", Vector2(0, H * 0.14), el_l)
	var sh_r = bone("shoulder_right", Vector2(W * 0.22, -H * 0.14), torso)
	var el_r = bone("elbow_right", Vector2(W * 0.06, H * 0.16), sh_r)
	var wr_r = bone("wrist_right", Vector2(0, H * 0.14), el_r)
	var knee_l = bone("knee_left", Vector2(-W * 0.12, H * 0.02), hip)
	var ank_l = bone("ankle_left", Vector2(0, H * 0.15), knee_l)
	var knee_r = bone("knee_right", Vector2(W * 0.12, H * 0.02), hip)
	var ank_r = bone("ankle_right", Vector2(0, H * 0.15), knee_r)
	# Sprites attached to bones (hidden-area overlap: slices overlap joints)
	part(tex, Rect2(W*0.20, H*0.26, W*0.6, H*0.52), Vector2(0, 0), torso) # hidden extension to hips
	part(tex, Rect2(W*0.62, H*0.30, W*0.38, H*0.55), Vector2(W*0.10, H*0.10), torso) # cape layer
	part(tex, Rect2(W*0.10, 0, W*0.8, H*0.32), Vector2(0, -H*0.08), head)
	part(tex, Rect2(0, H*0.30, W*0.30, H*0.22), Vector2(-W*0.02, H*0.05), sh_l)
	part(tex, Rect2(0, H*0.50, W*0.28, H*0.20), Vector2(0, H*0.05), el_l)
	part(tex, Rect2(W*0.70, H*0.30, W*0.30, H*0.22), Vector2(W*0.02, H*0.05), sh_r)
	part(tex, Rect2(W*0.72, H*0.50, W*0.28, H*0.20), Vector2(0, H*0.05), el_r)
	part(tex, Rect2(W*0.14, H*0.58, W*0.38, H*0.30), Vector2(0, 0), knee_l) # thigh hidden extension
	part(tex, Rect2(W*0.18, H*0.84, W*0.34, H*0.16), Vector2(0, H*0.04), ank_l)
	part(tex, Rect2(W*0.46, H*0.58, W*0.38, H*0.30), Vector2(0, 0), knee_r)
	part(tex, Rect2(W*0.48, H*0.84, W*0.34, H*0.16), Vector2(0, H*0.04), ank_r)
	# Bone markers
	for b in [hip, torso, head, sh_l, el_l, wr_l, sh_r, el_r, wr_r, knee_l, ank_l, knee_r, ank_r]:
		var dot = ColorRect.new()
		dot.color = Color(1, 0.85, 0.2)
		dot.size = Vector2(10, 10)
		dot.position = Vector2(-5, -5)
		b.add_child(dot)
	var label = Label.new()
	label.text = "Skeleton2D + Bone2D: hip torso head shoulder elbow wrist knee ankle"
	label.position = Vector2(240, 30)
	label.add_theme_font_size_override("font_size", 26)
	root2d.add_child(label)
	var frames = []
	for i in 24:
		var k = float(i) / 24.0
		var sw = sin(k * TAU * 2.0)
		sh_l.rotation = sw * 0.55
		sh_r.rotation = -sw * 0.55
		el_l.rotation = -0.5 - absf(sw) * 0.6
		el_r.rotation = 0.5 + absf(sw) * 0.6
		knee_l.rotation = sw * 0.6
		knee_r.rotation = -sw * 0.6
		ank_l.rotation = -sw * 0.35
		ank_r.rotation = sw * 0.35
		head.rotation = sw * 0.08
		torso.rotation = sw * 0.05
		skel.position.x = 300.0 + k * 680.0
		skel.position.y = 620.0 - absf(sw) * 14.0
		await create_timer(0.05).timeout
		await RenderingServer.frame_post_draw
		var img = root.get_texture().get_image()
		img.save_png(OS.get_cmdline_user_args()[0] + "/frame_%02d.png" % i)
	print("RIG FRAMES DONE bones=13")
	quit()
