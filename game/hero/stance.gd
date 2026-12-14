extends RefCounted
# Additive stance in Hori's skeleton space (+Z forward, +X left).
# Preserve the authored clips, including arm swing, blinks and breathing.
const STRIDE_RATIO = .72
const LOWER_TIME = .48
const RISE_TIME = .56
var rig: Skeleton3D
var bones := {}
var saved := {}
var legs := []
var latched := false
var progress := 0.
var depth := 0.
var ratio_change := 0.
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
var moving_time := 0.
var gait := ""
var breath_time := 0.
var residual := 0.

func _init(skeleton: Skeleton3D):
    rig = skeleton
    for i in rig.get_bone_count():
        bones[rig.get_bone_name(i)] = i
    for side in ["Left", "Right"]:
        var thigh: int = bones[side+"UpLeg"]
        var shin: int = bones[side+"Leg"]
        var foot: int = bones[side+"Foot"]
        legs.append({
            "side": side, "width": 0., "sign": 1. if side == "Left" else -1.,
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
    for leg in legs:
        leg.width = 0.
        leg.erase("anchor")
    gait = ""
    moving_time = 0.
    residual = 0.
    latched = false
    progress = 0.
    depth = 0.
    ratio_change = 0.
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

func update(dt: float, low: bool, speed: float, turn: float):
    # Spine initiates descent. The hips lead on the way back up.
    progress = move_toward(progress, 1. if low else 0., dt / (LOWER_TIME if low else RISE_TIME))
    var previous_depth := depth
    depth = smoothstep(.08, 1., progress)
    ratio_change = (depth-previous_depth)*(STRIDE_RATIO-1.)
    chest = smoothstep(0., .83, progress)
    # A small follow-through in the forearms and a forward push during the rise.
    arm_weight = lerpf(arm_weight, chest, 1.-exp(-dt*17.))
    drive = lerpf(drive, 0. if low else sin(progress*PI), 1.-exp(-dt*14.))
    var accel := (speed - previous_speed) / maxf(.001, dt)
    previous_speed = speed
    bend = lerpf(bend, clampf(accel*.006, -.085, .115), 1.-exp(-dt*9.))
    look = lerpf(look, clampf(turn*.47, -.48, .48), 1.-exp(-dt*13.))
    bank = lerpf(bank, -clampf(turn*.31, -.17, .17)*minf(1., speed/4.), 1.-exp(-dt*8.))

func walk_rate(speed: float, phase: float, stride: float, dt: float) -> float:
    # Shortening a step also moves the ankle relative to the root. Compensate
    # for that displacement while the leading sandal bears the weight.
    var ankle_z := .322 - fposmod(phase, .5)*stride
    var idle_z := -.004 if phase < .5 else .042
    var correction := (ankle_z-idle_z)*ratio_change / dt
    var travel := clampf(speed+correction, speed*.3, speed*1.65)
    return travel/(stride*lerpf(1., STRIDE_RATIO, depth))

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
    # Change track width one leg at a time, only while that sandal is airborne.
    var walking := animation.current_animation == "Walk"
    var running := animation.current_animation == "Run"
    if not running or not in_world: run_scale = 1.
    var moving := walking or running
    var phase := animation.current_animation_position/animation.current_animation_length if moving else 0.
    if gait != animation.current_animation or not in_world:
        for leg in legs:
            leg.erase("anchor")
        moving_time = 0.
    gait = animation.current_animation
    moving_time += dt
    breath_time += dt
    var plant := in_world and moving and moving_time > .155
    var step := phase*TAU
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
    # Arms and shoulder girdle settle after a turn or a hard stop.
    var effort := smoothstep(1.7,5.2,previous_speed) if in_world else 0.
    arm_lag = lerpf(arm_lag,bend,1.-exp(-dt*6.))
    shoulder_lag = lerpf(shoulder_lag,bank,1.-exp(-dt*8.))
    var trail := bank-shoulder_lag
    var weight := .021*residual+effort*(.22*trail+.015*sin(breath_time*1.77))
    var breath := .011*sin(breath_time*2.14) + .004*sin(breath_time*3.57)
    var adjusting := false
    for i in legs.size():
        var leg: Dictionary = legs[i]
        var t := fposmod(phase+i*.5, 1.)
        if not walking or (t>.60 and t<.98):
            leg.width = move_toward(leg.width, depth, dt*(6. if walking else 9.))
        adjusting = adjusting or leg.width > 0.
    var base := {}
    for name in ["Spine","Spine1","Spine2","Neck","Head","Scarf","LeftArm","RightArm","LeftForeArm","RightForeArm"]:
        base[name] = rig.get_bone_global_pose(bones[name]).basis
    if depth > 0. or adjusting or plant or run_scale < .9999 or crossing > 0.:
        var hips: int = bones.Hips
        saved[hips] = rig.get_bone_pose(hips)
        var origin := rig.get_bone_pose_position(hips)
        var feet := []
        for leg in legs:
            feet.append(rig.get_bone_global_pose(leg.foot))
        # Drop the pelvis and shift it back. Keep some vertical motion on each step.
        var low := Vector3(origin.x*1.32-.012, .706 + (origin.y-1.035)*.52, origin.z-.162+.045*drive)
        # Stay compact during the crossing without moving either planted ankle.
        var dip := .076*crossing*(1.-depth)
        rig.set_bone_pose_position(hips,origin.lerp(low,depth)-Vector3.UP*dip)
        for i in legs.size():
            solve_leg(legs[i], feet[i], fposmod(phase+i*.5, 1.), running, plant)
    var flex := chest*.596 + bend + .082*drive + breath + (.033 if walking else 0.) + .18*crossing*(1.-depth)
    rotate_from_clip("Spine", .46*flex, .09*look, .32*bank, base)
    rotate_from_clip("Spine1", .8*flex, .21*look+weight*.48, .68*bank-weight*.33, base)
    rotate_from_clip("Spine2", flex, .39*look+weight, bank-.62*weight, base)
    rotate_from_clip("Neck", .53*flex, .71*look, .68*bank, base)
    rotate_from_clip("Head", .135*flex-.26*breath, look-.42*weight, .31*bank-.18*weight, base)
    rotate_from_clip("Scarf", .19*flex-.12*(chest-arm_weight), .38*look, .68*bank, base)
    # Bend elbows and carry hands clear of the knees. Keep the original wrist swing.
    for leg in legs:
        var side: String = leg.side
        var sign_x: float = leg.sign
        var lead := sign_x * arm_weight
        var swing := sign_x * cos(step+.13) if walking else 0.
        var guard := swing*(.062 + .154*arm_weight)
        var follow := .036*sign_x*residual+.56*(arm_lag-bend)-.52*sign_x*trail
        rotate_from_clip(side+"Arm", .25*arm_weight+.42*bend-.084*lead-guard+follow, .39*look, bank+.16*lead-.67*trail, base)
        rotate_from_clip(side+"ForeArm", -.626*arm_weight+.27*bend-.1*lead-guard-.04+follow*.53, .39*look-.14*lead, bank-trail, base)
        if arm_weight > .001:
            relax_hand(side+"Hand", sign_x, arm_weight)

func relax_hand(hand: String, side: float, amount: float):
    # The knuckle line supplies a hinge even when the wrist turns.
    var edge: Vector3 = rig.get_bone_rest(bones[hand+"Index1"]).origin - rig.get_bone_rest(bones[hand+"Pinky1"]).origin
    var hinge := (rig.get_bone_global_pose(bones[hand]).basis * edge).normalized()
    for digit in ["Index", "Middle", "Ring", "Pinky"]:
        for joint in range(1, 4):
            var id: int = bones[hand+digit+str(joint)]
            var curl := -.19*side*amount*(.63 if digit=="Index" else 1.)
            change(id, Basis(hinge, curl)*rig.get_bone_global_pose(id).basis)

func solve_leg(leg: Dictionary, ankle: Transform3D, phase: float, running: bool, plant: bool):
    # Retain the heel/toe pivot when shortening the step. The sole height and
    # pivot distances are the ones used by tools/animate_hori.py.
    var pitch: float = (ankle.basis * leg.rest.inverse()).get_euler().x
    var angle := pitch * (1.-.48*depth)
    var target := ankle.origin
    # Scale around the idle ankle, so entering the stance never moves a planted foot.
    var rest_z: float = .019-.023*leg.sign
    var stride := target.z-rest_z-roll_offset(pitch)
    target.z = rest_z + stride*lerpf(1., STRIDE_RATIO, depth) + roll_offset(angle)
    target.x += leg.sign * maxf(0., .147-absf(target.x))*.49*leg.width
    target.y += sole_height(angle)-sole_height(pitch)
    if running and run_scale < 1.:
        target.z = (target.z-roll_offset(angle))*run_scale+roll_offset(angle)
        var floor_y := sole_height(angle)+.002
        target.y = lerpf(floor_y,target.y,.15+.85*run_scale)
    if running and plant:
        # Cancel residual toe pitch between the baked samples while the
        # whole sole carries weight. Ease back to the toe roll at push-off.
        var flat_weight := smoothstep(.015,.065,phase)*(1.-smoothstep(.158,.206,phase))
        angle = lerpf(angle,0.,flat_weight)
        target.y = lerpf(target.y,.089,flat_weight)
    if depth > 0.:
        target.y = maxf(target.y, sole_height(angle)+.002)
    # Cache the load-bearing point in world space as the pelvis turns around it.
    # Release it gradually towards toe-off. Limit correction during sharp pivots.
    var release := .25 if running else .60
    if plant and phase < release:
        var flat := (phase >= .065 and phase <= .158) if running else (phase >= .115 and phase <= .365)
        var pivot := Vector3(0., 0., 0. if flat else roll_offset(angle))
        var world := rig.global_transform * (target - pivot)
        if not leg.has("anchor"):
            leg.anchor = world
        var error: Vector3 = leg.anchor - world
        error.y = 0.
        var alpha := 1. - smoothstep(release*.64, release, phase)
        target += rig.global_transform.basis.inverse() * error.limit_length(.085) * alpha
    else:
        leg.erase("anchor")
    var foot_rotation: Basis = ankle.basis * leg.rest.inverse()
    reach_foot(leg, target, foot_rotation * Basis(Vector3.RIGHT, angle-pitch) * leg.rest)

func reach_foot(leg: Dictionary, target: Vector3, orientation: Basis):
    var upper := rig.get_bone_global_pose(leg.thigh)
    var reach := target-upper.origin
    var axis := reach.normalized()
    var a: float = leg.a
    var b: float = leg.b
    var length := clampf(reach.length(), absf(a-b)+.0001, a+b-.0001)
    var d := (length*length+a*a-b*b)/(2.*length)
    var pole := Vector3(leg.sign*(.094+.083*depth), 0., 1.).slide(axis).normalized()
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
