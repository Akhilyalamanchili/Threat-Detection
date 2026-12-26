extends CanvasLayer

var status: Label
var counters: Label
var place: Label
var help: Label

func panel(pos: Vector2, span: Vector2) -> Panel:
	var node = Panel.new()
	var style = StyleBoxFlat.new()
	style.bg_color = Color("101e2aee")
	style.set_corner_radius_all(12)
	style.border_color = Color("ffffff28")
	style.set_border_width_all(1)
	node.add_theme_stylebox_override("panel",style)
	node.position = pos
	node.size = span
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(node)
	return node

func label(parent, pos: Vector2, text: String, size: int, color = "f5f6ed") -> Label:
	var l = Label.new()
	l.position = pos
	l.text = text
	l.add_theme_font_size_override("font_size",size)
	l.add_theme_color_override("font_color",Color(color))
	parent.add_child(l)
	return l

func _ready():
	var left = panel(Vector2(28,26),Vector2(303,88))
	label(left,Vector2(20,13),"N A G A R     /     DISTRICT  01",15,"75ead3")
	place = label(left,Vector2(19,37),"Central junction",21)
	var right = panel(Vector2(922,26),Vector2(490,88))
	status = label(right,Vector2(20,12),"",16,"75ead3")
	counters = label(right,Vector2(20,40),"",18)
	var bar = panel(Vector2(123,824),Vector2(1194,50))
	if OS.has_feature("web"):
		right.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT,Control.PRESET_MODE_KEEP_SIZE,28)
		bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM,Control.PRESET_MODE_KEEP_SIZE,26)
	help = label(bar,Vector2(18,13),"1–4   City      5–7   Follow      F   Next vehicle      Drag   Orbit      Scroll   Zoom      Space   Pause      ±   Speed      P   Panel      H   Hide",16)

func update(sim, paused: bool, speed: float, view: String):
	place.text = view
	var data = sim.fleet.metrics()
	status.text = "%s     %02d:%02d     %s×       %d FPS" % ["PAUSED" if paused else "LIVE",int(sim.seconds/60),int(sim.seconds)%60,str(speed),Engine.get_frames_per_second()]
	counters.text = "%d vehicles     %d people     %d stopped     %d trips" % [data.vehicles,sim.walkers.people.size(),data.stopped,data.completed]
