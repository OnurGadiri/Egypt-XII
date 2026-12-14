extends RefCounted
# Additive stance in Hori's skeleton space (+Z forward, +X left).
# Preserve the authored clips, including arm swing, blinks and breathing.
const LOW_WALK = preload("res://hero/low_walk.gd")
var crouch := LOW_WALK.new()
const LOWER_TIME = .55
const RISE_TIME = .56
var rig: Skeleton3D
var bones := {}
var saved := {}
var legs := []
var latched := false
var progress := 0.
var depth := 0.
var depth_change := 0.
var chest := 0.
var bend := 0.
var look := 0.
var bank := 0.
var arm_weight := 0.
var drive := 0.
var previous_speed := 0.
var run_scale := 1.
var crossing := 0.
var arm_lag := 0.
var shoulder_lag := 0.
var steps := preload("res://hero/footwork.gd").new()
var gait := ""
var breath_time := 0.
var residual := 0.
var swing_weight := 0.

func _init(skeleton: Skeleton3D):
    rig = skeleton
    for i in rig.get_bone_count():
        bones[rig.get_bone_name(i)] = i
    for side in ["Left", "Right"]:
        var thigh: int = bones[side+"UpLeg"]
        var shin: int = bones[side+"Leg"]
        var foot: int = bones[side+"Foot"]
        legs.append({
            "side": side, "sign": 1. if side == "Left" else -1.,
            "thigh": thigh, "shin": shin, "foot": foot,
            "a": rig.get_bone_rest(shin).origin.length(),
            "b": rig.get_bone_rest(foot).origin.length(),
            "rest": rig.get_bone_global_rest(foot).basis,
        })

func restore():
    # An imported clip may omit constant tracks. Never accumulate offsets.
    for id in saved:
        rig.set_bone_pose(id, saved[id])
    saved.clear()

func reset():
    restore()
    steps.reset()
    gait = ""
    residual = 0.
    swing_weight = 0.
    latched = false
    progress = 0.
    depth = 0.
    depth_change = 0.
    crouch.motion = 0.
    crouch.amplitude = 1.
    crouch.phase = 0.
    chest = 0.
    bend = 0.
    look = 0.
    bank = 0.
    arm_weight = 0.
    drive = 0.
    previous_speed = 0.
    run_scale = 1.
    crossing = 0.
    arm_lag = 0.
    shoulder_lag = 0.

func update(dt: float, low: bool, speed: float, turn: float, lateral := 0.):
    # Spine initiates descent. The hips lead on the way back up.
    progress = move_toward(progress, 1. if low else 0., dt / (LOWER_TIME if low else RISE_TIME))
    var previous_depth := depth
    depth = smoothstep(.08, 1., progress)
    depth_change = depth-previous_depth
    chest = smoothstep(0., .83, progress)
    # A small follow-through in the forearms and a forward push during the rise.
    arm_weight = lerpf(arm_weight, chest, 1.-exp(-dt*17.))
    drive = lerpf(drive, 0. if low else sin(progress*PI), 1.-exp(-dt*14.))
    var accel := (speed - previous_speed) / maxf(.001, dt)
    previous_speed = speed
    bend = lerpf(bend, clampf(accel*.006, -.085, .115), 1.-exp(-dt*9.))
    look = lerpf(look, clampf(turn*.47, -.48, .48), 1.-exp(-dt*13.))
    # Look into the intended turn, lean only as the path actually curves.
    var lean := clampf(lateral*.018,-.21,.21)*(1.-.48*depth)
    bank = lerpf(bank,-lean,1.-exp(-dt*10.))

func walk_rate(speed: float, phase: float, stride: float, dt: float) -> float:
    # Shortening a step also moves the ankle relative to the root. Compensate
    # for that displacement while the leading sandal bears the weight.
    var t := fposmod(phase,.5)
    var normal := .322-t*stride
    var low := LOW_WALK.STRIKE-t*LOW_WALK.STRIDE
    var correction := (low-normal)*depth_change/dt
    var travel := clampf(speed+correction, speed*.3, speed*1.65)
    return travel/lerpf(stride,LOW_WALK.STRIDE,depth)

func run_rate(speed: float, phase: float, stride: float, full_speed: float, dt: float) -> float:
    # During acceleration a runner uses shorter steps before opening the stride.
    # Compensate for the changing reach under the supporting ankle.
    var ratio := clampf(speed/full_speed,.0,1.)
    var previous := run_scale
    run_scale = maxf(.53,ratio/(.55+.45*ratio))
    if gait != "Run": previous = run_scale
    var ankle_z := .274-fposmod(phase,.5)*stride
    var correction := ankle_z*(run_scale-previous)/dt
    return clampf(speed+correction,speed*.57,speed*1.4)/(stride*run_scale)

