extends Node

var host
var board: Panel
var tiles = []
var markers = []
var large: TextureRect
var info: Label
var legend: Label
var selected := 0
var enlarged := false
var toggle: Button
var detail: Button
var mode: Button
var freeze: Button
var guides: Button
var effects: Button
var save_one: Button
var save_burst: Button
var open_folder: Button
var exporter = preload("res://sensors/export.gd").new()
var expanded: TextureRect

func action(parent, title: String, p: Vector2, w: float, callback: Callable) -> Button:
	var b = Button.new()
	b.text = title
	b.position = p
	b.size = Vector2(w,36)
	b.focus_mode = Control.FOCUS_NONE
	host.panel.style(b)
	b.pressed.connect(callback)
	parent.add_child(b)
	return b

func image_box(parent, p: Vector2, size: Vector2) -> TextureRect:
	var box = TextureRect.new()
	box.position = p
	box.size = size
	box.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	box.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(box)
	return box

func setup(main):
	host = main
	add_child(exporter)
	toggle = action(host.hud,"C    CCTV   /   %02d" % host.network.cameras.size(),Vector2(354,50),166,toggle_board)
	board = host.hud.panel(Vector2(348,128),Vector2(1064,676))
	board.mouse_filter = Control.MOUSE_FILTER_STOP
	board.visible = false
	for i in host.network.cameras.size():
		var cam = host.network.cameras[i]
		var pin = action(host.hud,cam.sensor_id,Vector2.ZERO,56,open_camera.bind(i))
		pin.tooltip_text = cam.spec.name+"  /  "+cam.spec.type
		pin.visible = false
		markers.append(pin)
		var x = 14+(i%3)*347
		var y = 11+floori(i/3.0)*218
		var tile = host.hud.panel(Vector2(x,y),Vector2(340,210))
		tile.reparent(board,false)
		tile.mouse_filter = Control.MOUSE_FILTER_STOP
		tile.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		tile.gui_input.connect(tile_click.bind(i))
		var img = image_box(tile,Vector2(10,1),Vector2(320,180))
		var title = host.hud.label(tile,Vector2(8,180),"",14)
		var status = host.hud.label(tile,Vector2(222,180),"",13,"75ead3")
		status.size.x = 109
		status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		tiles.append({"tile":tile,"img":img,"title":title,"status":status,"seq":-1})
	legend = host.hud.label(board,Vector2(724,459),"CAMERA NETWORK\n\nClick a feed to enlarge\nTab   Next camera     C   Close\nI J K L   Pan / tilt    [ ]   Zoom",15,"75ead3")
	large = image_box(board,Vector2(20,10),Vector2(1024,576))
	large.visible = false
	info = host.hud.label(board,Vector2(20,588),"",15,"75ead3")
	detail = action(board,"All feeds",Vector2(16,626),102,toggle_detail)
	freeze = action(board,"Freeze",Vector2(125,626),94,toggle_freeze)
	guides = action(board,"Coverage",Vector2(226,626),104,coverage)
	mode = action(board,"Abstract mode",Vector2(724,600),149,toggle_mode)
	effects = action(board,"Sensor FX",Vector2(882,600),143,toggle_effects)
	save_one = action(board,"Save PNG",Vector2(337,626),106,export_frame.bind(false))
	save_burst = action(board,"Save burst",Vector2(450,626),122,export_frame.bind(true))
	open_folder = action(board,"Folder",Vector2(579,626),85,browse)
	var backdrop = ColorRect.new()
	backdrop.size = Vector2(1440,900)
	backdrop.color = Color.BLACK
	host.hud.add_child(backdrop)
	expanded = image_box(host.hud,Vector2.ZERO,backdrop.size)
	expanded.visibility_changed.connect(func(): backdrop.visible = expanded.visible)
	expanded.mouse_filter = Control.MOUSE_FILTER_STOP
	expanded.gui_input.connect(close_expanded)
	expanded.visible = false
	display(false)

func close_expanded(event: InputEvent):
	if event is InputEventMouseButton and event.pressed:
		expanded.visible = false

func browse():
	var path = ProjectSettings.globalize_path(exporter.ROOT)
	DirAccess.make_dir_recursive_absolute(path)
	OS.shell_open(path)

func export_frame(burst: bool):
	exporter.save(host.network.cameras[selected],burst)

func toggle_effects():
	host.network.toggle_effects()
	reset_textures()

func reset_textures():
	for item in tiles:
		item.img.texture = null
		item.seq = -1
	large.texture = null
	expanded.texture = null

func reset():
	if not board:
		return
	reset_textures()
	display(false)

func toggle_board():
	expanded.visible = false
	board.visible = not board.visible
	toggle.text = "C    Close CCTV" if board.visible else "C    CCTV   /   %02d" % host.network.cameras.size()
	if board.visible:
		refresh()

func tile_click(event: InputEvent, i: int):
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		selected = i
		display(true)

func open_camera(i: int):
	selected = i
	if not board.visible:
		toggle_board()
	display(true)

