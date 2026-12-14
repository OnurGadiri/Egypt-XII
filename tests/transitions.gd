extends SceneTree

# Measure the final bone transforms, including the chain's reach limit.
var stage
var rig: Skeleton3D
var failures := 0
var previous := []
var highest := {}
var worst := {}
var label := ""
var seen := {}
var contacts := 0
var supported := 0

func _initialize():
    run.call_deferred()

func key(code, pressed):
    var event := InputEventKey.new()
    event.keycode = code
    event.pressed = pressed
    Input.parse_input_event(event)

func check(ok, message):
    if not ok:
        failures += 1
        push_error(message)

func record(metric: String, value: float, tick: int):
    if value>highest.get(metric,0.):
        highest[metric] = value
        worst[metric] = label+" frame "+str(tick)

func measure(tick: int):
    var stance = stage.stance
    var steps = stance.steps
    var pose := []
    seen[steps.action] = true
    if steps.feet[0].planted or steps.feet[1].planted:
        supported += 1
    for i in 2:
        var leg: Dictionary = stance.legs[i]
        var foot: Transform3D = rig.get_bone_global_pose(leg.foot)
        var angles: Vector3 = (foot.basis*leg.rest.inverse()).get_euler()
        var floor_gap: float = foot.origin.y-stance.sole_height(angles.x)-.002
        var flat: Vector3 = foot.origin-Basis(Vector3.UP,angles.y).z*stance.roll_offset(angles.x)
        var world := rig.global_transform*flat
        var ankle := rig.global_transform*foot.origin
        var held: bool = steps.feet[i].planted
        var at := Vector2(world.x,world.z)
        if held:
            contacts += 1
            record("height",absf(floor_gap),tick)
        record("penetration",-floor_gap,tick)
        if not previous.is_empty():
            var last: Dictionary = previous[i]
            if last.held and held:
                record("slide",at.distance_to(last.at),tick)
                record("twist",absf(angle_difference(last.yaw,stage.hero.rotation.y+angles.y)),tick)
            if floor_gap<.003 and last.gap<.003:
                record("ground",at.distance_to(last.at),tick)
            record("ankle",ankle.distance_to(last.ankle),tick)
        pose.append({"at":at,"ankle":ankle,"held":held,"gap":floor_gap,"yaw":stage.hero.rotation.y+angles.y})
    var y := rig.get_bone_global_pose(stance.bones.Hips).origin.y
    if not previous.is_empty():
        record("hips",absf(y-previous[2]),tick)
    pose.append(y)
    previous = pose

func run():
    change_scene_to_file("res://court.tscn")
    for i in 5: await process_frame
    stage = current_scene
    rig = stage.stance.rig
    stage.explore(true)
    for n in 12:
        label = str(n)
        stage.explore(true)
        stage.hero.position = Vector3(0.,0.,12.)
        stage.hero.velocity = Vector3.ZERO
        stage.move_heading = 0.
        stage.hero.rotation.y = PI
        previous.clear()
        for j in 4: await physics_frame
        var low := n>=9
        key(KEY_CTRL,low)
        key(KEY_SHIFT,n!=8 and not low)
        key(KEY_W,true)
        for j in 44+n*3:
            await physics_frame
            measure(j-44-n*3)
        var steps = stage.stance.steps
        var initial_support := supported
        seen.clear()
        if n%3==0:
            key(KEY_W,false)
        elif n%3==1:
            stage.move_heading = PI
        else:
            key(KEY_D,true)
            key(KEY_W,false)
        for j in 42:
            if n==10 and j==11: stage.move_heading += 1.48
            await physics_frame
            measure(j)
        var stop_action: int = steps.KNEEL if low else steps.STOP
        check(seen.has([stop_action,steps.PIVOT,steps.CUT][n%3]),"Missing transition "+label)
        if n%3==0 or low:
            check(supported-initial_support>=32,"Prolonged loss of contact "+label)
        key(KEY_W,false)
        key(KEY_D,false)
        key(KEY_SHIFT,false)
        key(KEY_CTRL,false)
        for j in 34:
            await physics_frame
            measure(j+42)
    label = "stationary"
    var start: Vector3 = stage.hero.position
    var angle: float = stage.hero.rotation.y
    stage.move_heading = angle-PI
    var mouse := InputEventMouseMotion.new()
    mouse.relative = Vector2(-PI*.5/.0031,0.)
    stage._unhandled_input(mouse)
    var lifted := [false,false]
    for j in 48:
        await physics_frame
        measure(j)
        var feet: Array = stage.stance.steps.feet
        for i in 2:
            if feet[i].height>.03: lifted[i]=true
        check(feet[0].planted or feet[1].planted,"Both feet airborne during stationary pivot")
    check(lifted[0] and lifted[1],"Pivot needs two steps")
    check(absf(angle_difference(angle,stage.hero.rotation.y)-PI*.5)<.01,"Turn in place heading")
    check(start.distance_to(stage.hero.position)<.002,"Root drift while turning in place")
    check(contacts>1000,"Missing contact samples")
    check(highest.height<.006 and highest.penetration<.005,"Lost floor contact")
    check(highest.slide<.006 and highest.ground<.006,"Slide during a transition")
    check(highest.twist<.025,"Planted sole spun")
    check(highest.hips<.04 and highest.ankle<.22,"Discontinuous pose")
    print("Samples ",contacts," peaks (m, rad) ",highest)
    print(worst)
    for player in [stage.wind,stage.shoe,stage.shoe.cloth,stage.seal]: player.stop()
    for i in 10:
        OS.delay_msec(12)
        await process_frame
    print("Transition failures: ",failures)
    quit(1 if failures else 0)
