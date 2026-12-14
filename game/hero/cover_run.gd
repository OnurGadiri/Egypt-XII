extends RefCounted

# The court uses box colliders for the playable faces of columns, desks and walls.
# Candidate positions are in world space. Never relocate the player to a marker.
const RANGE := 9.
const MAX_SPEED := 4.65
const REFRESH := .16
var active := false
var requested := false
var target := {}
var route := PackedVector3Array()
var next := 0
var speed := 0.
var blocked := 0.
var refresh := 0.
var elapsed := 0.
var camera_side := 0.
var low_start := false
var last_peek := 0.

func reset():
    active = false
    requested = false
    target = {}
    route.clear()
    next = 0
    speed = 0.
    blocked = 0.
    refresh = 0.
    elapsed = 0.
    camera_side = 0.
    last_peek = 0.

func cancel():
    reset()
    blocked = .88

func clear_leg(body: CharacterBody3D, start: Vector3, end: Vector3) -> bool:
    var transform := body.global_transform
    transform.origin = start
    if body.test_move(transform,end-start): return false
    # The court has a flat floor. Do not start a crossing over an unsupported gap.
    var samples := ceili(start.distance_to(end)/.48)
    for j in range(1,samples+1):
        var point := start.lerp(end,float(j)/samples)
        var ray := PhysicsRayQueryParameters3D.create(point+Vector3.UP*.17,point-Vector3.UP*.18)
        ray.exclude = [body.get_rid()]
        var floor_hit := body.get_world_3d().direct_space_state.intersect_ray(ray)
        if floor_hit.is_empty() or floor_hit.normal.y < .94: return false
    return true

func path_to(body: CharacterBody3D, cover, end: Vector3) -> PackedVector3Array:
    var start := body.global_position
    if clear_leg(body,start,end): return PackedVector3Array([end])
    # When looking past the current column, go out past its near corner,
    # run along its flank, then turn inward after clearing the far corner.
    var shape := cover.surface.get_child(0) as CollisionShape3D
    if not shape or not shape.shape is BoxShape3D: return PackedVector3Array()
    var half: Vector3 = shape.shape.size*.5
    var axes := shape.global_basis
    var width := half.dot((axes.inverse()*cover.tangent).abs())
    var depth := half.dot((axes.inverse()*cover.normal).abs())
    var center := shape.global_position
    center.y = start.y
    var preferred := signf(cover.peek)
    if preferred == 0.:
        preferred = signf((end-center).dot(cover.tangent))
        if preferred == 0.: preferred = cover.resting_side
    for side in [preferred,-preferred,preferred*2.,-preferred*2.]:
        # A wider second pass allows for an urn beside the corner.
        var margin := .52 if absf(side)<1.5 else 1.09
        var outside: Vector3 = center + cover.tangent*signf(side)*(width+margin)
        var first: Vector3 = outside + cover.normal*(depth+.43)
        var second: Vector3 = outside - cover.normal*(depth+.43)
        if start.distance_to(first)>3. or not clear_leg(body,start,first): continue
        if clear_leg(body,first,end): return PackedVector3Array([first,end])
        if clear_leg(body,first,second) and clear_leg(body,second,end):
            return PackedVector3Array([first,second,end])
    return PackedVector3Array()

func round_corners(body: CharacterBody3D, path: PackedVector3Array) -> PackedVector3Array:
    if path.size()==1: return path
    var last := body.global_position
    var result := PackedVector3Array()
    for i in path.size()-1:
        var corner := path[i]
        var cut := minf(.64,.46*minf(last.distance_to(corner),corner.distance_to(path[i+1])))
        var a := corner.move_toward(last,cut)
        var b := corner.move_toward(path[i+1],cut)
        result.append(a)
        for sample in range(1,6):
            var t := sample/5.
            var point := a.lerp(corner,t).lerp(corner.lerp(b,t),t)
            if not clear_leg(body,result[-1],point): return path
            result.append(point)
        last = corner
    result.append(path[-1])
    return result

