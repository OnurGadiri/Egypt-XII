extends SceneTree

var stage
var rig: Skeleton3D
var failures := 0
var feet := ["LeftFoot", "RightFoot"]

func _initialize():
    run.call_deferred()

func key(code, down):
    var event := InputEventKey.new()
    event.keycode = code
    event.pressed = down
    Input.parse_input_event(event)

func check(ok, message):
    if not ok:
        push_error(message)
        failures += 1

func point(bone: String) -> Vector3:
    return rig.global_transform * rig.get_bone_global_pose(rig.find_bone(bone)).origin

func frames(count):
    for i in count:
        await physics_frame

func run():
    change_scene_to_file("res://court.tscn")
    for i in 5: await process_frame
    stage = current_scene
    rig = stage.model.find_child("Skeleton3D", true, false)
    stage.hero.position = Vector3(0., 0., 12.)
    stage.explore(true)
    stage.move_heading = 0.
    stage.hero.rotation.y = PI
    await frames(6)
    var ankle := [point(feet[0]), point(feet[1])]
    var standing := point("Head").y
    var drift := 0.
    var max_step := 0.
    var head := standing
    for i in 155:
        if i in [0, 48, 97, 111]:
            key(KEY_C, true)
        if i in [2, 50, 99, 113]:
            key(KEY_C, false)
        await physics_frame
        var y := point("Head").y
        max_step = maxf(max_step, absf(y-head))
        head = y
        for j in 2:
            drift = maxf(drift, point(feet[j]).distance_to(ankle[j]))
        if i==42:
            print("Head drop (m) ", standing-y)
            check(standing-y > .37 and standing-y < .56, "Crouch height")
            check(point("LeftLeg").z < point("LeftFoot").z-.18, "Knee flexion")
        if i in [92, 154]:
            check(absf(standing-y)<.025, "Rise or interrupted crouch")
    print("Standing ankle drift (mm) ", drift*1000, ", largest vertical step (mm) ", max_step*1000)
    check(drift < .004 and max_step < .035, "Stationary stance discontinuity")
    key(KEY_W, true)
    await frames(39)
    key(KEY_CTRL, true)
    var planted := {}
    var slip := 0.
    var transitions := 0.
    var height := 0.
    var samples := 0
    var start: Vector3
    for i in 244:
        if i==49: key(KEY_SHIFT, true)
        if i==184:
            var dist := start.distance_to(stage.hero.position)
            print("Two seconds low (m) ", dist)
            check(absf(dist - 2.*stage.LOW_SPEED)<.01, "Low gait speed")
            key(KEY_SHIFT, false)
            key(KEY_CTRL, false)
        await physics_frame
        if i==63: start=stage.hero.position
        var phase: float = stage.animation.current_animation_position / stage.animation.current_animation_length
        for j in 2:
            var t := fposmod(phase+j*.5, 1.)
            if t < .12 or t > .355:
                planted.erase(j)
                continue
            var pos := point(feet[j])
            if not planted.has(j): planted[j]=pos
            var drift_m := pos.distance_to(planted[j])
            if i>54 and i<184:
                samples+=1
                slip=maxf(slip,drift_m)
                height=maxf(height,absf(pos.y-.087))
            transitions=maxf(transitions,drift_m)
    print("Low flat samples ", samples, ", drift (mm) ", slip*1000, ", vertical error (mm) ", height*1000, ", with transitions (mm) ", transitions*1000)
    check(samples > 40 and slip < .009 and height < .007, "Low planted foot")
    check(transitions < .009, "Stance change foot slip")
    check(stage.stance.depth==0., "Ctrl release")
    key(KEY_SHIFT, true)
    await frames(30)
    stage.action(KEY_C)
    await frames(55)
    check(stage.stance.depth==1. and stage.animation.current_animation=="Walk", "Sprint to crouch")
    key(KEY_W, false)
    key(KEY_SHIFT, false)
    await frames(28)
    check(stage.foot_phase==-1 and stage.stance.depth==1., "Stopped in crouch")
    stage.hero.position=stage.DESK+Vector3(0,0,1.1)
    stage.action(KEY_E)
    await frames(67)
    check(stage.delivery==1 and stage.stance.depth==0., "Stand for handoff")
    stage.explore(false)
    for player in [stage.wind, stage.shoe, stage.shoe.cloth, stage.seal]: player.stop()
    for i in 10:
        OS.delay_msec(12)
        await process_frame
    print("Stance failures: ", failures)
    quit(1 if failures else 0)