func change(id: int, orientation: Basis):
    # Jump correction can touch the same joint after the stance layer.
    if not saved.has(id):
        saved[id] = rig.get_bone_pose(id)
    var parent := rig.get_bone_parent(id)
    var local := orientation if parent == -1 else rig.get_bone_global_pose(parent).basis.inverse() * orientation
    rig.set_bone_pose_rotation(id, local.orthonormalized().get_rotation_quaternion())

func rotate_from_clip(name: String, tilt: float, yaw: float, roll: float, base: Dictionary):
    var delta := Basis.from_euler(Vector3(tilt, yaw, roll))
    change(bones[name], delta * base[name])

func apply_pose(dt: float, animation: AnimationPlayer, in_world: bool):
    if not in_world: steps.reset()
    var walking := animation.current_animation == "Walk"
    var running := animation.current_animation == "Run"
    if not running or not in_world: run_scale = 1.
    var moving := walking or running
    var phase := animation.current_animation_position/animation.current_animation_length if moving else 0.
    gait = animation.current_animation
    breath_time += dt
    var step := phase*TAU
    var kneel := steps.knee
    crouch.update(dt,phase,walking,previous_speed if in_world else 1.,steps.turn_speed)
    var gait_weight := depth*crouch.motion*(1.-kneel)
    var lead_side := 1. if steps.front_leg==0 else -1.
    if moving:
        # The original eyelid keys only play at rest.
        var blink := 1.-smoothstep(.008,.089,absf(fposmod(breath_time,3.67)-2.29))
        if blink > 0.:
            var lids: int = bones.Eyelids
            var head := rig.get_bone_global_pose(bones.Head).basis
            var axis := (head * rig.get_bone_global_rest(bones.Head).basis.inverse()).x.normalized()
            change(lids,Basis(axis,blink*.445)*rig.get_bone_global_pose(lids).basis)
    # Shoulders lag behind the hips. Shorten arm travel when moving down low.
    residual = lerpf(residual, sin(step-.38) if walking else 0., 1.-exp(-dt*19.))
    swing_weight = lerpf(swing_weight,cos(step+.13) if walking else 0.,1.-exp(-dt*24.))
    # Arms and shoulder girdle settle after a turn or a hard stop.
    var effort := smoothstep(1.7,5.2,previous_speed) if in_world else 0.
    arm_lag = lerpf(arm_lag,bend,1.-exp(-dt*6.))
    shoulder_lag = lerpf(shoulder_lag,bank,1.-exp(-dt*8.))
    var trail := bank-shoulder_lag
    var weight := .021*residual+effort*(.22*trail+.015*sin(breath_time*1.77))
    var breath := .011*sin(breath_time*2.14) + .004*sin(breath_time*3.57)
    var base := {}
    for name in ["Spine","Spine1","Spine2","Neck","Head","Scarf","LeftArm","RightArm","LeftForeArm","RightForeArm"]:
        base[name] = rig.get_bone_global_pose(bones[name]).basis
        if gait_weight>0. and name in ["Spine","Spine1","Spine2","Neck","Head"]:
            # Give the low stride its own spine rotation instead of adding
            # a second gait on top of the standing walk's shoulder swing.
            var rest := rig.get_bone_global_rest(bones[name]).basis.orthonormalized()
            base[name] = base[name].orthonormalized().slerp(rest,gait_weight)
    if in_world or depth > 0. or crossing > 0.:
        var hips: int = bones.Hips
        saved[hips] = rig.get_bone_pose(hips)
        var origin := rig.get_bone_pose_position(hips)
        var feet := []
        for leg in legs:
            feet.append(rig.get_bone_global_pose(leg.foot))
        # Drop the pelvis and shift it back. Keep some vertical motion on each step.
        # Travel over the support leg with a slight rise at mid-stance.
        # The rear knee only settles after that foot is behind the hip.
        var low := Vector3(origin.x*.65,.687+(origin.y-1.035)*.52,origin.z-.105+.052*drive)
        low = low.lerp(crouch.pelvis,crouch.motion)
        low = low.lerp(Vector3(-.019*lead_side,.535,-.118),kneel)
        # Stay compact during the crossing without moving either planted ankle.
        var dip := .076*crossing*(1.-depth)
        # Shift the pelvis inside the supporting foot and flex the knees
        # under braking. Solve the legs against the original ankle positions.
        var load := (absf(bank)*.095+maxf(0.,-bend)*.28)*(1.-.55*depth)
        var shift := Vector3(-bank*.15+steps.balance,-dip-load-steps.compression,bend*.21-steps.tilt*.19)
        rig.set_bone_pose_position(hips,origin.lerp(low,depth)+shift)
        var hip_basis := rig.get_bone_global_pose(hips).basis
        if gait_weight>0.:
            var rest := rig.get_bone_global_rest(hips).basis.orthonormalized()
            hip_basis = hip_basis.orthonormalized().slerp(Basis.from_euler(crouch.hips)*rest,gait_weight)
        var pelvic_turn := -.41*steps.twist-.098*lead_side*kneel
        change(hips,Basis(Vector3.UP,pelvic_turn)*hip_basis)
        steps.solve(self,feet,phase,animation.current_animation,dt)
    var flex := chest*lerpf(lerpf(.938,crouch.chest.x,crouch.motion),.453,kneel)
    flex += bend + .082*drive + breath + .18*crossing*(1.-depth) + steps.tilt
    flex += .033*smoothstep(.0,1.4,previous_speed)+.056*effort
    weight += steps.twist + lead_side*.122*kneel
    var counter_turn := crouch.chest.y*gait_weight
    var roll := bank+crouch.chest.z*gait_weight
    rotate_from_clip("Spine", (.46+.23*gait_weight)*flex, .09*look-.19*counter_turn, .32*roll, base)
    rotate_from_clip("Spine1", (.8+.14*gait_weight)*flex, .21*look+weight*.48+.52*counter_turn, .68*roll-weight*.33, base)
    rotate_from_clip("Spine2", flex, .39*look+weight+counter_turn, roll-.62*weight, base)
    rotate_from_clip("Neck", .53*flex, .71*look+.32*counter_turn, .68*roll, base)
    rotate_from_clip("Head", .135*flex-.26*breath, look-.42*weight, .31*roll-.18*weight, base)
    rotate_from_clip("Scarf", .19*flex-.12*(chest-arm_weight), .38*look, .68*bank, base)
    # Bend elbows and carry hands clear of the knees. Keep the original wrist swing.
    for leg in legs:
        var side: String = leg.side
        var sign_x: float = leg.sign
        var lead := sign_x * arm_weight
        var swing := sign_x*swing_weight
        var guard := swing*(.062 + .154*arm_weight)
        var follow := .036*sign_x*residual+.56*(arm_lag-bend)-.52*sign_x*trail
        rotate_from_clip(side+"Arm", .25*arm_weight+.42*bend-.084*lead-guard+follow, .39*look, bank+.16*lead-.67*trail, base)
        rotate_from_clip(side+"ForeArm", -.626*arm_weight+.27*bend-.1*lead-guard-.04+follow*.53, .39*look-.14*lead, bank-trail, base)
        var counter := .38*steps.twist*sign_x
        if steps.spread > .001:
            aim_limb(side+"Arm",side+"ForeArm",-.12+counter,sign_x*.64,steps.spread)
            aim_limb(side+"ForeArm",side+"Hand",.78+counter,sign_x*.28,steps.spread)
        if arm_weight > .001:
            # Let the hands trail the elbows in motion. On the knee, the
            # front hand rests near the thigh and the other hangs by the belt.
            var front := lead_side==sign_x
            var shoulder := lerpf(-.357-.31*swing+.04*sign_x,.026 if front else -.31,kneel)
            var fore := lerpf(.291-.34*swing+.075*residual*sign_x,1.43 if front else .133,kneel)
            var width := lerpf(.355,.225 if front else .29,kneel)
            var angles := crouch.arm(sign_x)
            shoulder = lerpf(shoulder,angles.x,gait_weight)
            fore = lerpf(fore,angles.y,gait_weight)
            width = lerpf(width,angles.z,gait_weight)
            aim_limb(side+"Arm",side+"ForeArm",shoulder,sign_x*(width+steps.spread),arm_weight)
            # Give the wrist extra clearance while the same-side knee
            # swings past, then let it return towards the hip.
            var passing := .5-.5*sign_x*crouch.support
            var inward := lerpf(.23 if front else .064,.022-.14*passing,gait_weight)
            aim_limb(side+"ForeArm",side+"Hand",fore,-sign_x*inward,arm_weight)
            if gait_weight>0.:
                # Align the knuckles with the solved forearm, with a small
                # relaxed drop and a delayed wrist swing. Thumbs face forward.
                var angle := .63*fore-.099*sign_x*sin(crouch.phase-.38)*crouch.amplitude
                var fingers := Vector3(-.066*sign_x,-cos(angle),sin(angle)).normalized()
                var thumb := Vector3(-(.26+.19*passing)*sign_x,sin(angle),cos(angle))
                orient_hand(side+"Hand",fingers,thumb,gait_weight)
            if front and kneel>0.:
                var aim := Vector3(-.38*sign_x,-.19,1.).normalized()
                orient_hand(side+"Hand",aim,Vector3.DOWN.cross(aim)*sign_x,kneel)
            relax_hand(side+"Hand",sign_x,arm_weight*(1.-.18*gait_weight))

