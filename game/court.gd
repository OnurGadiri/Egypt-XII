extends Node3D
const COURT=preload("res://world/skyline.gd")
const HERO=preload("res://hero/Hori.glb")
const HERO_LAYER=1 << 1
var court=COURT.new()
var hero=CharacterBody3D.new()
var collision=CollisionShape3D.new()
const STANDING_HEIGHT=1.87
const CROUCH_HEIGHT=1.32
var model
var animation
var stance
var transfer=preload("res://hero/cover_run.gd").new()
var camera_peek=0.
var camera_cross=0.
var camera_rise=0.
var cover=preload("res://hero/cover.gd").new()
var jump=preload("res://hero/jump.gd").new()
const LOW_SPEED = .86
var cam=Camera3D.new()
var lens=CameraAttributesPractical.new()
var key=OmniLight3D.new()
var rim=OmniLight3D.new()
var view=0
var orbit=.327
var pitch=.021
var range_factor=1.
var drag=false
var walking=false
var move_heading=0.
var mouse_turned=false
var chase_dist=3.95
var pose=0
var show_info=true
var modes=["Idle","Walk","Run"]
var looks=["Portrait","Full figure","Travel gear"]
var t=0.
var hud
var sun_key=DirectionalLight3D.new()
var notice=""
var delivery=0
var handling=false
var handed_over=false
var wind=AudioStreamPlayer.new()
var shoe=preload("res://hero/footsteps.gd").new()
var seal=AudioStreamPlayer.new()
# One complete cycle contains two steps. Distances match tools/animate_hori.py.
const WALK_STRIDE = 1.40
const WALK_SPEED = 1.40
const JOG_SPEED = 3.35
const RUN_SPEED = 5.20
const RUN_STRIDE = RUN_SPEED * 20. / 30.
var foot_phase=-1

func soundscape():
    add_child(wind)
    add_child(shoe)
    add_child(seal)
    wind.stream=preload("res://wind.wav")
    wind.volume_db=-9.
    wind.finished.connect(wind.play)
    wind.play()
    seal.stream=preload("res://seal.wav")
    seal.volume_db=-9.

func cadence(speed):
    if stance.steps.owns_feet():
        shoe.update_motion(stance.rig,stance.legs,0.,speed,stance.depth,false)
        var side=stance.steps.impact
        if side>=0:
            shoe.contact(stance.rig,stance.legs,side,stance.steps.intensity,stance.depth)
        foot_phase=-1
        return
    var moving=speed>=.08 and animation.current_animation in ["Walk","Run"]
    var phase=animation.current_animation_position/animation.current_animation_length if moving else 0.
    shoe.update_motion(stance.rig,stance.legs,phase,speed,stance.depth,moving)
    foot_phase=shoe.last_side

const DESK=Vector3(-2.4,0,-9.6)
const QUAY=Vector3(13.7,0,7.6)
var destination=DESK
var tracking=Vector3.ZERO

func task():
    return ["Collect the sealed order","Carry the order to the quay","Dispatch delivered"][delivery]

func update_task():
    if transfer.active:
        notice="Moving to cover"
    elif transfer.blocked>0.:
        notice="Cover move unavailable"
    elif cover.active and absf(cover.peek)>.3:
        notice="Peeking    ·    Release to pull back"
    elif cover.active:
        notice="Low cover" if cover.low or wants_low() else "In cover"
    elif cover.unavailable>0.:
        notice="Move closer to a wall, column or desk"
    elif delivery==2:
        notice="Order delivered    ·    R   Replay route"
    else:
        var dist=hero.position.distance_to(destination)
        if dist<2.15:
            notice="E    "+("Collect the papyrus" if delivery==0 else "Leave the order at the quay")
        else:
            var local=(destination-hero.position).rotated(Vector3.UP,-move_heading)
            var angle=atan2(local.x,-local.z)
            var direction="Ahead" if absf(angle)<.33 else ("Turn around" if absf(angle)>2.7 else ("Right" if angle>0. else "Left"))
            notice="%s     ·     %d m" % [direction,ceili(dist)]
    hud.queue_redraw()

