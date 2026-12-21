class_name AnimProfiles
extends RefCounted
## Animation / attack profiles for Fantasy Battle Chess (Ultimate upgrade,
## staged weapon choreography upgraded v3.3.0: all eight pawn weapons
## (spear/sword proof + crossbow/axe/dagger/mace/halberd complete in
## main.gd pose choreography; sequences below are the rig fallback),
## draw/raise/strike/follow-
## through per weapon, anticipation holds, weight shifts in node motion).
##
## WHY THE ANGLE LIMITS EXIST (measured, not guessed): the characters are 2D
## cutout layers on a Skeleton2D rig (see main.gd _spawn_piece). Rotating a
## joint past its safe limit tears the layer slab away from the body - the old
## attacks used shoulder angles up to 2.4-6.0 rad and the characters visibly
## fragmented (verification-evidence/VERIFICATION-REPORT-AR.md section 3).
## Layers were regenerated with joint overlap caps/discs/underpaint
## (tools-ultimate/characters/gen_layers_v2.py) and every limit below was
## checked visually at the limit pose. Big motion is therefore expressed as
## NODE motion (lunge / jump / pitch / yaw / squash in each step's "node"
## dict), never by breaking a joint.
##
## INTEGRATION (main.gd, not done here):
##   var AP = preload("res://ultimate/anim_profiles.gd")
##   # per-frame states (idle/walk/run): phase = seconds * speed
##   var pose = AP.state_pose("idle", phase, AP.class_of(tex_name))
##   for bn in pose: bones[bn].rotation = pose[bn]
##   # attacks: play the step list; each step is
##   # {pose, dur, ease, node:{forward,up,pitch,yaw,squash}, sfx, fx,
##   #  projectile:{kind,speed,arc,color,trail,radius,from_height} or {}}
##   for step in AP.attack_sequence(profile):
##       _pose_bones(attacker, step.pose, step.dur)   # existing helper
##       # tween attacker.position/rotation/scale by step.node relative to
##       # the strike position, play step.sfx, spawn step.projectile from
##       # attacker + (0, from_height, 0) to the victim over
##       # distance / projectile.speed seconds with sin arc = projectile.arc,
##       # then await step.dur. "fx" names an effect for _burst/_shockwave:
##       # "burst" | "shockwave" | "both" | "shake" | "".
##   All poses returned here are already inside SAFE_LIMITS; clamp_pose()
##   is provided for any hand-authored pose.
##
## PAWN WEAPON TRUTH (documented mismatch): main.gd PAWN_VARIANTS labels
## index 1 "archer", 3 "spear", 5 "mace", 6 "crossbow", 7 "mage", but the
## actual sprites are 1=spear+shield, 3=bow, 5=crossbow, 6=mace,
## 7=halberd (long spear). PAWN_WEAPONS below maps index -> real weapon and
## profile_for_pawn() returns the matching attack profile, so the archer
## shoots arrows and the halberdier thrusts. Identity/art is unchanged;
## only the label->profile mapping is corrected. "mage" is kept as an alias
## profile (cast) for compatibility; no pawn sprite is a mage.

# ---------------------------------------------------------------- limits ---
# Radians. hip must stay 0 (rotates legs+base), torso <= 0.10 (body/cape/
# arms shear off the legs above that), head moves only the hair layer.
# ankle has no layer attached in main.gd, so it is visually inert: limit 0.
# Limits re-measured after the v3 layer regeneration (cloth pixels moved
# to the cape/torso layer, component cleanup - gen_layers_v3.py): at the
# old limits (shoulder 0.45-0.50, elbow 0.50) cape/sleeve slabs visibly
# detached from the kings/queen/bow pawn at real attack angles. The values
# below are the largest at which no detached cape shard appears in the
# extreme windup/strike pose of any of the 26 characters (pose sheet in
# tools-ultimate/fixes/shots/attack-poses-all26.png); big motion stays in
# node lunge/leap/pitch/yaw. Residual honest seam: weapon/shield edge
# strips still rotate as one slab around the wrist on some pawns.
const SAFE_LIMITS := {
	"hip": 0.0, "torso": 0.10, "head": 0.14,
	"elbow_left": 0.10, "elbow_right": 0.10,
	"wrist_left": 0.16, "wrist_right": 0.16,
	"ankle_left": 0.0, "ankle_right": 0.0,
}
# Per-class shoulder/knee limits (robes/dresses/horse/tower tear earlier).
const CLASS_LIMITS := {
	"armored": {"shoulder": 0.34, "knee": 0.34},  # king is "caped"
	"caped":   {"shoulder": 0.30, "knee": 0.30},  # kings
	"robed":   {"shoulder": 0.28, "knee": 0.16},  # queen, bishop (dress/robe)
	"knight":  {"shoulder": 0.28, "knee": 0.10},  # rider + horse in one sprite
	"rook":    {"shoulder": 0.27, "knee": 0.12},  # tower / armoured fortress
}
const NET_WEAPON_LIMIT := 0.52  # |shoulder+elbow+wrist| per side

