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
@export_range(5.0, 60.0, 0.5) var tune_sun_elevation: float = 22.0
@export_range(0.0, 360.0, 1.0) var tune_sun_azimuth: float = 210.0
@export_range(0.0, 4.0, 0.05) var tune_sun_energy: float = 1.9
## 0 = neutrální bílá, 1 = syté oranžové západní slunce.
@export_range(0.0, 1.0, 0.01) var tune_sun_warmth: float = 0.8
## Úhlová velikost slunce (°): měkký stín PCSS, u paty ostrý, dál rozmazaný (Forward+).
@export_range(0.0, 5.0, 0.1) var tune_sun_angular_size: float = 1.5
@export_range(0.0, 3.0, 0.05) var tune_shadow_blur: float = 1.0
@export_range(0.0, 1.0, 0.01) var tune_shadow_opacity: float = 0.85

@export_group("Prostředí")
@export_range(0.0, 2.0, 0.05) var tune_ambient_energy: float = 0.7
@export_range(0.0, 1.0, 0.01) var tune_ambient_warmth: float = 0.3
@export_range(0.0, 8.0, 0.1) var tune_ssao_intensity: float = 2.5
@export_range(0.2, 4.0, 0.1) var tune_ssao_radius: float = 1.5
## Kolik AO je vidět i na přímém slunci (0 = jen ve stínu).
@export_range(0.0, 1.0, 0.01) var tune_ssao_light_affect: float = 0.25
## Odražené světlo v obrazovce (SSIL), 0 = vypnuto.
@export_range(0.0, 2.0, 0.05) var tune_ssil_intensity: float = 0.6
@export_range(0.0, 1.0, 0.01) var tune_glow_intensity: float = 0.3
@export_range(0.0, 2.0, 0.05) var tune_glow_threshold: float = 0.9
@export_range(0.0, 0.03, 0.0005) var tune_fog_density: float = 0.002
## 0 = šedý opar, 1 = teplý opar barvy slunce.
@export_range(0.0, 1.0, 0.01) var tune_fog_warmth: float = 0.6
@export_range(0.0, 1.0, 0.01) var tune_fog_sun_scatter: float = 0.1
## Tonemapper: 2 Filmic, 3 ACES, 4 AgX.
@export_range(0, 4, 1) var tune_tonemapper: int = 2
@export_range(0.5, 2.0, 0.01) var tune_saturation: float = 1.15
@export_range(0.5, 2.0, 0.01) var tune_contrast: float = 1.05
@export_range(0.5, 2.0, 0.01) var tune_exposure: float = 1.0

@export_group("Barevné doladění (LUT)")
@export_range(0.0, 0.15, 0.005) var tune_grade_lift: float = 0.03
@export_range(0.0, 1.0, 0.01) var tune_grade_shadow_cool: float = 0.35
@export_range(0.0, 1.0, 0.01) var tune_grade_highlight_warm: float = 0.3

@export_group("Rozmazání (tilt-shift / DOF)")
## 0 = bez rozmazání, 1 = původní DOF kamery (podle hloubky), 2 = tilt-shift (podle řádku obrazovky).
@export_range(0, 2, 1) var tune_blur_mode: int = 2
## Střed ostrého pásu na obrazovce (0 = nahoře, 1 = dole).
@export_range(0.0, 1.0, 0.01) var tune_tilt_center: float = 0.5
## Poloviční šířka ostrého pásu (podíl výšky obrazovky).
@export_range(0.0, 0.5, 0.01) var tune_tilt_width: float = 0.12
## Na jaké vzdálenosti za pásem rozmazání doroste naplno.
@export_range(0.05, 1.0, 0.01) var tune_tilt_falloff: float = 0.35
@export_range(0.0, 2.0, 0.05) var tune_tilt_strength: float = 1.0
## Největší poloměr rozmazání v pixelech.
@export_range(0.0, 40.0, 0.5) var tune_tilt_max_blur: float = 12.0
## Kolik rozmazání zbude pod pásem (spodní okraj musí zůstat čitelný).
@export_range(0.0, 1.0, 0.01) var tune_tilt_bottom: float = 0.4
@export_range(0.0, 3.0, 0.05) var tune_dof_amount: float = 0.45
## Poloměr ostré zóny kolem hráče (m), měřeno podél pohledu kamery.
@export_range(1.0, 30.0, 0.5) var tune_focus_range: float = 12.0
@export_range(1.0, 40.0, 0.5) var tune_dof_transition: float = 16.0

