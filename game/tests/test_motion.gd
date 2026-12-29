extends SceneTree
## How the character moves, measured on the bare floor of motion_stage.gd: feet that stand do not slide, joints bend only the way they can,
## nothing jumps between two frames, and each move does what it is there for.
const Stage = preload("res://tests/motion_stage.gd")
const Avatar = preload("res://body/avatar.gd")
## Metres a standing foot may creep, and degrees a bone may turn in one frame (a cast is allowed to be quicker).
const SLIDE := 0.05
const TURN := 38.0
const TURN_CAST := 75.0
const CASTS := ["heat", "push", "both", "refused", "heat_run"]
const KNEE := Vector2(-1.0, 158.0)
const NECK := 88.0
## Metres a sole may go into flat ground.
const SUNK := 0.035
const FLAT := ["idle", "walk", "run", "sprint", "turn", "turn_sprint", "weave", "jump", "jump_run", "fall", "sit", "heat", "push", "both", "refused", "heat_run", "dig", "fill", "pick_up", "hold", "pushed"]
var checks := 0
var failures: Array[String] = []
var stage
var steps: Array = []
var _seen := {}

func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures.append(what)
		push_error("FAIL " + what)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	stage = Stage.new()
	root.add_child(stage)
	stage.avatar.footstep.connect(func(left: bool, at: Vector3, ground: Object, strength: float) -> void: steps.append({"left": left, "at": at, "ground": ground, "strength": strength, "time": stage.time}))
	for move: String in Stage.MOVES:
		if move != "idle_long": await _measure(move)
	await _landings()
	await _stopping()
	await _air()
	await _hands()
	await _resting()
	await _mixing()
	await _cloth()
	print("Motion suite: %d checks, %d failures" % [checks, failures.size()])
	for line in failures: print("  - ", line)
	quit(1 if failures else 0)

func _bone(name: String) -> Transform3D:
	var skeleton: Skeleton3D = stage.avatar.body.skeleton()
	return skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(name))

## The point of the sole under the ball of a foot, which is what stands on the ground when the heel is up.
func _sole(side: String) -> Vector3:
	var skeleton: Skeleton3D = stage.avatar.body.skeleton()
	var ankle := skeleton.get_bone_global_rest(skeleton.find_bone("foot_" + side)).origin
	var under := skeleton.get_bone_global_rest(skeleton.find_bone("ball_" + side)).origin - ankle
	under.y = -ankle.y - skeleton.get_meta("lift", 0.0)
	return _bone("foot_" + side) * under

# ------------------------------------------------------------------ what holds for every move

func _measure(move: String) -> void:
	_seen = {"slid": 0.0, "slid_at": 0, "turned": 0.0, "bone": "", "when": 0, "knee": Vector2(999, -999), "neck": 0.0, "sunk": 0.0, "last": {}, "stood": {}, "finite": true}
	await stage.play(move, _look)
	var most := TURN_CAST if move in CASTS else TURN
	if OS.get_environment("MOTION_TABLE") != "":
		print("%-12s slid %.3f  turned %5.1f (%s, frame %d)  knee %4.0f..%4.0f  neck %3.0f  sunk %.3f  slid at %d" % [move, _seen.slid, _seen.turned, _seen.bone, _seen.when, _seen.knee.x, _seen.knee.y, _seen.neck, _seen.sunk, _seen.slid_at])
	check(_seen.finite, move + ": every bone has a place")
	check(_seen.slid < SLIDE, "%s: a foot that stands does not slide (%.3f m)" % [move, _seen.slid])
	check(_seen.turned < most, "%s: no bone jumps (%s turns %.0f degrees at frame %d)" % [move, _seen.bone, _seen.turned, _seen.when])
	check(_seen.knee.x > KNEE.x and _seen.knee.y < KNEE.y and _seen.neck < NECK, "%s: joints stay within what a body can (knee %.0f to %.0f, neck %.0f)" % [move, _seen.knee.x, _seen.knee.y, _seen.neck])
	if move in FLAT: check(_seen.sunk < SUNK, "%s: no foot goes into the ground (%.3f m)" % [move, _seen.sunk])