const PAWN_WEAPONS := ["sword", "spear", "axe", "bow",
		"dagger", "crossbow", "mace", "halberd"]
const PAWN_PROFILES := ["slash", "spear", "axe", "bow",
		"fast", "crossbow", "mace", "halberd"]
# Required weapon set (Johnson): sword, spear, axe, bow, dagger, crossbow,
# mace, long spear (= halberd sprite). All eight are present in the art.

static func class_of(tex_name: String) -> String:
	if tex_name.contains("king"): return "caped"
	if tex_name.contains("queen") or tex_name.contains("bishop"): return "robed"
	if tex_name.contains("knight"): return "knight"
	if tex_name.contains("rook"): return "rook"
	return "armored"

static func profile_for_pawn(pawn_index: int) -> String:
	return PAWN_PROFILES[clampi(pawn_index, 0, 7)]

static func limit_for(bone: String, cls: String) -> float:
	if bone.begins_with("shoulder"):
		return CLASS_LIMITS.get(cls, CLASS_LIMITS["armored"])["shoulder"]
	if bone.begins_with("knee"):
		return CLASS_LIMITS.get(cls, CLASS_LIMITS["armored"])["knee"]
	return SAFE_LIMITS.get(bone, 0.0)

static func clamp_pose(pose: Dictionary, cls: String) -> Dictionary:
	var out := {}
	for bn in pose:
		var lim := limit_for(bn, cls)
		out[bn] = clampf(float(pose[bn]), -lim, lim)
	# keep the weapon from swinging past its net limit on either side
	for side in ["left", "right"]:
		var net: float = out.get("shoulder_" + side, 0.0) \
				+ out.get("elbow_" + side, 0.0) + out.get("wrist_" + side, 0.0)
		if absf(net) > NET_WEAPON_LIMIT and out.has("wrist_" + side):
			out["wrist_" + side] = clampf(
					out["wrist_" + side] - (net - signf(net) * NET_WEAPON_LIMIT),
					-SAFE_LIMITS["wrist_left"], SAFE_LIMITS["wrist_left"])
	return out

