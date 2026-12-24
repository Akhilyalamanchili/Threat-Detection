extends AnimatableBody3D

# Length, width, cruising speed, acceleration
const TYPES = {
	"car": [4.4,1.85,13.5,2.8], "bus": [10.5,2.55,10.0,1.6],
	"truck": [7.2,2.5,10.5,1.8], "auto": [2.65,1.45,9.5,2.2],
	"bike": [2.1,0.75,14.0,3.4]
}
var uid: int
var kind: String
var length: float
var width: float
var cruise: float
var accel: float
var speed := 0.0
var waiting := 0.0
var elapsed := 0.0
var route: Array
var index := 1
var lane: int
var next_lane: int
var direction: Vector3
var remaining: float
var turn: Curve3D
var travel := 0.0
var lateral: float
var changed := false
var blocked := false
var elevated := false
var service := false

func _init(id: int, type: String, profile: float):
	uid = id
	kind = type
	var spec = TYPES[type]
	length = spec[0]
	width = spec[1]
	cruise = spec[2]*profile
	accel = spec[3]*profile
	sync_to_physics = false
	add_to_group("sensor_candidates")
	collision_layer = 2
	var collider = CollisionShape3D.new()
	collider.shape = BoxShape3D.new()
	var height = 3.2 if type in ["bus","truck"] else 1.65
	collider.shape.size = Vector3(length,height,width)
	collider.position.y = height/2.0
	add_child(collider)

func drive(dt: float, free: float, limit: float) -> float:
	var target = minf(limit, sqrt(2*4.0*maxf(0,free)))
	speed = move_toward(speed,target,dt*(accel if speed < target else 5.0))
	var distance = minf(speed*dt,maxf(0,free))
	speed = distance/dt
	elapsed += dt
	if speed < 0.2:
		waiting += dt
	return distance

func face(d: Vector3):
	rotation.y = atan2(-d.z,d.x)
