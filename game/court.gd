extends Node3D
const COURT=preload("res://world/skyline.gd")
const HERO=preload("res://hero/Hori.glb")
const HERO_LAYER=1 << 1
var court=COURT.new()
var hero=CharacterBody3D.new()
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
const RUN_SPEED = 5.20
const RUN_STRIDE = RUN_SPEED * 20. / 30.
const SPRINT_ACCELERATION = 15.6
const SPRINT_BRAKING = 22.4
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
    var collision=CollisionShape3D.new()
    collision.shape=CapsuleShape3D.new()
    collision.shape.height=1.87
    collision.shape.radius=.315
    collision.position.y=.935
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
    walking=on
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
    var phase=.235
    if was_moving:
        phase=fposmod(animation.current_animation_position/animation.current_animation_length,1.)
    animation.play(name,.145 if moving else .16)
    if moving:
        # Both clips land the left foot at 0 and the right at half a cycle.
        animation.seek(phase*animation.current_animation_length,false)
    else:
        foot_phase=-1

func locomotion(speed,dt):
    # Use measured horizontal travel so a wall stops the stride and its sound.
    # Hysteresis avoids repeated gait changes along a glancing collision.
    if speed < .08:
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
    stance.apply_pose(dt,animation,walking and not handling and jump.state==jump.GROUND)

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
        if walking:move_heading-=event.relative.x*.0031
        else:orbit-=event.relative.x*.006
        pitch=clampf(pitch+event.relative.y*.0037,-.23,.89)

func _physics_process(dt):
    if not walking:
        if hud and hud.last_low!=wants_low():hud.queue_redraw()
        if wants_low() and pose==2:
            pose=1
            play("Walk")
            hud.queue_redraw()
        stance.update(dt,wants_low(),0.,0.)
        if pose==1:
            animation.speed_scale=lerpf(1.,LOW_SPEED/(WALK_STRIDE*stance.STRIDE_RATIO),stance.depth)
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
    var fast=Input.is_key_pressed(KEY_SHIFT) and not low and stance.depth<.1
    var dir=axis.normalized().rotated(Vector3.UP,move_heading)
    var target=dir*(LOW_SPEED if low else (RUN_SPEED if fast else WALK_SPEED))
    var planar=Vector3(hero.velocity.x,0.,hero.velocity.z)
    var current_speed=planar.length()
    var braking=target.length()+.01<current_speed or target.dot(planar)<0.
    var acceleration=12.5 if braking else 9.5
    if current_speed>WALK_SPEED+.01 or (fast and not braking):
        acceleration=SPRINT_BRAKING if braking else SPRINT_ACCELERATION
    planar=planar.move_toward(target,dt*acceleration)
    jump.move(hero,target,planar,dt,stance.depth,animation)
    var actual=hero.get_real_velocity()
    var speed=Vector2(actual.x,actual.z).length()
    var turn=0.
    if jump.state!=jump.FLIGHT and axis.length_squared()>0. and speed>.06:
        turn=angle_difference(hero.rotation.y,atan2(actual.x,actual.z))
        hero.rotation.y+=clampf(turn*(1.-exp(-dt*19.)),-13.*dt,13.*dt)
    stance.update(dt,low and speed<2.,speed,turn)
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
    high-=stance.depth*([.424,.216,.34][view] if watching else .36)
    if walking:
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