func deliver():
    if transfer.active or cover.active or cover.pending or jump.state!=jump.GROUND or jump.queued>0.:return
    if handling or delivery==2 or hero.position.distance_to(destination)>2.15:return
    stance.latched=false
    handling=true
    model.rotation.z=0.
    handed_over=false
    hero.velocity=Vector3.ZERO
    notice="Collecting the order" if delivery==0 else "Leaving the order"
    play("Handle")

func pass_order():
    handed_over=true
    seal.pitch_scale=1. if delivery==0 else 1.5
    seal.play()
    delivery+=1
    destination=QUAY
    court.letters[0].visible=false
    court.letters[1].visible=delivery==2
    update_task()


func _ready():
    soundscape()
    add_child(court)
    add_child(cam)
    cam.near=.035
    cam.far=270.
    cam.attributes=lens
    court.create(cam)
    add_child(hero)
    collision.shape=CapsuleShape3D.new()
    collision.shape.height=STANDING_HEIGHT
    collision.shape.radius=.315
    collision.position.y=STANDING_HEIGHT*.5
    hero.add_child(collision)
    model=HERO.instantiate()
    hero.add_child(model)
    model.position.y=-.002
    stance=preload("res://hero/stance.gd").new(model.find_child("Skeleton3D",true,false))
    animation=model.find_child("AnimationPlayer",true,false)
    animation.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
    for clip in modes:
        animation.get_animation(clip).loop_mode=Animation.LOOP_LINEAR
    animation.play("Idle")
    dress()
    court.furnish([DESK,QUAY])
    add_child(sun_key)
    sun_key.light_cull_mask=HERO_LAYER
    sun_key.light_color=Color("fff0d6")
    sun_key.shadow_enabled=true
    sun_key.shadow_bias=.027
    sun_key.shadow_normal_bias=.49
    sun_key.shadow_blur=2.
    sun_key.directional_shadow_mode=DirectionalLight3D.SHADOW_ORTHOGONAL
    sun_key.directional_shadow_max_distance=7.5
    sun_key.shadow_opacity=.9
    for light in [key,rim]:
        add_child(light)
        # Camera-relative fill lights can pass very close to pillars and walls.
        light.light_cull_mask=HERO_LAYER
        light.omni_range=3.6
        light.omni_attenuation=1.64
        light.light_specular=.34
    key.light_color=Color("ffe8cf")
    rim.light_color=Color("fff0d4")
    hud=preload("res://legend.gd").new()
    var layer=CanvasLayer.new()
    add_child(layer)
    layer.add_child(hud)
    hud.level=self
    hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    camera_pose(.1)

func dress():
    var visited={}
    for node in model.find_children("*","MeshInstance3D",true,false):
        node.extra_cull_margin=1.2
        node.lod_bias=4.
        node.layers=HERO_LAYER
        for i in node.mesh.get_surface_count():
            var mat=node.mesh.surface_get_material(i)
            if not mat:continue
            if visited.has(mat):
                if visited[mat] is ShaderMaterial:node.set_surface_override_material(i,visited[mat])
                continue
            visited[mat]=true
            mat.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
            match mat.resource_name:
                "Peat wool","Slate twill","Black flax","Ox blood":
                    var cloth=ShaderMaterial.new()
                    cloth.shader=preload("res://hero/twill.gdshader")
                    cloth.set_shader_parameter("threads",mat.albedo_texture)
                    cloth.set_shader_parameter("weave",mat.normal_texture)
                    cloth.set_shader_parameter("dye",mat.albedo_color)
                    visited[mat]=cloth
                    node.set_surface_override_material(i,cloth)
                "Hori | sunlit skin":
                    var skin=ShaderMaterial.new()
                    skin.shader=preload("res://hero/skin.gdshader")
                    skin.set_shader_parameter("pigment",mat.albedo_texture)
                    skin.set_shader_parameter("pores",mat.normal_texture)
                    skin.set_shader_parameter("oils",preload("res://hero/skin_spec.png"))
                    node.set_surface_override_material(i,skin)
                "Brows","Lash line":
                    mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
                "Hori | umber iris":
                    var eye=ShaderMaterial.new()
                    eye.shader=preload("res://hero/eyes.gdshader")
                    eye.set_shader_parameter("iris",mat.albedo_texture)
                    node.set_surface_override_material(i,eye)

