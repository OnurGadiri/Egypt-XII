extends AudioStreamPlayer3D

# The heel strike and the cloth moving past the knee happen at different times.
const STONE = [preload("res://sole0.wav"), preload("res://sole1.wav"), preload("res://sole2.wav"),
               preload("res://sole3.wav"), preload("res://sole4.wav"), preload("res://sole5.wav")]
const SOFT = [preload("res://quiet0.wav"), preload("res://quiet1.wav"),
              preload("res://quiet2.wav"), preload("res://quiet3.wav")]
const CLOTH = [preload("res://fold0.wav"), preload("res://fold1.wav"),
               preload("res://fold2.wav"), preload("res://fold3.wav")]
var cloth := AudioStreamPlayer3D.new()
var previous := [-1, -1, -1]
var contacts := 0
var last_side := -1
var cloth_phase := -1
var low := false

func _ready():
    add_child(cloth)
    for source in [self, cloth]:
        source.unit_size = 4.0
        source.max_distance = 22.0
        source.max_db = 0.
        source.panning_strength = 1.35
        source.attenuation_filter_cutoff_hz = 15500.

func variant(bank: Array, slot: int) -> AudioStream:
    var index := randi_range(0, bank.size()-2)
    if index >= previous[slot] and previous[slot] >= 0:
        index += 1
    previous[slot] = index
    return bank[index]

func rustle(at: Vector3, gain: float):
    cloth.global_position = at
    cloth.stream = variant(CLOTH, 2)
    cloth.volume_db = gain + randf_range(-1.2, .8)
    cloth.pitch_scale = randf_range(.85, 1.09)
    cloth.play()

func update_motion(rig: Skeleton3D, legs: Array, cycle: float, speed: float, depth: float, moving: bool):
    var hips := rig.global_transform * rig.get_bone_global_pose(rig.find_bone("Hips")).origin
    if (depth > .31 and not low) or (depth < .15 and low):
        low = not low
        rustle(hips, -22.)
    if not moving:
        last_side = -1
        cloth_phase = -1
        return
    var side := floori(fposmod(cycle, 1.)*2.)
    var swing := floori(fposmod(cycle+.157, 1.)*2.)
    var effort := smoothstep(.8, 5.2, speed)
    if swing != cloth_phase and cloth_phase >= 0:
        rustle(hips, -28. + effort*6. - depth*4.)
    cloth_phase = swing
    if side != last_side and last_side >= 0:
        contact(rig,legs,side,effort,depth)
    last_side = side

func contact(rig: Skeleton3D, legs: Array, side: int, effort: float, depth: float):
    global_position = rig.global_transform * rig.get_bone_global_pose(legs[side].foot).origin
    stream = variant(SOFT, 1) if depth > .36 else variant(STONE, 0)
    pitch_scale = randf_range(.92, 1.04) + effort*.055 - depth*.07
    volume_db = -11.5 + effort*4. - depth*10. + randf_range(-1.3, .9)
    play()
    contacts += 1

func jump_contact(at: Vector3, landing: bool, impact: float, depth: float):
    global_position = at
    stream = variant(SOFT, 1) if depth > .5 or not landing else variant(STONE, 0)
    volume_db = (-12. + 6.*impact if landing else -12.) - depth*5.
    pitch_scale = (1.-.14*impact if landing else 1.035) + randf_range(-.025,.025)
    play()
    rustle(at+Vector3.UP*.83, -18. if landing else -20.)
