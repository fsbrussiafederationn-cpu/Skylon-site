extends SceneTree
# Run with --fixed-fps 60 and an isolated XDG_DATA_HOME for a clean pilot.
# Uses real touch event dispatch (including transformed viewport coordinates).
var game
var failed := 0
var frame_count := 0
var pilot_yaw := 0.0
var pilot_initial := 0.0
var kvn_initial := 0.0

var attitudes_drawn := 0

# На дисплее Godot проверяет триангуляцию даже при вертикальном пикировании.
# scripts/test.sh отклоняет весь набор при любой ошибке рендера.
func draw_vampire_angles():
    var ui = game.ui
    for pitch in [-90., -89., -80., -77., -72., -70., -45., 0., 45., 70., 72., 77., 80., 89., 90.]:
        for roll in 24:
            var body := Basis.from_euler(Vector3(deg_to_rad(pitch), .5, deg_to_rad(15. * roll)))
            ui.hud.vampire._horizon(ui, Vector2(70., 70.), 40., body)
            attitudes_drawn += 1

func _initialize():
    call_deferred("test")

func _process(_delta):
    frame_count += 1
    if frame_count > 1000:
        printerr("FAIL test watchdog, last mode: ", game.mode if game else "uninitialized")
        quit(1)
    return false

func check(passed: bool, what: String):
    print("PASS " if passed else "FAIL ", what)
    if not passed:
        failed += 1

func frames(n := 3):
    for i in n:
        await process_frame

func finger(id, p, phase):
    var event
    if phase == 0:
        event = InputEventScreenDrag.new()
    else:
        event = InputEventScreenTouch.new()
        event.pressed = phase == 1
    event.position = Vector2(p.x * root.size.x / game.ui.w, p.y * root.size.y / game.ui.h)
    event.index = id
    Input.parse_input_event(event)
    Input.flush_buffered_events()

func click(k):
    var target = game.ui.buttons.get(k)
    if target == null:
        check(false, "Missing button %s in %s" % [k, game.ui.buttons.keys()])
        await frames()
        return
    finger(4, target.get_center(), 1)
    await frames(1)
    finger(4, target.get_center(), -1)
    await frames(2)

func slide(idx: int, fraction: float):
    if not game.ui.tracks.has(idx):
        check(false, "Missing track %d in %s" % [idx, game.ui.tracks.keys()])
        return
    var track: Rect2 = game.ui.tracks[idx]
    var pt := track.get_center()
    var end := Vector2(track.position.x + track.size.x * fraction, pt.y)
    finger(3, pt, 1)
    finger(3, end, 0)
    finger(3, end, -1)
    await frames(2)

func profile_value(section: String, key: String) -> float:
    var cfg := ConfigFile.new()
    if cfg.load("user://acro.cfg") != OK:
        return -999.0
    return float(cfg.get_value(section, key, -999.0))

func choose(use_kvn: bool):
    if game.kvn != use_kvn:
        await click("kvn" if use_kvn else "fpv")
    check(game.kvn == use_kvn and game.model.visible and game.mode == "intro",
        "KVN preview" if use_kvn else "FPV preview")