func show_view(n):
    view=n
    hud.queue_redraw()
    orbit=[.327,.286,PI+.32][view]
    pitch=[.022,.088,.068][view]
    range_factor=1.

func explore(on):
    transfer.reset()
    camera_peek=0.
    camera_cross=0.
    camera_rise=0.
    cover.reset()
    jump.reset()
    stance.reset()
    fit_capsule()
    walking=on
    mouse_turned=false
    model.rotation.z=0.
    foot_phase=-1
    shoe.last_side=-1
    shoe.cloth_phase=-1
    shoe.low=false
    drag=false
    Input.mouse_mode=Input.MOUSE_MODE_CAPTURED if on else Input.MOUSE_MODE_VISIBLE
    if on:
        tracking=hero.position
        move_heading=.247 if delivery==0 else -1.84
        hero.rotation.y=move_heading+PI
        pitch=.159
        chase_dist=3.95
    else:
        handling=false
        hero.position=Vector3.ZERO
        hero.velocity=Vector3.ZERO
        hero.rotation.y=0
        pose=0
        play(modes[pose])
        show_view(view)
    hud.queue_redraw()

func play(name):
    animation.speed_scale=1.
    var previous=animation.current_animation
    if previous==name:return
    var was_moving=previous=="Walk" or previous=="Run"
    var moving=name=="Walk" or name=="Run"
    var phase=stance.steps.entry_phase
    if was_moving:
        phase=fposmod(animation.current_animation_position/animation.current_animation_length,1.)
    animation.play(name,.145 if moving else (.225 if stance.steps.owns_feet() else .16))
    if moving:
        # Both clips land the left foot at 0 and the right at half a cycle.
        animation.seek(phase*animation.current_animation_length,false)
    else:
        foot_phase=-1

func locomotion(speed,dt):
    # Use measured horizontal travel so a wall stops the stride and its sound.
    # Hysteresis avoids repeated gait changes along a glancing collision.
    if speed < .08 or stance.steps.owns_feet():
        play("Idle")
    else:
        var threshold=1.93 if animation.current_animation=="Run" else 2.32
        var run=speed>threshold
        play("Run" if run else "Walk")
        var duration=animation.current_animation_length
        if jump.touched_down:
            animation.seek(0. if jump.lead>0. else duration*.5,false)
        var phase=animation.current_animation_position/duration
        if run:
            animation.speed_scale=duration*stance.run_rate(speed,phase,RUN_STRIDE,RUN_SPEED,dt)
        else:
            animation.speed_scale=duration*stance.walk_rate(speed,phase,WALK_STRIDE,dt)
            animation.speed_scale=maxf(animation.speed_scale,duration*stance.steps.cadence_floor)
        stance.steps.cadence=animation.speed_scale/duration
    advance_pose(dt)
    jump.pose(stance)
    cover.pose(stance)
    if jump.launched or jump.touched_down:
        var side=0 if jump.lead>0. else 1
        if jump.launched:side=1-side
        var foot=stance.rig.get_bone_global_pose(stance.legs[side].foot)
        shoe.jump_contact(stance.rig.global_transform*foot.origin,jump.touched_down,jump.impact,jump.low)
    if jump.state==jump.GROUND or (jump.state==jump.LAND and jump.age>.095):
        cadence(speed)
    else:
        foot_phase=-1
        shoe.last_side=-1
        shoe.cloth_phase=-1

