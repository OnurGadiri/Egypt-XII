extends SceneTree

# Measure the feet after imported animation, physics and camera-relative movement.
var stage
var rig: Skeleton3D
var failures := 0
var slip := {"Walk": 0., "Run": 0.}
var heights := {"Walk": 0., "Run": 0.}
var plant_samples := {"Walk": 0, "Run": 0}
var last_plant := {}
var last_phase := 0.
var last_clip := ""
var steady_frames := 0
var changes := 0

func _initialize():
    run.call_deferred()

func check(ok, message):
    if not ok:
        failures += 1
        push_error(message)

func key(code, down):
    var event := InputEventKey.new()
    event.keycode = code
    event.pressed = down
    Input.parse_input_event(event)

func inspect_step():
    var player: AnimationPlayer = stage.animation
    var name := player.current_animation
    if name != "Walk" and name != "Run":
        last_clip = ""
        last_plant.clear()
        return
    var phase := player.current_animation_position / player.current_animation_length
    if name != last_clip:
        if not last_clip.is_empty():
            changes += 1
            var step := fposmod(phase - last_phase, 1.)
            check(step < .04, "Lost phase on %s to %s, delta %.3f" % [last_clip, name, step])
        steady_frames = 0
        last_plant.clear()
    last_phase = phase
    last_clip = name
    steady_frames += 1
    if steady_frames < 18:
        return
    for side in ["Left", "Right"]:
        var local_phase := fposmod(phase + (.5 if side == "Right" else 0.), 1.)
        # Flat support only. The heel and toes pivot during the rest of stance.
        var flat := local_phase >= .12 and local_phase <= .355
        if name == "Run":
            flat = local_phase >= .065 and local_phase <= .158
        if not flat:
            last_plant.erase(side)
            continue
        var bone := rig.find_bone(side + "Foot")
        var ankle := rig.global_transform * rig.get_bone_global_pose(bone).origin
        if not last_plant.has(side):
            last_plant[side] = ankle
        else:
            plant_samples[name] += 1
            var start: Vector3 = last_plant[side]
            var drift := Vector2(start.x-ankle.x, start.z-ankle.z).length()
            slip[name] = maxf(slip[name], drift)
            heights[name] = maxf(heights[name], absf(ankle.y - .087))

func travel(frames):
    for i in frames:
        await physics_frame
        inspect_step()

func run():
    change_scene_to_file("res://court.tscn")
    for i in 5: await process_frame
    stage = current_scene
    rig = stage.model.find_child("Skeleton3D", true, false)
    stage.hero.position = Vector3(0., 0., 12.)
    stage.explore(true)
    stage.move_heading = 0.
    stage.hero.rotation.y = PI
    key(KEY_W, true)
    var second := Engine.physics_ticks_per_second
    await travel(39)
    var start: Vector3 = stage.hero.position
    await travel(second)
    var walked := start.distance_to(stage.hero.position)
    check(stage.animation.current_animation == "Walk", "Walking")
    check(absf(walked - 1.4) < .01, "Unexpected walk speed")
    key(KEY_SHIFT, true)
    await travel(7)
    check(stage.stance.run_scale < .9 and stage.stance.run_scale > .53, "Shorter accelerating stride")
    await travel(11)
    check(absf(stage.stance.run_scale-1.) < .01,"Full stride after acceleration")
    check(stage.hero.get_real_velocity().length() > 5.15, "Slow acceleration from walk")
    start = stage.hero.position
    await travel(second)
    var ran := start.distance_to(stage.hero.position)
    print("One second at full speed in meters. Walk ", snappedf(walked, .01), ", run ", snappedf(ran, .01))
    check(absf(ran - 5.2) < .01, "Unexpected run speed")
    check(absf(stage.animation.speed_scale - 1.) < .01, "Run cycle does not match ground speed")
    await travel(33)
    check(stage.animation.current_animation == "Run", "Running")
    var spm: float = 120.*stage.animation.speed_scale/stage.animation.current_animation_length
    check(absf(spm-180.)<.1, "Running cadence")
    var reach := [0.,0.]
    var heel := [0.,0.]
    var last_wrist := [Vector3.ZERO, Vector3.ZERO]
    var max_step := 0.
    for i in 41:
        await travel(1)
        for j in 2:
            var side := "Left" if j == 0 else "Right"
            var hand := rig.get_bone_global_pose(rig.find_bone(side+"Hand")).origin
            var foot := rig.get_bone_global_pose(rig.find_bone(side+"Foot")).origin
            reach[j] = maxf(reach[j],hand.y)
            heel[j] = maxf(heel[j],foot.y)
            if i>0: max_step = maxf(max_step,hand.distance_to(last_wrist[j]))
            last_wrist[j] = hand
    print("Run at ",snappedf(spm,.1)," steps/min. Peak wrist heights ",reach,", heel heights ",heel)
    check(minf(heel[0],heel[1])>.41,"Both heels recover")
    check(absf(reach[0]-reach[1])<.13 and max_step<.18,"Balanced arms and continuous loop")
    key(KEY_SHIFT, false)
    await travel(86)
    check(changes == 2, "Expected two matched gait changes")
    key(KEY_W, false)
    await travel(23)
    check(stage.animation.current_animation == "Idle", "Stopping")
    # A full sprint must still stop within reach of the delivery desk.
    key(KEY_W, true)
    key(KEY_SHIFT, true)
    await travel(33)
    check(stage.hero.get_real_velocity().length() > 5.15, "Sprint from rest")
    start = stage.hero.position
    key(KEY_W, false)
    key(KEY_SHIFT, false)
    await travel(21)
    var stopping_distance := start.distance_to(stage.hero.position)
    print("Sprint braking distance in meters ", snappedf(stopping_distance, .01))
    check(stopping_distance < .75 and stage.animation.current_animation == "Idle", "Sprint braking")
    for clip in ["Walk", "Run"]:
        print(clip, " flat samples ", plant_samples[clip], ", max horizontal drift (mm) ", snappedf(slip[clip]*1000,.01), ", height error (mm) ", snappedf(heights[clip]*1000,.01))
        check(plant_samples[clip] > 5, "Missing plant samples in " + clip)
        check(slip[clip] < .012 and heights[clip] < .007, "Unstable plant in " + clip)
    # Push into the middle of the order desk until the body comes to rest.
    stage.hero.position = stage.DESK + Vector3(0., 0., 2.)
    key(KEY_W, true)
    key(KEY_SHIFT, true)
    await travel(69)
    check(stage.animation.current_animation == "Idle" and stage.foot_phase == -1, "Stepping against wall")
    key(KEY_W, false)
    key(KEY_SHIFT, false)
    stage.explore(false)
    for player in [stage.wind, stage.shoe, stage.shoe.cloth, stage.seal]:
        player.stop()
    for i in 10:
        OS.delay_msec(12)
        await process_frame
    print("Locomotion failures: ", failures)
    quit(1 if failures else 0)
