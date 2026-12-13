extends RefCounted

# All times are seconds and distances are meters. The CharacterBody owns travel.
enum {GROUND, LOAD, FLIGHT, LAND}
const GRAVITY := 10.8
const JUMP_HEIGHT := .585
const BUFFER := .14
const STEER := 2.65
var state := GROUND
var age := 0.
var queued := 0.
var vertical := 0.
var launch := 0.
var loading := 0.
var low := 0.
var stride := 0.
var moving := 0.
var lead := 1.
var impact := 0.
var launched := false
var touched_down := false
var release_time := 0.
var lift := 0.
var floor_y := 0.
var run_up := 0.

func reset():
    state = GROUND
    age = 0.
    queued = 0.
    vertical = 0.
    lift = 0.
    launched = false
    touched_down = false

func request():
    # Only a fresh key press close to contact can queue another jump.
    if state == GROUND or (state == FLIGHT and vertical < -1.95) or state == LAND:
        queued = BUFFER

func move(body: CharacterBody3D, target: Vector3, planar: Vector3, dt: float,
        depth: float, animation: AnimationPlayer):
    launched = false
    touched_down = false
    age += dt
    if state == LAND and age >= release_time:
        state = GROUND
    if state == GROUND and queued > 0. and body.is_on_floor():
        queued = 0.
        state = LOAD
        run_up = 0.
        age = 0.
        low = depth
        stride = smoothstep(.25, 4.6, planar.length())
        moving = smoothstep(.08, 1.4, planar.length())
        loading = lerpf(.20, .133, stride)
        # Predict which foot will be free when the last ground step finishes.
        var phase := animation.current_animation_position/maxf(animation.current_animation_length,.001)
        var rate := animation.speed_scale/maxf(animation.current_animation_length,.001)
        lead = -1. if fposmod(phase+rate*loading, 1.) < .5 else 1.
    # A press that reached the floor stays valid through impact absorption.
    if state != LAND:
        queued = maxf(0., queued-dt)
    if state == LOAD:
        # Respond to acceleration or braking during the wind-up, including
        # Space and a movement key pressed on the same tick.
        stride = move_toward(stride,smoothstep(.25,4.6,planar.length()),dt*7.)
        moving = move_toward(moving,smoothstep(.08,1.4,planar.length()),dt*9.)
    if state == LOAD and age + .00001 >= loading:
        state = FLIGHT
        age = 0.
        floor_y = body.position.y
        launch = sqrt(2.*GRAVITY*JUMP_HEIGHT*lerpf(1.,.68,low))
        vertical = launch
        launched = true
    if state == FLIGHT:
        if not launched:
            # Carry takeoff momentum. Releasing a key does not stop Hori in midair.
            var carried := Vector3(body.velocity.x,0.,body.velocity.z)
            var steer := target.limit_length(maxf(1.4, carried.length()))
            planar = carried.move_toward(steer, dt*(STEER if target.length_squared() > 0. else .65))
        body.velocity = planar + Vector3.UP*(vertical - GRAVITY*dt*.5)
        vertical -= GRAVITY*dt
    else:
        body.velocity = planar + Vector3.DOWN*.3
    body.move_and_slide()
    if state == LOAD and age > 0.:
        run_up += body.get_position_delta().length()
    if state == FLIGHT:
        if body.is_on_ceiling() and vertical > 0.:
            vertical = 0.
        lift = maxf(0.,body.position.y-floor_y)
        if vertical <= 0. and body.is_on_floor():
            impact = clampf(-vertical/3.55,.25,1.3)
            state = LAND
            touched_down = true
            age = 0.
            release_time = lerpf(.31,.19,stride)
            vertical = 0.
            lift = 0.
    elif not body.is_on_floor() and body.velocity.y < 0.:
        # Walking off a raised surface starts a fall, never a free extra launch.
        state = FLIGHT
        floor_y = body.position.y
        vertical = -.3
        launch = 0.
        low = depth
        stride = smoothstep(.25, 4.6, planar.length())
        moving = smoothstep(.08, 1.4, planar.length())
        age = 0.