func find_target(body: CharacterBody3D, cover, heading: float) -> Dictionary:
    var view := Vector3.FORWARD.rotated(Vector3.UP,heading)
    var origin := body.global_position
    var options := []
    for obj in body.get_tree().get_nodes_in_group("cover"):
        if obj == cover.surface or not obj is StaticBody3D or obj.get_child_count()==0: continue
        var shape := obj.get_child(0) as CollisionShape3D
        if not shape or not shape.shape is BoxShape3D or shape.disabled: continue
        var half: Vector3 = shape.shape.size*.5
        var center := shape.global_position
        if absf(center.y-origin.y-.53)>half.y: continue
        center.y = origin.y
        var axes := shape.global_basis
        for n in [axes.x,-axes.x,axes.z,-axes.z]:
            var side := Vector3.UP.cross(n)
            var depth := half.dot((axes.inverse()*n).abs())
            var width := half.dot((axes.inverse()*side).abs())
            if width<.34 or (origin-center).dot(n)<depth+.32: continue
            var along := clampf((origin-center).dot(side),-width+.33,width-.33)
            var goal: Vector3 = center+n*(depth+cover.OFFSET)+side*along
            var delta := goal-origin
            var dist := delta.length()
            if dist<1.5 or dist>RANGE: continue
            var alignment := view.dot(delta/dist)
            if alignment<-.08: continue
            var score: float = dist+5.5*(1.-alignment)+.75*(1.-cover.normal.dot(n))
            options.append({"goal":goal,"surface":obj,"normal":n,"score":score})
    options.sort_custom(func(a,b): return a.score<b.score)
    for option in options:
        var path := path_to(body,cover,option.goal)
        if path.is_empty(): continue
        option.path = round_corners(body,path)
        return option
    return {}

func update(body: CharacterBody3D, cover, heading: float, dt: float):
    blocked = maxf(0.,blocked-dt)
    if active: return
    if not cover.active or cover.blend<.97:
        requested = false
        target = {}
        refresh = 0.
        return
    refresh -= dt
    if requested or refresh<=0. or signf(cover.peek)!=last_peek:
        # Do not silently switch targets if the marked path just closed.
        var marked = target.get("surface")
        target = find_target(body,cover,heading)
        refresh = REFRESH
        last_peek = signf(cover.peek)
        if requested and (target.is_empty() or (marked!=null and marked!=target.surface)):
            requested = false
            blocked = .88
    if requested:
        requested = false
        active = true
        low_start = cover.low
        route = target.path
        next = 0
        elapsed = 0.
        blocked = 0.
        speed = 0.
        camera_side = clampf((route[0]-body.global_position).dot(cover.tangent),-1.,1.)
        cover.leave()

func move(body: CharacterBody3D, cover, dt: float) -> float:
    elapsed += dt
    if not is_instance_valid(target.surface) or elapsed>5. or not body.is_on_floor():
        cancel()
        return 0.
    var remaining := body.global_position.distance_to(route[-1])
    var desired := minf(MAX_SPEED,sqrt(2.*14.*remaining))
    var origin := body.global_position
    var direction := origin.direction_to(route[next])
    var anticipate := origin.direction_to(along_path(origin,.56))
    var bend := clampf(1.-direction.dot(anticipate),0.,1.)
    speed = move_toward(speed,desired*(1.-.46*bend),dt*15.)
    var yaw := atan2(anticipate.x,anticipate.z)
    var turn := angle_difference(body.rotation.y,yaw)
    body.rotation.y += clampf(turn*(1.-exp(-dt*17.)),-dt*12.,dt*12.)
    var to := along_path(origin,speed*dt,true)
    var motion := to-origin
    motion.y = 0.
    body.velocity = motion/dt + Vector3.DOWN*.3
    body.move_and_slide()
    var travel := body.get_position_delta()
    travel.y = 0.
    if body.is_on_wall() or not body.is_on_floor():
        cancel()
    elif next==route.size()-1 and body.global_position.distance_to(route[-1])<.032:
        # Confirm the actual face at arrival before entering its pose.
        var hit: Dictionary = cover.cast(body,body.global_position+Vector3.UP*.53,-target.normal*.68)
        if hit.is_empty() or hit.collider!=target.surface or hit.normal.dot(target.normal)<.98:
            cancel()
        else:
            cover.enter(body,hit)
            cover.impact = maxf(.52,cover.impact)
            reset()
    return travel.length()/dt

func along_path(from: Vector3, distance: float, advance := false) -> Vector3:
    # Consume the full frame's distance even when passing a curve sample.
    var cursor := next
    while cursor<route.size()-1:
        var leg := from.distance_to(route[cursor])
        if distance<leg: break
        distance -= leg
        from = route[cursor]
        cursor += 1
    if advance: next = cursor
    return from.move_toward(route[cursor],distance)
