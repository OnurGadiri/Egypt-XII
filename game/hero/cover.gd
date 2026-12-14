extends RefCounted

# The player capsule is 0.315 m wide from its center to the wall.
const REACH := 1.24
const OFFSET := .385
const MARGIN := .235
const STRIDE := .64
var active := false
var pending := false
var surface: StaticBody3D
var normal := Vector3.ZERO
var tangent := Vector3.ZERO
var plane := Vector3.ZERO
var low := false
var blend := 0.
var sidestep := 0.
var cycle := .25
var pace := 0.
var glance := 0.
var kneel := 0.
var unavailable := 0.
var entry_yaw := 0.
var pivot := 0.
var turn_time := .36
var gaze := 0.
var shoulder := 0.
var resting_side := 1.
var impact := 0.
var settle := 0.
var edge := 0.
var peek := 0.
var edge_time := 0.
var peek_side := 0.
var support := -1
var support_x := 0.

func reset():
    active = false
    peek = 0.
    pending = false
    surface = null
    low = false
    blend = 0.
    unavailable = 0.
    pace = 0.
    sidestep = 0.
    glance = 0.
    kneel = 0.

func toggle():
    if active:
        leave()
    else:
        pending = true

func leave():
    pending = false
    active = false
    sidestep = 0.
    surface = null

func cast(body: CharacterBody3D, origin: Vector3, ray: Vector3) -> Dictionary:
    var query := PhysicsRayQueryParameters3D.create(origin,origin+ray)
    query.exclude = [body.get_rid()]
    return body.get_world_3d().direct_space_state.intersect_ray(query)

func supported(body: CharacterBody3D, at: Vector3, side: float) -> bool:
    var from := at + Vector3.UP*.53 + tangent*side
    var hit := cast(body,from,-normal*(REACH+.1))
    return not hit.is_empty() and hit.collider == surface and normal.dot(hit.normal) > .98

func acquire(body: CharacterBody3D, heading: float) -> bool:
    # Search around the capsule, preferring what the player is approaching.
    # Recheck both shoulders so a thin edge cannot pull the body around a corner.
    var view := Vector3.FORWARD.rotated(Vector3.UP,heading)
    var best := INF
    var found := {}
    for i in 12:
        var dir := view.rotated(Vector3.UP,i*TAU/12.)
        var hit := cast(body,body.global_position+Vector3.UP*.53,dir*REACH)
        if hit.is_empty() or not hit.collider.is_in_group("cover"): continue
        var n: Vector3 = hit.normal
        if absf(n.y) > .05 or -dir.dot(n) < .91: continue
        var distance := n.dot(body.global_position-hit.position)
        var cost := distance + .25*view.dot(n)
        if cost >= best: continue
        normal = n
        tangent = Vector3.UP.cross(normal)
        surface = hit.collider
        if not supported(body,body.global_position,MARGIN) or not supported(body,body.global_position,-MARGIN):
            continue
        best = cost
        found = hit
    if found.is_empty():
        surface = null
        unavailable = .95
        return false
    enter(body,found)
    return true

func enter(body: CharacterBody3D, found: Dictionary):
    surface = found.collider
    normal = found.normal
    plane = found.position
    tangent = Vector3.UP.cross(normal)
    var high := cast(body,body.global_position+Vector3.UP*1.48,-normal*(REACH+.1))
    low = high.is_empty() or high.collider != surface
    active = true
    unavailable = 0.
    cycle = .25
    pace = 0.
    sidestep = 0.
    glance = 0.
    kneel = 0.
    entry_yaw = body.rotation.y
    pivot = angle_difference(entry_yaw,atan2(normal.x,normal.z))
    impact = clampf(-normal.dot(body.velocity)/5.2,0.,1.)
    turn_time = lerpf(.28,.44,absf(pivot)/PI)-.063*impact
    resting_side = -1. if tangent.dot(body.velocity)<-.2 else 1.
    gaze = 0.
    shoulder = 0.
    settle = 0.
    edge = 0.
    peek = 0.
    peek_side = 0.
    edge_time = 0.
    support = -1
    body.velocity = Vector3.ZERO