const Tuning := preload("res://scripts/debug/tuning.gd")
const TILT_SHIFT_SHADER := preload("res://scenes/lookdev/tilt_shift.gdshader")
const LUT_SIZE := 32
const GREY_FOG := Color(0.62, 0.64, 0.66)

const SHOT_DEFAULT_FRAMES := 60
## Bližší kamera na postavy (`--lookdev-cam=near`): [vzdálenost, sklon].
const NEAR_CAMERA := Vector2(9.0, 32.0)

const WARM_SUN := Color(1.0, 0.62, 0.30)
const NEUTRAL_SUN := Color(1.0, 0.97, 0.92)
const COOL_AMBIENT := Color(0.55, 0.65, 0.80)
const WARM_AMBIENT := Color(0.85, 0.70, 0.60)

## Odstíny pro rozdělené tónování (split toning) v LUT: stíny do modra, světla do oranžova.
const GRADE_SHADOW_TINT := Color(0.35, 0.50, 0.75)
const GRADE_HIGHLIGHT_TINT := Color(1.0, 0.72, 0.42)

var _sun: DirectionalLight3D
var _env: Environment
var _attrs: CameraAttributesPractical
var _tilt_layer: CanvasLayer
var _tilt_mat: ShaderMaterial
var _camera: Camera3D
var _rig: CameraRig
var _lut: ImageTexture3D
var _lut_key: Vector3 = Vector3(-1.0, -1.0, -1.0)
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


## Barevné doladění jednoho tónu v sRGB 0–1 (z toho se staví 3D LUT):
## `lift` zvedne černou (stíny nejsou úplně černé), `shadow_cool` posune tmavé tóny do modra,
## `highlight_warm` světlé do oranžova. Posun odstínu skoro nemění jas.
static func grade_color(c: Color, lift: float, shadow_cool: float, highlight_warm: float) -> Color:
	var v := Vector3(c.r, c.g, c.b)
	var l := v.dot(Vector3(0.2126, 0.7152, 0.0722))
	var shadow_w := (1.0 - l) * (1.0 - l)
	var highlight_w := l * l
	v += _tint_offset(GRADE_SHADOW_TINT) * shadow_w * shadow_cool
	v += _tint_offset(GRADE_HIGHLIGHT_TINT) * highlight_w * highlight_warm
	v = Vector3.ONE * lift + v * (1.0 - lift)
	v = v.clamp(Vector3.ZERO, Vector3.ONE)
	return Color(v.x, v.y, v.z)


## Vrstvy 3D LUT (index vrstvy = modrý kanál, x = červený, y = zelený), hodnoty přes `grade_color`.
static func lut_images(size: int, lift: float, shadow_cool: float, highlight_warm: float) -> Array[Image]:
	var layers: Array[Image] = []
	var n := float(maxi(2, size) - 1)
	for bi in size:
		var img := Image.create_empty(size, size, false, Image.FORMAT_RGB8)
		for gi in size:
			for ri in size:
				img.set_pixel(ri, gi, grade_color(Color(ri / n, gi / n, bi / n), lift, shadow_cool, highlight_warm))
		layers.append(img)
	return layers


## Odstín bez jasu: barva minus její šedá se stejnou svítivostí.
static func _tint_offset(tint: Color) -> Vector3:
	var t := Vector3(tint.r, tint.g, tint.b)
	return t - Vector3.ONE * t.dot(Vector3(0.2126, 0.7152, 0.0722))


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


## Míra tilt-shiftu 0–1 pro řádek obrazovky `y` (0 = nahoře, 1 = dole). Ostrý pás má střed
## `center` a poloviční šířku `half_width`, za ním rozmazání plynule (smoothstep) roste přes
## `falloff`. Pod pásem se násobí `bottom_scale`, ať spodní okraj, odkud chodí zombie, zůstane
## čitelnější. Stejný vzorec počítá shader `tilt_shift.gdshader`.
static func tilt_shift_amount(y: float, center: float, half_width: float, falloff: float, bottom_scale: float) -> float:
	var d := y - center
	var t := clampf((absf(d) - half_width) / maxf(falloff, 0.0001), 0.0, 1.0)
	t = t * t * (3.0 - 2.0 * t)
	if d > 0.0:
		t *= clampf(bottom_scale, 0.0, 1.0)
	return t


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
	# Kvalita měkkých stínů je globální; look-dev je samostatná scéna, ve městě se nic nemění.
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_HIGH)
	if _camera:
		_attrs = CameraAttributesPractical.new()
		_attrs.dof_blur_far_enabled = true
		_attrs.dof_blur_near_enabled = true
		_camera.attributes = _attrs
	_build_tilt_shift()
	_shot = parse_shot_args(OS.get_cmdline_user_args())
	if float(_shot["fps"]) > 0.0:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	_apply()


