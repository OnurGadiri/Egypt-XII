extends RefCounted

# One cycle includes both steps. The two support intervals overlap briefly.
const STRIDE := .90
const STRIKE := .142
const RELEASE := .575

var motion := 0.
var support := 0.
var pelvis := Vector3.ZERO
var hips := Vector3.ZERO
var chest := Vector3.ZERO
var phase := 0.
var amplitude := 1.

# Each row is one eighth of a full cycle. Weight moves across before
# toe-off, then the pelvis rises over the shin and settles for the catch.
# Lateral load, vertical displacement (m), forward rotation of the left hip.
const LOAD := [
    Vector3(.18,-.009,1.), Vector3(.81,-.014,.58),
    Vector3(1.,.006,-.08), Vector3(.66,.012,-.76),
    Vector3(-.18,-.009,-1.), Vector3(-.81,-.014,-.58),
    Vector3(-1.,.006,.08), Vector3(-.66,.012,.76)
]
# Upper arm pitch, forearm pitch and outward elbow reach. The elbow leads
# the hand, which finishes its swing just after the opposite heel lands.
const ARM := [
    Vector3(-.76,.015,.44), Vector3(-.72,-.065,.42),
    Vector3(-.59,.055,.40), Vector3(-.40,.32,.43),
    Vector3(-.32,.49,.49), Vector3(-.36,.56,.50),
    Vector3(-.52,.43,.48), Vector3(-.69,.19,.46)
]

static func sample(keys: Array, cycle: float) -> Vector3:
    var key := fposmod(cycle,1.)*keys.size()
    var i := int(key)%keys.size()
    return keys[i].cubic_interpolate(keys[(i+1)%keys.size()],keys[i-1],keys[(i+2)%keys.size()],key-floorf(key))

func update(dt: float, cycle: float, walking: bool, speed: float, turn_speed: float):
    if walking:
        phase = cycle*TAU
    var moving := smoothstep(.04,.57,speed) if walking else 0.
    motion = move_toward(motion,moving,dt*(6. if walking else 4.5))
    # Quick turning steps have less time for body and arm travel.
    amplitude = lerpf(amplitude,1.-.66*smoothstep(1.2,5.,turn_speed),1.-exp(-dt*12.))
    var load := sample(LOAD,phase/TAU)
    var shoulders := sample(LOAD,phase/TAU-.054)
    support = load.x*amplitude
    pelvis = Vector3(.054*support,.747+load.y*amplitude,-.068+.012*sin(2.*phase-.22)*amplitude)
    hips = Vector3(.22,-.164*load.z*amplitude,-.071*support)
    chest = Vector3(1.17-1.24*shoulders.y*amplitude,.115*shoulders.z*amplitude,.089*shoulders.x*amplitude)

func arm(side: float) -> Vector3:
    # The satchel occupies the right hip. Let that elbow trail a little
    # farther out, keeping the free hand closer to the leading thigh.
    var angles := sample(ARM,phase/TAU+(.474 if side<0. else 0.))
    return Vector3(-.53,.24,.45).lerp(angles,amplitude)+Vector3(.043,.064,-.037)*side

# Forward distance of the unrolled sole, ground clearance and pitch.
static func foot(t: float) -> Vector3:
    var step := STRIKE-STRIDE*t
    var heel := -.026*(1.-smoothstep(0.,.064,t))
    var toe := .46*smoothstep(.39,.605,t)
    if t<=RELEASE:
        return Vector3(step,0.,heel+toe)
    var swing := (t-RELEASE)/(1.-RELEASE)
    # Hold the toe back through push-off. Pass low and match the ground
    # velocity before taking weight, without lifting the knee a second time.
    step += STRIDE*smoothstep(.085,.955,swing)
    var lift := .042*smoothstep(0.,.32,swing)*(1.-smoothstep(.32,.96,swing))
    var pitch := lerpf(toe+.057*smoothstep(.575,.64,t),-.026,smoothstep(.655,.95,t))
    return Vector3(step,lift,pitch)
