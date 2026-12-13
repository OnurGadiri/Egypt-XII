extends SceneTree

var stage
var cover
var failures := 0

func _initialize():
    start.call_deferred()

func check(ok, label):
    if not ok:
        failures += 1
        print("FAIL ",label)

func key(code, down):
    var e := InputEventKey.new()
    e.keycode = code
    e.pressed = down
    Input.parse_input_event(e)

func tap(code):
    key(code, true)
    key(code, false)

func wait_ticks(count):
    for i in count: await physics_frame

func place(at, heading := 0.):
    stage.hero.position = at
    stage.hero.velocity = Vector3.ZERO
    stage.move_heading = heading
    stage.hero.rotation.y = heading+PI
    await wait_ticks(5)

func bone(name):
    var rig: Skeleton3D = stage.stance.rig
    return rig.global_transform * rig.get_bone_global_pose(stage.stance.bones[name]).origin

func start():
    change_scene_to_file("res://court.tscn")
    for i in 5: await process_frame
    stage = current_scene
    cover = stage.cover
    tap(KEY_Q)
    await wait_ticks(3)
    check(not cover.active and not cover.pending,"Viewer")
    stage.explore(true)
    await place(Vector3.ZERO)
    tap(KEY_Q)
    await wait_ticks(3)
    check(not cover.active and cover.unavailable>0.,"No cover in open space")
    await place(Vector3(-6,0,-1.28))
    tap(KEY_SPACE)
    await wait_ticks(22)
    tap(KEY_Q)
    await wait_ticks(2)
    check(not cover.active and stage.jump.state == stage.jump.FLIGHT,"No midair cover")
    await wait_ticks(58)
    tap(KEY_Q)
    await wait_ticks(38)
    check(cover.active and not cover.low,"High pillar")
    check(absf(stage.hero.position.z+1.805)<.01,"Distance from pillar")
    check(stage.hero.transform.basis.z.dot(Vector3.BACK)>.99,"Back against surface")
    check(bone("Head").y>1.45,"Standing head")
    # Regression for the floating right hand in the column idle pose.
    var highest := -INF
    var nearest := INF
    for i in 72:
        await physics_frame
        var hips: Vector3 = bone("Hips")
        for hand in ["LeftHand","RightHand"]:
            var wrist: Vector3 = bone(hand)-hips
            highest = maxf(highest,wrist.y)
            nearest = minf(nearest,wrist.dot(cover.tangent)*(1. if hand=="LeftHand" else -1.))
    print("Standing cover wrist height relative to hips (m) ",snappedf(highest,.001))
    check(highest<-.045 and nearest>.145,"Relax both hands below the waist and outside the torso")
    key(KEY_CTRL,true)
    await wait_ticks(38)
    check(bone("Head").y<1.25,"Duck behind tall cover")
    key(KEY_CTRL,false)
    key(KEY_D,true)
    await wait_ticks(60)
    check(stage.hero.position.x > -5.6 and stage.hero.position.x < -5.5,"Stop before pillar corner")
    var stopped: Vector3 = stage.hero.position
    var contacts: int = stage.shoe.contacts
    await wait_ticks(20)
    check(stage.hero.position.distance_to(stopped)<.003 and contacts==stage.shoe.contacts,"No edge drift or steps")
    key(KEY_D,false)
    tap(KEY_Q)
    await wait_ticks(18)
    check(not cover.active and cover.blend==0.,"Q exit")
    await place(stage.DESK+Vector3(0,0,1.42))
    tap(KEY_Q)
    await wait_ticks(44)
    check(cover.active and cover.low and stage.stance.depth>.99,"Low table")
    print("Low cover head joint (m) ",snappedf(bone("Head").y,.001))
    check(bone("Head").y<1.0 and bone("RightLeg").y>.05 and bone("RightLeg").y<.16,"Kneeling profile")
    key(KEY_D,true)
    await wait_ticks(25)
    check(cover.active and cover.low and cover.kneel<.01 and bone("RightLeg").y>.3,"Rise to a low sidestep")
    key(KEY_D,false)
    await wait_ticks(32)
    check(cover.kneel>.99,"Settle behind the desk")
    tap(KEY_E)
    await wait_ticks(3)
    check(not stage.handling and cover.active,"No simultaneous interaction")
    tap(KEY_SPACE)
    await wait_ticks(20)
    check(stage.jump.state==stage.jump.FLIGHT and not cover.active,"Jump out")
    await wait_ticks(59)
    check(stage.stance.depth<.01,"Automatic crouch released")
    await place(Vector3(-13.6,0,3.),PI/2.)
    tap(KEY_Q)
    await wait_ticks(36)
    check(cover.active and cover.normal.dot(Vector3.RIGHT)>.99,"Side wall")
    contacts = stage.shoe.contacts
    key(KEY_A,true)
    var drift := 0.
    var plants := 0
    var previous := -1
    var anchor := Vector3.ZERO
    for i in 100:
        await physics_frame
        if i<16: continue
        var side := 0 if cover.cycle<.5 else 1
        var foot: Vector3 = bone("LeftFoot" if side==0 else "RightFoot")
        if previous!=side:
            previous=side
            anchor=foot
            plants+=1
        drift=maxf(drift,foot.distance_to(anchor))
    key(KEY_A,false)
    print("Lateral contacts ",stage.shoe.contacts-contacts,", planted foot drift (mm) ",snappedf(drift*1000.,.01))
    check(plants>=4 and drift<.008 and stage.shoe.contacts-contacts>=4,"Side step support")
    check(stage.hero.position.z>4.6 and absf(stage.hero.position.x+14.115)<.01,"Camera-relative wall slide")
    stage.action(KEY_TAB)
    await wait_ticks(3)
    check(not cover.active and cover.blend==0. and stage.hero.position==Vector3.ZERO,"Viewer reset")
    for player in [stage.wind,stage.shoe,stage.shoe.cloth,stage.seal]:
        player.stop()
    for i in 10:
        OS.delay_msec(12)
        await process_frame
    print("Cover failures: ",failures)
    quit(1 if failures else 0)
