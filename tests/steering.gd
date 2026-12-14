extends SceneTree

var stage
var failures := 0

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

func mouse(yaw: float):
    var event := InputEventMouseMotion.new()
    event.relative = Vector2(-yaw/.0031,0.)
    stage._unhandled_input(event)

func frames(count):
    for i in count: await physics_frame

func velocity() -> Vector3:
    var v: Vector3 = stage.hero.get_real_velocity()
    return Vector3(v.x,0.,v.z)

func run():
    change_scene_to_file("res://court.tscn")
    for i in 5: await process_frame
    stage = current_scene
    stage.hero.position = Vector3(0.,0.,12.)
    stage.explore(true)
    stage.move_heading = 0.
    stage.hero.rotation.y = PI
    key(KEY_W,true)
    key(KEY_ALT,true)
    await frames(35)
    check(absf(velocity().length()-3.35)<.01,"Running speed")
    check(stage.animation.current_animation=="Run" and stage.stance.run_scale<.9,"Relaxed run stride")
    key(KEY_ALT,false)
    key(KEY_SHIFT,true)
    await frames(20)
    for i in 22:
        mouse(.025)
        await physics_frame
    check(velocity().length()>5.15,"Lost momentum in a gentle curve")
    check(stage.stance.bank<-.06,"No lean into the curve")
    check(absf(angle_difference(stage.hero.rotation.y,PI+.55))<.1,"Mouse tracking lag")
    mouse(-PI/2.)
    var before := velocity()
    await frames(2)
    check(before.dot(velocity())>0. and velocity().length()<5.,"No braking into corner")
    await frames(31)
    var forward := Vector3.FORWARD.rotated(Vector3.UP,stage.move_heading)
    check(velocity().dot(forward)>5.1,"Slow recovery from corner")
    mouse(PI)
    var minimum := 5.2
    for i in 42:
        await physics_frame
        minimum = minf(minimum,velocity().length())
    check(minimum<.7 and velocity().dot(forward)<-5.1,"Reversal must brake then accelerate")
    key(KEY_W,false)
    key(KEY_SHIFT,false)
    await frames(36)
    check(absf(stage.stance.bank)<.005 and velocity().length()<.01,"Unsettled stop")
    key(KEY_CTRL,true)
    key(KEY_W,true)
    await frames(40)
    for i in 24:
        mouse(-.03)
        await physics_frame
    check(absf(velocity().length()-.86)<.01 and stage.stance.depth==1.,"Crouched turn pace")
    check(stage.stance.bank>0. and stage.stance.bank<.04,"Crouched balance")
    key(KEY_CTRL,false)
    key(KEY_W,false)
    stage.explore(false)
    for player in [stage.wind,stage.shoe,stage.shoe.cloth,stage.seal]:
        player.stop()
    for i in 10:
        OS.delay_msec(12)
        await process_frame
    print("Steering failures: ",failures)
    quit(1 if failures else 0)
