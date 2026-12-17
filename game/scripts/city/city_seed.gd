extends RefCounted
## Seed města (0.0.4b, docs/design/mesto.md, pravidla 8, 9, 38): `CZ-XXXXX`, 5 znaků Crockford
## base32 (25 bitů). Ze seedu se odvozují nezávislé proudy náhody (výřez, start, auta, zombie, barvy),
## takže změna jednoho systému nepřehází ostatní. Stejný seed = stejné výsledky (RandomNumberGenerator
## s pevným seed a stavem je deterministický).

const PREFIX: String = "CZ-"
const ALPHABET: String = "0123456789ABCDEFGHJKMNPQRSTVWXYZ"
const LENGTH: int = 5


## Seed z příkazové řádky (`--seed=`), jinak `fixed` (seed scény); nic platného = "" (volající losuje).
## Neplatný `--seed=` se ignoruje: boti šíření jím předávají číselný seed šíření.
static func from_args(args: PackedStringArray, fixed: String) -> String:
	for arg in args:
		if arg.begins_with("--seed="):
			var from_arg := normalize(arg.trim_prefix("--seed="))
			if from_arg != "":
				return from_arg
	return normalize(fixed)


## Kanonický tvar seedu z textu hráče, neplatný = "". Malá písmena, mezery a chybějící předpona
## nevadí; O se čte jako 0, I a L jako 1 (Crockford).
static func normalize(text: String) -> String:
	var t := text.strip_edges().to_upper().replace(" ", "")
	if t.begins_with(PREFIX):
		t = t.substr(PREFIX.length())
	t = t.replace("O", "0").replace("I", "1").replace("L", "1")
	if t.length() != LENGTH:
		return ""
	for ch in t:
		if ALPHABET.find(ch) < 0:
			return ""
	return PREFIX + t


static func is_valid(code: String) -> bool:
	return code.length() == PREFIX.length() + LENGTH and normalize(code) == code


## Kanonický seed → číslo 0 … 2^25 − 1 (neplatný = -1).
static func to_int(code: String) -> int:
	var t := normalize(code)
	if t.is_empty():
		return -1
	var n := 0
	for ch in t.substr(PREFIX.length()):
		n = n * 32 + ALPHABET.find(ch)
	return n


## Číslo → seed (bere se dolních 25 bitů).
static func from_int(value: int) -> String:
	var n := value & ((1 << (5 * LENGTH)) - 1)
	var s := ""
	for i in LENGTH:
		s = ALPHABET[n & 31] + s
		n >>= 5
	return PREFIX + s


## Nezávislý proud náhody pro jeden systém (`&"center"`, `&"start"`, `&"cars"`, `&"zombies"`, `&"colors"`).
static func rng_for(code: String, stream: StringName) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = _mix(to_int(code) * 1000003 + String(stream).hash())
	return rng


## Index středu výřezu pro seed; `attempt` > 0 = další střed v pořadí (pravidlo 38), -1 bez středů.
static func center_index(code: String, count: int, attempt: int) -> int:
	if count <= 0:
		return -1
	var first := int(rng_for(code, &"center").randi() % count)
	return (first + attempt) % count


## Promíchání bitů (splitmix64, konstanty jako int64 se znaménkem), aby sousední seedy nedávaly podobná čísla.
static func _mix(value: int) -> int:
	var z := value + -7046029254386353131
	z = (z ^ ((z >> 30) & 0x3FFFFFFFF)) * -4658895280553007687
	z = (z ^ ((z >> 27) & 0x1FFFFFFFFF)) * -7723592293110705685
	return z ^ ((z >> 31) & 0x1FFFFFFFF)
