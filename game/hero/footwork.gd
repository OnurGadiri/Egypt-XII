extends RefCounted
const LOW_WALK = preload("res://hero/low_walk.gd")

# The transition tracks use world-space footprints. The base clips continue to
# animate the spine and arms while either foot can finish its own step.
enum { GAIT, CUT, PIVOT, STOP, KNEEL, RISE }
const KNEEL_TIME := .58
const FRONT_STEP := Vector3(.162,0.,.237)
const REAR_STEP := Vector3(.155,0.,-.712)
const TOE_ANGLE := 1.22
var knee := 0.
var front_leg := 0
var action := GAIT
var age := 0.
var duration := 0.
var direction := 0.
var intensity := 0.
var first := 0
var landing := 0.
var takeoff := 0.
var feet := []
var starts := []
var goals := []
var last_clip := ""
var previous_root := Vector3.ZERO
var impact := -1
var entry_phase := .235
var cadence_floor := 0.
var cadence := 1.
var turn_rate := 0.
var turn_speed := 0.
var compression := 0.
var balance := 0.
var tilt := 0.
var twist := 0.
var spread := 0.
var stride_bias := 0.
var rise_limit := 0.
var released := false
var pivot_goal := 0.
var stationary := false
var start_yaw := 0.
var arc_yaw := 0.

class Foot:
    # Point under the flat ankle, before rolling onto heel or toe.
    var point: Vector3
    var yaw: float
    var pitch: float
    var height: float
    var planted: bool
    func _init(at: Vector3, heading: float, angle := 0., lift := 0., contact := true):
        point = at
        yaw = heading
        pitch = angle
        height = lift
        planted = contact

    func between(other: Foot, t: float) -> Foot:
        return Foot.new(point.lerp(other.point,t),lerp_angle(yaw,other.yaw,t),
            lerpf(pitch,other.pitch,t),lerpf(height,other.height,t),false)

func reset():
    action = GAIT
    age = 0.
    feet.clear()
    starts.clear()
    goals.clear()
    last_clip = ""
    entry_phase = .235
    impact = -1
    cadence_floor = 0.
    cadence = 1.
    turn_rate = 0.
    turn_speed = 0.
    compression = 0.
    balance = 0.
    tilt = 0.
    twist = 0.
    spread = 0.
    stride_bias = 0.
    rise_limit = 0.
    stationary = false
    knee = 0.
    front_leg = 0

static func braking(speed: float) -> float:
    return lerpf(8.4,25.,sqrt(smoothstep(.8,5.2,speed)))

# Integrate the same braking law as the controller, starting after this tick.
func rest_point(at: Vector3, velocity: Vector3, dt: float) -> Vector3:
    var speed := velocity.length()
    var travel := 0.
    while speed > 0.:
        speed = move_toward(speed,0.,dt*braking(speed))
        travel += speed*dt
    return at+velocity.normalized()*travel

func owns_feet() -> bool:
    return action in [STOP,PIVOT,KNEEL,RISE]