func _process(delta: float) -> void:
	_step_shot(delta)
	_apply()


## Tilt-shift: celoobrazovkový ColorRect se shaderem nad 3D, pod HUD (vrstva -1),
## takže se nerozmazávají ladicí panely. Je potomkem rigu, takže ho snímek neskryje.
func _build_tilt_shift() -> void:
	_tilt_layer = CanvasLayer.new()
	_tilt_layer.name = "TiltShift"
	_tilt_layer.layer = -1
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tilt_mat = ShaderMaterial.new()
	_tilt_mat.shader = TILT_SHIFT_SHADER
	rect.material = _tilt_mat
	_tilt_layer.add_child(rect)
	add_child(_tilt_layer)


## LUT se přestaví jen při změně parametrů (32³ pixelů je na každý snímek moc).
func _update_lut() -> void:
	var key := Vector3(tune_grade_lift, tune_grade_shadow_cool, tune_grade_highlight_warm)
	if key == _lut_key:
		return
	_lut_key = key
	var layers := lut_images(LUT_SIZE, key.x, key.y, key.z)
	if _lut == null:
		_lut = ImageTexture3D.new()
		_lut.create(Image.FORMAT_RGB8, LUT_SIZE, LUT_SIZE, LUT_SIZE, false, layers)
	else:
		_lut.update(layers)
	_env.adjustment_color_correction = _lut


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
		# „tune_x“ patří rigu, „Uzel.tune_x“ jinému laditelnému uzlu (např. Level).
		values[key if "." in key else "%s.%s" % [name, key]] = overrides[key]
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
		_sun.light_angular_distance = tune_sun_angular_size
		_sun.shadow_enabled = true
		_sun.shadow_blur = tune_shadow_blur
		_sun.shadow_opacity = tune_shadow_opacity
	if _env:
		_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		_env.ambient_light_color = ambient_color(tune_ambient_warmth)
		_env.ambient_light_energy = tune_ambient_energy
		_env.ssao_enabled = tune_ssao_intensity > 0.0
		_env.ssao_intensity = tune_ssao_intensity
		_env.ssao_radius = tune_ssao_radius
		_env.ssao_light_affect = tune_ssao_light_affect
		_env.ssil_enabled = tune_ssil_intensity > 0.0
		_env.ssil_intensity = tune_ssil_intensity
		_env.glow_enabled = tune_glow_intensity > 0.0
		_env.glow_intensity = tune_glow_intensity
		_env.glow_hdr_threshold = tune_glow_threshold
		_env.fog_enabled = tune_fog_density > 0.0
		_env.fog_density = tune_fog_density
		_env.fog_light_color = GREY_FOG.lerp(sun_color(1.0), tune_fog_warmth * 0.6)
		_env.fog_sun_scatter = tune_fog_sun_scatter
		_env.tonemap_mode = clampi(tune_tonemapper, 0, 4) as Environment.ToneMapper
		_env.tonemap_exposure = tune_exposure
		_env.adjustment_enabled = true
		_env.adjustment_saturation = tune_saturation
		_env.adjustment_contrast = tune_contrast
		_update_lut()
	if _tilt_layer:
		_tilt_layer.visible = tune_blur_mode == 2
		_tilt_mat.set_shader_parameter("band_center", tune_tilt_center)
		_tilt_mat.set_shader_parameter("band_half_width", tune_tilt_width)
		_tilt_mat.set_shader_parameter("falloff", tune_tilt_falloff)
		_tilt_mat.set_shader_parameter("bottom_scale", tune_tilt_bottom)
		_tilt_mat.set_shader_parameter("strength", tune_tilt_strength)
		_tilt_mat.set_shader_parameter("max_blur_px", tune_tilt_max_blur)
	if _attrs:
		_attrs.dof_blur_far_enabled = tune_blur_mode == 1
		_attrs.dof_blur_near_enabled = tune_blur_mode == 1
		var focus := _rig.tune_camera_distance if _rig else 18.0
		var bounds := dof_bounds(focus, tune_focus_range)
		_attrs.dof_blur_amount = tune_dof_amount
		_attrs.dof_blur_near_distance = bounds.x
		_attrs.dof_blur_near_transition = minf(tune_dof_transition, maxf(0.1, bounds.x))
		_attrs.dof_blur_far_distance = bounds.y
		_attrs.dof_blur_far_transition = tune_dof_transition