func _look(frame: int) -> void:
	var skeleton: Skeleton3D = stage.avatar.body.skeleton()
	for side: String in ["l", "r"]:
		var ball := _sole(side)
		if stage.avatar.motion.FootDown(side == "l") and stage.player.is_on_floor() and stage.avatar.seated() == 0.0:
			if not _seen.stood.has(side): _seen.stood[side] = ball
			var slid := Vector2(ball.x - _seen.stood[side].x, ball.z - _seen.stood[side].z).length()
			if slid > _seen.slid:
				_seen.slid = slid
				_seen.slid_at = frame
		else: _seen.stood.erase(side)
		var thigh := _bone("thigh_" + side).origin
		var calf := _bone("calf_" + side).origin
		var foot := _bone("foot_" + side).origin
		var bend := rad_to_deg((calf - thigh).angle_to(foot - calf))
		_seen.knee = Vector2(minf(_seen.knee.x, bend), maxf(_seen.knee.y, bend))
		if stage.player.is_on_floor(): _seen.sunk = maxf(_seen.sunk, stage.player.global_position.y - Avatar.FEET - ball.y)
	_seen.neck = maxf(_seen.neck, rad_to_deg(_bone("head").basis.get_rotation_quaternion().angle_to(_bone("spine_03").basis.get_rotation_quaternion())))
	for b in skeleton.get_bone_count():
		var turn := skeleton.get_bone_pose_rotation(b)
		if not skeleton.get_bone_global_pose(b).is_finite(): _seen.finite = false
		if frame > 2 and _seen.last.has(b):
			var by := rad_to_deg(turn.angle_to(_seen.last[b]))
			if by > _seen.turned:
				_seen.turned = by
				_seen.bone = skeleton.get_bone_name(b)
				_seen.when = frame
		_seen.last[b] = turn

# ------------------------------------------------------------------ what single moves are there for

func _hips() -> float: return _bone("pelvis").origin.y - stage.player.global_position.y

func _landings() -> void:
	var lowest := {"jump": 9.0, "fall": 9.0}
	var stood := 0.0
	for move: String in lowest:
		steps.clear()
		await stage.play(move, func(_frame: int) -> void:
			if stage.player.is_on_floor() and stage.time > 0.5: lowest[move] = minf(lowest[move], _hips()))
		stood = _hips()
		check(stood - lowest[move] > 0.04, move + ": the knees take the landing")
		check(steps.any(func(step: Dictionary) -> bool: return step.strength > (0.3 if move == "jump" else 0.9)), move + ": and it is heard")
	check(lowest.jump - lowest.fall > 0.25, "a high fall goes far lower than a jump")

func _stopping() -> void:
	steps.clear()
	var ahead := [0.0]
	var lean := [0.0]
	await stage.play("sprint", func(_frame: int) -> void:
		if stage.time > 1.0 and stage.time < 2.4: lean[0] = maxf(lean[0], -_bone("spine_03").basis.y.z)
		if stage.time > 2.5: ahead[0] = maxf(ahead[0], stage.player.global_position.z - minf(_bone("ball_l").origin.z, _bone("ball_r").origin.z)))
	check(ahead[0] > 0.30, "a sprint is caught on a foot set out ahead (%.2f m)" % ahead[0])
	check(lean[0] > 0.35, "a sprint leans into its way")
	var run: Array = steps.filter(func(step: Dictionary) -> bool: return step.time > 1.0 and step.time < 2.4)
	check(run.size() >= 4 and run.size() <= 9, "feet are heard as often as they come down (%d)" % run.size())
	var turns := true
	for i in range(1, run.size()): turns = turns and run[i].left != run[i - 1].left
	check(turns, "left and right by turns")
	check(run.all(func(step: Dictionary) -> bool: return step.ground is StaticBody3D and step.strength > 0.6), "with the ground they came down on and their strength")

func _air() -> void:
	var knee := [0.0]
	await stage.play("jump_run", func(_frame: int) -> void:
		if not stage.player.is_on_floor() and stage.time > 1.25 and stage.time < 1.5: knee[0] = maxf(knee[0], maxf(_bone("calf_l").origin.y, _bone("calf_r").origin.y) - _bone("pelvis").origin.y))
	check(knee[0] > -0.12, "a running jump drives a knee up (%.2f m from the hips)" % knee[0])

