extends RefCounted
## Postaví auta s alarmem a psy z výběru míst (`SpotPicker.pick`, nebo z markerů plánu úrovně s `kind`
## alarm / dog). Auto z plánu města už má svůj kvádr, proto `own_body` = false.

const AlarmCarScene := preload("res://scenes/world/alarm_car.tscn")
const DogSpotScene := preload("res://scenes/world/dog_spot.tscn")


## Vloží pod `parent` uzly pro `picks` ({alarm: [{pos, yaw, length, thickness}], dog: [{pos}]}),
## vrací je. `own_body` = true postaví auta vlastní kvádr (scénář bez aut z plánu).
static func spawn(parent: Node3D, picks: Dictionary, own_body: bool) -> Array[Node3D]:
	var out: Array[Node3D] = []
	var i := 0
	for a: Dictionary in picks.get("alarm", []):
		i += 1
		var car := AlarmCarScene.instantiate() as AlarmCar
		car.name = "AlarmCar%d" % i
		car.own_body = own_body
		var pos: Vector2 = a["pos"]
		if a.has("length"):
			car.size = Vector3(float(a["length"]), car.size.y, float(a["thickness"]))
		car.position = Vector3(pos.x, 0.0, pos.y)
		car.rotation.y = float(a.get("yaw", 0.0))
		parent.add_child(car)
		out.append(car)
	i = 0
	for d: Dictionary in picks.get("dog", []):
		i += 1
		var dog := DogSpotScene.instantiate() as DogSpot
		dog.name = "DogSpot%d" % i
		var pos: Vector2 = d["pos"]
		dog.position = Vector3(pos.x, 0.0, pos.y)
		dog.rotation.y = float(d.get("yaw", 0.0))
		parent.add_child(dog)
		out.append(dog)
	return out
