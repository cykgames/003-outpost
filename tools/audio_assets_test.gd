extends Node
## Audio-asset test for 003-outpost (audio-replacement pass, 2026-12-19).
## Pins the contract: 4 BGM tracks (menu + 3 maps) staged as OGG, a game-over
## SFX, the Music autoload API (play_menu / play_for_map / play_game_over),
## scene->track coverage (3 maps -> 3 distinct tracks), CREDITS provenance,
## and the headless no-op contract. Run: godot --headless --path . res://tools/audio_assets_test.tscn

const BGM_KEYS := ["menu", "field", "dunes", "grove"]
const SFX_KEYS := ["game_over"]
const MAX_BGM_SECONDS := 50.0

var _fails := 0


func _expect(cond: bool, label: String) -> void:
	if cond:
		print("AUDIO_OK: ", label)
	else:
		_fails += 1
		print("AUDIO_FAIL: ", label)


func _read_text(path: String) -> String:
	if not FileAccess.file_exists(path):
		return ""
	var f := FileAccess.open(path, FileAccess.READ)
	var t := f.get_as_text()
	f.close()
	return t


func _ready() -> void:
	# BGM_FILES — 4 tracks (menu + 3 maps) staged as OGG.
	var bgm_missing := 0
	for k in BGM_KEYS:
		var p := "res://assets/audio/bgm/%s.ogg" % k
		if not FileAccess.file_exists(p):
			bgm_missing += 1
			print("  missing BGM: ", p)
	_expect(bgm_missing == 0, "BGM_FILES all 4 BGM tracks present (missing=%d)" % bgm_missing)

	# BGM_FORMAT — valid OGG containers.
	var bgm_bad := 0
	var bgm_lens := []
	for k in BGM_KEYS:
		var p := "res://assets/audio/bgm/%s.ogg" % k
		if FileAccess.file_exists(p):
			var s := ResourceLoader.load(p)
			if s == null or not (s is AudioStreamOggVorbis):
				bgm_bad += 1
			elif s.has_method("get_length"):
				var d: float = s.get_length()
				bgm_lens.append(d)
	_expect(bgm_bad == 0, "BGM_FORMAT all BGM files are valid OGG (bad=%d)" % bgm_bad)

	# BGM_TRIM — every track <= 50 s (APK budget guard).
	var bgm_long := 0
	for d in bgm_lens:
		if d > MAX_BGM_SECONDS:
			bgm_long += 1
	_expect(bgm_long == 0, "BGM_TRIM every track <= 50 s (long=%d, lens=%s)" % [bgm_long, str(bgm_lens)])

	# SFX_FILES — game-over sting present.
	var sfx_missing := 0
	for k in SFX_KEYS:
		var p := "res://assets/audio/%s.ogg" % k
		if not FileAccess.file_exists(p):
			sfx_missing += 1
			print("  missing SFX: ", p)
	_expect(sfx_missing == 0, "SFX_FILES all SFX present (missing=%d)" % sfx_missing)

	# MUSIC_SCRIPT — Music autoload script exists with the required API.
	var music_src := _read_text("res://assets/scripts/music.gd")
	var has_api := music_src.contains("func play_menu") \
		and music_src.contains("func play_for_map") \
		and music_src.contains("func play_game_over") \
		and music_src.contains("scene_changed")
	_expect(has_api and music_src.contains("headless"),
		"MUSIC_SCRIPT music.gd has full API + scene_changed + headless guard")

	# SCENE_MAP_COVERAGE — 3 maps map to 3 distinct tracks via SCENE_TRACK_MAP.
	var music_script: Script = load("res://assets/scripts/music.gd")
	var smap: Dictionary = music_script.SCENE_TRACK_MAP
	var distinct := {}
	for frag in smap:
		distinct[smap[frag]] = true
	_expect(smap.size() >= 3 and distinct.size() >= 3,
		"SCENE_MAP_COVERAGE 3 maps map to >= 3 distinct tracks (maps=%d, distinct=%d)" % [smap.size(), distinct.size()])

	# CREDITS — records every BGM track + source URLs + license + date.
	var credits := _read_text("res://CREDITS.md")
	var cred_ok := credits.contains("2026-12-19") \
		and credits.contains("opengameart.org") \
		and credits.contains("CC0")
	for k in BGM_KEYS:
		if not credits.contains(k):
			cred_ok = false
			print("  CREDITS missing track: ", k)
	_expect(cred_ok, "CREDITS records every BGM track + opengameart URLs + license + 2026-12-19")

	# HEADLESS_SAFE — autoload API does not crash in headless.
	var mm := get_node_or_null("/root/Music")
	if mm != null and mm.has_method("play_menu"):
		mm.play_menu()
		mm.play_for_map("field")
		mm.play_for_map("grove")
		mm.play_game_over()
		_expect(true, "HEADLESS_SAFE play_menu/play_for_map/play_game_over do not crash in headless")
	else:
		_expect(false, "HEADLESS_SAFE Music autoload lacks play_menu/play_for_map API")

	if _fails == 0:
		print("AUDIO_PASS")
	else:
		print("AUDIO_FAIL count=%d" % _fails)
	get_tree().quit(1 if _fails > 0 else 0)