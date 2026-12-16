extends SceneTree
## Headless tests for core/ (Alex's part): GameManager, rounds, timer, score, pause, best score, balls,
## rack, Go-Go grab and throw, and that Will's sandbox still runs its own loop.
##   godot --headless --path . -s tests/test_game_loop.gd
## Rounds are shortened to 1.5 s with a 1 s countdown so the whole session runs in seconds.

var fails := 0
var gm: Node
var scene: Node3D
var log := []  # signals received, in order


func check(cond: bool, msg: String) -> void:
	print(("  ok    " if cond else "  FAIL  ") + msg)
	if not cond:
		fails += 1


func near(a: float, b: float, eps := 0.02) -> bool:
	return absf(a - b) < eps


func wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func wait_for_state(state: int, limit := 5.0) -> bool:
	var t := 0.0
	while gm.state != state and t < limit:
		await process_frame
		t += 1.0 / 60.0
	return gm.state == state


func count(name: String) -> int:
	return log.filter(func(e): return e[0] == name).size()


func last(name: String) -> Array:
	for i in range(log.size() - 1, -1, -1):
		if log[i][0] == name:
			return log[i]
	return []


## Drop a rack ball straight through the hoop from above the rim.
func drop_through_hoop(ball: Basketball, hoop: Hoop) -> void:
	ball.global_position = hoop.rim_global_position() + Vector3(0, 0.8, 0)
	ball.release(Vector3.ZERO)