func _hands() -> void:
	stage.home()
	stage.avatar.act("refused")
	for i in 20:
		await physics_frame
		stage.step(Vector3.ZERO, false)
	check((stage.avatar.hand() - stage.avatar.chest()).length() < 0.55, "a refused cast draws the hand back")
	var thing := Node3D.new()
	stage.add_child(thing)
	for kind: String in [Avatar.LANTERN, Avatar.TOOL]:
		stage.home()
		stage.avatar.give(kind, thing)
		for i in 40:
			await physics_frame
			stage.step(Vector3(0, 0, -1), false)
		var side := -1 if kind == Avatar.LANTERN else 1
		check(thing.global_position.distance_to(stage.avatar.hand(side)) < 0.01, kind + ": the thing goes with the hand")
	stage.avatar.give("")
	for i in 60:
		await physics_frame
		stage.step(Vector3.ZERO, false)
	check(stage.avatar.hand(-1).y < stage.avatar.chest().y - 0.3 and stage.avatar.hand().y < stage.avatar.chest().y - 0.3, "and without a thing the arms are free again")
	thing.free()
	var straight := _bone("spine_03").basis.y
	stage.home()
	for i in 30:
		await physics_frame
		stage.step(Vector3.ZERO, false)
	straight = _bone("spine_03").basis.y
	stage.avatar.shove(Vector3(5, 0, 0))
	var bent := 0.0
	for i in 20:
		await physics_frame
		stage.step(Vector3.ZERO, false)
		bent = maxf(bent, _bone("spine_03").basis.y.x - straight.x)
	check(bent > 0.12, "a push from outside bends him its way (%.2f)" % bent)

func _resting() -> void:
	stage.home()
	var moments := 0
	var on := false
	for i in 60 * 34:
		if i % 4 == 0: await physics_frame
		stage.step(Vector3.ZERO, false)
		var now: float = stage.avatar.motion.Resting
		if now > 0.9 and not on: moments += 1
		on = now > 0.9 if not on else now > 0.1
	check(moments == 2, "standing long, he does two different small things (%d)" % moments)
	stage.home()
	for i in 60 * 10:
		if i % 4 == 0: await physics_frame
		stage.step(Vector3.ZERO, false)
	check(stage.avatar.motion.Resting > 0.5, "the first after nine seconds")
	for i in 12:
		await physics_frame
		stage.step(Vector3(0, 0, -1), false)
	check(stage.avatar.motion.Resting < 0.05, "and walking ends it at once")

func _mixing() -> void:
	stage.home()
	for i in 40:
		await physics_frame
		stage.step(Vector3(0, 0, -1), false)
	stage.avatar.act("heat")
	var feet := {}
	var out := 0.0
	for i in 36:
		await physics_frame
		stage.step(Vector3(0, 0, -1), false)
		if i < 18: out = maxf(out, (stage.avatar.hand() - stage.avatar.chest()).dot(Vector3.FORWARD))
		for left: bool in [true, false]: feet[[left, stage.avatar.motion.FootDown(left)]] = true
	check(out > 0.45 and feet.size() == 4, "he casts while his legs run on")

## A body with a few hanging bones, as the traveller's has: they follow late, stay whole and come to rest.
func _cloth() -> void:
	var skeleton: Skeleton3D = stage.avatar.body.skeleton()
	var head := skeleton.find_bone("head")
	var before := head
	for i in 3:
		var bone := skeleton.add_bone("hair_test_%d" % i)
		skeleton.set_bone_parent(bone, before)
		skeleton.set_bone_rest(bone, Transform3D(Basis.IDENTITY, Vector3(0, 0.05 if i == 0 else -0.09, -0.12 if i == 0 else 0.0)))
		before = bone
	stage.avatar._take_skeleton()
	stage.home()
	for i in 60:
		await physics_frame
		stage.step(Vector3.ZERO, false)
	var name := "hair_test_2"
	var rest: Vector3 = _bone("head").affine_inverse() * _bone(name).origin
	var off := 0.0
	var whole := true
	for i in 120:
		await physics_frame
		stage.step(Vector3(0, 0, -1) if i < 20 else Vector3.ZERO, true)
		off = maxf(off, (_bone("head").affine_inverse() * _bone(name).origin).distance_to(rest))
		whole = whole and _bone(name).is_finite() and absf(_bone(name).origin.distance_to(_bone("hair_test_1").origin) - 0.09) < 0.001
	check(whole, "a chain of hair keeps its length")
	check(off > 0.03, "it stays behind when he starts (%.3f m)" % off)
	check((_bone("head").affine_inverse() * _bone(name).origin).distance_to(rest) < 0.02, "and hangs still when he stands")
