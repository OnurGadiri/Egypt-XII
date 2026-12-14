extends SceneTree

var stage
var failures := 0

func _initialize():
    run.call_deferred()

func check(value, description):
    if not value:
        failures += 1
        push_error(description)

func key(code, down):
    var event := InputEventKey.new()
    event.keycode = code
    event.pressed = down
    Input.parse_input_event(event)

func tap(code):
    key(code, true)
    await process_frame
    key(code, false)
    await process_frame

func approach(point: Vector3, sprint: bool, radius := 1.75):
    key(KEY_SHIFT, sprint)
    key(KEY_W, true)
    var expected := "Run" if sprint else "Walk"
    var moving := false
    for i in 510:
        var delta: Vector3 = point - stage.hero.position
        if delta.length() < radius:
            break
        stage.move_heading = atan2(-delta.x, -delta.z)
        await physics_frame
        moving = moving or stage.animation.current_animation == expected
    key(KEY_W, false)
    key(KEY_SHIFT, false)
    for i in 22:
        await physics_frame
    check(moving, "Expected movement clip " + expected)
    check(stage.hero.position.distance_to(point) < radius, "Could not reach %s from %s" % [point, stage.hero.position])

func run():
    change_scene_to_file("res://court.tscn")
    for i in 5:
        await process_frame
    stage = current_scene
    var rig = stage.model.find_child("Skeleton3D", true, false)
    print("Hori rig: ", rig.get_bone_count(), " bones. Clips: ", stage.animation.get_animation_list())
    check(rig.get_bone_count() >= 54, "Missing rig bones")
    # Camera motion should never move a light patch across the scenery.
    var stone = stage.court.find_children("*","MeshInstance3D",true,false)[0]
    var outfit = stage.model.find_children("*","MeshInstance3D",true,false)[0]
    for lamp in [stage.key, stage.rim, stage.sun_key]:
        check((lamp.light_cull_mask & stone.layers) == 0, "Character light spills onto the court")
        check((lamp.light_cull_mask & outfit.layers) != 0, "Character light misses Hori")
    for clip in stage.modes + ["Handle"]:
        check(stage.animation.has_animation(clip), "Missing " + clip)
    await tap(KEY_3)
    check(stage.view == 2, "Gear view")
    await tap(KEY_SPACE)
    check(stage.animation.current_animation == "Walk", "Preview walk")
    await tap(KEY_SPACE)
    check(stage.animation.current_animation == "Run", "Preview run")
    var period = stage.court.period
    for i in 3:
        await tap(KEY_L)
        check(stage.court.period == (period + i + 1) % 3, "Lighting change")
    await tap(KEY_ENTER)
    check(stage.walking, "Enter courtyard")
    await tap(KEY_E)
    check(stage.delivery == 0, "Picking up from too far away")
    await approach(stage.DESK, false)
    await tap(KEY_E)
    await tap(KEY_TAB)
    check(not stage.handling and stage.delivery == 0 and stage.court.letters[0].visible, "Cancel before contact")
    await tap(KEY_ENTER)
    await approach(stage.DESK, true)
    await tap(KEY_E)
    check(stage.handling, "Reach for the order")
    for i in 65: await physics_frame
    check(stage.delivery == 1 and not stage.court.letters[0].visible, "Order pickup")
    await tap(KEY_E)
    check(stage.delivery == 1, "Cannot deliver before reaching quay")
    await approach(Vector3(1,0,0), true, 0.9)
    await approach(Vector3(10,0,0), true, 0.9)
    await approach(stage.QUAY, true)
    await tap(KEY_E)
    for i in 65: await physics_frame
    check(stage.delivery == 2 and stage.court.letters[1].visible, "Delivery at quay")
    await tap(KEY_R)
    check(stage.delivery == 0 and stage.court.letters[0].visible and not stage.court.letters[1].visible, "Replay")
    await tap(KEY_TAB)
    check(not stage.walking and stage.hero.position == Vector3.ZERO, "Return to character")
    # Fixed-step tests can run much faster than the audio mixer.
    for player in [stage.wind, stage.shoe, stage.shoe.cloth, stage.seal]:
        player.stop()
    for i in 10:
        OS.delay_msec(12)
        await process_frame
    print("River Court failures: ", failures)
    quit(1 if failures else 0)
