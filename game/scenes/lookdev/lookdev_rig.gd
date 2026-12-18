class_name LookdevRig
extends Node
## Look-dev prostředí podle kotvy `docs/references/00_style_anchor.png`:
## teplé nízké slunce, měkké stíny, SSAO, bloom, barevná korekce a miniaturní
## tilt-shift (DOF navázaný na vzdálenost kamery od hráče).
## Všechny hodnoty `tune_*` jdou ladit v panelu F1, preset je `presets/lookdev.json`.
##
## Snímek pro review board (okenní běh, headless nevykresluje):
##   godot --path game res://scenes/lookdev/lookdev.tscn -- --lookdev-shot=C:/cesta/shot.png
## Další argumenty: `--lookdev-preset=<soubor v presets/>`, `--lookdev-frames=<n>` (čekání před snímkem),
## `--lookdev-cam=near` (bližší kamera na postavy), `--lookdev-set=tune_x=<číslo>` (víckrát),
## `--lookdev-fps=<s>` (po s sekundách vypíše `[lookdev] fps=…`, vsync vypnutý).

@export var sun_path: NodePath
@export var environment_node_path: NodePath
@export var camera_path: NodePath
@export var rig_path: NodePath

@export_group("Slunce")
@export_range(5.0, 60.0, 0.5) var tune_sun_elevation: float = 17.0
@export_range(0.0, 360.0, 1.0) var tune_sun_azimuth: float = 150.0
@export_range(0.0, 4.0, 0.05) var tune_sun_energy: float = 1.6
## 0 = neutrální bílá, 1 = syté oranžové západní slunce.
@export_range(0.0, 1.0, 0.01) var tune_sun_warmth: float = 0.75
@export_range(0.0, 3.0, 0.05) var tune_shadow_blur: float = 1.6
@export_range(0.0, 1.0, 0.01) var tune_shadow_opacity: float = 0.9

@export_group("Prostředí")
@export_range(0.0, 2.0, 0.05) var tune_ambient_energy: float = 0.7
@export_range(0.0, 1.0, 0.01) var tune_ambient_warmth: float = 0.25
@export_range(0.0, 8.0, 0.1) var tune_ssao_intensity: float = 2.5
@export_range(0.0, 1.0, 0.01) var tune_glow_intensity: float = 0.2
@export_range(0.0, 2.0, 0.05) var tune_glow_threshold: float = 1.3
@export_range(0.0, 0.03, 0.0005) var tune_fog_density: float = 0.004
@export_range(0.5, 2.0, 0.01) var tune_saturation: float = 1.05
@export_range(0.5, 2.0, 0.01) var tune_contrast: float = 1.1
@export_range(0.5, 2.0, 0.01) var tune_exposure: float = 0.85

@export_group("Tilt-shift (DOF)")
@export_range(0.0, 3.0, 0.05) var tune_dof_amount: float = 0.45
## Poloměr ostré zóny kolem hráče (m), měřeno podél pohledu kamery.
@export_range(1.0, 30.0, 0.5) var tune_focus_range: float = 12.0
@export_range(1.0, 40.0, 0.5) var tune_dof_transition: float = 16.0

const Tuning := preload("res://scripts/debug/tuning.gd")
const SHOT_DEFAULT_FRAMES := 60
## Bližší kamera na postavy (`--lookdev-cam=near`): [vzdálenost, sklon].
const NEAR_CAMERA := Vector2(9.0, 32.0)

const WARM_SUN := Color(1.0, 0.62, 0.30)
const NEUTRAL_SUN := Color(1.0, 0.97, 0.92)
const COOL_AMBIENT := Color(0.55, 0.65, 0.80)
const WARM_AMBIENT := Color(0.85, 0.70, 0.60)

var _sun: DirectionalLight3D
var _env: Environment
var _attrs: CameraAttributesPractical
var _camera: Camera3D
var _rig: CameraRig
var _shot: Dictionary = {}
var _shot_frame: int = 0
var _shot_time: float = 0.0


## Barva slunce podle „teploty“ 0–1.
static func sun_color(warmth: float) -> Color:
	return NEUTRAL_SUN.lerp(WARM_SUN, clampf(warmth, 0.0, 1.0))


## Barva ambientu podle „teploty“ 0–1 (stíny zůstávají chladnější než světlo).
static func ambient_color(warmth: float) -> Color:
	return COOL_AMBIENT.lerp(WARM_AMBIENT, clampf(warmth, 0.0, 1.0))


## Směr, kterým slunce svítí: výška nad obzorem a azimut (0° = k -Z, po směru hodin).
static func sun_direction(elevation_deg: float, azimuth_deg: float) -> Vector3:
	var el := deg_to_rad(elevation_deg)
	var az := deg_to_rad(azimuth_deg)
	# Vektor ke slunci; světlo svítí opačně.
	var to_sun := Vector3(sin(az) * cos(el), sin(el), -cos(az) * cos(el))
	return -to_sun


## Argumenty příkazové řádky za `--` pro snímek a měření (viz hlavička souboru).
static func parse_shot_args(args: PackedStringArray) -> Dictionary:
	var result := {"shot": "", "preset": "", "frames": SHOT_DEFAULT_FRAMES, "cam": "", "set": {}, "fps": 0.0}
	for arg in args:
		if arg.begins_with("--lookdev-shot="):
			result["shot"] = arg.trim_prefix("--lookdev-shot=")
		elif arg.begins_with("--lookdev-preset="):
			result["preset"] = arg.trim_prefix("--lookdev-preset=")
		elif arg.begins_with("--lookdev-frames="):
			result["frames"] = maxi(1, arg.trim_prefix("--lookdev-frames=").to_int())
		elif arg.begins_with("--lookdev-cam="):
			result["cam"] = arg.trim_prefix("--lookdev-cam=")
		elif arg.begins_with("--lookdev-fps="):
			result["fps"] = arg.trim_prefix("--lookdev-fps=").to_float()
		elif arg.begins_with("--lookdev-set="):
			var pair := arg.trim_prefix("--lookdev-set=").split("=")
			if pair.size() == 2 and pair[1].is_valid_float():
				(result["set"] as Dictionary)[pair[0]] = pair[1].to_float()
	return result