func tick(body: CharacterBody3D, heading: float, allowed: bool, dt: float):
    unavailable = maxf(0.,unavailable-dt)
    if pending:
        pending = false
        if allowed and body.is_on_floor():
            acquire(body,heading)
    if active and (not allowed or not is_instance_valid(surface) or not body.is_on_floor()
            or not supported(body,body.global_position,0.)):
        leave()
    blend = move_toward(blend,1. if active else 0.,dt/(turn_time if active else .24))
    if not active: peek = move_toward(peek,0.,dt*5.)
    if active:
        var camera := angle_difference(atan2(normal.x,normal.z),heading)
        var intent := clampf(camera*1.12,-1.,1.)
        if absf(glance)>.38: resting_side = signf(glance)
        var look := lerpf(resting_side*.46,intent,smoothstep(.08,.7,absf(camera)))
        gaze = lerpf(gaze,lerpf(look,glance,absf(glance)),1.-exp(-dt*10.))
        shoulder = lerpf(shoulder,gaze,1.-exp(-dt*6.8))
        settle += dt

func update_peek(body: CharacterBody3D, stop: float, crouched: bool, dt: float):
    # The end of one collider may be flush with another wall. Require
    # space both beside the head and beyond the corner before leaning.
    if stop != peek_side:
        peek_side = stop
        edge_time = 0.
    if stop != 0. and blend >= .98:
        var eye := body.global_position + Vector3.UP*(1.05 if crouched else 1.54)
        var reach := tangent*stop*.51
        if cast(body,eye,reach).is_empty() and cast(body,eye+reach,-normal*.94).is_empty():
            edge_time += dt
        else:
            edge_time = 0.
    var target := stop if edge_time > .09 else 0.
    peek = move_toward(peek,target,dt*(3.8 if target != 0. else 5.))

func lean_amount() -> float:
    return signf(peek)*smoothstep(0.,1.,absf(peek))

func move(body: CharacterBody3D, axis: float, crouched: bool, dt: float):
    var before := body.global_position
    var gap := normal.dot(before-plane)
    var align := clampf((OFFSET-gap)*13.,-3.8,1.7)
    var target := axis*(.76 if crouched else 1.12)*smoothstep(.30,.86,blend)
    sidestep = move_toward(sidestep,target,dt*8.)
    var stop := 0.
    if absf(sidestep) > .001:
        var margin := signf(sidestep)*MARGIN+sidestep*dt
        if not supported(body,before,margin):
            stop = axis
            sidestep = 0.
    update_peek(body,stop,crouched,dt)
    edge = lerpf(edge,stop,1.-exp(-dt*8.))
    body.velocity = tangent*sidestep + normal*align + Vector3.DOWN*.3
    body.move_and_slide()
    var travel := tangent.dot(body.global_position-before)
    cycle = fposmod(cycle+travel/STRIDE,1.)
    var speed := travel/dt
    # Keep the supporting boot planted when coming to a halt. The free
    # boot can finish its step even after the body reaches a corner.
    if absf(speed) > .06:
        support = 0 if cycle < .5 else 1
        support_x = (.25-fposmod(cycle,.5))*STRIDE
    pace = move_toward(pace,smoothstep(.02,.57,absf(speed)),dt*7.)
    glance = lerpf(glance,clampf(speed*1.6+edge,-1.,1.),1.-exp(-dt*11.))
    kneel = move_toward(kneel,1. if crouched and absf(speed)<.06 else 0.,dt*4.7)
    # Start the turn with the shoulders and step around the supporting leg.
    body.rotation.y = entry_yaw + pivot*smoothstep(0.,.94,blend)
    return absf(speed)