# ---------------------------------------------------------------- states ---
## Looping states. phase in radians (advance by delta * speed).
## Returns a full pose dict (all bones) inside safe limits.
static func state_pose(state: String, phase: float, cls: String) -> Dictionary:
	var sh: float = CLASS_LIMITS.get(cls, CLASS_LIMITS["armored"])["shoulder"]
	var kn: float = CLASS_LIMITS.get(cls, CLASS_LIMITS["armored"])["knee"]
	var p := {"hip": 0.0, "torso": 0.0, "head": 0.0,
		"shoulder_left": 0.0, "shoulder_right": 0.0,
		"elbow_left": 0.0, "elbow_right": 0.0,
		"wrist_left": 0.0, "wrist_right": 0.0,
		"knee_left": 0.0, "knee_right": 0.0,
		"ankle_left": 0.0, "ankle_right": 0.0}
	match state:
		"idle":  # breathing chest, slow head look-around, hands/cape sway
			var s := sin(phase)
			var look := sin(phase * 0.37)  # slower gaze drift than breath
			p["torso"] = s * 0.034 + look * 0.012
			p["head"] = sin(phase + 0.6) * -0.040 + look * 0.075
			p["shoulder_left"] = s * 0.060 + look * 0.020
			p["shoulder_right"] = s * -0.060 + look * 0.020
			p["elbow_left"] = sin(phase + 0.4) * 0.055
			p["elbow_right"] = sin(phase + 0.4) * -0.055
			p["wrist_left"] = sin(phase + 0.9) * 0.050
			p["wrist_right"] = sin(phase + 0.9) * -0.050
			p["knee_left"] = 0.018 + s * 0.012  # weight shift leg to leg
			p["knee_right"] = -0.018 + s * 0.012
		"walk":
			var s := sin(phase)
			p["knee_left"] = s * kn * 0.85
			p["knee_right"] = -s * kn * 0.85
			p["shoulder_left"] = -s * sh * 0.62
			p["shoulder_right"] = s * sh * 0.62
			p["elbow_left"] = -0.22 - absf(s) * 0.18
			p["elbow_right"] = 0.22 + absf(s) * 0.18
			p["torso"] = s * 0.045
			p["head"] = -s * 0.05
			p["wrist_left"] = s * 0.13 + cos(phase) * 0.05
			p["wrist_right"] = -s * 0.13 - cos(phase) * 0.05
		"run":  # bigger swing + forward lean; node bob is the integrator's
			var s := sin(phase)
			p["knee_left"] = s * kn
			p["knee_right"] = -s * kn
			p["shoulder_left"] = -s * sh * 0.9
			p["shoulder_right"] = s * sh * 0.9
			p["elbow_left"] = -0.38 - absf(s) * 0.22
			p["elbow_right"] = 0.38 + absf(s) * 0.22
			p["torso"] = 0.08 + s * 0.04
			p["head"] = -0.08 - s * 0.04
			p["wrist_left"] = s * 0.19 + cos(phase) * 0.07
			p["wrist_right"] = -s * 0.19 - cos(phase) * 0.07
		"victory":  # arms raised within limits; integrator adds node jumps
			var s := absf(sin(phase))
			p["shoulder_left"] = sh * (0.55 + 0.45 * s)
			p["shoulder_right"] = -sh * (0.55 + 0.45 * s)
			p["elbow_left"] = 0.20 * s
			p["elbow_right"] = -0.20 * s
			p["head"] = -0.12 * s
			p["torso"] = -0.05 * s
			p["knee_left"] = kn * 0.35 * (1.0 - s)
			p["knee_right"] = -kn * 0.35 * (1.0 - s)
		"cast":  # staff arm raised, counter-rotated elbow keeps staff upright
			var s := 0.5 + 0.5 * sin(phase)
			p["shoulder_left"] = sh * (0.65 + 0.35 * s)
			p["elbow_left"] = -0.28 * s
			p["wrist_left"] = 0.12 * sin(phase * 2.0)
			p["shoulder_right"] = -sh * 0.55
			p["elbow_right"] = -0.18
			p["head"] = -0.10
			p["torso"] = -0.05
		"jump":  # airborne tuck (phase 0..PI over the leap): crouch->tuck->land
			var k := clampf(phase / PI, 0.0, 1.0)
			var air := sin(k * PI)
			p["knee_left"] = kn * (0.85 * air + 0.45 * (1.0 - air) * (1.0 - k))
			p["knee_right"] = -kn * (0.65 * air + 0.45 * (1.0 - air) * k)
			p["shoulder_left"] = sh * 0.75 * air
			p["shoulder_right"] = -sh * 0.75 * air
			p["elbow_left"] = 0.24 * air
			p["elbow_right"] = -0.24 * air
			p["torso"] = lerpf(0.09, -0.04, air)
			p["head"] = lerpf(0.05, -0.09, air)
		"turn":  # anticipation twist before facing a new direction
			var s2 := sin(clampf(phase, 0.0, PI))
			p["torso"] = 0.10 * s2
			p["head"] = -0.13 * s2
			p["shoulder_left"] = sh * 0.45 * s2
			p["shoulder_right"] = -sh * 0.45 * s2
			p["knee_left"] = kn * 0.35 * s2
			p["knee_right"] = -kn * 0.35 * s2
		"hit":  # one-shot recoil pose (phase ignored); node knockback added by caller
			p["torso"] = -0.10
			p["head"] = 0.14
			p["shoulder_left"] = sh * 0.8
			p["shoulder_right"] = -sh * 0.8
			p["elbow_left"] = 0.30
			p["elbow_right"] = -0.30
			p["knee_left"] = kn * 0.5
			p["knee_right"] = -kn * 0.5
		"death":  # slump pose; the fall itself is node rotation:x by the caller
			p["torso"] = 0.10
			p["head"] = 0.14
			p["shoulder_left"] = sh
			p["shoulder_right"] = -sh
			p["elbow_left"] = 0.35
			p["elbow_right"] = -0.35
			p["knee_left"] = kn * 0.7
			p["knee_right"] = -kn * 0.7
	return clamp_pose(p, cls)

