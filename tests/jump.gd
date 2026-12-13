extends SceneTree

var stage
var jump
var failures := 0

func _initialize():
    start.call_deferred()

func check(ok, description):
    if not ok:
        failures += 1
        print("FAIL ", description)

func key(code, down):
    var event := InputEventKey.new()
    event.keycode = code
    event.pressed = down
    Input.parse_input_event(event)

func wait_ticks(count):
    for i in count: await physics_frame

func bone(name):
    return stage.stance.rig.get_bone_global_pose(stage.stance.bones[name]).origin

func leap(label, expected_rise, expected_range, brake := false):
    var launches := 0
    var landings := 0
    var peak := 0.
    var baseline: Vector3 = stage.hero.position
    var last: Vector3 = baseline
    var distance := 0.
    var loaded := 2.
    var compressed := 2.
    var contacts := -1
    var tucked := false
    var tested_air := false
    var min_ankle := 2.
    var anchor: Vector3
    var slip := 0.
    key(KEY_SPACE, true)
    for i in 91:
        await physics_frame
        var pos: Vector3 = stage.hero.position
        if jump.state == jump.LOAD:
            loaded = minf(loaded,bone("Hips").y)
        if jump.launched:
            launches += 1
            baseline = last
            contacts = stage.shoe.contacts
            if expected_range > .5:
                check(jump.moving > .9, label+" moving takeoff")
            check(stage.shoe.stream in stage.shoe.SOFT, label+" takeoff sound")
            if brake:
                key(KEY_W, false)
                key(KEY_SHIFT, false)
        if jump.state == jump.FLIGHT:
            peak = maxf(peak,pos.y-baseline.y)
            check(stage.shoe.contacts == contacts, label+" airborne footstep")
            if absf(jump.vertical) < .25:
                tucked = minf(bone("LeftFoot").y,bone("RightFoot").y) > .22
                if not tested_air:
                    tested_air = true
                    stage.action(KEY_SPACE)
                    stage.action(KEY_E)
                    check(not stage.handling, label+" midair interaction")
        if jump.touched_down:
            landings += 1
            distance = baseline.z-pos.z
            check(stage.hero.is_on_floor(), label+" premature landing")
            check(absf(baseline.y-pos.y)<.01, label+" floor alignment")
            var bank = stage.shoe.SOFT if jump.low>.5 else stage.shoe.STONE
            check(stage.shoe.stream in bank, label+" impact sound")
        if jump.state == jump.LAND:
            compressed = minf(compressed,bone("Hips").y)
            if label == "Running" and jump.age <= .068:
                var ankle: Vector3 = stage.stance.rig.global_transform * bone("LeftFoot" if jump.lead > 0. else "RightFoot")
                if jump.touched_down: anchor = ankle
                slip = maxf(slip,absf(ankle.z-anchor.z))
            min_ankle = minf(min_ankle,minf(bone("LeftFoot").y,bone("RightFoot").y))
        last = pos
    key(KEY_SPACE, false)
    print(label," rise ",snappedf(peak,.001)," m, travel ",snappedf(distance,.001)," m")
    check(launches == 1 and landings == 1, label+" single jump while held")
    check(jump.state == jump.GROUND and stage.hero.is_on_floor(), label+" recovery")
    check(absf(peak-expected_rise)<.012 and absf(distance-expected_range)<.13,label+" trajectory")
    check(loaded<.946 and compressed<.94 and tucked,label+" loading, tuck and landing")
    check(slip<.012,label+" landing drift in meters "+str(slip))
    check(min_ankle>.075,label+" landing foot below floor")

func start():
    change_scene_to_file("res://court.tscn")
    for i in 6: await process_frame
    stage = current_scene
    jump = stage.jump
    stage.action(KEY_SPACE)
    check(stage.pose == 1 and jump.queued == 0.,"Viewer Space")
    stage.explore(true)
    stage.hero.position = Vector3(0,0,16)
    stage.hero.rotation.y = PI
    stage.move_heading = 0.
    await wait_ticks(24)
    await leap("Standing",.585,0.)
    key(KEY_W,true)
    await leap("Walk from rest",.585,.93)
    await wait_ticks(29)
    await leap("Walking",.585,.93)
    key(KEY_SHIFT,true)
    await wait_ticks(33)
    await leap("Running",.585,3.46)
    await leap("Released sprint",.585,3.31,true)
    stage.action(KEY_C)
    await wait_ticks(38)
    await leap("Crouched",.398,0.)
    check(stage.stance.depth>.99 and bone("Hips").y<.74,"Return to crouch")
    stage.action(KEY_C)
    await wait_ticks(40)
    # An early press on descent should survive the impact, then be consumed once.
    var count := 0
    var buffered := false
    stage.action(KEY_SPACE)
    for i in 163:
        await physics_frame
        if jump.launched: count += 1
        if not buffered and jump.vertical < -2.6:
            stage.action(KEY_SPACE)
            buffered = true
    check(count == 2 and jump.state == jump.GROUND,"Buffered landing input")
    stage.hero.position = stage.DESK + Vector3(0,0,1.55)
    await wait_ticks(6)
    await leap("At desk",.585,0.)
    stage.hero.position = Vector3(0,0,12)
    stage.court.barrier(Vector3(0,2.25,12),Vector3(3,.2,3))
    await wait_ticks(6)
    stage.action(KEY_SPACE)
    var ceiling := false
    var highest := 0.
    for i in 80:
        await physics_frame
        ceiling = ceiling or stage.hero.is_on_ceiling()
        highest = maxf(highest,stage.hero.position.y)
    check(ceiling and highest<.29 and jump.state == jump.GROUND,"Ceiling collision")
    stage.action(KEY_SPACE)
    await wait_ticks(16)
    check(jump.state == jump.FLIGHT,"Jump before switching modes")
    stage.action(KEY_TAB)
    await wait_ticks(3)
    check(jump.state == jump.GROUND and stage.hero.position == Vector3.ZERO,"Exit in flight")
    for player in [stage.wind,stage.shoe,stage.shoe.cloth,stage.seal]:
        player.stop()
    for i in 10:
        OS.delay_msec(12)
        await process_frame
    print("Jump failures: ",failures)
    quit(1 if failures else 0)
