extends Node
## BGM + game-over SFX player for 003-outpost (audio-replacement pass,
## 2026-12-19). The game previously had NO audio at all. This autoload adds
## one menu track plus one track per map (field / dunes / grove), selected
## automatically from the current scene path on `scene_changed`, A/B
## crossfaded, plus a one-shot game-over sting. Sources + licenses recorded
## in CREDITS.md.
##
## Headless contract (same as the other cykgames audio autoloads): streams
## are still loaded so tests can assert them, but nothing is played and no
## AudioStreamPlayers are created.

const FADE_SECONDS := 0.8
const FADE_FLOOR_DB := -36.0

## Map scene filename fragment -> BGM track key. The menu is the fallback.
const SCENE_TRACK_MAP := {
	"map_template": "field",
	"map_dunes": "dunes",
	"map_grove": "grove",
}
const TRACK_KEYS: Array[String] = ["menu", "field", "dunes", "grove"]

var _streams: Dictionary = {}
var _players: Array = []
var _active := 0
var _current := ""
var _headless := false
var _game_over_player: AudioStreamPlayer


func _ready() -> void:
	_headless = DisplayServer.get_name() == "headless"
	for key in TRACK_KEYS:
		var path := "res://assets/audio/bgm/%s.ogg" % key
		if ResourceLoader.exists(path):
			var s: AudioStream = load(path)
			if s != null:
				# Loop forward so a 45 s trim plays seamlessly under a wave
				# that can last minutes. loop_mode 1 = LOOP_MODE_FORWARD.
				if "loop_mode" in s:
					s.loop_mode = 1
				elif "loop" in s:
					s.loop = true
				_streams[key] = s
	if _headless:
		return
	for i in 2:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	# One-shot game-over sting (separate from the A/B BGM pair).
	if ResourceLoader.exists("res://assets/audio/game_over.ogg"):
		_game_over_player = AudioStreamPlayer.new()
		add_child(_game_over_player)
		_game_over_player.stream = load("res://assets/audio/game_over.ogg")
	get_tree().scene_changed.connect(_on_scene_changed)
	# The first scene (menu) does not emit scene_changed, so start it here.
	_play_key("menu")


func _on_scene_changed() -> void:
	var cs := get_tree().current_scene
	if cs == null:
		return
	var path: String = cs.scene_file_path
	var file := path.get_file()
	var key := "menu"
	for frag in SCENE_TRACK_MAP:
		if file.contains(frag):
			key = SCENE_TRACK_MAP[frag]
			break
	_play_key(key)


func play_menu() -> void:
	_play_key("menu")


func play_for_map(map_key: String) -> void:
	_play_key(map_key)


func play_game_over() -> void:
	if _headless or _game_over_player == null:
		return
	_game_over_player.play()


func stop_all() -> void:
	_current = ""
	for p in _players:
		var ap: AudioStreamPlayer = p
		ap.stop()
	if _game_over_player != null:
		_game_over_player.stop()


func _play_key(key: String) -> void:
	if _headless or key == _current or not _streams.has(key) or _players.is_empty():
		return
	_current = key
	var incoming: AudioStreamPlayer = _players[_active]
	var outgoing: AudioStreamPlayer = _players[1 - _active]
	_active = 1 - _active
	var was_playing := outgoing.playing
	if was_playing:
		var tw := create_tween()
		tw.tween_property(outgoing, "volume_db", FADE_FLOOR_DB, FADE_SECONDS)
		tw.tween_callback(outgoing.stop)
	incoming.stream = _streams[key]
	incoming.volume_db = FADE_FLOOR_DB if was_playing else 0.0
	incoming.play()
	if was_playing:
		var tw2 := create_tween()
		tw2.tween_property(incoming, "volume_db", 0.0, FADE_SECONDS)