func pose(s):
    if blend <= 0.: return
    var weight := smoothstep(0.,1.,blend)
    var rig: Skeleton3D = s.rig
    var duck: float = s.depth
    var phase := cycle*TAU
    var hips: int = s.bones.Hips
    var original := rig.get_bone_pose(hips)
    if not s.saved.has(hips): s.saved[hips] = original
    var feet := []
    for leg in s.legs:
        feet.append(rig.get_bone_global_pose(leg.foot))
    var around := lean_amount()
    var extent := absf(around)
    var down := smoothstep(0.,1.,kneel)*duck
    # Lean into the stop, absorb the last step and release the shoulders.
    var breath := sin(s.breath_time*2.12)
    var scan := sin(s.breath_time*1.16)*.044+sin(s.breath_time*.61)*.023
    var rest_shift := (-.045+.014*breath+.026*shoulder+.042*edge)*(1.-pace)
    var brace := sin(PI*weight) if active else 0.
    var landing := exp(-6.*maxf(settle-turn_time,0.))*smoothstep(.52,1.,blend)
    var drop := (.043+.061*impact)*landing + .044*brace
    var height := .908-.397*duck+.004*breath+.014*pace*cos(2.*phase)-drop
    var offset := Vector3(rest_shift+.047*sin(phase)*pace+.136*around+.054*extent,
        height+(.095*duck-.046)*extent,-.086+.038*duck+.167*down+.047*extent)
    rig.set_bone_pose_position(hips,original.origin.lerp(offset,weight))
    var lead := clampf(pivot,-1.,1.)*brace
    var lean := .14+.96*duck+.017*breath+.19*brace+.074*landing
    var look := 1.13*gaze+scan+.4*lead
    var twist := .53*shoulder+.23*lead+.058*sin(phase-.35)*pace
    var bank := -.054+.05*glance-.027*pace*cos(phase)-.18*edge
    # Transfer weight over the outside foot. Turn the chest before the
    # head reaches its sightline, leaving both boots inside cover.
    twist = lerpf(twist,signf(around)*1.28,extent)
    look = lerpf(look,signf(around)*2.49,extent)
    bank = lerpf(bank,-.56*signf(around),extent)
    lean = lerpf(lean,.16+.36*duck,extent)
    var targets := {
        "Hips": Vector3(.022,.11*shoulder+.036*pace*sin(phase)+.32*around,-.018*breath),
        "Spine": Vector3(.47*lean,.41*twist,.24*bank),
        "Spine1": Vector3(.81*lean,.76*twist,.6*bank),
        "Spine2": Vector3(lean,twist,bank),
        "Neck": Vector3(.66*lean,.67*look,.014*breath),
        "Head": Vector3(.24*lean+.029*breath,look,-.04*gaze)
    }
    for name in targets:
        var id: int = s.bones[name]
        var rest := rig.get_bone_global_rest(id).basis.orthonormalized()
        var current := rig.get_bone_global_pose(id).basis.orthonormalized()
        s.change(id,current.slerp(Basis.from_euler(targets[name])*rest,weight))
    for i in 2:
        var leg: Dictionary = s.legs[i]
        var side: float = leg.sign
        var base: Transform3D = feet[i]
        var t := fposmod(cycle+.5*i,1.)
        # During support the ankle moves by exactly the opposite distance
        # to the body. During swing it clears the floor and passes the hips.
        var shift := (.25-t+smoothstep(.5,1.,t))*STRIDE*pace
        var lift := pow(sin(PI*clampf((t-.5)*2.,0.,1.)),2.)*.083*pace
        if support == i:
            shift = lerpf(shift,support_x,(1.-pace)*(1.-duck))
        elif support >= 0:
            lift += .057*sin(PI*pace)*(1.-duck)
        var target := Vector3(side*(.196+.026*duck)+shift,.089+lift,.14+.073*duck+.125*side)
        # Lower one knee and roll that boot onto the toes, freeing the other
        # leg to push off on the next sidestep.
        var pitch := 0.
        if active and blend < 1.:
            # Two successive foot lifts during the pivot, never both at once.
            var first := side*pivot < 0.
            var swing_t := clampf((blend-(.0 if first else .47))/.47,0.,1.)
            var step := sin(PI*swing_t)*minf(1.,absf(pivot)+impact)
            target.y += .116*step
            target.z -= .074*step
        if side < 0.:
            pitch = 1.18*down
            target.z = lerpf(target.z,-.216,down)
            target.y += s.sole_height(pitch)-.087+.098*sin(PI*down)
        else:
            target.z += .171*down
        var shoe := Basis(Vector3.UP,.31*side+.19*glance)*Basis(Vector3.RIGHT,pitch)*Basis(leg.rest)
        var rotation := base.basis.orthonormalized().slerp(shoe.orthonormalized(),weight)
        s.reach_foot(leg,base.origin.lerp(target,weight),rotation)
        # Arms hang beside the belt. The elbow trails each step and the
        # forearm follows without crossing the abdomen. Keep the hood-side
        # shoulder away from the wall during the turn.
        var swing := side*pace*(.125*sin(phase-.57)+.042*cos(2.*phase))
        var drift := .022*breath+.034*side*shoulder
        var upper := lerpf(-.13-.088*side,-.27+.23*side,duck)+drift+swing+.19*brace
        var elbow := lerpf(.36-.066*side,.92+.31*side,duck)+.11*pace+.12*landing
        var spread := lerpf(.19+.055*side,.48,duck)+.12*brace
        upper += .13*extent
        elbow += .23*extent
        spread += .14*extent
        var fore := upper+elbow-.064*side*pace*cos(phase-.38)
        s.aim_limb(leg.side+"Arm",leg.side+"ForeArm",upper,side*spread,weight)
        s.aim_limb(leg.side+"ForeArm",leg.side+"Hand",fore,side*lerpf(.024,-.13,duck),weight)
        s.relax_hand(leg.side+"Hand",side,1.42*weight*(1.-s.arm_weight))