func short_rounds() -> Array[RoundConfig]:
	var result: Array[RoundConfig] = []
	for source in gm.rounds:
		var r: RoundConfig = source.duplicate()
		r.duration = 1.5
		result.append(r)
	return result


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(120.0).timeout.connect(func() -> void:
		print("  FAIL  timed out"); quit(1))

	# ---- 1. Autoload and round data ------------------------------------------------------------
	gm = root.get_node_or_null("GameManager")
	check(gm != null, "GameManager autoload exists at /root/GameManager")
	var names: Array = gm.rounds.map(func(r): return r.name)
	check(names == ["Home Court", "Moon Shot", "Drifting Hoop", "Asteroid Field"], "four rounds from core/rounds/: %s" % [names])
	check(gm.rounds[1].gravity_scale == 0.3 and gm.rounds[2].hoop_motion == "slide" and gm.rounds[3].asteroids > 0 and gm.rounds.all(func(r): return r.duration == 45.0), "round data: 45 s rounds, moon gravity 0.3, sliding hoop, asteroid field")
	check(not gm.is_attached() and gm.can_grab(), "no court attached yet: no sessions, grabbing allowed (tests, sandboxes)")
	gm.start_session()
	check(gm.state == gm.State.MENU, "start_session does nothing without a court")

	# ---- 2. Main scene: court attaches, START starts round 1 -------------------------------------
	gm.persist_best = false
	gm.best = 0
	gm.countdown_seconds = 1
	gm.rounds = short_rounds()
	for sig in ["state_changed", "round_started", "round_ended", "session_ended", "time_changed", "score_changed", "countdown_changed", "paused_changed"]:
		gm.connect(sig, func(a = null, b = null) -> void: log.append([sig, a, b]))
	scene = load("res://main.tscn").instantiate()
	scene.get_node("XROrigin3D").set_script(null)  # it quits without a headset
	scene.get_node("PlayerRig").persist_settings = false
	root.add_child(scene)
	current_scene = scene
	await wait(0.2)
	var rig: PlayerRig = scene.get_node("PlayerRig")
	var cam: XRCamera3D = scene.get_node("XROrigin3D/XRCamera3D")
	var left: XRController3D = scene.get_node("XROrigin3D/LeftHand")
	var right: XRController3D = scene.get_node("XROrigin3D/RightHand")
	var menus: Node3D = scene.get_node("World/Menus")
	var hud: Node3D = scene.get_node("World/HUD")
	var hoop: Hoop = scene.get_node("World/Hoop")
	var challenges: ChallengeController = scene.get_node("World/ChallengeController")
	var core: Node3D = scene.get_node("Core")
	var rack: BallRack = scene.get_node("Core/BallRack")
	var countdown: Label3D = scene.get_node("Core/Countdown")
	var pause_menu: PauseMenu = scene.get_node("Core/PauseMenu")
	var left_gogo: GoGoHand = scene.get_node("XROrigin3D/LeftHand/GoGoHand")
	var right_gogo: GoGoHand = scene.get_node("XROrigin3D/RightHand/GoGoHand")
	cam.position = Vector3(0, 1.7, 0)
	rig.set_process(false)  # no headset input to poll
	check(gm.is_attached() and gm.state == gm.State.MENU, "main.tscn's Core attaches itself; state MENU")
	check(rack.balls.size() == 6 and rack.balls_in_rack() == 6, "6 balls resting in the rack")
	check(rack.global_basis.z.dot((Vector3.ZERO - rack.global_position).normalized() * Vector3(1, 0, 1)) > 0.95, "the rack's front faces the shooting spot")
	check(rack.balls[0].global_position.distance_to(Vector3(0, 1.45, 0.08)) < 1.2, "rack balls are within a short Go-Go reach of the shooting spot")
	check(menus.visible and not gm.can_grab(), "start menu showing; no grabbing before the game starts")

	rig.place_at(Vector3(2, 0, 2), Vector3(1, 0, 0))  # wander off; round start should bring you back
	menus.get("_button").press()  # Will's START button calls GameManager.start_session()
	await process_frame
	check(gm.state == gm.State.COUNTDOWN and gm.round_index == 0, "START begins round 1 with a countdown")
	check(not menus.visible, "the menu closes on round_started")
	check(count("round_started") == 1 and last("round_started")[1].name == "Home Court", "round_started(config) sent once with Home Court")
	check(str(hud.get("_round_label").text) == "HOME COURT", "Will's HUD shows the round name")
	check(near(rig.head_position().x, 0) and near(rig.head_position().z, 0) and rig.head_forward_flat().dot(Vector3(0, 0, -1)) > 0.999, "round start puts the player on the shooting spot facing the hoop")
	check(countdown.visible and countdown.text == "1", "countdown shows on screen")
	check(not gm.can_grab(), "no grabbing during the countdown")
	check(await wait_for_state(gm.State.PLAYING), "countdown ends and play starts")
	check(last("countdown_changed")[1] == 0 and countdown.text == "GO!", "GO! at the end of the countdown")
	check(gm.can_grab(), "grabbing allowed while playing")

	# ---- 3. Scoring ------------------------------------------------------------------------------
	var hud_sees_score: bool = hud.get("_counting_baskets_locally") == false
	check(hud_sees_score, "Will's HUD uses GameManager.score_changed (no longer counts on its own)")
	drop_through_hoop(rack.balls[0], hoop)
	await wait(1.0)
	check(gm.score == 1 and last("score_changed")[1] == 1, "a basket scores 1")
	check(str(hud.get("_score_label").text) == "1", "the HUD shows the score")
	check(rack.balls[0].is_resting() == false or rack.balls[0].global_position.y < 2.0, "the ball fell through the hoop")

	# ---- 4. Round end -----------------------------------------------------------------------------
	var held := rack.balls[1]
	held.grab(left_gogo)
	left_gogo.held_ball = held
	check(await wait_for_state(gm.State.ROUND_SUMMARY), "the timer runs out and the round ends")
	check(count("round_ended") == 1 and last("round_ended")[1] == 1, "round_ended(1) sent exactly once")
	var seconds: Array = log.filter(func(e): return e[0] == "time_changed").map(func(e): return ceili(e[1]))
	check(seconds.count(0) == 1, "time reaches 0 exactly once (whole seconds sent: %s)" % [seconds])
	check(menus.visible and str(menus.get("_title").text) == "HOME COURT" and str(menus.get("_body").text).begins_with("You scored 1"), "summary screen: Home Court, you scored 1")
	check(rack.balls_in_rack() == 6 and not held.is_held(), "every ball returns to the rack at the buzzer, including the held one")
	await process_frame
	check(left_gogo.held_ball == null, "the hand lets go of a ball that was returned")
	check(not rig.is_movement_enabled(), "movement off between rounds")
	drop_through_hoop(rack.balls[2], hoop)
	await wait(1.0)
	check(gm.score == 1 and gm.total == 1, "a basket after the buzzer does not count")
	rack.return_all()

	# ---- 5. Round 2 (low gravity) and pause ------------------------------------------------------
	menus.get("_button").press()  # NEXT ROUND
	await process_frame
	check(gm.round_index == 1 and last("round_started")[1].name == "Moon Shot" and gm.score == 0, "NEXT ROUND starts Moon Shot with the score reset")
	check(rig.is_movement_enabled(), "movement back on for the new round")
	check(await wait_for_state(gm.State.PLAYING), "round 2 playing")
	var floater := rack.balls[3]
	floater.global_position = Vector3(3, 2, 3)
	floater.release(Vector3.ZERO)
	await wait(0.1)
	check(near(floater.gravity_scale, 0.3, 0.001), "Will's ChallengeController gives balls moon gravity (0.3)")
	floater.respawn()
	gm.toggle_pause()
	var time_at_pause: float = gm.time_left
	check(gm.paused and pause_menu.is_open() and not gm.can_grab(), "B/Y pauses: menu open, no grabbing")
	check(not rig.can_move(), "the pause menu pauses movement (it is a world menu)")
	await wait(0.5)
	check(near(gm.time_left, time_at_pause, 0.001), "the clock stops while paused")
	pause_menu.button(0).press()  # RESUME
	check(not gm.paused and not pause_menu.is_open() and gm.can_grab(), "RESUME closes the menu and play continues")
	await wait(0.2)
	check(gm.time_left < time_at_pause, "the clock runs again")
	gm.pause()
	pause_menu.button(1).press()  # RESTART
	await process_frame
	check(gm.round_index == 0 and gm.state == gm.State.COUNTDOWN and not gm.paused and not pause_menu.is_open() and gm.total == 0, "RESTART from pause goes back to round 1")

	# ---- 6. Full session to the final screen, then play again -------------------------------------
	var round_count: int = gm.rounds.size()
	for i in round_count:
		await wait_for_state(gm.State.PLAYING)
		if gm.rounds[i].asteroids > 0:
			check(challenges.asteroid_count() == gm.rounds[i].asteroids, "the asteroid round builds its field")
		drop_through_hoop(rack.balls[i], hoop)
		await wait_for_state(gm.State.ROUND_SUMMARY if i < round_count - 1 else gm.State.FINAL)
		if i < round_count - 1:
			menus.get("_button").press()
			await process_frame
	check(gm.state == gm.State.FINAL and gm.total == 4, "four rounds, one basket each: total 4")
	check(challenges.asteroid_count() == 0, "the asteroid field is cleared when its round ends")
	check(count("session_ended") == 1 and last("session_ended")[1] == 4 and last("session_ended")[2] == 4, "session_ended(total 4, best 4)")
	check(str(menus.get("_title").text) == "GAME OVER" and str(menus.get("_body").text).contains("Best: 4"), "final screen shows total and best")
	check(hoop.motion == Hoop.Motion.NONE, "the sliding hoop stops after the session")
	menus.get("_button").press()  # PLAY AGAIN
	await process_frame
	check(gm.round_index == 0 and gm.total == 0 and gm.best == 4 and gm.state == gm.State.COUNTDOWN, "PLAY AGAIN restarts at round 1; best is kept")

	# ---- 7. Best score saved between sessions ----------------------------------------------------
	var path := "user://test_scores.cfg"
	gm.save_best(12, path)
	check(gm.load_best(path) == 12 and gm.load_best("user://nope.cfg") == 0, "best score saves and loads (0 when there is no file)")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

	# ---- 8. Go-Go settings ------------------------------------------------------------------------
	var s := GoGoSettings.new()
	check(s.map_distance(0.3) == 0.3 and near(s.map_distance(s.arm_length), s.max_reach, 0.001), "Go-Go: 1:1 near the body, full reach at full extension")
	check(s.map_distance(5.0) == s.max_reach, "reach never exceeds max_reach")
	s.observe_reach(0.7)
	check(near(s.arm_length, 0.7, 0.001) and near(s.map_distance(0.7), s.max_reach, 0.001), "a longer reach teaches the arm length")
	s.observe_reach(1.5)
	check(s.arm_length == s.max_arm_length, "learning is capped (tracking glitches can't stretch it)")

	# ---- 9. Grab and throw -----------------------------------------------------------------------
	await wait_for_state(gm.State.PLAYING)
	left_gogo.set_process(false)
	right_gogo.set_process(false)
	var ball := rack.balls[0]
	var chest := left_gogo.chest_position()
	var to_ball := ball.global_position - chest
	# Find the real reach that puts the virtual hand on the ball (inverse of the mapping).
	var lo := 0.0; var hi := left_gogo.settings.arm_length
	for i in 40:
		var mid := (lo + hi) / 2.0
		if left_gogo.settings.map_distance(mid) < to_ball.length(): lo = mid
		else: hi = mid
	left.global_position = chest + to_ball.normalized() * lo
	left_gogo.update_virtual_hand()
	left_gogo.update_selection()
	check(left_gogo.virtual_position.distance_to(ball.global_position) < 0.05, "the virtual hand reaches the rack ball %.2f m away" % to_ball.length())
	check(left_gogo.candidate == ball and ball.is_highlighted(), "the ball under the virtual hand glows")
	check(left_gogo.try_grab() and ball.is_held() and ball.held_by == left_gogo, "grip grabs it")
	check(rig.is_holding_ball(), "Abdul's rig sees the held ball (smooth movement pauses)")
	right.global_position = left.global_position
	right_gogo.update_virtual_hand()
	right_gogo.update_selection()
	check(right_gogo.candidate != ball and not right_gogo.try_grab(), "the other hand cannot take a held ball")
	left.global_position = chest + Vector3(0.1, 0.1, -0.3)
	left_gogo.update_virtual_hand()
	left_gogo.call("_update_held_ball")
	check(ball.global_position.distance_to(left_gogo.virtual_position) < 0.001, "the held ball follows the virtual hand")
	left_gogo.set("_samples", [])
	for i in 7:  # swing forward and up at about 3 m/s
		left.global_position += Vector3(0, 0.025, -0.045)
		left_gogo.call("_record_sample")
		await wait(0.017)
	var v: Vector3 = left_gogo.throw()
	check(not ball.is_held() and not ball.freeze and ball.linear_velocity.is_equal_approx(v), "letting go throws the ball")
	check(v.length() > 4.0 and v.length() <= left_gogo.max_throw_speed and v.z < 0 and v.y > 0, "thrown forward and up at %.1f m/s (real hand x2, capped at 14)" % v.length())
	check(gm.last_thrower == left, "GameManager knows which hand threw (it gets the basket haptic)")
	ball.respawn()

	# ---- 10. Ball return rules -------------------------------------------------------------------
	var b := rack.balls[4]
	b.global_position = Vector3(2, 0.12, 2)
	b.release(Vector3.ZERO)
	await wait(b.still_seconds + 0.6)
	check(b.is_resting() and b.global_position.distance_to(b.home.origin) < 0.01, "a ball lying still returns to its slot after 4 s")
	b.still_seconds = 100.0
	b.loose_seconds = 0.5
	b.global_position = Vector3(-2, 1.0, 1)
	b.release(Vector3(3, 2, 0))
	await wait(0.9)
	check(b.is_resting(), "a ball loose for too long returns")
	b.loose_seconds = 8.0
	b.global_position = Vector3(6.5, 3.0, 0)
	b.release(Vector3(4, 0, 0))
	await wait(0.6)
	check(b.is_resting(), "a ball that leaves the court returns")
	b.global_position = Vector3(0, -2.5, 0)
	b.release(Vector3.ZERO)
	await wait(0.1)
	check(b.is_resting(), "a ball below the floor returns")
	b.still_seconds = 4.0
	var h := rack.balls[5]
	h.grab(right_gogo)
	await wait(0.5)
	check(h.is_held(), "a held ball never returns by itself")
	h.respawn()
	left_gogo.set_process(true)
	right_gogo.set_process(true)

	# ---- 11. Will's sandbox still runs its own loop ---------------------------------------------
	scene.queue_free()
	await wait(0.2)
	check(not gm.is_attached(), "leaving main.tscn detaches the court")
	var sandbox: Node3D = load("res://world/dev/world_sandbox.tscn").instantiate()
	root.add_child(sandbox)
	current_scene = sandbox
	await wait(0.2)
	var s_menus: Node3D = sandbox.get_node("World/Menus")
	var s_hud: Node3D = sandbox.get_node("World/HUD")
	var s_hoop: Hoop = sandbox.get_node("World/Hoop")
	log.clear()
	s_menus.get("_button").press()  # the sandbox's START
	await process_frame
	check(gm.state == gm.State.MENU and count("round_started") == 0, "sandbox START does not start a real session (no double loop)")
	check(not s_menus.visible and sandbox.get("_round") == 0, "the sandbox's own round 1 starts")
	sandbox.call("_spawn_ball", s_hoop.rim_global_position() + Vector3(0, 1.0, 0), Vector3.ZERO)
	await wait(1.2)
	check(int(s_hud.get("score")) == 1, "the sandbox HUD still counts baskets")
	sandbox.set("_time_left", 0.01)
	await wait(0.1)
	s_menus.get("_button").press()  # NEXT ROUND
	await process_frame
	check(int(s_hud.get("score")) == 0 and sandbox.get("_round") == 1, "the sandbox HUD score resets for its next round")

	print("\ngame_loop: %s" % ("ALL PASSED" if fails == 0 else "%d FAILED" % fails))
	quit(fails)
