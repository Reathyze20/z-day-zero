class_name PlayerBreath
extends AudioStreamPlayer3D
## Dech vyčerpaného hráče (docs/design/telo_a_utek.md, pravidlo 60), zástupný zvuk ze `synth.gd`.
## Oddychuje dech za dechem, dokud vyčerpání nepřejde; poslední dech dohraje. Jen zvuk pro hráče:
## `Events.noise_emitted` se nevysílá, zombie ho neslyší (hlídá test). Každý hráč má svůj (co-op).

const Synth := preload("res://scripts/audio/synth.gd")

const RATE: int = 22050
## Hlasitost (dB), slábnutí se vzdáleností (m) a kam až je slyšet (m).
const VOLUME_DB: float = -8.0
const UNIT_SIZE: float = 4.0
const RANGE_M: float = 25.0

## Vzorky se spočítají jednou pro všechny hráče.
static var _stream: AudioStreamWAV = null


func _ready() -> void:
	volume_db = VOLUME_DB
	unit_size = UNIT_SIZE
	max_distance = RANGE_M
	attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE


## Volá hráč každý fyzikální snímek. Vrací true, když je hráč vyčerpaný (oddychuje). Další dech
## začne, až dozní předchozí. Mimo scénu jen připraví zvuk a nehraje (test).
func update(exhausted: bool) -> bool:
	if not exhausted:
		return false
	if _stream == null:
		_stream = Synth.to_wav(Synth.breath_samples(RATE), RATE)
	stream = _stream
	if is_inside_tree() and not playing:
		play()
	return true