func settings_test():
    await choose(false)
    await click("settings")
    check(game.in_settings and game.ui.tracks.size() == 5, "Rates tab by default")
    await click("defaults")
    pilot_initial = game.quad.rates.z
    await slide(2, 0.84)
    pilot_yaw = game.quad.rates.z
    check(pilot_yaw > 600.0 and pilot_yaw != pilot_initial, "Yaw changed by drag")
    await click("tab1")
    check(game.ui.tracks.size() >= 4, "Camera tab")
    var tilt: float = game.settings.tilt
    await slide(0, .74)
    check(not is_equal_approx(tilt, game.settings.tilt), "Camera tilt control")
    var fov: float = game.settings.fov
    await slide(1, .32)
    check(not is_equal_approx(fov, game.settings.fov), "Field of view control")
    await slide(2, .88)
    await slide(3, .72)
    await click("tab2")
    check(game.ui.tracks.size() >= 5, "Touch tab")
    var saved_sticks: Dictionary = game.settings.duplicate()
    for i in 5:
        await slide(i, [.92, .38, .79, .84, .71][i])
    var changed: Array = []
    for k in saved_sticks:
        if game.settings[k] != saved_sticks[k]:
            changed.append(k)
    check(changed.size() == 5, "Radius, opacity, both offsets, dead zone respond")
    await click("tab3")
    await click("quality2")
    await click("fps90")
    check(Engine.max_fps == 90, "FPS cap 90")
    await click("close_save")
    check(is_equal_approx(profile_value("pilot", "fps"), 90.0) and
        is_equal_approx(profile_value("pilot", "yaw"), pilot_yaw), "FPV profile saved")
    await choose(true)
    await click("settings")
    await click("defaults")
    kvn_initial = game.quad.rates.z
    await click("tab0")
    await slide(2, .16)
    var kvn_yaw: float = game.quad.rates.z
    check(not is_equal_approx(kvn_yaw, pilot_yaw) and not is_equal_approx(kvn_yaw, kvn_initial), "KVN custom yaw")
    await click("close_save")
    check(is_equal_approx(profile_value("kvn", "yaw"), kvn_yaw) and
        is_equal_approx(profile_value("pilot", "yaw"), pilot_yaw), "Both profiles persisted separately")
    await choose(false)
    check(is_equal_approx(game.quad.rates.z, pilot_yaw), "Switch restores FPV profile")
    await click("settings")
    await click("defaults")
    check(is_equal_approx(game.quad.rates.z, pilot_initial), "Reset default rates")
    for k in changed:
        check(game.settings[k] == saved_sticks[k], "Default restored: " + k)
    await click("tab1")
    await slide(2, .9)
    await click("close_save")
    check(is_equal_approx(profile_value("kvn", "yaw"), kvn_yaw), "FPV reset leaves KVN settings intact")

func altitude_and_camera():
    await click("free")
    check(game.mode == "flight" and game.pov.current and game.quad.enabled and not game.model.visible, "FPV camera and arm")
    var stationary_fov: float = game.pov.fov
    var a: Vector2 = game.ui.left_center
    var b: Vector2 = game.ui.right_center
    finger(0, a + Vector2(0,114), 1)
    finger(0, a + Vector2(0,-29), 0)
    await frames(28)
    check(game.quad.position.y > .22, "Lift")
    check(game.distance_flown > .1 and game.ground_speed < .05, "Vertical path counts without adding ground speed")
    check(game.audio._sport.playing and game.audio._sport.volume_linear > .02 and game.audio._light.volume_linear < .005, "FPV motor active")
    finger(1, b + Vector2(46,0), 1)
    await frames(5)
    check(game.quad.axes.x > .2 and game.quad.throttle > .6, "Two fingers")
    finger(0, a, -1)
    finger(1, b, -1)
    await frames(5)
    check(game.quad.throttle > .6 and game.quad.axes.is_zero_approx(), "Throttle latched, spring axes centered")
    game.quad.linear_velocity = Vector3(12, 14, -16)
    await frames(11)
    var v: Vector3 = game.quad.linear_velocity
    var horizontal := Vector2(v.x,v.z).length()
    check(absf(game.ground_speed - horizontal) < .75 and game.ground_speed < v.length() - 1., "Horizontal speed in m/s")
    check(game.pov.fov > stationary_fov + .2, "Camera widens at speed")
    check(game.audio._air.playing and game.audio._air.volume_linear > .001, "Air layer active at speed")
    check(game.signal_level >= 0. and game.signal_level <= 1., "Radio signal normalized")
    await click("pause")
    check(game.mode == "pause" and paused, "Pause")
    var pt: Vector3 = game.quad.position
    var path: float = game.distance_flown
    var before: float = game.audio._sport.volume_linear
    await frames(7)
    check(pt.is_equal_approx(game.quad.position) and is_equal_approx(path,game.distance_flown), "Pause freezes physics and distance")
    check(game.audio._sport.volume_linear < .01 or game.audio._sport.volume_linear < before, "Audio fades on pause")
    await click("settings")
    await click("close")
    await click("resume")
    check(game.mode == "flight" and not paused, "Resume")
    await click("restart")
    await frames(8)
    check(game.mode == "flight" and game.quad.throttle == 0 and game.quad.position.y < .08 and game.quad.rotation.length() < .02, "Reset")
    check(game.distance_flown < .05 and game.ground_speed < .05, "Reset telemetry")