func begin_step(kind: int, root: Transform3D, velocity: Vector3, speed: float,
        error: float, depth: float, dt: float):
    action = kind
    age = 0.
    intensity = smoothstep(.6,5.2,speed)
    direction = signf(error)
    var pivot := kind == PIVOT
    var yaw := root.basis.get_euler().y
    var end := rest_point(root.origin,velocity,dt)
    starts = feet.duplicate()
    # Keep the loaded leg on the ground. If we catch a sprint in flight,
    # land the forward foot first instead of pulling the rear leg past it.
    var a: Foot = starts[0]
    var b: Foot = starts[1]
    if a.planted != b.planted:
        first = 1 if a.planted else 0
    elif not a.planted:
        first = 0 if (a.point-b.point).dot(root.basis.z)>0. else 1
    elif pivot:
        var left := absf(angle_difference(a.yaw,yaw))
        var right := absf(angle_difference(b.yaw,yaw))
        # An interrupted turn may already have one leg near its twist limit.
        first = 0 if direction>0. else 1
        if maxf(left,right)>.49:
            first = 0 if left>right else 1
        if knee>.5:
            first = 1-front_leg
    else:
        first = 0 if (a.point-b.point).dot(root.basis.z)<0. else 1
    var side := 1. if first==0 else -1.
    var turn := error if pivot else 0.
    pivot_goal = yaw+turn
    var lead := yaw+turn*.72
    var width := .132+.025*depth
    var reach := .065+.056*intensity+.119*depth
    var front := Vector3(side*width,0.,reach)
    if pivot:
        front = Vector3(side*.119,0.,.035)
    var back := Vector3(-side*width,0.,-.054-.04*intensity-.17*depth)
    goals = [Foot.new(end+front.rotated(Vector3.UP,lead),lead+.09*side),
        Foot.new(end+back.rotated(Vector3.UP,yaw+turn),yaw+turn-.09*side)]
    if pivot and intensity<.1:
        # Reserve space at touchdown, when the old support is still fixed.
        var across := Basis(Vector3.UP,yaw+turn*.52).x*side
        var gap := across.dot(goals[0].point-starts[1-first].point)
        goals[0].point += across*clampf(.166-gap,0.,.21)
    var distance: float = starts[first].point.distance_to(goals[0].point)
    landing = clampf(.095+distance*.082+.03*depth,.105,.218)
    if not starts[first].planted:
        # Preserve the flight already in progress instead of suspending the
        # runner for another complete swing when the foot is about to land.
        landing = clampf(.056+.105*distance,.091,.215)
    released = false
    takeoff = landing+.024
    if not starts[1-first].planted:
        takeoff = 0.
    elif intensity>.1:
        # The rear sandal must leave before the hip passes its reach.
        var gap: float = (end-starts[1-first].point).dot(root.basis.z)
        takeoff = lerpf(takeoff,.038,smoothstep(.42,.94,gap))
    duration = (.40+.13*depth+.06*intensity) if pivot else (.45+.14*intensity+.036*depth)
    entry_phase = .19+first*.5

# A half-kneel has two distinct contacts. Place the leading foot, load it,
# then reach back and settle onto the other knee with the toes tucked.
func stance_step(root: Transform3D, velocity: Vector3, down: bool, dt: float):
    var yaw := root.basis.get_euler().y
    var end := rest_point(root.origin,velocity,dt)
    starts = feet.duplicate()
    age = 0.
    released = false
    intensity = 0.
    action = KNEEL if down else RISE
    duration = KNEEL_TIME if down else .53
    if down:
        if starts[0].planted != starts[1].planted:
            front_leg = 1 if starts[0].planted else 0
        else:
            front_leg = 0 if (starts[0].point-starts[1].point).dot(root.basis.z)>-.06 else 1
    first = front_leg if down else 1-front_leg
    if not starts[1-first].planted and starts[first].planted:
        first = 1-first
    goals.clear()
    for i in [first,1-first]:
        var side := 1. if i==0 else -1.
        var rear: bool = i!=front_leg
        var point := REAR_STEP if rear else FRONT_STEP
        if not down: point = Vector3(.147,0.,.019-.023*side)
        point.x *= side
        var splay := side*(.17 if down and not rear else .077)
        goals.append(Foot.new(end+root.basis*point,yaw+splay,TOE_ANGLE if down and rear else 0.))
    landing = .159 if down else .239
    takeoff = landing+.021
    entry_phase = .18+.5*front_leg

func turn_in_place(root: Transform3D, heading: float, depth: float, dt: float):
    if feet.is_empty() or stationary: return
    start_yaw = root.basis.get_euler().y
    arc_yaw = angle_difference(start_yaw,heading)
    if absf(arc_yaw)<1.17: return
    begin_step(PIVOT,root,Vector3.ZERO,0.,arc_yaw,depth,dt)
    stationary = true
    duration = .32+.078*absf(arc_yaw)+.11*depth
    landing = .47*duration
    takeoff = landing+.018

func pivot_yaw(dt: float) -> float:
    return start_yaw+arc_yaw*smoothstep(.04,.92,(age+dt)/duration)