## Suggested loop speeds (rad/s of phase) and node bob per state.
const STATE_MOTION := {
	"idle": {"speed": 2.4, "bob": 0.0},
	"walk": {"speed": 7.0, "bob": 0.03},
	"run": {"speed": 11.0, "bob": 0.09},
	"victory": {"speed": 5.0, "bob": 0.16},
	"cast": {"speed": 3.0, "bob": 0.06},
	"jump": {"speed": 3.4, "bob": 0.0},
	"turn": {"speed": 6.0, "bob": 0.0},
}

# --------------------------------------------------------------- attacks ---
## Projectile specs for ranged profiles. speed = world units/sec (integrator
## divides distance by it), arc = peak height of the sin arc, trail = fading
## ribbon/particles behind it, from_height = launch height above the node.
const PROJECTILES := {
	"queen":    {"kind": "lightning_bolt", "speed": 9.0, "arc": 0.55,
			"color": Color(0.65, 0.85, 1.0), "trail": "electric",
			"radius": 0.14, "from_height": 2.05},
	"magic":    {"kind": "arcane_orb", "speed": 6.5, "arc": 0.85,
			"color": Color(0.55, 0.75, 1.0), "trail": "sparkle",
			"radius": 0.17, "from_height": 2.0},
	"mage":     {"kind": "arcane_orb", "speed": 7.5, "arc": 0.45,
			"color": Color(0.75, 0.55, 1.0), "trail": "sparkle",
			"radius": 0.12, "from_height": 1.6},
	"bow":      {"kind": "arrow", "speed": 11.0, "arc": 0.70,
			"color": Color(1.0, 0.85, 0.45), "trail": "thin",
			"radius": 0.05, "from_height": 1.45},
	"crossbow": {"kind": "bolt", "speed": 16.0, "arc": 0.05,
			"color": Color(1.0, 0.88, 0.55), "trail": "thin",
			"radius": 0.045, "from_height": 1.30},
	# Pawn proof: spear pawn THROWS his spear from his own square; the
	# detailed spear flies, impacts, then returns to his hand (main.gd
	# _proof_spear). He never advances before the throw.
	"spear":    {"kind": "thrown_spear", "speed": 7.5, "arc": 0.50,
			"color": Color(1.0, 0.85, 0.45), "trail": "streak",
			"radius": 0.05, "from_height": 1.55},
}
## Ranged profiles strike from their own square (projectile travels, then
## the piece moves legally onto the captured square). Melee profiles lunge.
const RANGED := ["queen", "magic", "mage", "bow", "crossbow", "spear"]

static func _step(pose: Dictionary, dur: float, ease: String = "sine",
		node: Dictionary = {}, sfx: String = "", fx: String = "",
		projectile: Dictionary = {}) -> Dictionary:
	var n := {"forward": 0.0, "up": 0.0, "pitch": 0.0, "yaw": 0.0, "squash": 1.0}
	for k in node: n[k] = node[k]
	return {"pose": pose, "dur": dur, "ease": ease, "node": n,
			"sfx": sfx, "fx": fx, "projectile": projectile}

