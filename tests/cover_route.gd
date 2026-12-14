extends SceneTree

var stage
var cover
var transfer
var failures := 0

func _initialize():
    run.call_deferred()

func check(ok, message):
    if not ok:
        failures += 1
        print("FAIL ",message)

func key(code, down):
    var event := InputEventKey.new()
    event.keycode = code
    event.pressed = down
    Input.parse_input_event(event)

func tap(code):
    key(code,true)
    key(code,false)

func ticks(n):
    for i in n: await physics_frame

func bone(name) -> Vector3:
    var rig: Skeleton3D = stage.stance.rig
    return rig.global_transform * rig.get_bone_global_pose(stage.stance.bones[name]).origin

func enter(at: Vector3):
    stage.explore(false)
    stage.hero.position = at
    stage.explore(true)
    stage.move_heading = 0.
    stage.hero.rotation.y = PI
    await ticks(6)
    tap(KEY_Q)
    await ticks(44)
    check(cover.active,"Acquire surface")

func peek(side: float):
    var code := KEY_D if side>0. else KEY_A
    var width := 1.11 if cover.low else .71
    var edge: Vector3 = cover.surface.global_position + side*width*cover.tangent
    var home: Vector3 = stage.hero.position
    key(code,true)
    await ticks(90 if not cover.low else 186)
    var line: float = side*cover.tangent.dot(bone("Head")-edge)
    var root: Vector3 = stage.hero.position
    check(side*cover.peek>.99 and line>.06,"Head clears corner")
    check(side*cover.tangent.dot(root-edge)<-.21,"Capsule remains behind edge")
    check(absf((root-home).dot(cover.normal))<.01,"No drift from wall")
    var foot := bone("LeftFoot" if side>0. else "RightFoot")
    await ticks(10)
    check(foot.distance_to(bone("LeftFoot" if side>0. else "RightFoot"))<.012,"Planted foot")
    key(code,false)
    await ticks(22)
    check(cover.peek==0. and stage.hero.position.distance_to(root)<.005,"Retract in place")
    check(side*cover.tangent.dot(bone("Head")-edge)<0.,"Head back inside cover")
    print("Peek clearance (m) ",snappedf(line,.001))

func cross_gap():
    check(not transfer.target.is_empty(),"Destination marker")
    if transfer.target.is_empty(): return
    var destination = transfer.target.surface
    var goal: Vector3 = transfer.target.goal
    var last: Vector3 = stage.hero.position
    var moving := 0
    var peak := 0.
    tap(KEY_F)
    for i in 240:
        await physics_frame
        var step := last.distance_to(stage.hero.position)
        peak = maxf(peak,step)
        last = stage.hero.position
        if transfer.active:
            moving += 1
            check(not cover.active and stage.hero.is_on_floor(),"Grounded crossing")
            if moving==8: tap(KEY_E)
            check(not stage.handling,"No pickup during transfer")
        elif moving>0: break
    check(moving>15 and peak<.082,"Bounded continuous motion")
    await ticks(44)
    check(cover.active and cover.surface==destination,"Entered marked cover")
    check(last.distance_to(goal)<.05,"Endpoint")
    check(stage.hero.transform.basis.z.dot(cover.normal)>.99,"Finish turned outward")
    print("Crossing ticks ",moving,", max displacement per tick (m) ",snappedf(peak,.001))

func run():
    change_scene_to_file("res://court.tscn")
    for i in 6: await process_frame
    stage = current_scene
    cover = stage.cover
    transfer = stage.transfer
    tap(KEY_F)
    await ticks(2)
    check(not transfer.active and not transfer.requested,"Viewer ignores F")
    await enter(Vector3(-6,0,-1.35))
    await peek(1.)
    await cross_gap()
    check(not cover.low,"Tall to tall")
    # Turn the camera from the next column toward the order desk.
    stage.move_heading = -.66
    await ticks(14)
    await cross_gap()
    check(cover.low and cover.kneel>.98,"Settle at desk")
    stage.move_heading = 0.
    await peek(1.)
    await cross_gap()
    check(not cover.low and stage.stance.depth<.02,"Stand after low cover")
    await enter(Vector3(6,0,-1.35))
    await peek(-1.)
    tap(KEY_F)
    await ticks(18)
    check(transfer.active,"Started to the left")
    tap(KEY_Q)
    await ticks(25)
    check(not transfer.active and not cover.active and stage.hero.velocity.length()<.4,"Cancel and brake")
    await enter(Vector3(-6,0,-1.35))
    tap(KEY_F)
    await ticks(14)
    stage.action(KEY_TAB)
    await ticks(4)
    check(not transfer.active and transfer.target.is_empty() and stage.hero.position==Vector3.ZERO,"Tab during crossing")
    # A new obstacle blocks both ways around the column before F is pressed.
    await enter(Vector3(-6,0,-1.35))
    stage.court.barrier(Vector3(-6,1.,-4.45),Vector3(21,2.,.26))
    await ticks(12)
    tap(KEY_F)
    await ticks(6)
    check(not transfer.active and cover.active and transfer.blocked>0.,"Blocked route stays in cover")
    # The first collider ends, but a second flush surface closes the view.
    stage.court.barrier(Vector3(-4.63,1.1,-2.9),Vector3(1.32,2.2,1.42))
    key(KEY_D,true)
    await ticks(80)
    check(cover.active and cover.peek==0.,"Do not lean through a wall seam")
    key(KEY_D,false)
    for player in [stage.wind,stage.shoe,stage.shoe.cloth,stage.seal]:
        player.stop()
    for i in 10:
        OS.delay_msec(12)
        await process_frame
    print("Cover route failures: ",failures)
    quit(1 if failures else 0)
