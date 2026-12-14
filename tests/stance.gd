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
    var supports := {}
    var lifted := [false,false]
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
            var foot = stage.stance.steps.feet[j]
            if not foot.planted:
                supports.erase(j)
                if foot.height>.03: lifted[j]=true
                continue
            var pos := point(feet[j])
            if not supports.has(j): supports[j] = pos
            drift = maxf(drift,pos.distance_to(supports[j]))
        check(not supports.is_empty(),"No support while changing stance")
        if i==42:
            print("Head drop (m) ", standing-y)
            check(standing-y > .37 and standing-y < .56, "Crouch height")
            check(lifted[0] and lifted[1],"Missing placement steps")
            check(point("RightLeg").y>.05 and point("RightLeg").y<.1,"Rear knee contact")
            check(point("RightFoot").z>point("RightLeg").z+.38,"Rear leg extended")
            check(point("LeftLeg").y>.47 and absf(point("LeftLeg").z-point("LeftFoot").z)<.12,"Front knee support")
            check(absf(point("LeftFoot").y-.087)<.005,"Front sole contact")
            check(absf(stage.collision.shape.height-stage.CROUCH_HEIGHT)<.001,"Crouch collider")
        if i in [92, 154]:
            check(absf(standing-y)<.025, "Rise or interrupted crouch")
    print("Support ankle drift (mm) ", drift*1000, ", largest vertical step (mm) ", max_step*1000)
    check(drift < .004 and max_step < .035, "Stationary stance discontinuity")
    key(KEY_W, true)
    await frames(39)
    key(KEY_CTRL, true)
    var planted := {}
    var slip := 0.
    var transitions := 0.
    var height := 0.
    var samples := 0
    var strikes := []
    var last_foot := -1
    var hip_min := 1.
    var hip_max := -1.
    var head_sway := 0.
    var clearance := 1.
    var track := 1.
    var wrist_bend := 0.
    var swing := [0.,0.]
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
        if i>=60 and i<184:
            var hip: Vector3 = point("Hips")-stage.hero.position
            hip_min = minf(hip_min,hip.x)
            hip_max = maxf(hip_max,hip.x)
            head_sway = maxf(head_sway,absf(point("Head").x-stage.hero.position.x))
            var gap := point(feet[0])-point(feet[1])
            track = minf(track,gap.dot(rig.global_basis.x))
            var side: int = stage.shoe.last_side
            if side!=last_foot:
                if last_foot>=0: strikes.append(i)
                last_foot=side
            for j in 2:
                var limb := "Left" if j==0 else "Right"
                var wrist := point(limb+"Hand")
                var forearm := wrist-point(limb+"ForeArm")
                var hand := point(limb+"HandMiddle1")-wrist
                wrist_bend = maxf(wrist_bend,forearm.angle_to(hand))
                clearance = minf(clearance,point(limb+"Hand").distance_to(point(limb+"Leg")))
                swing[j] = maxf(swing[j],point(feet[j]).y)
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
    print("Crouch strikes ",strikes,", hip travel ",hip_max-hip_min,", head sway ",head_sway,", wrist to knee ",clearance)
    check(strikes.size()>=4,"Missing low steps")
    for i in range(1,strikes.size()):
        var seconds := float(strikes[i]-strikes[i-1])/Engine.physics_ticks_per_second
        check(seconds>.44 and seconds<.54,"Crouch step timing")
    check(hip_min<-.03 and hip_max>.03 and head_sway<.08,"Crouch weight transfer")
    print("Minimum ankle spacing (m) ",track,", peak wrist bend (degrees) ",rad_to_deg(wrist_bend))
    check(track>.255 and track<.32,"Crouched foot spacing")
    check(wrist_bend<deg_to_rad(24.),"Wrist folded away from forearm")
    check(clearance>.095 and minf(swing[0],swing[1])>.21,"Knee clearance and heel recovery")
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
    await frames(12)
    check(minf(point("LeftLeg").y,point("RightLeg").y)<.1,"Kneel after walking")
    # Releasing crouch must not force the capsule through a low ceiling.
    var ceiling := StaticBody3D.new()
    var shape := CollisionShape3D.new()
    shape.shape = BoxShape3D.new()
    shape.shape.size = Vector3(1.6,.1,1.6)
    ceiling.add_child(shape)
    stage.add_child(ceiling)
    ceiling.global_position = stage.hero.global_position+Vector3.UP*1.52
    await frames(3)
    stage.action(KEY_C)
    await frames(45)
    check(stage.stance.depth>.99,"Standing through a low ceiling")
    ceiling.queue_free()
    await frames(43)
    check(stage.stance.depth==0. and absf(stage.collision.shape.height-stage.STANDING_HEIGHT)<.001,"Rise when clear")
    stage.action(KEY_C)
    await frames(41)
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
