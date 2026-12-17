extends SceneTree
## Headless tests for shooting: the trigger aims (never teleports) while a ball is held, aimed shots lock
## onto the hoop, and the aim assist makes real physics shots go in for every round's rules.
##   godot --headless --path . -s tests/test_aim_assist.gd

var fails := 0
var scene: Node3D
var rig: PlayerRig
var cam: XRCamera3D
var left: XRController3D
var right: XRController3D
var hand: GoGoHand
var hoop: Hoop
var rack: BallRack
var challenges: ChallengeController
var baskets := 0


func check(cond: bool, msg: String) -> void:
	print(("  ok    " if cond else "  FAIL  ") + msg)
	if not cond:
		fails += 1


func wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func _initialize() -> void:
	_run.call_deferred()


## Stand at `spot` facing the hoop, hold a ball out in front, point the controller `off_degrees` away from
## the hoop (seen from above) and pull/release the trigger. Returns true if the ball went in.
func aimed_shot(spot: Vector3, off_degrees: float, ball_index := 0) -> Dictionary:
	var to_hoop := hoop.rim_global_position() - spot
	to_hoop.y = 0
	rig.place_at(spot, to_hoop)
	var ball := rack.balls[ball_index]
	ball.respawn()
	var forward := to_hoop.normalized().rotated(Vector3.UP, deg_to_rad(off_degrees))
	right.global_position = rig.head_position() + Vector3.DOWN * 0.35 + forward * 0.35 + forward.cross(Vector3.UP) * 0.15
	right.look_at(right.global_position + forward + Vector3.UP * 0.6)
	await process_frame
	ball.grab(hand)
	hand.held_ball = ball
	await process_frame
	var started := hand.begin_shot_aim()
	await process_frame
	await process_frame
	var preview := hand.get("_arc").visible as bool
	var locked := hand.aim_locked
	var before := baskets
	var release_from := ball.global_position
	var velocity := hand.release_shot()
	var crossing := Vector3.INF
	var prev := ball.global_position
	var rim_at := Vector3.INF
	for f in 180:
		await physics_frame
		var p := ball.global_position
		var rim := hoop.rim_global_position()
		if crossing == Vector3.INF and prev.y > rim.y and p.y <= rim.y:
			crossing = p - rim
		prev = p
	var scored := baskets > before
	if OS.has_environment("AIM_DEBUG") or not scored:
		print("    from=%s v=%s cross_offset=%s locked=%s hoopv=%s grav=%s" % [release_from, velocity, crossing, hand.aim_locked, hand.hoop_velocity, ball.gravity_scale])
	var landed := ball.global_position
	ball.respawn()
	return {"started": started, "preview": preview, "locked": locked, "scored": scored, "velocity": velocity, "landed": landed}


