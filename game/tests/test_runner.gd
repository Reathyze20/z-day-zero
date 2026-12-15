extends SceneTree
## Spuštění: godot --headless --path game -s res://tests/test_runner.gd
## (nebo python tools/run_tests.py). Exit code 0 = vše prošlo.

const TEST_DIR := "res://tests"


func _initialize() -> void:
	var total := 0
	var failed := 0
	for file in _test_files():
		var script: GDScript = load(TEST_DIR.path_join(file))
		if script == null or not script.can_instantiate():
			# Soubor, který se nenačte (parse error, chybějící preload), je selhání,
			# ne přeskočený test. Jinak by zelený výsledek mohl lhát.
			total += 1
			failed += 1
			printerr("  FAIL  %s: soubor se nepodařilo načíst" % file)
			continue
		for method in script.get_script_method_list():
			var method_name: String = method["name"]
			if not method_name.begins_with("test_"):
				continue
			total += 1
			var instance: Object = script.new()
			instance.set("_current", "%s::%s" % [file, method_name])
			instance.call(method_name)
			var fails: PackedStringArray = instance.get("failures")
			if fails.is_empty():
				print("  ok    %s::%s" % [file, method_name])
			else:
				failed += 1
				for f in fails:
					printerr("  FAIL  %s" % f)
	print("\n%d testů, %d selhalo" % [total, failed])
	quit(1 if failed > 0 or total == 0 else 0)


func _test_files() -> PackedStringArray:
	var result: PackedStringArray = []
	for f in DirAccess.get_files_at(TEST_DIR):
		if f.begins_with("test_") and f.ends_with(".gd") and f != "test_runner.gd" and f != "test_case.gd":
			result.append(f)
	result.sort()
	return result