## Attack step list per profile. Poses are pre-clamped for the profile's
## class. Node offsets are relative to the strike position, forward = toward
## the victim. Total durations ~0.7-1.4 s.
static func attack_sequence(profile: String) -> Array:
	var cls := "armored"
	match profile:
		"king": cls = "caped"
		"queen", "magic", "mage": cls = "robed"
		"lance": cls = "knight"
		"rook": cls = "rook"
	var seq: Array = []
	match profile:
		"king":  # heavy royal cleave: slow raise, leap, slam + shockwave
			seq = [
				_step({"shoulder_left": 0.45, "shoulder_right": -0.45,
					"elbow_left": 0.28, "elbow_right": -0.28,
					"torso": -0.08, "head": -0.10,
					"knee_left": 0.18, "knee_right": -0.18}, 0.55, "sine_out",
					{"up": 0.06, "squash": 0.96}),
				_step({"shoulder_left": -0.32, "shoulder_right": 0.32,
					"elbow_left": -0.12, "elbow_right": 0.12,
					"torso": 0.10, "head": 0.08,
					"knee_left": 0.30, "knee_right": -0.30}, 0.18, "quad_in",
					{"forward": 0.34, "up": 0.30, "pitch": 0.30, "squash": 1.04},
					"slash"),
				_step({"torso": 0.06, "shoulder_left": -0.15,
					"shoulder_right": 0.15}, 0.30, "sine",
					{"forward": 0.34, "squash": 0.94}, "hit", "both"),
			]
		"queen":  # cast from her own square: gather, hover, raise, lightning
			seq = [
				_step({"shoulder_left": 0.16, "shoulder_right": -0.16,
					"elbow_left": 0.32, "elbow_right": -0.32,
					"head": 0.08}, 0.36, "sine_out", {"squash": 0.96}, "magic"),
				_step({"shoulder_left": 0.38, "elbow_left": -0.24,
					"shoulder_right": -0.26, "elbow_right": -0.18,
					"head": -0.10, "torso": -0.05}, 0.50, "sine_out",
					{"up": 0.28}, "magic"),
				_step({"shoulder_left": 0.16, "elbow_left": 0.12,
					"shoulder_right": -0.38, "elbow_right": 0.14,
					"head": 0.06, "torso": 0.06}, 0.16, "quad_in",
					{"up": 0.34, "pitch": 0.10}, "magic", "",
					PROJECTILES["queen"]),
				_step({"shoulder_left": 0.10, "shoulder_right": -0.10,
					"head": 0.0, "torso": 0.0}, 0.35, "sine",
					{"up": 0.10}, "hit", "burst"),
			]
		"magic":  # bishop: gather -> staff raised -> orb arcs onto victim
			seq = [
				_step({"shoulder_left": 0.14, "shoulder_right": -0.14,
					"elbow_left": 0.30, "elbow_right": -0.30,
					"head": 0.08, "torso": 0.05}, 0.34, "sine_out",
					{"squash": 0.96}, "magic"),
				_step({"shoulder_left": 0.38, "elbow_left": -0.22,
					"head": -0.10, "torso": -0.06}, 0.50, "sine_out",
					{"up": 0.05}, "magic"),
				_step({"shoulder_left": 0.20, "elbow_left": 0.05,
					"head": 0.05, "torso": 0.05}, 0.18, "quad_in",
					{"pitch": 0.08}, "magic", "", PROJECTILES["magic"]),
				_step({"shoulder_left": 0.0, "torso": 0.0}, 0.30, "sine",
					{}, "hit", "both"),
			]
		"mage":  # alias cast (no mage pawn sprite; kept for compatibility)
			seq = [
				_step({"shoulder_left": 0.34, "shoulder_right": -0.34,
					"elbow_left": 0.30, "elbow_right": -0.30,
					"head": -0.08}, 0.40, "sine_out", {"up": 0.08}, "magic"),
				_step({"shoulder_left": 0.15, "shoulder_right": -0.15,
					"torso": 0.06}, 0.15, "quad_in", {"pitch": 0.08},
					"magic", "", PROJECTILES["mage"]),
				_step({"torso": 0.0}, 0.28, "sine", {}, "hit", "burst"),
			]
		"lance":  # knight: gallop leap with the horse, lance thrust at apex
			seq = [
				_step({"shoulder_right": -0.32, "elbow_right": 0.14,
					"torso": -0.06, "head": -0.08}, 0.28, "sine_out",
					{"forward": -0.12, "squash": 0.95}),
				_step({"shoulder_right": 0.28, "elbow_right": -0.10,
					"torso": 0.08, "head": 0.06}, 0.30, "quad_in",
					{"forward": 0.46, "up": 0.42, "pitch": 0.22}, "slash"),
				_step({"shoulder_right": 0.05, "torso": 0.02}, 0.32, "sine",
					{"forward": 0.40}, "hit", "burst"),
			]
		"rook":  # fortress slam: crouch, leap, ground-shaking landing
			seq = [
				_step({"knee_left": 0.12, "knee_right": -0.12,
					"shoulder_left": -0.22, "shoulder_right": 0.22,
					"torso": 0.08}, 0.40, "sine_out", {"squash": 0.90}),
				_step({"shoulder_left": 0.28, "shoulder_right": -0.28,
					"torso": -0.06, "head": -0.08}, 0.26, "quad_out",
					{"forward": 0.30, "up": 0.55, "squash": 1.05}, "slash"),
				_step({"knee_left": 0.12, "knee_right": -0.12,
					"shoulder_left": -0.18, "shoulder_right": 0.18,
					"torso": 0.10}, 0.16, "quad_in",
					{"forward": 0.38, "squash": 0.92}, "hit", "both"),
			]
		"slash":  # sword pawn proof: raise -> coil -> dash slash -> follow
			seq = [
				_step({"shoulder_right": -0.34, "elbow_right": -0.10,
					"wrist_right": -0.16, "shoulder_left": 0.20,
					"torso": -0.06, "head": -0.04,
					"knee_left": 0.28, "knee_right": -0.28}, 0.28, "sine_out",
					{"forward": -0.05, "squash": 0.97}),
				_step({"shoulder_right": -0.34, "elbow_right": 0.10,
					"wrist_right": -0.16, "shoulder_left": 0.30,
					"torso": -0.10, "head": -0.06,
					"knee_left": 0.34, "knee_right": -0.34}, 0.20, "sine_out",
					{"forward": -0.16, "squash": 0.94}),
				_step({"shoulder_right": 0.34, "elbow_right": -0.10,
					"wrist_right": 0.16, "shoulder_left": -0.24,
					"torso": 0.10, "head": 0.08,
					"knee_left": 0.34, "knee_right": -0.34}, 0.15, "quad_in",
					{"forward": 0.55, "pitch": 0.18}, "slash", "burst"),
				_step({"shoulder_right": 0.24, "elbow_right": 0.10,
					"torso": 0.07, "knee_left": 0.30,
					"knee_right": -0.30}, 0.22, "quad_out",
					{"forward": 0.68, "pitch": 0.08}, "hit", "burst"),
				_step({"shoulder_right": 0.02, "torso": 0.0}, 0.26, "sine",
					{"forward": 0.40}, "", ""),
			]
		"spear":  # spear pawn proof: raise -> coil -> THROW -> catch -> recover
			seq = [
				_step({"shoulder_right": -0.34, "elbow_right": -0.10,
					"shoulder_left": 0.34, "elbow_left": 0.10,
					"torso": -0.04, "head": -0.04,
					"knee_left": 0.28, "knee_right": -0.28}, 0.30, "sine_out",
					{"forward": -0.06, "squash": 0.97}),
				_step({"shoulder_right": -0.34, "elbow_right": 0.10,
					"wrist_right": -0.16, "shoulder_left": 0.34,
					"torso": -0.10, "head": -0.06,
					"knee_left": 0.34, "knee_right": -0.34}, 0.42, "sine_out",
					{"forward": -0.20, "squash": 0.94}),
				_step({"shoulder_right": 0.34, "elbow_right": -0.10,
					"shoulder_left": -0.20, "torso": 0.10, "head": 0.08,
					"knee_left": 0.34, "knee_right": -0.34}, 0.45, "quad_in",
					{"forward": 0.24, "pitch": 0.14}, "slash", "",
					PROJECTILES["spear"]),
				_step({"shoulder_right": -0.20, "elbow_right": -0.10,
					"torso": 0.04}, 0.38, "sine",
					{"forward": 0.10}, "hit", "burst"),
				_step({"shoulder_right": 0.02, "torso": 0.0}, 0.24, "sine",
					{"forward": 0.0}),
			]
		"axe":  # axe pawn complete: grip -> heavy raise -> trembling hold -> chop -> follow -> recover
			seq = [
				_step({"shoulder_left": 0.22, "shoulder_right": -0.22,
					"elbow_left": 0.30, "elbow_right": -0.30,
					"torso": 0.05, "knee_left": 0.24, "knee_right": -0.24},
					0.22, "sine_out", {"forward": -0.06, "squash": 0.94}),
				_step({"shoulder_left": 0.50, "shoulder_right": -0.50,
					"elbow_left": 0.24, "elbow_right": -0.24,
					"torso": -0.09, "head": -0.08,
					"knee_left": 0.20, "knee_right": -0.20}, 0.50, "sine_out",
					{"up": 0.05, "squash": 0.96}),
				_step({"shoulder_left": 0.52, "shoulder_right": -0.52,
					"torso": -0.10, "head": -0.09}, 0.16, "sine",
					{"up": 0.07, "squash": 0.97}),  # trembling hold at apex
				_step({"shoulder_left": -0.38, "shoulder_right": 0.38,
					"torso": 0.10, "head": 0.10,
					"knee_left": 0.32, "knee_right": -0.32}, 0.16, "quad_in",
					{"forward": 0.34, "up": 0.22, "pitch": 0.28}, "slash"),
				_step({"torso": 0.05, "shoulder_left": -0.12,
					"shoulder_right": 0.12}, 0.28, "sine",
					{"forward": 0.34, "squash": 0.94}, "hit", "both"),
			]
		"bow":  # archer pawn: raise bow -> draw -> aim hold -> loose arrow
			seq = [
				_step({"shoulder_right": -0.34, "elbow_right": 0.02,
					"shoulder_left": 0.10, "head": 0.06, "torso": -0.03},
					0.28, "sine_out", {"up": 0.03}),
				_step({"shoulder_right": -0.40, "elbow_right": 0.08,
					"shoulder_left": 0.30, "elbow_left": 0.48,
					"head": 0.10, "torso": -0.05}, 0.45, "sine_out",
					{}, "slash"),
				_step({"shoulder_right": -0.41, "elbow_right": 0.06,
					"shoulder_left": 0.31, "elbow_left": 0.49,
					"head": 0.11, "torso": -0.05}, 0.18, "sine",
					{"squash": 0.99}),  # aim hold, breath steady
				_step({"shoulder_right": -0.42, "elbow_right": 0.04,
					"shoulder_left": -0.18, "elbow_left": -0.12,
					"head": 0.08}, 0.10, "quad_in", {"pitch": 0.05},
					"slash", "", PROJECTILES["bow"]),
				_step({"shoulder_right": -0.10, "shoulder_left": 0.0,
					"torso": 0.0}, 0.30, "sine", {}, "hit", "burst"),
			]
		"fast":  # dagger pawn complete: crouch -> blink slash -> backhand -> final thrust -> recover
			seq = [
				_step({"shoulder_right": -0.34, "torso": 0.09, "head": 0.09,
					"knee_left": 0.36, "knee_right": -0.36}, 0.16, "sine_out",
					{"forward": -0.10, "squash": 0.90}),
				_step({"shoulder_right": -0.48, "torso": -0.08,
					"knee_left": 0.34, "knee_right": -0.34,
					"head": 0.08}, 0.10, "quad_out",
					{"forward": 0.30, "yaw": 0.5}, "slash"),
				_step({"shoulder_right": 0.45, "torso": 0.10,
					"head": -0.06}, 0.09, "quad_in",
					{"forward": 0.38, "yaw": -0.5}, "slash", "burst"),
				_step({"shoulder_right": -0.48, "torso": -0.08}, 0.10,
					"quad_out", {"forward": 0.30, "up": 0.30, "yaw": 0.4},
					"slash"),
				_step({"shoulder_right": 0.45, "torso": 0.10,
					"knee_left": 0.36, "knee_right": -0.36}, 0.11, "quad_in",
					{"forward": 0.42, "pitch": 0.20}, "hit", "burst"),
			]
		"mace":  # mace pawn complete: crouch grip -> windmill windup -> hold -> ground slam -> recover
			seq = [
				_step({"shoulder_right": -0.28, "elbow_right": 0.26,
					"torso": 0.07, "knee_left": 0.32, "knee_right": -0.32},
					0.20, "sine_out", {"squash": 0.92}),
				_step({"shoulder_right": -0.50, "elbow_right": -0.35,
					"wrist_right": -0.25, "torso": -0.08}, 0.16, "sine",
					{"yaw": 0.8}, "slash"),
				_step({"shoulder_right": 0.45, "elbow_right": 0.30,
					"wrist_right": 0.20, "torso": 0.08}, 0.16, "sine",
					{"yaw": 1.6}, "slash"),
				_step({"shoulder_right": -0.50, "elbow_right": -0.35,
					"wrist_right": -0.25, "torso": -0.08}, 0.16, "sine",
					{"yaw": 2.4, "up": 0.12}, "slash"),
				_step({"shoulder_right": 0.40, "torso": 0.10,
					"knee_left": 0.34, "knee_right": -0.34}, 0.15, "quad_in",
					{"forward": 0.36, "pitch": 0.24, "yaw": 3.14159},
					"hit", "both"),
			]
		"crossbow":  # crossbow pawn complete: crank load -> draw string -> aim hold -> bolt -> recover
			seq = [
				_step({"shoulder_left": 0.18, "shoulder_right": -0.18,
					"elbow_left": 0.34, "elbow_right": -0.34,
					"torso": 0.08, "head": 0.10}, 0.34, "sine",
					{"squash": 0.95}),
				_step({"shoulder_left": 0.30, "shoulder_right": -0.32,
					"elbow_left": 0.28, "elbow_right": -0.28,
					"head": 0.10, "torso": 0.05}, 0.65, "sine_out"),
				_step({"shoulder_left": 0.26, "shoulder_right": -0.28,
					"torso": 0.02}, 0.08, "quad_in",
					{"forward": -0.14, "pitch": -0.06}, "slash", "",
					PROJECTILES["crossbow"]),
				_step({"shoulder_left": 0.05, "shoulder_right": -0.05,
					"torso": 0.0}, 0.30, "sine", {}, "hit", "burst"),
			]
		"halberd":  # long-spear pawn complete: brace plant -> pull-back -> long thrust -> recoil -> recover
			seq = [
				_step({"shoulder_right": -0.26, "shoulder_left": 0.22,
					"torso": -0.04, "knee_left": 0.30, "knee_right": -0.30},
					0.20, "sine_out", {"forward": 0.06, "squash": 0.95}),
				_step({"shoulder_right": -0.48, "elbow_right": 0.20,
					"shoulder_left": 0.38, "torso": -0.09,
					"head": -0.06}, 0.42, "sine_out",
					{"forward": -0.14, "squash": 0.96}),
				_step({"shoulder_right": 0.34, "elbow_right": -0.08,
					"shoulder_left": -0.20, "torso": 0.10,
					"knee_left": 0.38, "knee_right": -0.38}, 0.15, "quad_in",
					{"forward": 0.55, "pitch": 0.20}, "slash"),
				_step({"shoulder_right": 0.08, "torso": 0.03}, 0.30, "sine",
					{"forward": 0.46}, "hit", "burst"),
			]
		_:
			seq = [_step({"shoulder_right": -0.40, "torso": -0.06}, 0.25),
				_step({"shoulder_right": 0.35, "torso": 0.08}, 0.15,
					"quad_in", {"forward": 0.32}, "hit", "burst")]
	for step in seq:
		step["pose"] = clamp_pose(step["pose"], cls)
	return seq

static func is_ranged(profile: String) -> bool:
	return profile in RANGED

static func projectile_for(profile: String) -> Dictionary:
	return PROJECTILES.get(profile, {})