func drive(dt: float, root: Transform3D, velocity: Vector3, previous: float,
        held: bool, error: float, delta_yaw: float, depth: float, low: bool):
    impact = -1
    var speed := velocity.length()
    if not feet.is_empty() and root.origin.distance_to(previous_root)>.55:
        reset()
    previous_root = root.origin
    age += dt
    var rate := delta_yaw/dt
    turn_rate = lerpf(turn_rate,rate,1.-exp(-dt*16.))
    # A left-to-right sweep briefly has zero signed rate. Keep the compact
    # turning stride until that step has finished instead of lunging forward.
    turn_speed = lerpf(turn_speed,absf(rate),1.-exp(-dt*(28. if absf(rate)>turn_speed else 6.)))
    cadence_floor = minf(.58+.26*turn_speed,2.45)*smoothstep(.4,1.7,turn_speed)
    var resting := not held or (speed<.065 and absf(error)<.25)
    var settle := smoothstep(.16,KNEEL_TIME,age) if action==KNEEL and low and resting else 0.
    knee = move_toward(knee,settle,dt*4.7)
    if stationary:
        if not held and age<duration:
            animate(dt,depth)
            return
        stationary = false
        action = GAIT
    var stop := resting and previous>.075
    if action in [KNEEL,RISE]:
        if not resting or (action==RISE and age>=duration):
            action = GAIT
        elif low != (action==KNEEL):
            stance_step(root,velocity,low,dt)
    if resting and low and action!=KNEEL and speed<1.1 and feet.size()==2:
        stance_step(root,velocity,true,dt)
    if action in [KNEEL,RISE]:
        animate(dt,depth)
        return
    if action==STOP and (age>=duration or (held and (speed>.08 or absf(error)>.5))):
        action = GAIT
    if action==PIVOT and held:
        var desired := root.basis.get_euler().y+error-delta_yaw
        # A new command can interrupt either half of a pivot. Hand the
        # current stance back to the stride before leaving the footprints.
        var redirect := absf(angle_difference(pivot_goal,desired))>.65 or (delta_yaw*direction<-.01 and speed>1.)
        if redirect and absf(error)>1.45 and error*delta_yaw>0. and speed<previous:
            begin_step(PIVOT,root,velocity,previous,error-delta_yaw,depth,dt)
        elif redirect or age>=duration or (age>=landing+.045 and (absf(error)<.5 or speed>1.6)):
            action = GAIT
    if action==CUT and age>=duration:
        action = GAIT
    if not feet.is_empty():
        if action!=STOP and (stop or (action==PIVOT and not held)):
            begin_step(STOP,root,velocity,previous,0.,depth,dt)
        elif held and absf(error)>2.35 and action!=PIVOT and error*delta_yaw>=0.:
            begin_step(PIVOT,root,velocity,previous,error-delta_yaw,depth,dt)
        elif held and absf(error)>.52 and (action==GAIT or
                (action==CUT and signf(error)!=direction and age>.06)):
            action = CUT
            age = 0.
            duration = .30+.10*depth+.075*absf(error)
            intensity = smoothstep(.28,1.6,absf(error))
            direction = signf(error)
    animate(dt,depth)

# Keyed additive motion. Transfer onto the catch foot, absorb the impact,
# counter-rotate through the shoulders and recover after the feet settle.
func animate(dt: float, depth: float):
    var t := clampf(age/maxf(duration,.001),0.,1.)
    var load := 0.
    var shift := 0.
    var flex := 0.
    var rotation := 0.
    var arms := 0.
    var widen := 0.
    var side := 1. if first==0 else -1.
    if action in [KNEEL,RISE]:
        var transfer := smoothstep(.07,.42,t)*(1.-smoothstep(.46,.92,t))
        var lead := 1. if front_leg==0 else -1.
        shift = lead*.063*transfer
        flex = .188*transfer
        arms = .12*transfer
    elif action==STOP:
        var catch := smoothstep(.0,.35,t)*(1.-smoothstep(.43,.94,t))
        var settle := smoothstep(.36,.63,t)*(1.-smoothstep(.63,1.,t))
        load = (.035+.104*intensity)*catch
        shift = side*(.046*catch-.023*settle)
        flex = (.09+.20*intensity)*catch-.073*settle
        rotation = side*(.11*catch-.052*settle)
        arms = (.12+.29*intensity)*catch
    elif action==PIVOT:
        var push := smoothstep(0.,.28,t)*(1.-smoothstep(.48,.95,t))
        var cross := smoothstep(.12,.57,t)
        load = (.091+.043*intensity)*push
        shift = side*lerpf(-.041,.061,cross)*push
        rotation = direction*lerpf(.35,-.17,cross)*push
        flex = .205*push
        arms = .42*push
    elif action==CUT:
        var brace := smoothstep(0.,.25,t)*(1.-smoothstep(.38,1.,t))*intensity
        var inside := smoothstep(.07,.59,t)
        load = .072*brace
        shift = direction*lerpf(-.034,.044,inside)*brace
        rotation = direction*lerpf(.21,-.12,inside)*brace
        flex = .105*brace
        arms = .29*brace
        widen = direction*.061*brace
    var w := 1.-exp(-dt*28.)
    compression = lerpf(compression,load*(1.-.52*depth),w if load>compression else 1.-exp(-dt*13.))
    balance = lerpf(balance,shift,w)
    twist = lerpf(twist,rotation,w)
    tilt = lerpf(tilt,flex*(1.-.46*depth),w)
    spread = lerpf(spread,arms,w)
    stride_bias = lerpf(stride_bias,widen,w)

