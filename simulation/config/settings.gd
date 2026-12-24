extends RefCounted

static func read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_error("Map file not found: "+path)
		return {}
	var cfg = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not cfg is Dictionary or not valid(cfg):
		push_error("Invalid district settings. Check the supported values in README.md.")
		return {}
	return cfg

static func valid(cfg: Dictionary) -> bool:
	for name in ["block_m","vehicles","pedestrians","vehicle_hz","walk_hz","seed","green_seconds"]:
		if typeof(cfg.get(name)) not in [TYPE_FLOAT,TYPE_INT] or cfg[name] != int(cfg[name]):
			return false
	if cfg.block_m < 88 or cfg.block_m > 128 or cfg.green_seconds < 5:
		return false
	if cfg.vehicles < 0 or cfg.pedestrians < 0 or cfg.vehicles > 250 or cfg.pedestrians > 500:
		return false
	if cfg.vehicle_hz < 20 or cfg.vehicle_hz > 120 or cfg.walk_hz < 1 or int(cfg.vehicle_hz)%int(cfg.walk_hz):
		return false
	for name in ["roundabout","park","hospital"]:
		if not coord(cfg.get(name)):
			return false
		for v in cfg[name]:
			if v < (-1 if name == "roundabout" else -2) or v > 1:
				return false
	if cfg.park == cfg.hospital or not cfg.get("gates") is Array or cfg.gates.size() < 2:
		return false
	var seen = []
	for gate in cfg.gates:
		if not coord(gate) or gate in seen:
			return false
		if max(abs(gate[0]),abs(gate[1])) != 2 or min(abs(gate[0]),abs(gate[1])) > 1:
			return false
		seen.append(gate)
	return true

static func coord(v) -> bool:
	if not v is Array or v.size() != 2:
		return false
	for n in v:
		if typeof(n) not in [TYPE_FLOAT,TYPE_INT] or n != int(n):
			return false
	return true