func advance_pose(dt):
    stance.restore()
    animation.advance(0. if jump.touched_down else dt)
    var preview_rest=not walking and pose==0
    if preview_rest:
        stance.steps.drive(dt,stance.rig.global_transform,Vector3.ZERO,0.,false,0.,0.,stance.depth,wants_low())
    # The jump load blends out of the actual one-knee pose.
    var grounded=jump.state==jump.GROUND or (jump.state==jump.LOAD and stance.steps.knee>.0)
    var free=walking and not handling and grounded and not cover.active and not transfer.active
    stance.apply_pose(dt,animation,preview_rest or free)
    if walking: fit_capsule()

func fit_capsule():
    # Keep the lower cap on the same floor plane throughout the descent.
    var height=lerpf(STANDING_HEIGHT,CROUCH_HEIGHT,stance.depth)
    if is_equal_approx(height,collision.shape.height): return
    collision.shape.height=height
    collision.position.y=height*.5

func wants_low():
    return stance.latched or Input.is_key_pressed(KEY_CTRL)

func action(code):
    if code==KEY_ESCAPE:
        if walking:explore(false)
        else:get_tree().quit()
        return
    if code==KEY_F11:
        get_window().mode=Window.MODE_FULLSCREEN if get_window().mode==Window.MODE_WINDOWED else Window.MODE_WINDOWED
    if transfer.active and code in [KEY_Q,KEY_SPACE]:
        transfer.reset()
        return
    if not handling and code==KEY_C:
        stance.latched=not stance.latched
    if walking and not handling:
        if code==KEY_F and cover.active:transfer.requested=true
        if code==KEY_Q and jump.state==jump.GROUND and jump.queued<=0.:
            cover.toggle()
        if code==KEY_SPACE:
            cover.leave()
            jump.request()
    if walking and code==KEY_E:deliver()
    if walking and not handling and delivery==2 and code==KEY_R:
        delivery=0
        destination=DESK
        court.letters[0].visible=true
        court.letters[1].visible=false
    if code==KEY_M:AudioServer.set_bus_mute(0,not AudioServer.is_bus_mute(0))
    if code==KEY_H:show_info=not show_info
    if code==KEY_L:court.set_time((court.period+1)%3)
    if code==KEY_ENTER or code==KEY_TAB:explore(!walking)
    if not walking:
        if code>=KEY_1 and code<=KEY_3:show_view(code-KEY_1)
        if code==KEY_SPACE:
            pose=(pose+1)%(2 if wants_low() else 3)
            play(modes[pose])
    hud.queue_redraw()

func _unhandled_input(event):
    if event is InputEventKey and event.pressed and not event.echo:action(event.keycode)
    if event is InputEventMouseButton:
        if event.button_index==MOUSE_BUTTON_LEFT: drag=event.pressed
        if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
            var factor=.91 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1.1
            if walking:chase_dist=clampf(chase_dist*factor,1.86,6.)
            else:range_factor=clampf(range_factor*factor,.47,1.47)
    if event is InputEventMouseMotion and (walking or drag):
        if walking:
            move_heading-=event.relative.x*.0031
            mouse_turned=event.relative.x!=0.
        else:orbit-=event.relative.x*.006
        pitch=clampf(pitch+event.relative.y*.0037,-.23,.89)

