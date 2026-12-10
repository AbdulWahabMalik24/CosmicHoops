extends SceneTree
## Headless tests for player/ (Abdul): the Player API, teleport, snap turn, smooth movement, court bounds,
## comfort settings and the main scene wiring.
##   godot --headless --path . -s tests/test_player_rig.gd
## Runs main.tscn itself. utils/xr_origin_3d.gd quits when no headset is found, so the test removes that
## script from XROrigin3D before the scene starts.

var fails := 0
var scene: Node3D
var rig: PlayerRig
var origin: XROrigin3D
var cam: XRCamera3D
var left: XRController3D
var right: XRController3D


func check(cond: bool, msg: String) -> void:
	print(("  ok    " if cond else "  FAIL  ") + msg)
	if not cond:
		fails += 1


func near(a: float, b: float, eps := 0.02) -> bool:
	return absf(a - b) < eps


func wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func facing_dot(dir: Vector3) -> float:
	return rig.head_forward_flat().dot(Vector3(dir.x, 0, dir.z).normalized())


func steps(seconds: float, dt := 0.02) -> void:
	for i in int(seconds / dt):
		rig.step(dt)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# A watchdog so a script error can never hang a CI run.
	create_timer(60.0).timeout.connect(func() -> void:
		print("  FAIL  timed out"); quit(1))

	# ---- 1. Main scene wiring ------------------------------------------------------------------
	var packed: PackedScene = load("res://main.tscn")
	var base := packed.get_state().get_base_scene_state()
	check(base != null and base.get_path() == "res://root.tscn", "main.tscn is inherited from root.tscn")
	check(ProjectSettings.get_setting("application/run/main_scene") == "res://main.tscn", "project main scene is main.tscn")
	scene = packed.instantiate()
	scene.get_node("XROrigin3D").set_script(null)  # it would quit() without a headset
	scene.get_node("PlayerRig").persist_settings = false  # do not read or write the real user:// file
	root.add_child(scene)
	current_scene = scene
	await wait(0.2)
	rig = scene.get_node("PlayerRig")
	origin = scene.get_node("XROrigin3D")
	cam = scene.get_node("XROrigin3D/XRCamera3D")
	left = scene.get_node("XROrigin3D/LeftHand")
	right = scene.get_node("XROrigin3D/RightHand")
	check(scene.has_node("World/Hoop") and scene.has_node("World/Menus"), "Will's world is instanced")
	check(scene.has_node("XROrigin3D/LeftHand/LaserPointer") and scene.has_node("XROrigin3D/RightHand/LaserPointer"), "laser pointers on both hands")
	check(scene.has_node("PerfMonitor"), "perf monitor present")
	check(rig.origin == origin and rig.camera == cam and rig.left_hand == left and rig.right_hand == right, "rig node references resolved")
	check(get_first_node_in_group(&"player_rig") == rig, "rig is findable through the player_rig group")
	var left_aim := rig.aim_node(left)
	check(left_aim != null and left_aim.pose == &"aim" and left_aim.tracker == &"left_hand" and rig.aim_node(right).tracker == &"right_hand", "aim-pose controllers created for both hands")
	check(rig.vignette != null and rig.vignette.get_parent() == cam, "vignette sits under the camera")
	check(rig.settings.movement == ComfortSettings.Movement.TELEPORT and rig.settings.snap_turn_degrees == 45.0, "defaults: teleport, 45 degree turns")
	rig.set_process(false)  # drive input by hand from here on (tweens still run)

	# ---- 2. Menus pause locomotion --------------------------------------------------------------
	var menus: Node3D = scene.get_node("World/Menus")
	check(menus.visible and rig.is_menu_open() and not rig.can_move(), "start menu open: movement paused (the laser owns the trigger)")
	check(not rig.begin_aim(left), "cannot aim a teleport while a menu is open")
	var gm := root.get_node_or_null("GameManager")
	if gm:
		gm.persist_best = false
	menus.get("_button").press()  # START: GameManager starts round 1 and the menu closes
	await wait(0.05)
	check(not menus.visible and rig.can_move(), "START closes the menu and movement resumes")

	# ---- 3. Player API: place_at, reset_to_spawn --------------------------------------------------
	cam.position = Vector3(0.5, 1.7, -0.3)  # player standing off-centre in their play area
	origin.global_transform = Transform3D(Basis(Vector3.UP, deg_to_rad(30)), Vector3(1, 0, 2))
	var placed_count := [0]
	rig.placed.connect(func(_p: Vector3) -> void: placed_count[0] += 1)
	for facing in [Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(-1, 0, 1)]:
		rig.place_at(Vector3(-2, 0, 3), facing)
		var head := rig.head_position()
		check(near(head.x, -2) and near(head.z, 3) and near(origin.global_position.y, 0) and facing_dot(facing) > 0.999, "place_at puts the head on the target facing %s" % facing)
	rig.place_at(Vector3(1, 0, 1))
	check(near(rig.head_position().x, 1) and near(rig.head_position().z, 1) and facing_dot(Vector3(-1, 0, 1)) > 0.999, "place_at without facing keeps the current direction")
	rig.reset_to_spawn()
	check(near(rig.head_position().x, 0) and near(rig.head_position().z, 0) and facing_dot(Vector3(0, 0, -1)) > 0.999, "reset_to_spawn: shooting spot, facing the hoop")
	check(placed_count[0] == 5, "placed signal fires for each placement")

	# ---- 4. set_movement_enabled --------------------------------------------------------------------
	rig.set_movement_enabled(false)
	check(not rig.is_movement_enabled() and not rig.begin_aim(left), "movement disabled: no teleport")
	rig.set_movement_enabled(true)
	check(rig.begin_aim(left), "movement enabled again: can aim")
	rig.set_movement_enabled(false)
	check(rig.aiming_hand == null, "disabling movement cancels an aim in progress")
	rig.set_movement_enabled(true)

	# ---- 5. Teleport ----------------------------------------------------------------------------------
	cam.position = Vector3(0.3, 1.7, -0.2)
	rig.reset_to_spawn()
	var tilt := Transform3D(Basis(Vector3.RIGHT, deg_to_rad(5)), Vector3(0, 1.2, 0))  # -Z tilted 5 deg up: lands about 5 m ahead
	rig.aim_node(left).global_transform = tilt
	check(rig.begin_aim(left), "trigger on the left hand starts aiming")
	check(not rig.begin_aim(right), "the other hand cannot aim at the same time")
	rig.update_aim(left, Vector2.ZERO)
	var aim := rig.teleport_aim(left)
	var dist := Vector2(aim.landing_point.x, aim.landing_point.z).length()
	var vx := aim.arc_speed * cos(deg_to_rad(5)); var vy := aim.arc_speed * sin(deg_to_rad(5))
	var expected := vx * (vy + sqrt(vy * vy + 2 * 9.8 * 1.2)) / 9.8
	check(aim.has_landing and aim.landing_valid and absf(dist - expected) < 0.35, "arc lands %.2f m ahead (projectile maths: %.2f m)" % [dist, expected])
	check(aim.visuals_visible(), "arc and marker visible while aiming")
	check(aim.facing.dot(Vector3(0, 0, -1)) > 0.99, "stick at rest: arrive facing the way you travel")
	rig.update_aim(left, Vector2(1, 0))
	check(aim.facing.x > 0.99, "stick right: arrive facing 90 degrees right")
	rig.update_aim(left, Vector2(0.2, 0.1))
	check(aim.facing.dot(Vector3(0, 0, -1)) > 0.99, "small stick movement inside the dead zone is ignored")
	rig.update_aim(left, Vector2(-1, 0))
	var landing := aim.landing_point
	var want := aim.facing
	var teleported := [0]
	rig.teleported.connect(func(_p: Vector3) -> void: teleported[0] += 1)
	var t0 := Time.get_ticks_msec()
	check(rig.end_aim(left) and rig.busy, "release starts the glide")
	check(not aim.visuals_visible(), "arc hidden on release")
	await process_frame
	await process_frame
	check(not rig.begin_aim(left), "cannot start a new aim mid-glide")
	while rig.busy and Time.get_ticks_msec() - t0 < 2000:
		await process_frame
	var elapsed := (Time.get_ticks_msec() - t0) / 1000.0
	check(not rig.busy and elapsed < 0.6, "glide is quick (%.2f s, setting %.2f s)" % [elapsed, rig.glide_time])
	var head := rig.head_position()
	check(near(head.x, landing.x) and near(head.z, landing.z) and near(origin.global_position.y, 0), "head lands on the marker, feet on the floor")
	check(facing_dot(want) > 0.999 and want.x < -0.99, "player faces the chosen direction (left)")
	check(teleported[0] == 1, "teleported signal fires once")

	# Invalid targets: past the far baseline, off the side of the court, and pointing at the sky.
	rig.reset_to_spawn()
	rig.aim_node(left).global_transform = Transform3D(Basis(Vector3.RIGHT, deg_to_rad(25)), Vector3(0, 1.2, 0))
	rig.begin_aim(left)
	rig.update_aim(left, Vector2.ZERO)
	check(aim.has_landing and aim.landing_point.z < -7.7 and not aim.landing_valid, "an arc landing past the far baseline (%.1f m) is invalid" % -aim.landing_point.z)
	rig.cancel_aim()
	rig.place_at(Vector3(5.0, 0, 0), Vector3(1, 0, 0))  # near the right sideline, facing out
	rig.aim_node(left).global_transform = Transform3D(Basis.looking_at(Vector3(1, 0.3, 0)), rig.head_position() + Vector3(0, -0.5, 0))
	rig.begin_aim(left)
	rig.update_aim(left, Vector2.ZERO)
	check(aim.has_landing and not aim.landing_valid, "landing off the court is invalid (red)")
	var before := origin.global_transform
	check(not rig.end_aim(left) and origin.global_transform.is_equal_approx(before), "releasing on an invalid spot does nothing")
	rig.aim_node(left).global_transform = Transform3D(Basis(Vector3.RIGHT, deg_to_rad(85)), rig.head_position())
	rig.begin_aim(left)
	rig.update_aim(left, Vector2.ZERO)
	check(not aim.has_landing and not aim.landing_valid, "pointing at the sky never lands")
	rig.cancel_aim()
	check(rig.is_valid_teleport_target(Vector3(0, 0, -4.5)), "under the hoop is a valid spot")
	check(not rig.is_valid_teleport_target(Vector3(0, 0, -8.0)), "behind the far baseline is not")

	# A menu opening mid-aim cancels the aim.
	rig.reset_to_spawn()
	rig.aim_node(left).global_transform = tilt
	rig.begin_aim(left)
	menus.call("show_start")
	rig.update_aim(left, Vector2.ZERO)
	check(rig.aiming_hand == null, "a menu opening mid-aim cancels the teleport")
	menus.call("hide_menu")

	# Holding a ball blocks teleport: with a ball in hand the trigger aims the shot (core/grab/go_go_hand.gd).
	var ball := RigidBody3D.new()
	ball.set_meta(&"test", true)
	ball.set_script(load("res://tests/helpers/fake_ball.gd"))
	ball.add_to_group(&"balls")
	scene.add_child(ball)
	check(rig.begin_aim(left), "teleport aim starts with empty hands")
	ball.set(&"is_held", true)
	rig.update_aim(left, Vector2.ZERO)
	check(rig.aiming_hand == null, "picking up a ball cancels the teleport aim")
	check(rig.is_holding_ball() and not rig.begin_aim(left) and not rig.begin_aim(right), "holding a ball: the trigger does not teleport (it aims the shot)")
	ball.set(&"is_held", false)
	check(rig.begin_aim(left), "teleport works again once the ball is thrown")
	rig.cancel_aim()

	# ---- 6. Snap turn ------------------------------------------------------------------------------------
	cam.position = Vector3(0.45, 1.7, -0.3)
	origin.global_transform = Transform3D(Basis(Vector3.UP, deg_to_rad(20)), Vector3(1, 0, 2))
	var head_before := rig.head_position()
	var fwd_before := rig.head_forward_flat()
	rig.process_stick(right, 0.9)
	var turned := rad_to_deg(fwd_before.signed_angle_to(rig.head_forward_flat(), Vector3.UP))
	check(near(turned, -45.0, 0.1) and rig.head_position().distance_to(head_before) < 0.001, "stick right turns 45 degrees right about the head (%.1f)" % turned)
	rig.process_stick(right, 0.95)
	check(near(rad_to_deg(fwd_before.signed_angle_to(rig.head_forward_flat(), Vector3.UP)), -45.0, 0.1), "holding the stick does not keep turning")
	rig.process_stick(right, 0.1)
	rig.process_stick(right, -0.9)
	check(rig.head_forward_flat().dot(fwd_before) > 0.9999, "back to centre, then left turns back")
	rig.process_stick(right, 0.0)
	rig.settings.snap_turn_degrees = 90.0
	rig.process_stick(right, 0.8)
	check(near(rad_to_deg(fwd_before.signed_angle_to(rig.head_forward_flat(), Vector3.UP)), -90.0, 0.1), "turn angle follows the comfort setting (90)")
	rig.process_stick(right, 0.0)
	rig.settings.snap_turn_degrees = 45.0
	rig.process_stick(left, 0.0)
	rig.aim_node(left).global_transform = Transform3D(Basis(Vector3.RIGHT, deg_to_rad(25)), rig.head_position() - Vector3(0, 0.5, 0))
	rig.begin_aim(left)
	var fwd_aiming := rig.head_forward_flat()
	rig.process_stick(left, 1.0)
	check(rig.head_forward_flat().dot(fwd_aiming) > 0.9999, "the aiming hand's stick sets direction, it does not turn")
	rig.cancel_aim()

	# ---- 7. Smooth (lean) movement ------------------------------------------------------------------------
	ball.set(&"is_held", false)
	var mode_changes := [0]
	rig.movement_mode_changed.connect(func(_m: int) -> void: mode_changes[0] += 1)
	rig.set_movement_mode(ComfortSettings.Movement.SMOOTH)
	rig.settings.snap_turn_degrees = 30.0  # not a mode change
	rig.settings.snap_turn_degrees = 45.0
	check(mode_changes[0] == 1, "movement_mode_changed fires only for a real mode change")
	check(not rig.begin_aim(left), "smooth mode: the trigger does not teleport")
	cam.position = Vector3(0.0, 1.7, 0.0)
	rig.reset_to_spawn()
	rig.recentre()
	var lean := rig.lean
	cam.position = Vector3(0.0, 1.7, -0.05)
	var origin_before := origin.global_position
	steps(1.0)
	check(origin.global_position.is_equal_approx(origin_before), "leaning inside the dead zone does not move you")
	cam.position = Vector3(0.0, 1.7, -0.30)
	rig.step(0.05)
	check(lean.velocity.length() <= lean.acceleration * 0.05 + 1e-4 and lean.velocity.length() > 0.0, "speed ramps up gradually")
	steps(1.5)
	check(near(lean.velocity.length(), lean.speed_for_lean(0.30), 0.01) and lean.velocity.normalized().dot(Vector3(0, 0, -1)) > 0.999, "leaning forward moves you forward at %.2f m/s" % lean.velocity.length())
	check(rig.vignette.current_restriction() > 0.3, "the vignette closes in while moving (%.0f%%)" % (rig.vignette.current_restriction() * 100.0))
	await process_frame
	check(rig.lean_guide.visible and rig.lean_guide.dot_color() == LeanGuide.COLOR_LEAN, "lean guide shows a yellow dot while leaning")
	ball.set(&"is_held", true)
	steps(1.5)
	check(lean.velocity.length() == 0.0, "holding a ball stops smooth movement (leaning to shoot never moves you)")
	ball.set(&"is_held", false)
	steps(1.0)
	check(lean.velocity.length() > 1.0, "letting go of the ball resumes movement")
	cam.position = Vector3(0.0, 1.7, 0.0)
	steps(4.0)
	check(lean.velocity.length() == 0.0 and rig.vignette.current_restriction() < 0.05, "back to the centre: stop, and the view opens again")
	# Court bounds
	rig.place_at(Vector3(5.5, 0, 0), Vector3(1, 0, 0))
	rig.recentre()
	cam.position = cam.position + Vector3(0, 0, -0.35)  # lean forward (= +X in the world now)
	steps(3.0)
	check(rig.head_position().x <= rig.court_center.x + rig.court_half_extents.x + 0.001, "you stop at the court edge (x = %.2f)" % rig.head_position().x)
	cam.position = Vector3(0.0, 1.7, 0.0)
	rig.recentre()
	# Auto-calibration after switching to smooth
	rig.set_movement_mode(ComfortSettings.Movement.TELEPORT)
	lean.is_calibrated = false
	rig.set_movement_mode(ComfortSettings.Movement.SMOOTH)
	rig.set_process(true)
	cam.position = Vector3(0.2, 1.6, 0.1)
	await wait(rig.auto_calibrate_delay + 0.3)
	rig.set_process(false)
	check(lean.is_calibrated and near(lean.centre.x, 0.2) and near(lean.centre.y, 0.1), "the lean centre is set automatically after switching to smooth")

	# ---- 8. Buttons --------------------------------------------------------------------------------------
	cam.position = Vector3(0.0, 1.7, 0.0)
	rig._on_button_pressed("ax_button", right)
	check(near(lean.centre.y, 0.0), "A/X in smooth mode re-centres")
	rig.set_movement_mode(ComfortSettings.Movement.TELEPORT)
	rig.place_at(Vector3(3, 0, 3), Vector3(1, 0, 0))
	rig._on_button_pressed("ax_button", left)
	check(near(rig.head_position().x, 0) and near(rig.head_position().z, 0) and facing_dot(Vector3(0, 0, -1)) > 0.999, "A/X in teleport mode returns to the shooting spot")

	# ---- 9. Comfort panel -----------------------------------------------------------------------------------
	var panel := rig.comfort_panel
	rig._on_button_pressed("menu_button", right)
	check(not panel.is_open(), "the right Menu button (system button) does not open the panel")
	rig._on_button_pressed("menu_button", left)
	check(panel.is_open() and rig.is_menu_open() and not rig.can_move(), "left Menu opens the comfort panel and pauses movement")
	var to_panel := panel.global_position - rig.head_position()
	check(to_panel.normalized().dot(Vector3(0, 0, -1)) > 0.9 and panel.global_basis.z.dot(Vector3(0, 0, 1)) > 0.99, "panel opens in front of the player, facing them")
	check(panel._move_button.collision_layer == WorldUtil.LAYER_UI, "panel buttons are on the UI layer for the laser")
	check(Array(panel.button_texts()) == ["MOVE: TELEPORT", "TURN: 45°", "VIGNETTE: ON"], "panel shows the current settings")
	panel._move_button.press()
	panel._turn_button.press()
	panel._vignette_button.press()
	check(rig.settings.movement == ComfortSettings.Movement.SMOOTH and rig.settings.snap_turn_degrees == 90.0 and not rig.settings.vignette, "buttons change mode, turn angle and vignette")
	check(Array(panel.button_texts()) == ["MOVE: SMOOTH", "TURN: 90°", "VIGNETTE: OFF"], "labels update after each press")
	panel._close_button.press()
	check(not panel.is_open() and panel._move_button.collision_layer == 0 and rig.can_move(), "CLOSE hides the panel and its buttons stop catching rays")
	rig.settings.vignette = true
	rig.set_movement_mode(ComfortSettings.Movement.TELEPORT)
	rig.settings.snap_turn_degrees = 45.0

	# ---- 10. Settings save and load ----------------------------------------------------------------------
	var saved := ComfortSettings.new()
	saved.movement = ComfortSettings.Movement.SMOOTH
	saved.snap_turn_degrees = 30.0
	saved.vignette = false
	var path := "user://test_comfort.cfg"
	check(saved.save_to(path) == OK, "settings save to user://")
	var loaded := ComfortSettings.new()
	check(loaded.load_from(path) and loaded.movement == ComfortSettings.Movement.SMOOTH and loaded.snap_turn_degrees == 30.0 and not loaded.vignette, "settings load back the same")
	check(not ComfortSettings.new().load_from("user://does_not_exist.cfg"), "a missing file keeps the defaults")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var turns := ComfortSettings.new()
	check(turns.next_turn_step() == 90.0 and turns.next_turn_step() == 30.0 and turns.next_turn_step() == 45.0, "turn steps cycle 45 -> 90 -> 30 -> 45")

	# ---- 11. Glide vignette ------------------------------------------------------------------------------------
	rig.reset_to_spawn()
	rig.step(0.5)
	rig.teleport_to(Vector3(0, 0, -3), Vector3(0, 0, -1))
	for i in 5:
		rig.step(0.02)
	check(rig.vignette.current_restriction() > 0.1, "the view narrows during the teleport glide (%.0f%%)" % (rig.vignette.current_restriction() * 100.0))
	while rig.busy:
		await process_frame
	rig.settings.vignette = false
	steps(3.0)
	rig.teleport_to(Vector3(0, 0, 0), Vector3(0, 0, -1))
	for i in 5:
		rig.step(0.02)
	check(rig.vignette.current_restriction() < 0.01, "with the vignette off, the glide stays clear")
	while rig.busy:
		await process_frame
	rig.settings.vignette = true

	# ---- 12. Perf monitor ---------------------------------------------------------------------------------------
	var perf: PerfMonitor = scene.get_node("PerfMonitor")
	perf.set_process(false)
	perf.report()  # flush the real frames collected so far
	for i in 90:
		perf.add_frame(1.0 / 72.0)
	for i in 10:
		perf.add_frame(1.0 / 50.0)
	var report := perf.report()
	check(report.begins_with("[PERF]") and report.contains("over budget 10%") and report.contains("worst 20.0 ms"), "perf report: " + report)

	print("\nplayer_rig: %s" % ("ALL PASSED" if fails == 0 else "%d FAILED" % fails))
	quit(fails)
