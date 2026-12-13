extends SceneTree
var stage
var failures := 0
var previous_sample: AudioStream
var previous_side := -1
var last_contact := -1
var drift := 0.
var samples := 0
var planted := {}

func _initialize():
    run.call_deferred()

func check(ok, label):
    if not ok:
        failures += 1
        push_error(label)

func key(code, down):
    var event := InputEventKey.new()
    event.keycode = code
    event.pressed = down
    Input.parse_input_event(event)

func measure(count, low):
    var rig: Skeleton3D = stage.stance.rig
    var stepper = stage.shoe
    var start: int = stepper.contacts
    planted.clear()
    for i in count:
        stage.move_heading += .009
        await physics_frame
        var anim: AnimationPlayer = stage.animation
        var phase := anim.current_animation_position / anim.current_animation_length
        for j in 2:
            var local := fposmod(phase + j*.5, 1.)
            if local < .12 or local > .35:
                planted.erase(j)
                continue
            var ankle := rig.global_transform * rig.get_bone_global_pose(stage.stance.legs[j].foot).origin
            if not planted.has(j): planted[j] = ankle
            var diff: Vector3 = ankle - planted[j]
            drift = maxf(drift, Vector2(diff.x, diff.z).length())
            samples += 1
        if last_contact == stepper.contacts: continue
        check(stepper.last_side != previous_side, "Repeated foot")
        check(stepper.stream != previous_sample, "Repeated sample")
        check((stepper.SOFT if low else stepper.STONE).has(stepper.stream), "Incorrect footstep bank")
        check((stepper.volume_db < -17.) == low, "Incorrect contact level")
        previous_sample = stepper.stream
        previous_side = stepper.last_side
        last_contact = stepper.contacts
    var events: int = stepper.contacts - start
    print("Quiet " if low else "Regular ", events, " contacts")
    check(events >= 5 and events <= 7, "Contact count")

func run():
    change_scene_to_file("res://court.tscn")
    for i in 4: await process_frame
    stage = current_scene
    stage.explore(true)
    stage.hero.position = Vector3(2.,0.,6.)
    stage.move_heading = 0.
    stage.hero.rotation.y = PI
    key(KEY_W, true)
    for i in 46: await physics_frame
    last_contact = stage.shoe.contacts
    await measure(180, false)
    key(KEY_CTRL, true)
    for i in 50: await physics_frame
    previous_side = -1
    last_contact = stage.shoe.contacts
    await measure(180, true)
    check(stage.shoe.cloth.stream != null, "Missing cloth layer")
    print("Curving walk flat samples ", samples, ", max horizontal drift (mm) ", snappedf(drift*1000.,.01))
    check(samples > 90 and drift < .009, "Foot drift in turn")
    key(KEY_W, false)
    key(KEY_CTRL, false)
    for i in 44: await physics_frame
    var final_count: int = stage.shoe.contacts
    for i in 65: await physics_frame
    check(stage.shoe.contacts == final_count, "Footsteps after stopping")
    for player in [stage.wind,stage.shoe,stage.shoe.cloth,stage.seal]: player.stop()
    for i in 10:
        OS.delay_msec(12)
        await process_frame
    print("Stride audio failures: ", failures)
    quit(1 if failures else 0)