func transition(i: int, root: Transform3D) -> Foot:
    var lead := i==first
    var start: Foot = starts[i]
    var goal: Foot = goals[0 if lead else 1]
    var begin := 0. if lead else takeoff
    var finish := landing if lead else maxf(landing+.146,duration*(.94 if stationary else .74))
    var changing := action in [KNEEL,RISE]
    if changing and not lead: finish = .453
    var t := clampf((age-begin)/(finish-begin),0.,1.)
    if t>=1.:
        if not feet[i].planted: impact = i
        return goal
    if t<=0. and not lead:
        if changing: return start
        var support := start.between(start,0.)
        support.planted = start.planted
        # Roll the heel up as the rear leg extends. Its toe stays put.
        var behind := (root.origin-start.point).dot(root.basis.z)
        support.pitch = maxf(start.pitch,.98*smoothstep(.17,.61,behind))
        return support
    if not lead and not released:
        # Begin the recovery at the toe-off pose, not the pitch at entry.
        released = true
        start = feet[i]
        starts[i] = start
    var pose := start.between(goal,smoothstep(0.,1.,t))
    var arc := sin(PI*t)
    if changing:
        # Roll off the toe and straighten the ankle as the knee rises.
        var rear := i!=front_leg
        pose.pitch = lerpf(start.pitch,goal.pitch,smoothstep(.03,.89,t))
        pose.height += arc*arc*(.069 if rear else .046)
        return pose
    pose.height += arc*arc*(.055+.049*intensity)
    pose.pitch += .22*sin(TAU*t)*arc
    if not lead:
        pose.pitch += intensity*.63*sin(PI*smoothstep(0.,.69,t))
        pose.height += intensity*.082*sin(PI*smoothstep(0.,.62,t))
    if action==PIVOT:
        var side := 1. if i==0 else -1.
        pose.point += root.basis.x*side*.084*arc*arc
        # A near half-turn can put the shortest angular path on the
        # opposite side of the knee. Bring the lifted shoe with the thigh.
        var body := root.basis.get_euler().y
        pose.yaw = lerp_angle(start.yaw,body,smoothstep(0.,.42,t))
        pose.yaw = lerp_angle(pose.yaw,goal.yaw,smoothstep(.48,1.,t))
    return pose

# Carry the difference between the departing and incoming poses through
# swing. A locked foot never interpolates sideways to a new clip's ankle.
var offsets := [null,null]
var elapsed := [0.,0.]

