extends SceneTree
## Snímek dne a noci (den_noc.md pravidlo 11, okenní běh, ne headless):
##   godot --path game -s res://tests/daynight_shot.gd -- --scene=city --phase=night --out=C:/cesta/noc.png
## `--scene=city|plocha|arena`, `--phase=day|dusk|night|dawn`, `--wait=6` (s před snímkem), `--light=1` (zapne baterku).
## Vypíše `[shot] p1=<1. percentil jasu 0–1> mean=<průměr>`; nástroj `capture` (F12) dělá totéž ve hře.
const SCENES := {"city": "res://scenes/level/city_spread.tscn", "plocha": "res://scenes/level/sireni_plocha.tscn",
	"arena": "res://scenes/level/zombie_arena.tscn"}
const PHASES := {"day": DayClock.Phase.DAY, "dusk": DayClock.Phase.DUSK, "night": DayClock.Phase.NIGHT,
	"dawn": DayClock.Phase.DAWN}
var _scene: Node
var _t: float = 0.0
var _wait: float = 6.0
var _phase: String = "night"
var _out: String = ""
var _jumped: bool = false
var _light: bool = false
var _time: float = -1.0


func _initialize() -> void:
	var scene := "city"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--scene="):
			scene = arg.trim_prefix("--scene=")
		elif arg.begins_with("--phase="):
			_phase = arg.trim_prefix("--phase=")
		elif arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
		elif arg.begins_with("--wait="):
			_wait = arg.trim_prefix("--wait=").to_float()
		elif arg.begins_with("--t="):
			_time = arg.trim_prefix("--t=").to_float()
		elif arg == "--light=1":
			_light = true
	_scene = (load(SCENES[scene]) as PackedScene).instantiate()
	CityLevel.pin_tool_seed(_scene)
	var rec := _scene.get_node_or_null("RunRecorder")
	if rec != null:
		rec.set("output_dir", "user://runs_shot")
	root.add_child(_scene)
	current_scene = _scene
	var checklist := _scene.get_node_or_null("ChecklistPanel")
	if checklist != null:
		checklist.queue_free()  # panel „Co zkusit“ by zkreslil jas snímku


func _process(delta: float) -> bool:
	_t += delta
	if not _jumped and _t > 2.0:
		_jumped = true
		var dn := _scene.get_node("DayNight")
		dn.call("jump_to", int(PHASES[_phase]))
		if _time >= 0.0:
			dn.set("game_time", _time)
		dn.set("auto_run", false)
		dn.set("_running", false)
		if _light:
			for p in get_nodes_in_group("player"):
				p.call("give_flashlight")
				p.call("set_flashlight", true)
	if _t >= 2.0 + _wait:
		var img := root.get_viewport().get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		var lumas: PackedFloat32Array = PackedFloat32Array()
		var sum := 0.0
		for y in range(0, img.get_height(), 2):
			for x in range(0, img.get_width(), 2):
				var c := img.get_pixel(x, y)
				var l := DayClock.luma(c)
				lumas.append(l)
				sum += l
		lumas.sort()
		var p1 := lumas[int(lumas.size() * 0.01)]
		print("[shot] p1=%.3f mean=%.3f fázi %s" % [p1, sum / lumas.size(), _phase])
		if _out != "":
			DirAccess.make_dir_recursive_absolute(_out.get_base_dir())
			img.save_png(_out)
		quit(0)
	return false