func crash_and_home():
    var name := "KVN" if game.kvn else "FPV"
    game.quad.position.y = 1.5
    game.quad.linear_velocity = Vector3(0,-5,0)
    await frames(30)
    check(game.mode == "crash", name + " crash")
    await click("start")
    check(game.mode == "flight" and game.quad.enabled and game.distance_flown < .05, name + " retry")
    await click("pause")
    await click("home")
    check(game.mode == "intro" and not paused and game.model.visible, name + " home again")

func kvn_test():
    await choose(true)
    check(is_equal_approx(game.quad.rates.z, profile_value("kvn", "yaw")), "Switch restores KVN profile")
    await click("settings")
    await click("defaults")
    await click("close_save")
    check(is_equal_approx(game.quad.rates.z, kvn_initial), "KVN reset")
    await click("free")
    check(game.kvn and game.mode == "flight" and game.SPOOL_LENGTH > 0.0, "KVN armed")
    var a: Vector2 = game.ui.left_center
    finger(0, a + Vector2(0,-53), 1)
    finger(0, a, -1)
    await frames(33)
    check(game.quad.position.y > .3 and game.distance_flown > .2, "KVN ascends and accumulates 3D cable path")
    check(game.audio._light.playing and game.audio._light.volume_linear > .02 and game.audio._sport.volume_linear < .005, "KVN motor selected")
    var start: Vector3 = game.quad.position
    var initial: float = game.distance_flown
    game.quad.linear_velocity = Vector3(16, 1, 0)
    await frames(12)
    var midway: float = game.distance_flown
    game.quad.linear_velocity = Vector3(-16, 1, 0)
    await frames(12)
    var travelled: float = game.distance_flown - initial
    var displacement := start.distance_to(game.quad.position)
    check(midway > initial + 1 and game.distance_flown > midway + 1 and travelled > displacement + 2, "Out-and-back consumes path length, not displacement")
    check(game.distance_flown < game.SPOOL_LENGTH and game.signal_level >= 0 and game.signal_level <= 1, "KVN telemetry in range")
    await click("restart")
    check(game.distance_flown < .05 and game.quad.throttle == 0., "KVN restart replenishes spool")
    await crash_and_home()

func test():
    game = load("res://main.tscn").instantiate()
    root.add_child(game)
    await frames(6)
    print("screen ", game.ui.size, " / ", root.size)
    check(game.mode == "intro" and game.model.visible, "Preflight")
    await click("info")
    check(game.ui.info, "Help")
    await click("help_foot")
    check(game.ui.help_foot and not game.ui.buttons.has("foot"), "Help shows foot controls and blocks underlying menu")
    await click("help_flight")
    check(not game.ui.help_foot and game.ui.info, "Flight help tab")
    await click("close_info")
    await choose(true)
    await settings_test()
    await click("spawn1")
    check(game.on_ground, "Ground mode selected")
    await altitude_and_camera()
    await crash_and_home()
    await kvn_test()
    game.ui.draw.connect(draw_vampire_angles, CONNECT_ONE_SHOT)
    game.ui.queue_redraw()
    await frames(3)
    check(attitudes_drawn == 360, "Vampire horizon full pitch and roll sweep")
    await frames(30)
    game.queue_free()
    await frames(3)
    OS.delay_msec(300)
    print("Failures: ", failed)
    quit(1 if failed else 0)