func gait_foot(i: int, raw: Foot, changed: bool, dt: float, running: bool) -> Foot:
    if feet.size()<2:
        offsets[i] = null
        return raw
    var last: Foot = feet[i]
    if raw.planted and last.planted:
        offsets[i] = null
        return Foot.new(last.point,last.yaw,move_toward(last.pitch,raw.pitch,dt*13.))
    if changed or (last.planted and not raw.planted):
        elapsed[i] = 0.
        offsets[i] = Foot.new(last.point-raw.point,angle_difference(raw.yaw,last.yaw),
            last.pitch-raw.pitch,last.height-raw.height)
    if offsets[i]!=null:
        elapsed[i] += dt
        var settle := .116 if running else .148
        var fade := 1.-smoothstep(0.,settle,elapsed[i])
        var delta: Foot = offsets[i]
        if raw.planted:
            # On a change into support, land the raised leg before locking it.
            if last.height < .012 or fade<.001:
                offsets[i] = null
                return Foot.new(last.point,last.yaw,move_toward(last.pitch,raw.pitch,dt*13.))
            raw.planted = false
        raw.point += delta.point*fade
        raw.yaw += delta.yaw*fade
        raw.pitch += delta.pitch*fade
        raw.height = maxf(0.,raw.height+delta.height*fade)
        if not raw.planted:
            # The outgoing clip may still have its heel down. Clear the
            # floor first, then let the incoming arc take over.
            var progress := minf(elapsed[i]/settle,1.)
            raw.height = maxf(raw.height,.036*sin(PI*progress))
        if fade<.001: offsets[i] = null
    return raw

func sample(s, leg: Dictionary, ankle: Transform3D, phase: float, running: bool,
        moving: bool) -> Foot:
    var root: Transform3D = s.rig.global_transform
    var depth: float = s.depth
    var side: float = leg.sign
    var rotation: Basis = ankle.basis*leg.rest.inverse()
    var pitch := rotation.get_euler().x
    var yaw := rotation.get_euler().y
    var flat: Vector3 = ankle.origin-Basis(Vector3.UP,yaw).z*s.roll_offset(pitch)
    var lift := maxf(0.,ankle.origin.y-s.sole_height(pitch)-.002)
    var release := .25 if running else lerpf(lerpf(.60,LOW_WALK.RELEASE,depth),.51,smoothstep(1.,3.5,turn_speed))
    var support := not moving or phase<=release
    if running:
        flat.z *= s.run_scale
        lift *= smoothstep(.35,1.,s.run_scale)
        pitch *= lerpf(.64,1.,s.run_scale)
    if moving:
        # Splay the outside foot on a cut. The incoming sole points into
        # the bend, reducing the twist needed while it carries weight.
        var opening := smoothstep(release,.94,phase) if not support else 1.
        var lead := clampf(turn_rate*(.067 if running else .125),-.38,.38)
        if not running:
            # Don't commit the landing to a stale heading on a mouse reversal.
            lead *= 1.-.65*smoothstep(4.,8.,turn_speed)
        yaw += lead*opening
        flat.x += (maxf(-side*stride_bias,0.)*side+lead*.083)*opening
        if depth>0. and not running:
            var low := LOW_WALK.foot(phase)
            var arc := sin(PI*clampf((phase-release)/(1.-release),0.,1.))
            # Land beneath the hip and pass outside the supporting boot.
            var width := .141+.032*arc+maxf(-side*stride_bias,0.)
            yaw = lerpf(yaw,side*.132+lead*opening,depth)
            flat.z = lerpf(flat.z,low.x,depth)
            flat.x = lerpf(flat.x,side*width+.081*lead*opening,depth)
            pitch = lerpf(pitch,low.z,depth)
            lift = lerpf(lift,low.y,depth)
        if not running:
            # Each foot traces a different radius. Match its reach to the
            # actual distance covered during a step, including angular travel.
            var bend := smoothstep(.35,2.9,turn_speed)
            var width := lerpf(.073,.141,depth)+bend*lerpf(.079,.026,depth)
            var stride := lerpf(1.4,LOW_WALK.STRIDE,depth)
            var arc_speed: float = s.previous_speed-side*turn_rate*width
            var scale := clampf(arc_speed/(stride*maxf(.35,cadence)),.08,lerpf(1.,.38,smoothstep(1.,6.,turn_speed)))
            flat.z *= lerpf(1.,scale,bend)
            flat.x = lerpf(flat.x,side*width,bend)
            pitch *= lerpf(1.,minf(scale,.65),bend)
            yaw += clampf(turn_rate*.039,-.20,.20)*opening
    if support:
        lift = 0.
        var flat_weight := smoothstep(.015,.065,phase)*(1.-smoothstep(.158,.206,phase)) if running else smoothstep(.055,.115,phase)*(1.-smoothstep(.365,.45,phase))
        pitch = lerpf(pitch,0.,flat_weight if moving else 1.)
    else:
        var swing := (phase-release)/(1.-release)
        var clearance := .043*sin(PI*swing)
        if running:
            clearance += .092*s.run_scale*sin(PI*smoothstep(0.,.88,swing))
        lift = maxf(lift,clearance)
    flat.y = 0.
    return Foot.new(root*flat,root.basis.get_euler().y+yaw,pitch,lift,support)

