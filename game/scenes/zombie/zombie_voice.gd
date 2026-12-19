extends AudioStreamPlayer3D
## Hlas zombie: krátké zachrčení signálu pozornosti (docs/design/periferni_videni.md, pravidlo 29).
## Jen zvuk pro hráče, 3D do `range_m`. Není to hluk pro jiné zombie: `Events.noise_emitted` se
## nevysílá (hlídá test).

const Synth := preload("res://scripts/audio/synth.gd")

const RATE: int = 22050
## Hlasitost zachrčení (dB) a jak rychle slábne se vzdáleností (velikost jednotky, m).
const VOLUME_DB: float = -6.0
const UNIT_SIZE: float = 3.0

## Vzorky se spočítají jednou pro všechny zombie.
static var _stream: AudioStreamWAV = null


func _ready() -> void:
	volume_db = VOLUME_DB
	unit_size = UNIT_SIZE
	attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE


## Zachrčí, slyšet do `range_m` m. Vrací false, když je dosah 0 (zvuk vypnutý). Mimo scénu jen
## připraví zvuk a nehraje (test).
func growl(range_m: float) -> bool:
	if range_m <= 0.0:
		return false
	if _stream == null:
		_stream = Synth.to_wav(Synth.growl_samples(RATE), RATE)
	stream = _stream
	max_distance = range_m
	if is_inside_tree():
		play()
	return true
