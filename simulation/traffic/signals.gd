extends RefCounted

enum { RED, AMBER, GREEN }
const WALK = 16.0
const CLEAR = 6.0
const AMBER_TIME = 3.0
var green: float
var cycle: float
var clocks := {}
var failed := {}
var circle: Vector2i

func _init(roads, duration: float):
	green = duration
	cycle = (green + AMBER_TIME + CLEAR)*2 + WALK
	circle = roads.circle
	for k in roads.nodes:
		clocks[k] = 0.0
	advance(0)

func advance(seconds: float):
	for k in clocks:
		clocks[k] = fposmod(seconds + (k.x+2*k.y)*9, cycle)

func light(k: Vector2i, east_west: bool) -> int:
	if k == circle:
		return GREEN
	if failed.get(k,false):
		return RED
	var t = clocks[k] - (0.0 if east_west else green+AMBER_TIME+CLEAR)
	if t < 0 or t >= green+AMBER_TIME:
		return RED
	return GREEN if t < green else AMBER

func can_cross(k: Vector2i) -> bool:
	return k != circle and not failed.get(k,false) and clocks[k] >= cycle-WALK and clocks[k] < cycle-13