func ground_motion(planar: Vector3, target: Vector3, dt: float) -> Vector3:
    var speed := planar.length()
    var goal := target.length()
    var effort := smoothstep(.8,RUN_SPEED,speed)
    var brake: float = stance.steps.braking(speed)
    if goal < .01:
        return planar.move_toward(Vector3.ZERO,brake*dt)

    # Limit lateral acceleration independently of propulsion. A gentle mouse
    # sweep keeps its pace, a tight corner needs a shorter, slower step.
    var yaw: float = atan2(planar.x,planar.z) if speed > .35 else hero.rotation.y
    var error := angle_difference(yaw,atan2(target.x,target.z))
    var corner := smoothstep(.26,1.95,absf(error))
    var grip := lerpf(8.,15.,effort)
    var rate := minf(11.,grip/maxf(speed,.6))
    # On a sustained sweep reduce the turning radius before the heading
    # falls so far behind the camera that the input looks like a reversal.
    if goal<=WALK_SPEED+.001 and speed<=WALK_SPEED+.01:
        var angular_speed: float = stance.steps.turn_speed
        goal = minf(goal,grip/maxf(1.,angular_speed))
    if absf(error)>2.35 or (speed<=.35 and absf(error)>1.3):
        # Plant and brake before pushing off in the opposite direction.
        return planar.move_toward(Vector3.ZERO,brake*dt)
    yaw += clampf(error,-rate*dt,rate*dt)
    goal *= 1.-.82*corner
    # Ease off the push as the stride opens to cruising speed.
    var push := lerpf(9.,18.,smoothstep(WALK_SPEED,RUN_SPEED,target.length()))
    push *= 1.-.34*smoothstep(.68,1.,speed/target.length())
    push *= lerpf(1.,.62,stance.depth)
    var next := move_toward(speed,goal,dt*(brake if goal<speed else push))
    return Vector3(sin(yaw),0.,cos(yaw))*next