func toggle_detail():
	display(not enlarged)

func display(single: bool):
	enlarged = single
	for item in tiles:
		item.tile.visible = not single
	if not single:
		expanded.visible = false
	for element in [info,large,detail,freeze,guides,save_one,save_burst,open_folder]:
		element.visible = single
	legend.visible = not single
	mode.position.y = 626 if single else 600
	effects.position.y = mode.position.y
	refresh()

func toggle_freeze():
	var cam = host.network.cameras[selected]
	cam.manual_freeze = not cam.manual_freeze
	refresh()

func toggle_mode():
	host.network.set_abstract(not host.network.abstract_mode)
	reset_textures()
	refresh()

func coverage():
	var cam = host.network.cameras[selected]
	for other in host.network.cameras:
		other.debug_mesh.visible = other == cam
	host.center = cam.position-cam.lens.global_basis.z*19
	host.center.y = 0
	host.pitch = 1.33
	host.radius = 117
	host.yaw = 0.0
	host.view = -2
	host.orient()
	toggle_board()

func key(code: int):
	if code == KEY_C:
		toggle_board()
	elif code == KEY_V:
		for cam in host.network.cameras:
			cam.debug_mesh.visible = false
	elif board.visible:
		match code:
			KEY_Z:
				if enlarged:
					expanded.visible = not expanded.visible
			KEY_TAB:
				selected = (selected+1)%tiles.size()
				display(true)
			KEY_ESCAPE:
				if expanded.visible:
					expanded.visible = false
				elif enlarged:
					display(false)
				else:
					toggle_board()

func update(dt: float):
	for i in markers.size():
		var pos = host.network.cameras[i].global_position
		var pin = markers[i]
		pin.visible = host.view == 1 and not board.visible and host.camera.is_position_in_frustum(pos)
		if pin.visible:
			pin.position = host.camera.unproject_position(pos)-pin.size/2
	if not board.visible:
		return
	if enlarged:
		var x = int(Input.is_key_pressed(KEY_J))-int(Input.is_key_pressed(KEY_L))
		var y = int(Input.is_key_pressed(KEY_I))-int(Input.is_key_pressed(KEY_K))
		var z = int(Input.is_key_pressed(KEY_BRACKETRIGHT))-int(Input.is_key_pressed(KEY_BRACKETLEFT))
		if x or y or z:
			host.network.cameras[selected].adjust(x*dt*35,y*dt*35,pow(2,z*dt))
	refresh()

func abstract_image(packet: Dictionary) -> Image:
	var result = Image.create(packet.resolution.x,packet.resolution.y,false,Image.FORMAT_RGB8)
	result.fill(Color("102131"))
	for d in packet.detections:
		var color = Color("ffbc63") if d["class"] == "vehicle" else Color("7bead5")
		result.fill_rect(Rect2i(Vector2i(d.pixel)-Vector2i(4,4),Vector2i(8,8)),color)
	return result

func refresh():
	var net = host.network
	effects.text = "Clean RGB" if net.cameras[0].effects else "Sensor FX"
	effects.disabled = net.abstract_mode
	mode.text = "Pixel mode" if net.abstract_mode else "Abstract mode"
	for i in tiles.size():
		var item = tiles[i]
		if enlarged and selected != i:
			continue
		var cam = net.cameras[i]
		var packet = cam.output
		if packet and item.seq != packet.sequence:
			var img = abstract_image(packet) if packet.has("detections") else packet.image
			if item.img.texture and item.img.texture.get_format() == img.get_format():
				item.img.texture.update(img)
			else:
				item.img.texture = ImageTexture.create_from_image(img)
			item.seq = packet.sequence
		var live = cam.status == "Live"
		item.img.modulate = Color.WHITE if live else Color("82878c")
		item.title.text = cam.sensor_id+"   "+cam.spec.name
		item.status.text = ("RGB" if cam.spec.type == "Thermal proxy" and not cam.effects else cam.spec.type) if live else cam.status
		item.status.add_theme_color_override("font_color",Color("75ead3" if live else "ffbe76"))
		if enlarged and selected == i:
			large.texture = item.img.texture
			expanded.texture = large.texture
			expanded.modulate = item.img.modulate
			save_one.disabled = not live or not packet.has("image") or exporter.worker.is_started()
			save_burst.disabled = save_one.disabled or cam.delivered.is_empty()
			save_burst.text = exporter.message if exporter.worker.is_started() else "Burst (%d)" % cam.delivered.size()
			large.modulate = item.img.modulate
			freeze.text = "Resume" if cam.manual_freeze else "Freeze"
			var profile = "Abstract" if net.abstract_mode else packet.get("profile","…")
			var extra = "IJKL  [ ]" if cam.spec.type == "PTZ" else ""
			info.text = "%s    %s    %s    %d×%d   %d°    %d Hz    Z  Expand    %s    %s" % [
				item.title.text,profile,cam.status,cam.viewport.size.x,cam.viewport.size.y,
				cam.lens.fov,cam.spec.fps,extra,exporter.message]