## Hranice DOF kolem ostré vzdálenosti: [near_distance, far_distance].
static func dof_bounds(focus_distance: float, focus_range: float) -> Vector2:
	return Vector2(maxf(0.0, focus_distance - focus_range), focus_distance + focus_range)


func _ready() -> void:
	add_to_group("tunable")
	_sun = get_node_or_null(sun_path) as DirectionalLight3D
	var we := get_node_or_null(environment_node_path) as WorldEnvironment
	_camera = get_node_or_null(camera_path) as Camera3D
	_rig = get_node_or_null(rig_path) as CameraRig
	if we:
		_env = we.environment
	if _camera:
		_attrs = CameraAttributesPractical.new()
		_attrs.dof_blur_far_enabled = true
		_attrs.dof_blur_near_enabled = true
		_camera.attributes = _attrs
	_shot = parse_shot_args(OS.get_cmdline_user_args())
	if float(_shot["fps"]) > 0.0:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	_apply()


func _process(delta: float) -> void:
	_step_shot(delta)
	_apply()


## Snímek / měření z příkazové řádky. Preset a přepisy až po pár snímcích,
## protože panel F1 svůj preset použije odloženě a jinak by je přepsal.
func _step_shot(delta: float) -> void:
	if str(_shot.get("shot", "")) == "" and float(_shot.get("fps", 0.0)) <= 0.0:
		return
	_shot_frame += 1
	_shot_time += delta
	if _shot_frame == 3:
		_apply_shot_overrides()
		_hide_hud()
	var fps_wait := float(_shot["fps"])
	if fps_wait > 0.0 and _shot_time < fps_wait:
		return
	if _shot_frame < int(_shot["frames"]):
		return
	if fps_wait > 0.0:
		var fps := Engine.get_frames_per_second()
		print("[lookdev] fps=%.1f po %.1f s (%.2f ms/snímek)" % [fps, _shot_time, 1000.0 / maxf(fps, 0.001)])
	var path := str(_shot["shot"])
	if path != "":
		var img := get_viewport().get_texture().get_image()
		DirAccess.make_dir_recursive_absolute(path.get_base_dir())
		var err := img.save_png(path)
		print("[lookdev] snímek %s (%dx%d) %s" % [path, img.get_width(), img.get_height(), error_string(err)])
	_shot = {}
	get_tree().quit()


## Snímek pro srovnání s referencí je bez HUD a ladicích panelů (vlastní vrstvy look-dev zůstávají).
func _hide_hud() -> void:
	for layer: Node in get_tree().root.find_children("*", "CanvasLayer", true, false):
		if not is_ancestor_of(layer):
			(layer as CanvasLayer).visible = false


func _apply_shot_overrides() -> void:
	var values := {}
	var preset := str(_shot["preset"])
	if preset != "":
		var text := FileAccess.get_file_as_string("res://presets/" + preset)
		values = Tuning.parse_preset(text)
		if values.is_empty():
			push_warning("Preset %s je prázdný nebo chybí." % preset)
	var overrides: Dictionary = _shot["set"]
	for key: String in overrides:
		values["%s.%s" % [name, key]] = overrides[key]
	for node: Node in get_tree().get_nodes_in_group("tunable"):
		for key: String in values:
			var parts := key.split(".")
			if parts.size() == 2 and parts[0] == node.name and parts[1] in node:
				node.set(parts[1], values[key])
	if str(_shot["cam"]) == "near" and _rig:
		_rig.tune_camera_distance = NEAR_CAMERA.x
		_rig.tune_pitch_degrees = NEAR_CAMERA.y


func _apply() -> void:
	if _sun:
		_sun.rotation = Basis.looking_at(sun_direction(tune_sun_elevation, tune_sun_azimuth)).get_euler()
		_sun.light_color = sun_color(tune_sun_warmth)
		_sun.light_energy = tune_sun_energy
		_sun.shadow_enabled = true
		_sun.shadow_blur = tune_shadow_blur
		_sun.shadow_opacity = tune_shadow_opacity
	if _env:
		_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		_env.ambient_light_color = ambient_color(tune_ambient_warmth)
		_env.ambient_light_energy = tune_ambient_energy
		_env.ssao_enabled = true
		_env.ssao_intensity = tune_ssao_intensity
		_env.glow_enabled = true
		_env.glow_intensity = tune_glow_intensity
		_env.glow_hdr_threshold = tune_glow_threshold
		_env.fog_density = tune_fog_density
		_env.tonemap_exposure = tune_exposure
		_env.adjustment_enabled = true
		_env.adjustment_saturation = tune_saturation
		_env.adjustment_contrast = tune_contrast
	if _attrs:
		var focus := _rig.tune_camera_distance if _rig else 18.0
		var bounds := dof_bounds(focus, tune_focus_range)
		_attrs.dof_blur_amount = tune_dof_amount
		_attrs.dof_blur_near_distance = bounds.x
		_attrs.dof_blur_near_transition = minf(tune_dof_transition, maxf(0.1, bounds.x))
		_attrs.dof_blur_far_distance = bounds.y
		_attrs.dof_blur_far_transition = tune_dof_transition
