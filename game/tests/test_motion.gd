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
## The same on stairs, where a sole on an edge may dip a little.
const STAIR_SUNK := 0.06
## Bones side by side in one piece of cloth, and how far their joints may part, in shares of how far apart they were sewn.
const PIECES := [["tail_front_3_l", "tail_side_3_l", "tail_back_3_l"], ["tail_front_3_r", "tail_side_3_r", "tail_back_3_r"], ["cape_arm_fore_2", "cape_arm_side_2", "cape_arm_rear_2", "cape_arm_aft_2", "cape_2"]]
const PARTED := 1.45
## Metres a knee may be out to the side of its hip.
const KNEE_OUT := 0.14
const FLAT := ["idle", "walk", "run", "sprint", "turn", "turn_sprint", "weave", "jump", "jump_run", "fall", "sit", "heat", "push", "both", "refused", "heat_run", "dig", "fill", "pick_up", "put_down", "hold", "pushed"]
var checks := 0
var failures: Array[String] = []
var stage
var steps: Array = []
var _seen := {}

func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures.append(what)
		push_error("FAIL: " + what)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	stage = Stage.new()
	root.add_child(stage)
	stage.avatar.footstep.connect(func(left: bool, at: Vector3, ground: Object, strength: float) -> void: steps.append({"left": left, "at": at, "ground": ground, "strength": strength, "time": stage.time}))
	for move: String in Stage.MOVES:
		if move != "idle_long": await _measure(move)
	await _stairs()
	await _turning()
	await _landings()
	await _stopping()
	await _air()
	await _hands()
	await _fingers()
	await _resting()
	await _mixing()
	await _coat()
	_face()
	await _cloth()
	await _pieces()
	print("RESULT %d/%d checks passed" % [checks - failures.size(), checks])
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

## How deep a sole goes into the stairs, at the ball and at the toes.
func _stairs() -> void:
	for move: String in ["steps", "steps_down", "steps_run"]:
		var deep := [0.0, 0]
		await stage.play(move, func(frame: int) -> void:
			for side: String in ["l", "r"]:
				var at := _sole(side)
				var in_it := Stage.stair_height(at) - at.y
				if in_it > deep[0]: deep[0] = in_it; deep[1] = frame)
		check(deep[0] < STAIR_SUNK, "%s: no foot goes through a stair (%.3f m at frame %d)" % [move, deep[0], deep[1]])

## In a sharp turn the legs stay under the body: once he faces his new way no knee stays out to the side of its own hip.
func _turning() -> void:
	for move: String in ["turn", "turn_sprint"]:
		var out := {"l": 0, "r": 0}
		await stage.play(move, func(_frame: int) -> void:
			var across := (_bone("thigh_l").origin - _bone("thigh_r").origin) * Vector3(1, 0, 1)
			if across.normalized().cross(Vector3.UP).dot(stage.player.velocity.normalized()) < 0.8: return
			for side: String in out:
				var knee := (_bone("calf_" + side).origin - _bone("thigh_" + side).origin).dot(across.normalized())
				if knee * (1.0 if side == "l" else -1.0) > KNEE_OUT: out[side] += 1)
		check(maxi(out.l, out.r) <= 1, "%s: no leg stays out sideways (%d frames)" % [move, maxi(out.l, out.r)])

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

## How far the fingers are closed (degrees, the middle one's tip against the palm): hanging at rest, half a fist in a run, flat for a push.
func _fingers() -> void:
	var closed := {}
	for look: Array in [["idle", 90], ["run", 100], ["push", 38]]:
		await stage.play(look[0], func(frame: int) -> void:
			if frame == look[1]: closed[look[0]] = rad_to_deg(_bone("hand_r").basis.get_rotation_quaternion().angle_to(_bone("middle_03_r").basis.get_rotation_quaternion())))
	check(closed.push < 25.0 and closed.idle > 40.0 and closed.idle < 90.0 and closed.run > 130.0, "hands hang loose, close in a run and open for a push (%.0f, %.0f, %.0f degrees)" % [closed.idle, closed.run, closed.push])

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

## The coat of someone who sits lies on the ground, and in a run it neither stands still nor flies over his back.
func _coat() -> void:
	var lowest := [1.0]
	await stage.play("sit", func(frame: int) -> void:
		if frame < 90 or frame > 170: return
		for side: String in ["front", "side", "back"]:
			for bone: String in ["tail_%s_2_l", "tail_%s_3_l", "tail_%s_2_r", "tail_%s_3_r"]:
				lowest[0] = minf(lowest[0], _bone(bone % side).origin.y - stage.avatar.global_position.y))
	check(lowest[0] > -0.01, "seated, his coat stays over the ground (%.3f m)" % lowest[0])
	var far := [0.0]
	await stage.play("sprint", func(_frame: int) -> void:
		var tail := _bone("tail_back_3_l").origin - _bone("tail_back_1_l").origin
		far[0] = maxf(far[0], rad_to_deg(tail.angle_to(Vector3.DOWN))))
	check(far[0] > 20.0 and far[0] < 95.0, "in a sprint the coat streams behind him, not over him (%.0f degrees)" % far[0])

## A refused spell shows in his face and passes. The clock of the face is the picture's, not the step's: it is moved by hand here.
func _face() -> void:
	stage.home()
	stage.avatar.act("refused")
	stage.step(Vector3.ZERO, false)
	stage.avatar.body.face._process(0.3)
	var hurt: float = stage.avatar.body.face.shown("hurt")
	for i in 60: stage.step(Vector3.ZERO, false)
	stage.avatar.body.face._process(1.0)
	check(hurt > 0.8 and stage.avatar.body.face.shown("hurt") < 0.05, "a refused spell shows in his face and passes (%.2f)" % hurt)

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

## Coat and mantle stay one piece of cloth, however he moves.
func _pieces() -> void:
	var skeleton: Skeleton3D = stage.avatar.body.skeleton()
	var sewn := func(name: String) -> Vector3: return skeleton.get_bone_global_rest(skeleton.find_bone(name)).origin
	for move: String in ["sprint", "turn_sprint", "weave", "jump_run", "sit"]:
		var most := [0.0, ""]
		await stage.play(move, func(frame: int) -> void:
			if frame < 3: return
			for piece: Array in PIECES:
				for i in range(1, piece.size()):
					var share: float = _bone(piece[i]).origin.distance_to(_bone(piece[i - 1]).origin) / sewn.call(piece[i]).distance_to(sewn.call(piece[i - 1]))
					if share > most[0]: most.assign([share, "%s at frame %d" % [piece[i], frame]]))
		check(most[0] < PARTED, "%s: the cloth stays one piece (%.2f of its width, %s)" % [move, most[0], most[1]])