func _physics_process(dt):
    var orbit_changed=mouse_turned
    mouse_turned=false
    if not walking:
        if hud and hud.last_low!=wants_low():hud.queue_redraw()
        if wants_low() and pose==2:
            pose=1
            play("Walk")
            hud.queue_redraw()
        stance.update(dt,wants_low(),0.,0.)
        if pose==1:
            animation.speed_scale=lerpf(1.,LOW_SPEED/stance.LOW_WALK.STRIDE,stance.depth)
        advance_pose(dt)
        cadence((LOW_SPEED if wants_low() else WALK_SPEED) if pose==1 else (RUN_SPEED if pose==2 else 0.))
        return
    if handling:
        stance.update(dt,false,0.,0.)
        advance_pose(dt)
        cadence(0.)
        # Hand contact is halfway through the one-second clip.
        if not handed_over:
            var to_table=destination-hero.position
            hero.rotation.y=lerp_angle(hero.rotation.y,atan2(to_table.x,to_table.z),1.-exp(-dt*18.))
            if to_table.length()>1.01:
                hero.velocity=to_table.normalized()*minf(2.9,(to_table.length()-1.)*12.)
                hero.velocity.y=-.3
                hero.move_and_slide()
                hero.velocity=Vector3.ZERO
            if animation.current_animation_position>=.47 or not animation.is_playing():
                pass_order()
        if not animation.is_playing() or animation.current_animation_position>.92:
            handling=false
            play("Idle")
        return
    var axis=Vector3(float(Input.is_key_pressed(KEY_D))-float(Input.is_key_pressed(KEY_A)),0,float(Input.is_key_pressed(KEY_S))-float(Input.is_key_pressed(KEY_W)))
    var was_in_cover=cover.active
    cover.tick(hero,move_heading,jump.state==jump.GROUND and jump.queued<=0.,dt)
    transfer.update(hero,cover,move_heading,dt)
    var dash=(1. if transfer.low_start or wants_low() else .74) if transfer.active else 0.
    stance.crossing=move_toward(stance.crossing,dash,dt*4.6)
    if transfer.active:
        if was_in_cover:shoe.rustle(hero.global_position+Vector3.UP,-18.)
        var before=hero.rotation.y
        var crossing_speed=transfer.move(hero,cover,dt)
        stance.update(dt,false,crossing_speed,angle_difference(before,hero.rotation.y))
        if cover.active:
            shoe.rustle(hero.global_position+Vector3.UP,-17.)
            crossing_speed=0.
        locomotion(crossing_speed,dt)
        update_task()
        return
    if cover.active:
        if not was_in_cover:
            foot_phase=-1
            shoe.last_side=-1
            shoe.cloth_phase=-1
            shoe.rustle(hero.global_position+Vector3.UP,-19.)
        var yaw=atan2(cover.normal.x,cover.normal.z)
        move_heading=yaw+clampf(angle_difference(yaw,move_heading),-1.19,1.19)
        var duck=cover.low or wants_low()
        var lateral=cover.move(hero,axis.x,duck,dt)
        stance.update(dt,duck,lateral,0.)
        play("Idle")
        advance_pose(dt)
        cover.pose(stance)
        shoe.update_motion(stance.rig,stance.legs,cover.cycle,lateral,stance.depth,lateral>.06)
        foot_phase=shoe.last_side
        update_task()
        return
    var low=wants_low()
    if not low and stance.depth>.01:
        # Sweep the existing capsule up by the missing height before rising.
        low=hero.test_move(hero.global_transform,Vector3.UP*(STANDING_HEIGHT-collision.shape.height))
    var pace=WALK_SPEED
    if low:pace=LOW_SPEED
    elif stance.depth<.1:
        if Input.is_key_pressed(KEY_SHIFT):pace=RUN_SPEED
        elif Input.is_key_pressed(KEY_ALT):pace=JOG_SPEED
    var dir=axis.normalized().rotated(Vector3.UP,move_heading)
    var target=dir*pace
    var planar=Vector3(hero.velocity.x,0.,hero.velocity.z)
    jump.move(hero,target,ground_motion(planar,target,dt),dt,stance.depth,animation)
    var actual=hero.get_real_velocity()
    var speed=Vector2(actual.x,actual.z).length()
    var before_yaw=hero.rotation.y
    var turn=0.
    var lateral=0.
    if jump.state==jump.GROUND and axis.is_zero_approx() and speed<.065:
        if orbit_changed:
            stance.steps.turn_in_place(stance.rig.global_transform,move_heading+PI,stance.depth,dt)
        if stance.steps.stationary:
            turn=angle_difference(hero.rotation.y,stance.steps.pivot_goal)
            hero.rotation.y=stance.steps.pivot_yaw(dt)
    if jump.state!=jump.FLIGHT and axis.length_squared()>0.:
        var desired=atan2(dir.x,dir.z)
        var travel=atan2(actual.x,actual.z) if speed>.06 else desired
        var lead=angle_difference(travel,desired)
        var facing=travel+clampf(lead,-.32,.32)
        if absf(lead)>2.35 or speed<.4:facing=desired
        turn=angle_difference(hero.rotation.y,desired)
        # For a near half-turn both arcs are viable. Turn toward the
        # trailing leg so the hips open instead of crossing the shins.
        if absf(turn)>3.04 and stance.steps.feet.size()==2 and speed<1.5:
            var feet=stance.steps.feet
            var split=hero.global_basis.z.dot(feet[0].point-feet[1].point)
            if absf(split)>.09 and turn*split>0.:
                turn-=signf(turn)*TAU
        # Finish braking before opening the hips fully into a reversal.
        var limit=lerpf(11.,7.,stance.depth)*dt*(1.-.54*smoothstep(1.5,5.2,speed))
        if pace<=WALK_SPEED and speed>.35 and absf(turn)<2.35:
            limit=dt*lerpf(7.,11.,smoothstep(4.,6.9,stance.steps.turn_speed))
        var correction=angle_difference(hero.rotation.y,facing)*(1.-exp(-dt*24.))
        if absf(turn)>PI:correction=turn
        hero.rotation.y+=clampf(correction,-limit,limit)
        if speed>.25 and planar.length()>.25:
            lateral=planar.normalized().cross(actual).y/dt
    if jump.state==jump.GROUND:
        stance.steps.drive(dt,stance.rig.global_transform,Vector3(actual.x,0.,actual.z),
            planar.length(),axis.length_squared()>0.,turn,angle_difference(before_yaw,hero.rotation.y),stance.depth,low)
    stance.update(dt,low and speed<2.,speed,turn,lateral)
    update_task()
    locomotion(speed,dt)