func _run() -> void:
	create_timer(120.0).timeout.connect(func() -> void:
		print("  FAIL  timed out"); quit(1))
	var gm := root.get_node_or_null("GameManager")
	gm.persist_best = false
	scene = load("res://main.tscn").instantiate()
	scene.get_node("XROrigin3D").set_script(null)
	scene.get_node("PlayerRig").persist_settings = false
	root.add_child(scene)
	current_scene = scene
	await wait(0.2)
	rig = scene.get_node("PlayerRig")
	cam = scene.get_node("XROrigin3D/XRCamera3D")
	left = scene.get_node("XROrigin3D/LeftHand")
	right = scene.get_node("XROrigin3D/RightHand")
	hand = scene.get_node("XROrigin3D/RightHand/GoGoHand")
	hoop = scene.get_node("World/Hoop")
	rack = scene.get_node("Core/BallRack")
	challenges = scene.get_node("World/ChallengeController")
	scene.get_node("World/Menus").hide_menu()
	cam.position = Vector3(0, 1.7, 0)
	rig.set_process(false)
	hoop.basket_scored.connect(func() -> void: baskets += 1)
	var rounds: Array = gm.rounds

	# ---- 1. Pure maths -------------------------------------------------------------------------------
	var from := Vector3(0, 1.4, -0.4)
	var target := Vector3(0, 3.05, -5)
	var accel := Vector3(0, -9.8, 0)
	var shot := AimAssist.solve(from, target, accel, 52.0, 0.0)
	var t: float = shot.time
	var arrive: Vector3 = from + shot.velocity * t + accel * 0.5 * t * t
	check(arrive.distance_to(target) < 0.001, "solver: the exact arc passes through the rim centre")
	var v_end: Vector3 = shot.velocity + accel * t
	var entry := rad_to_deg(atan2(-v_end.y, Vector2(v_end.x, v_end.z).length()))
	check(absf(entry - 52.0) < 0.5, "solver: the ball comes down into the rim at 52 degrees (%.1f)" % entry)
	var moving := AimAssist.solve(from, target, accel, 52.0, 0.0, func(s: float) -> Vector3: return target + Vector3(0.5, 0, 0) * s)
	var m_t: float = moving.time
	check(moving.target.distance_to(target + Vector3(0.5 * m_t, 0, 0)) < 0.001 and moving.target.x > 0.4, "solver: leads a hoop sliding right (aims %.2f m ahead, where it will be on arrival)" % moving.target.x)
	var land := AimAssist.landing_point(from, shot.velocity, accel, 3.05)
	check(Vector2(land.x - target.x, land.z - target.z).length() < 0.1, "landing_point finds where a shot comes down at rim height")
	check(AimAssist.strength_for_angle(10, 35, 0.9) == 0.9 and AimAssist.strength_for_angle(35, 35, 0.9) == 0.0 and AimAssist.strength_for_angle(26.25, 35, 1.0) == 0.5, "assist: full inside half the cone, fading to zero at its edge")

	# ---- 2. The trigger never teleports while a ball is held -----------------------------------------
	var ball := rack.balls[5]
	check(rig.begin_aim(left), "no ball held: trigger aims a teleport as before")
	ball.grab(scene.get_node("XROrigin3D/LeftHand/GoGoHand"))
	rig.update_aim(left, Vector2.ZERO)
	check(rig.aiming_hand == null, "grabbing a ball cancels a teleport aim in progress")
	check(not rig.begin_aim(left) and not rig.begin_aim(right), "holding a ball: neither trigger starts a teleport")
	var head := rig.head_position()
	check(not rig.end_aim(left) and rig.head_position().distance_to(head) < 0.001, "releasing the trigger does not move the player")
	ball.respawn()
	check(rig.begin_aim(right), "ball let go: teleport works again")
	rig.cancel_aim()
	check(not hand.begin_shot_aim(), "trigger with an empty hand does not aim a shot")

	# ---- 3. Aimed shots (trigger) for every round ----------------------------------------------------
	challenges.apply_round(rounds[0])
	var r := await aimed_shot(Vector3.ZERO, 12.0)
	check(r.started and r.preview, "holding a ball, the trigger aims and shows the arc")
	check(r.locked and r.scored, "Home Court: pointing 12 degrees off still locks on and scores")
	r = await aimed_shot(Vector3(3.0, 0, 1.5), -20.0, 1)
	check(r.locked and r.scored, "Home Court: from the side, 20 degrees off, it scores")
	r = await aimed_shot(Vector3(-1.5, 0, -2.5), 5.0, 2)
	check(r.locked and r.scored, "Home Court: close in, it scores")
	challenges.apply_round(rounds[1])
	r = await aimed_shot(Vector3.ZERO, 0.0)
	check(r.locked and r.scored, "Moon Shot (gravity 0.4): it scores")
	challenges.apply_round(rounds[2])
	await wait(1.0)  # let the hoop get moving
	r = await aimed_shot(Vector3.ZERO, 0.0)
	check(hoop.motion == Hoop.Motion.SLIDE and r.locked and r.scored, "Drifting Hoop: it leads the sliding hoop and scores")
	await wait(0.7)
	r = await aimed_shot(Vector3(1.0, 0, 0.5), 8.0, 1)
	check(r.scored, "Drifting Hoop: a second shot later in the slide scores")
	var windy: RoundConfig = rounds[0].duplicate()
	windy.wind = Vector3(1.2, 0, 0)
	challenges.apply_round(windy)
	r = await aimed_shot(Vector3.ZERO, 0.0)
	check(r.scored, "wind (1.2 m/s^2 sideways): the assist allows for it and scores")
	challenges.apply_round(rounds[0])
	r = await aimed_shot(Vector3.ZERO, 70.0)
	check(not r.locked and not r.scored, "pointing 70 degrees away: no lock, a miss")
	var miss_dir: Vector3 = r.velocity
	var expected := Vector3(0, 0, -1).rotated(Vector3.UP, deg_to_rad(70.0))
	check(AimAssist.flat_angle(miss_dir, expected) < 2.0, "the unlocked shot goes where you point")

	# ---- 3c. Frozen balls teleport -------------------------------------------------------------------
	# With the kinematic freeze mode, Jolt swept a held ball from the hand back to the rack on the next
	# physics step (at the buzzer, say) and smacked any ball in its path at ~40 m/s. Static teleports.
	check(rack.balls.all(func(b: Basketball) -> bool: return b.freeze_mode == RigidBody3D.FREEZE_MODE_STATIC), "frozen balls use the static freeze mode (they teleport, never sweep into other balls)")

	# ---- 4. Grip throws (no trigger) ------------------------------------------------------------------
	hand.set_process(false)  # feed the hand's motion directly
	rig.place_at(Vector3.ZERO, Vector3(0, 0, -1))
	for case in [[Vector3(0.4, 2.2, -2.4), true, "a lazy throw roughly at the hoop"], [Vector3(-0.3, 4.0, -3.0), true, "a too-strong lob"]]:
		var b := rack.balls[3]
		b.respawn()
		right.global_position = Vector3(0.2, 1.4, -0.35)
		hand.update_virtual_hand()
		b.grab(hand)
		hand.held_ball = b
		hand.call("_update_held_ball")
		var hand_speed: Vector3 = case[0] / hand.throw_speed_scale
		hand.set("_samples", [[0.0, right.global_position - hand_speed * 0.1], [0.1, right.global_position]])
		var before := baskets
		var v: Vector3 = hand.throw()
		check(hand.last_throw_assisted, "grip throw, %s: assisted" % case[2])
		await wait(3.0)
		check(baskets > before, "grip throw, %s: scores" % case[2])
		b.respawn()
	var quick := rack.balls[4]
	quick.respawn()
	await physics_frame
	quick.grab(hand)
	hand.held_ball = quick
	hand.call("_update_held_ball")
	await physics_frame  # Jolt syncs the frozen ball back to its rack slot here
	hand.set("_samples", [[0.0, right.global_position], [0.1, right.global_position]])
	hand.throw()
	check(quick.global_position.distance_to(hand.virtual_position) < 0.01, "a ball released right after a grab leaves from the hand, not from the rack")
	await physics_frame
	check(quick.global_position.distance_to(quick.home.origin) > 0.3, "and it stays released from there")
	quick.respawn()
	var side := rack.balls[3]
	side.respawn()
	side.grab(hand)
	hand.held_ball = side
	hand.set("_samples", [[0.0, right.global_position - Vector3(2.0, 0.5, 0) * 0.1], [0.1, right.global_position]])
	var sideways: Vector3 = hand.throw()
	check(not hand.last_throw_assisted and sideways.is_equal_approx(Vector3(4.0, 1.0, 0)), "a throw off to the side is left alone")
	side.respawn()
	side.grab(hand)
	hand.held_ball = side
	hand.set("_samples", [[0.0, right.global_position], [0.1, right.global_position + Vector3(0, -0.02, 0.01)]])
	hand.throw()
	check(not hand.last_throw_assisted, "a gentle drop is left alone")
	side.respawn()
	hand.settings.aim_assist = 0.0
	side.grab(hand)
	hand.held_ball = side
	hand.set("_samples", [[0.0, right.global_position - Vector3(0.2, 1.1, -1.2) * 0.1], [0.1, right.global_position]])
	var unassisted: Vector3 = hand.throw()
	check(not hand.last_throw_assisted and unassisted.is_equal_approx(Vector3(0.4, 2.2, -2.4)), "aim_assist = 0 turns it off")
	hand.settings.aim_assist = 1.0
	side.respawn()

	# ---- 5. Button layout: trigger grabs/throws, grip aims shots and teleports ---------------------------
	check(hand.grab_action == &"trigger" and hand.aim_action == &"grip" and rig.teleport_action == &"grip", "buttons: trigger grabs, grip aims shots and teleports")
	var rows: Array = ControlsPanel.CONTROLS.map(func(r): return r[0] + "=" + r[1])
	check(rows.has("TRIGGER=Grab a ball, let go to throw") and rows.has("GRIP + BALL=Aim the shot, let go to shoot") and rows.has("GRIP=Aim a teleport, let go to move"), "the CONTROLS panel matches")
	# Drive the real input path: a fake right-hand controller tracker fed to XRController3D.get_float.
	var tracker := XRControllerTracker.new()
	tracker.name = &"right_hand"
	tracker.type = XRServer.TRACKER_CONTROLLER
	XRServer.add_tracker(tracker)
	tracker.set_input(&"trigger", 0.0)
	tracker.set_input(&"grip", 0.0)
	await process_frame
	check(is_equal_approx(right.get_float(&"trigger"), 0.0), "fake controller connected")
	gm.countdown_seconds = 0
	gm.start_session()  # grabbing is only allowed during a round
	await process_frame
	check(gm.state == gm.State.PLAYING, "a round is running")
	var target_ball := rack.balls[0]
	target_ball.respawn()
	hand.set_process(true)
	var origin_node: XROrigin3D = scene.get_node("XROrigin3D")
	var place_hand := func(world: Vector3) -> void:  # the controller now follows the tracker's pose
		var pose := origin_node.global_transform.affine_inverse() * Transform3D(Basis(), world)
		for pose_name in [&"default", &"grip", &"aim"]:
			tracker.set_pose(pose_name, pose, Vector3.ZERO, Vector3.ZERO, XRPose.XR_TRACKING_CONFIDENCE_HIGH)
	var lo := 0.0
	var hi := hand.settings.arm_length + 0.3
	var chest := hand.chest_position()
	var to_ball := target_ball.global_position - chest
	for i in 40:
		var mid := (lo + hi) / 2.0
		if hand.settings.map_distance(mid) < to_ball.length(): lo = mid
		else: hi = mid
	place_hand.call(chest + to_ball.normalized() * lo)
	await process_frame
	await process_frame
	check(hand.candidate == target_ball, "the virtual hand is on a ball")
	tracker.set_input(&"grip", 1.0)
	await process_frame
	check(hand.held_ball == null, "squeezing the GRIP does not grab")
	tracker.set_input(&"grip", 0.0)
	await process_frame
	tracker.set_input(&"trigger", 1.0)
	await process_frame
	check(hand.held_ball == target_ball, "pulling the TRIGGER grabs the ball")
	check(not rig.begin_aim(right), "holding the ball: no teleport")
	tracker.set_input(&"grip", 1.0)
	await process_frame
	check(hand.aiming, "squeezing the GRIP with a ball aims the shot")
	rig.call("_poll_teleport", right)
	check(rig.aiming_hand == null, "...and does not start a teleport")
	tracker.set_input(&"grip", 0.0)
	await process_frame
	check(hand.held_ball == null and not target_ball.is_held(), "letting go of the GRIP shoots")
	await process_frame
	tracker.set_input(&"trigger", 0.0)
	await process_frame
	check(hand.held_ball == null, "letting go of the trigger afterwards does nothing more")
	target_ball.respawn()
	# Teleport now listens to the grip, not the trigger (empty hands).
	tracker.set_input(&"trigger", 1.0)
	rig.call("_poll_teleport", right)
	check(rig.aiming_hand == null, "empty hands: the TRIGGER does not teleport")
	tracker.set_input(&"trigger", 0.0)
	rig.call("_poll_teleport", right)
	tracker.set_input(&"grip", 1.0)
	rig.call("_poll_teleport", right)
	check(rig.aiming_hand == right, "empty hands: squeezing the GRIP aims a teleport")
	tracker.set_input(&"grip", 0.0)
	rig.call("_poll_teleport", right)
	check(rig.aiming_hand == null, "letting go of the GRIP ends the teleport aim")
	XRServer.remove_tracker(tracker)

	print("\naim_assist: %s" % ("ALL PASSED" if fails == 0 else "%d FAILED" % fails))
	quit(fails)