func pose(s):
    if state == GROUND: return
    var rig: Skeleton3D = s.rig
    var weight := 1.
    var load := 0.
    var extend := 0.
    var tuck := 0.
    var reach := 0.
    var squash := 0.
    var roll := 0.
    var drive := 0.
    var rise := 0.
    if state == LOAD:
        var t := age/loading
        weight = smoothstep(0.,.63,t)
        load = 1.-smoothstep(.49,1.,t)
        extend = smoothstep(.49,1.,t)
        roll = smoothstep(.70,1.,t)
        drive = smoothstep(.31,1.27,t)
    elif state == FLIGHT:
        # Use velocity for the pose so a ceiling hit or a long fall can shorten
        # or extend the arc. Hold the reach until actual floor contact.
        var u := clampf(.5-.5*vertical/maxf(launch,2.6),0.,1.)
        rise = smoothstep(0.,.17,u)
        extend = 1.-smoothstep(.02,.39,u)
        drive = smoothstep(.31,1.27,1.+age/maxf(loading,.13))*(1.-smoothstep(.12,.55,u))
        reach = smoothstep(.54,.976,u)
        tuck = smoothstep(0.,.44,u)*(1.-reach)
        roll = 1.-smoothstep(.50,.97,u)
        if launch == 0.:
            drive = 0.
            weight = smoothstep(0.,.14,age)
    else:
        var t := age/release_time
        weight = 1.-smoothstep(.28,1.,t)
        squash = sin(PI*.5*minf(t/.34,1.))*impact
        reach = 1.-smoothstep(0.,.44,t)
    if weight <= .0001: return

    var run := stride
    var split_amount := .40*moving + .60*run
    var flex := (.47-.15*run)*load + (.10+.13*run)*extend + (.33+.09*run)*tuck + .19*reach + .56*squash
    var twist := lead*run*(.09*extend+.15*tuck+.085*reach)
    var hips: int = s.bones.Hips
    var original := rig.get_bone_pose(hips)
    if not s.saved.has(hips): s.saved[hips] = original
    var ankles := []
    for leg in s.legs:
        ankles.append(rig.get_bone_global_pose(leg.foot))
        leg.erase("anchor")
    var down := (.176-.079*run+.186*low)*load + (.185-.074*run+.205*low)*squash
    var height := 1.016-down + .065*extend - .062*tuck - .026*reach
    var pelvis := Vector3(-lead*.024*run*load, height, .014-.088*load-.078*squash)
    rig.set_bone_pose_position(hips,original.origin.lerp(pelvis,weight))
    var targets := {
        "Spine": Vector3(.39*flex,-twist*.24,0.),
        "Spine1": Vector3(.75*flex,twist*.27,0.),
        "Spine2": Vector3(flex,twist,lead*.045*tuck*run),
        "Neck": Vector3(.51*flex,.5*twist,0.),
        "Head": Vector3(.13*flex+.12*reach,.14*twist,0.)
    }
    for name in targets:
        var id: int = s.bones[name]
        var rest := rig.get_bone_global_rest(id).basis.orthonormalized()
        var current := rig.get_bone_global_pose(id).basis.orthonormalized()
        s.change(id, current.slerp(Basis.from_euler(targets[name])*rest,weight))

    for i in 2:
        var leg: Dictionary = s.legs[i]
        var side: float = leg.sign
        var front := side == lead
        var split := split_amount if front else -split_amount
        var base: Transform3D = ankles[i]
        var point := Vector3(side*lerpf(.142,.079,split_amount),.089,.019-.023*side)
        # The rear boot rolls over the toe, the opposite thigh drives upward.
        var pitch := .38*roll + .21*tuck + .06*reach
        if front:
            pitch -= split_amount*(.34*tuck+.18*reach)
            point.z += split_amount*(.16*extend+.31*tuck)
            point.y += split_amount*(.21*extend+.20*tuck)
            # Match the forward foot to the first support frame of the gait.
            var strike := lerpf(.322,.274,run)*(1.-.28*low)
            point.z = lerpf(point.z,strike,moving*reach)
        else:
            pitch += split_amount*(.23*tuck+.16*extend)
            point.z -= split_amount*((.336+.08*rise)*extend+.50*tuck+.26*reach)
            point.y += split_amount*(.063*tuck+.20*reach)
        point.y += .168*tuck + .037*rise*extend
        point.z -= .081*tuck
        if state == LOAD:
            # The pushing foot tracks backward as the body passes over it.
            if front:
                point.z -= split_amount*.15*(1.-extend)
                point.y += split_amount*.085*load
            else:
                point.z = lerpf(point.z,maxf(-.36,.32-run_up),run)
        point.z += s.roll_offset(pitch)
        point.y += s.sole_height(pitch)-.087
        if state == LAND:
            # Resume the support foot directly from the synchronized gait.
            # The trailing leg takes a little longer to swing through.
            var follow := moving*(1. if front else smoothstep(0.,.115,age))
            point = point.lerp(base.origin,follow)
            pitch = lerpf(pitch,(base.basis * leg.rest.inverse()).get_euler().x,follow)
        var foot_basis := Basis(Vector3.UP,.077*side)*Basis(Vector3.RIGHT,pitch)*Basis(leg.rest)
        var rotation := base.basis.orthonormalized().slerp(foot_basis.orthonormalized(),weight)
        s.reach_foot(leg,base.origin.lerp(point,weight),rotation)

        # The arms swing forward on a standing leap and oppose the leading knee
        # on a running one. At contact the elbows move out for balance.
        var arm := -(.94-.75*run)*load*(1.-drive) + (.97-.78*run)*drive
        arm += (.24-.21*run)*tuck - .25*reach
        arm -= split*(.54*load+.90*drive+.75*tuck+.46*reach)
        arm += .14*side*tuck*(1.-run)
        var elbow := .30+.37*drive+.66*tuck+.37*run*(extend+tuck)+.43*squash
        var spread := .21+.49*tuck+.44*reach+.35*squash
        s.aim_limb(leg.side+"Arm",leg.side+"ForeArm",arm,side*spread,weight)
        s.aim_limb(leg.side+"ForeArm",leg.side+"Hand",arm+elbow,side*(.18*tuck-.115),weight)
        if s.arm_weight < 1.:
            s.relax_hand(leg.side+"Hand",side,weight*(1.-s.arm_weight)*(.44+.39*tuck))