func camera_pose(dt):
    var watching=not walking
    var yaw=orbit if watching else move_heading
    var elevation=pitch
    var dist=[1.51,3.48,2.28][view]*range_factor if watching else chase_dist
    var high=([1.512,.957,1.214][view] if watching else 1.34)
    if watching: high=lerpf(high,1.7,clampf((1.-range_factor)*2.19,0.,1.))
    tracking=tracking.lerp(hero.position,1.-exp(-14.*dt)) if walking else hero.position
    high-=stance.depth*([.51,.265,.34][view] if watching else .425)
    if walking:
        dist*=1.-.085*stance.depth*(1.-cover.blend)
        camera_peek=lerpf(camera_peek,cover.lean_amount(),1.-exp(-dt*15.))
        camera_cross=lerpf(camera_cross,transfer.camera_side,1.-exp(-dt*7.))
        # Ease over the desk and its lamps as Hori clears the low wall.
        var rise=1. if transfer.active and transfer.low_start else 0.
        camera_rise=lerpf(camera_rise,rise,1.-exp(-dt*4.6))
        elevation=lerpf(pitch,maxf(pitch,.66),camera_rise)
        dist=lerpf(dist,minf(dist,3.12),camera_rise)
        var extent=absf(camera_peek)
        dist=lerpf(dist,minf(2.75,dist),extent)
        high+=(.115+.24*stance.depth)*extent-.09*stance.crossing
        # Let the player rise within the frame while the camera follows the arc.
        high-=.28*jump.lift+cover.blend*(.14+.20*stance.depth)
    var focus=tracking+Vector3.UP*high
    if watching and view==0:
        focus+=Vector3.FORWARD*(-.139*stance.chest+.035*stance.depth)
    var offset=Vector3(sin(yaw)*cos(elevation),sin(elevation),cos(yaw)*cos(elevation))
    var right=Vector3(cos(yaw),0,-sin(yaw))
    var aim=focus
    cam.fov=[32.,36.,37.][view] if watching else 54.
    if watching and show_info:aim-=right*dist*.164
    if walking:
        aim+=right*(.31*(1.-absf(camera_peek))+.36*camera_cross)+cover.tangent*.88*camera_peek
        var ray=PhysicsRayQueryParameters3D.create(aim,aim+offset*dist)
        ray.exclude=[hero.get_rid()]
        var hit=get_world_3d().direct_space_state.intersect_ray(ray)
        if hit:dist=maxf(.31,aim.distance_to(hit.position)-.19)
    cam.position=aim+offset*dist
    cam.look_at(aim)
    var advanced=RenderingServer.get_current_rendering_method()=="forward_plus"
    if advanced:
        lens.dof_blur_far_enabled=watching
        lens.dof_blur_far_distance=dist+.33
        lens.dof_blur_far_transition=2.9
        lens.dof_blur_amount=.083 if view==0 else .043
    sun_key.visible=watching
    sun_key.rotation=Vector3(-.49,yaw-1.02,0.)
    sun_key.light_energy=[1.08,.69,.58][court.period]
    key.position=focus+offset*1.08-right*.84+Vector3.UP*.48
    key.light_energy=(.91 if court.period==2 else .68) if watching else .18
    rim.position=focus-offset*1.23+right*.77+Vector3.UP*.68
    rim.light_energy=2.38 if watching else .14

func _process(dt):
    t+=dt
    if not walking:
        orbit+=dt*(int(Input.is_key_pressed(KEY_RIGHT))-int(Input.is_key_pressed(KEY_LEFT)))*1.6
    camera_pose(dt)
    hud.visible=show_info

func _notification(what):
    if what==NOTIFICATION_APPLICATION_FOCUS_OUT:
        drag=false
        if walking:Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
    elif what==NOTIFICATION_APPLICATION_FOCUS_IN and walking:Input.mouse_mode=Input.MOUSE_MODE_CAPTURED
