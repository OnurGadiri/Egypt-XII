extends SceneTree

# Feed the same mouse events as gameplay, then inspect the final IK pose.
func _initialize():
    run.call_deferred()

func key(code, down):
    var event := InputEventKey.new()
    event.keycode = code
    event.pressed = down
    Input.parse_input_event(event)

func run():
    change_scene_to_file("res://court.tscn")
    for i in 6: await process_frame
    var stage = current_scene
    var rig: Skeleton3D = stage.stance.rig
    var failures := 0
    for reverse in [false,true]:
        for low in [false,true]:
            for rate in [.02,.044,.07,.11,.175,1.57,3.14]:
                stage.explore(false)
                stage.explore(true)
                stage.hero.position = Vector3(0.,0.,10.)
                stage.move_heading = 0.
                stage.hero.rotation.y = PI
                key(KEY_CTRL,low)
                key(KEY_W,true)
                for i in 66: await physics_frame
                var gap := 1.
                var spacing := 1.
                var peak := 0.
                var last := []
                var idle := 0
                for j in 140:
                    var mouse := InputEventMouseMotion.new()
                    var angle: float = rate if rate<1. or j%47==0 else 0.
                    if reverse and j%36>=18: angle *= -1.
                    mouse.relative = Vector2(-angle/.0031,0.)
                    stage._unhandled_input(mouse)
                    await physics_frame
                    var feet := []
                    for i in 2:
                        var ankle := rig.get_bone_global_pose(stage.stance.legs[i].foot).origin
                        feet.append(ankle)
                        if last.size(): peak = maxf(peak,last[i].distance_to(ankle))
                    last = feet
                    gap = minf(gap,feet[0].x-feet[1].x)
                    spacing = minf(spacing,feet[0].distance_to(feet[1]))
                    if stage.animation.current_animation=="Idle": idle += 1
                # A half-turn brakes into a dedicated pivot with an idle base.
                if gap<=0. or spacing<.10 or peak>.20 or (rate<3. and idle>0):
                    failures += 1
                    push_error("low=%s reverse=%s rate=%s gap=%.3f spacing=%.3f peak=%.3f idle=%d" %
                        [low,reverse,rate,gap,spacing,peak,idle])
    key(KEY_W,false)
    key(KEY_CTRL,false)
    stage.explore(false)
    for player in [stage.wind,stage.shoe,stage.shoe.cloth,stage.seal]: player.stop()
    for i in 10:
        OS.delay_msec(12)
        await process_frame
    print("Mouse turn failures: ",failures)
    quit(1 if failures else 0)
