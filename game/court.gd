extends Node3D
const COURT=preload("res://world/skyline.gd")
const HERO=preload("res://hero/Hori.glb")
var court=COURT.new()
var hero=CharacterBody3D.new()
var model
var animation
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
var shoe=AudioStreamPlayer.new()
var seal=AudioStreamPlayer.new()
# One complete cycle contains two steps. Distances match tools/animate_hori.py.
const WALK_STRIDE = 1.40
const RUN_STRIDE = 3.12
const WALK_SPEED = 1.40
const RUN_SPEED = 5.20
const SPRINT_ACCELERATION = 15.6
const SPRINT_BRAKING = 22.4
var foot_phase=-1
var foot_index=0
const FOOT=[preload("res://sole0.wav"),preload("res://sole1.wav"),preload("res://sole2.wav")]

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
    if speed<.08 or animation.current_animation=="Idle":
        foot_phase=-1
        return
    var phase=floori(animation.current_animation_position*2./animation.current_animation_length)
    if foot_phase == -1:
        foot_phase=phase
    elif phase!=foot_phase:
        foot_phase=phase
        shoe.pitch_scale=randf_range(.87,1.09)
        foot_index=(foot_index+1)%3
        shoe.stream=FOOT[foot_index]
        shoe.volume_db=-9. if speed>2. else -12.
        shoe.play()

const DESK=Vector3(-2.4,0,-9.6)
const QUAY=Vector3(13.7,0,7.6)
var destination=DESK
var tracking=Vector3.ZERO

func task():
    return ["Collect the sealed order","Carry the order to the quay","Dispatch delivered"][delivery]

func update_task():
    if delivery==2:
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
    if handling or delivery==2 or hero.position.distance_to(destination)>2.15:return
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
    animation=model.find_child("AnimationPlayer",true,false)
    animation.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
    for clip in modes:
        animation.get_animation(clip).loop_mode=Animation.LOOP_LINEAR
    animation.play("Idle")
    dress()
    court.furnish([DESK,QUAY])
    add_child(sun_key)
    sun_key.light_cull_mask=2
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
        light.omni_range=3.6
        light.omni_attenuation=1.64
        light.light_specular=.34
    key.light_color=Color("ffe7d2")
    rim.light_color=Color("ffe6c0")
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
        node.layers=2
        for i in node.mesh.get_surface_count():
            var mat=node.mesh.surface_get_material(i)
            if not mat or visited.has(mat):continue
            visited[mat]=true
            mat.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
            match mat.resource_name:
                "Hori | sunlit skin":
                    var skin=ShaderMaterial.new()
                    skin.shader=preload("res://hero/skin.gdshader")
                    skin.set_shader_parameter("pigment",mat.albedo_texture)
                    skin.set_shader_parameter("pores",mat.normal_texture)
                    node.set_surface_override_material(i,skin)
                "Sun bleached flax":
                    mat.albedo_color=Color(1.22,1.0,.822)
                "Warm selvage":
                    mat.albedo_color=Color(1.18,.848,.615)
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
    walking=on
    model.rotation.z=0.
    foot_phase=-1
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
        var stride=RUN_STRIDE if run else WALK_STRIDE
        animation.speed_scale=speed*animation.current_animation_length/stride
    animation.advance(dt)
    cadence(speed)

func action(code):
    if code==KEY_ESCAPE:
        if walking:explore(false)
        else:get_tree().quit()
        return
    if code==KEY_F11:
        get_window().mode=Window.MODE_FULLSCREEN if get_window().mode==Window.MODE_WINDOWED else Window.MODE_WINDOWED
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
            pose=(pose+1)%3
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
        animation.advance(dt)
        return
    if handling:
        animation.advance(dt)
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
    var fast=Input.is_key_pressed(KEY_SHIFT)
    var dir=axis.normalized().rotated(Vector3.UP,move_heading)
    var target=dir*(RUN_SPEED if fast else WALK_SPEED)
    var planar=Vector3(hero.velocity.x,0.,hero.velocity.z)
    var current_speed=planar.length()
    var braking=target.length()+.01<current_speed or target.dot(planar)<0.
    var acceleration=12.5 if braking else 9.5
    if current_speed>WALK_SPEED+.01 or (fast and not braking):
        acceleration=SPRINT_BRAKING if braking else SPRINT_ACCELERATION
    planar=planar.move_toward(target,dt*acceleration)
    hero.velocity=planar+Vector3.DOWN*.3
    hero.move_and_slide()
    var actual=hero.get_real_velocity()
    var speed=Vector2(actual.x,actual.z).length()
    var lean=0.
    if axis.length_squared()>0. and speed>.06:
        var turn=angle_difference(hero.rotation.y,atan2(actual.x,actual.z))
        hero.rotation.y+=clampf(turn*(1.-exp(-dt*19.)),-13.*dt,13.*dt)
        lean=-clampf(turn*.23,-.125,.125)*minf(1.,speed/RUN_SPEED)
    model.rotation.z=lerpf(model.rotation.z,lean,1.-exp(-dt*9.))
    update_task()
    locomotion(speed,dt)

func camera_pose(dt):
    var watching=not walking
    var yaw=orbit if watching else move_heading
    var dist=[1.49,3.31,2.28][view]*range_factor if watching else chase_dist
    var high=([1.494,.963,1.214][view] if watching else 1.34)
    if watching: high=lerpf(high,1.7,clampf((1.-range_factor)*2.19,0.,1.))
    tracking=tracking.lerp(hero.position,1.-exp(-14.*dt)) if walking else hero.position
    var focus=tracking+Vector3.UP*high
    var offset=Vector3(sin(yaw)*cos(pitch),sin(pitch),cos(yaw)*cos(pitch))
    var right=Vector3(cos(yaw),0,-sin(yaw))
    var aim=focus
    cam.fov=[32.,36.,37.][view] if watching else 54.
    if watching and show_info:aim-=right*dist*.164
    if walking:
        aim+=right*.31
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
    sun_key.rotation=Vector3(-.44,yaw-.86,0.)
    sun_key.light_energy=[1.23,.63,.56][court.period]
    key.position=focus+offset*1.41-right*.61+Vector3.UP*.57
    key.light_energy=(.84 if court.period==2 else .48) if watching else .18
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