func solve(s, ankles: Array, phase: float, clip: String, dt: float):
    var root: Transform3D = s.rig.global_transform
    var running := clip=="Run"
    var moving := running or clip=="Walk"
    var next := []
    var targets := []
    var rotations := []
    var lower := 0.
    for i in 2:
        var leg: Dictionary = s.legs[i]
        var foot: Foot
        if owns_feet():
            foot = transition(i,root)
        else:
            var raw := sample(s,leg,ankles[i],fposmod(phase+i*.5,1.),running,moving)
            foot = gait_foot(i,raw,clip!=last_clip,dt,running)
        if feet.size()==2 and foot.height<.005 and feet[i].height<.005:
            # Resolve heel strikes that fall between physics ticks. Keep the
            # contact point fixed until the sole has genuinely cleared it.
            foot.point = feet[i].point
            foot.yaw = feet[i].yaw
        next.append(foot)
    if (action==PIVOT and intensity<.1) or (moving and not running and not owns_feet()):
        # Keep the airborne shoe clear of the load-bearing leg. Never move
        # the planted contact to make room for the other foot.
        for i in 2:
            var swing: Foot = next[i]
            if swing.planted: continue
            # A mouse flick can redirect the swing target within one tick.
            # Allow a longer recovery when leaving a sprint in flight.
            if feet.size()==2 and feet[i].height>.005:
                var limit := lerpf(5.6,9.,smoothstep(.10,.23,feet[i].height))
                swing.point = feet[i].point.move_toward(swing.point,dt*limit)
                swing.pitch = move_toward(feet[i].pitch,swing.pitch,dt*12.)
            if not next[1-i].planted: continue
            var side: float = s.legs[i].sign
            var across := root.basis.x*side
            var anchor: Foot = next[1-i]
            var space := across.dot(swing.point-anchor.point)
            space += across.dot(Basis(Vector3.UP,swing.yaw).z)*s.roll_offset(swing.pitch)
            space -= across.dot(Basis(Vector3.UP,anchor.yaw).z)*s.roll_offset(anchor.pitch)
            var margin := lerpf(.14,.235,s.depth)
            if action==PIVOT: margin = .14
            swing.point += across*maxf(0.,margin-space)*smoothstep(.004,.035,swing.height)
    for i in 2:
        var leg: Dictionary = s.legs[i]
        var foot: Foot = next[i]
        var heading := Basis(Vector3.UP,angle_difference(root.basis.get_euler().y,foot.yaw))
        var target: Vector3 = root.affine_inverse()*foot.point+heading.z*s.roll_offset(foot.pitch)
        target.y = s.sole_height(foot.pitch)+.002+foot.height
        targets.append(target)
        rotations.append(heading*Basis(Vector3.RIGHT,foot.pitch)*leg.rest)
        # Solve the common pelvis height before either knee. Otherwise a
        # straight leg silently shortens the reach and drags its sandal.
        var reach: Vector3 = s.rig.get_bone_global_pose(leg.thigh).origin-target
        var length: float = leg.a+leg.b-.002
        var vertical := sqrt(maxf(0.,length*length-reach.x*reach.x-reach.z*reach.z))
        if foot.planted:
            lower = maxf(lower,reach.y-vertical)
    var hips: int = s.bones.Hips
    var origin: Vector3 = s.rig.get_bone_pose_position(hips)
    origin.y -= minf(lower,.15)
    if rise_limit>0.:
        origin.y = minf(origin.y,rise_limit+dt*1.65)
    rise_limit = origin.y
    s.rig.set_bone_pose_position(hips,origin)
    for i in 2:
        # The knee shares some of the rotation between pelvis and foot.
        var relative := angle_difference(root.basis.get_euler().y,next[i].yaw)
        s.reach_foot(s.legs[i],targets[i],rotations[i],clampf(relative*.46,-.55,.55))
    feet = next
    last_clip = "" if owns_feet() else clip
