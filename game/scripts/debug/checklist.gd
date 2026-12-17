extends RefCounted
## „Co zkusit“: krátký seznam pro režiséra z `docs/playtests/co_zkusit.md`, ve hře na F8
## (jen debug build). Soubor píše producent, když předává hratelnou verzi (`/postav`, `tools/hraj.py`).

## Cesta k seznamu vůči `res://` (repo/game → repo/docs).
const PATH := "../docs/playtests/co_zkusit.md"
## Víc bodů se do jednoho sezení nevejde; seznam má být krátký.
const MAX_ITEMS := 8


## Z markdownu vezme první nadpis `# ` a odrážky (`- `, `* `, `1. `), bez `**` a zpětných apostrofů.
static func parse(text: String) -> Dictionary:
	var title := ""
	var items := PackedStringArray()
	for raw in text.split("\n"):
		var line := raw.strip_edges()
		if title == "" and line.begins_with("# "):
			title = _clean(line.substr(2))
			continue
		var item := ""
		if line.begins_with("- ") or line.begins_with("* "):
			item = line.substr(2)
		else:
			var dot := line.find(". ")
			if dot > 0 and line.substr(0, dot).is_valid_int():
				item = line.substr(dot + 2)
		if item != "" and items.size() < MAX_ITEMS:
			items.append(_clean(item))
	return {"title": title, "items": items}


## Text panelu: nadpis, očíslované body, nápověda ke klávese.
static func format(parsed: Dictionary) -> String:
	var lines := PackedStringArray([parsed["title"]])
	var items: PackedStringArray = parsed["items"]
	for i in items.size():
		lines.append("%d. %s" % [i + 1, items[i]])
	lines.append("")
	lines.append("F8 skrýt / ukázat")
	return "\n".join(lines)


static func _clean(s: String) -> String:
	return s.replace("**", "").replace("`", "").strip_edges()