func orient_hand(hand: String, aim: Vector3, thumb_axis: Vector3, amount: float):
    var across := rig.get_bone_rest(bones[hand+"Index1"]).origin-rig.get_bone_rest(bones[hand+"Pinky1"]).origin
    var fingers := rig.get_bone_rest(bones[hand+"Middle1"]).origin
    var local := Basis(across,fingers.cross(across),fingers).orthonormalized()
    var thumb := thumb_axis.slide(aim).normalized()
    var rest := Basis(thumb,aim.cross(thumb),aim)*local.inverse()
    var wrist: int = bones[hand]
    change(wrist,rig.get_bone_global_pose(wrist).basis.orthonormalized().slerp(rest,amount))

func relax_hand(hand: String, side: float, amount: float):
    # The knuckle line supplies a hinge even when the wrist turns.
    var edge: Vector3 = rig.get_bone_rest(bones[hand+"Index1"]).origin - rig.get_bone_rest(bones[hand+"Pinky1"]).origin
    var hinge := (rig.get_bone_global_pose(bones[hand]).basis * edge).normalized()
    for digit in ["Index", "Middle", "Ring", "Pinky"]:
        for joint in range(1, 4):
            var id: int = bones[hand+digit+str(joint)]
            var curl := -.19*side*amount*(.63 if digit=="Index" else 1.)
            change(id, Basis(hinge, curl)*rig.get_bone_global_pose(id).basis)

func reach_foot(leg: Dictionary, target: Vector3, orientation: Basis, knee_yaw := 0.):
    var upper := rig.get_bone_global_pose(leg.thigh)
    var reach := target-upper.origin
    var axis := reach.normalized()
    var a: float = leg.a
    var b: float = leg.b
    var length := clampf(reach.length(), absf(a-b)+.0001, a+b-.0001)
    var d := (length*length+a*a-b*b)/(2.*length)
    var outward := .094+.083*depth
    if leg!=legs[steps.front_leg]:
        outward = lerpf(outward,.017,steps.knee)
    var forward := Vector3(leg.sign*outward,0.,1.).rotated(Vector3.UP,knee_yaw)
    var pole := forward.slide(axis).normalized()
    var knee := axis*d + pole*sqrt(maxf(0., a*a-d*d))
    var thigh_dir := upper.basis * rig.get_bone_rest(leg.shin).origin
    change(leg.thigh, Basis(Quaternion(thigh_dir.normalized(), knee.normalized()))*upper.basis)
    var lower := rig.get_bone_global_pose(leg.shin)
    var shin_dir := lower.basis * rig.get_bone_rest(leg.foot).origin
    change(leg.shin, Basis(Quaternion(shin_dir.normalized(), (axis*length-knee).normalized()))*lower.basis)
    change(leg.foot, orientation)

func sole_height(angle: float) -> float:
    var c := cos(angle)
    var s := sin(angle)
    return maxf(.087*c-.074*s, maxf(.087*c+.173*s, .081*c+.228*s))

func roll_offset(angle: float) -> float:
    var pivot := -.074 if angle < 0. else .228
    var height := .087 if angle < 0. else .081
    return pivot*(1.-cos(angle)) + height*sin(angle)

func aim_limb(bone: String, child: String, angle: float, lateral: float, weight: float):
    var id: int = bones[bone]
    var basis := rig.get_bone_global_pose(id).basis
    var direction := basis * rig.get_bone_rest(bones[child]).origin
    var aim := Vector3(lateral,-cos(angle),sin(angle)).normalized()
    var delta := Quaternion(direction.normalized(),aim)
    change(id,Basis(Quaternion.IDENTITY.slerp(delta,weight))*basis)
