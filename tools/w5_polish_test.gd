extends Node
# W5 polish structural fingerprint test (test-first).
# Usage:
#   godot --headless --path <repo> --quit-after 3600 res://tools/w5_polish_test.tscn
# Asserts STRUCTURAL fingerprints (layout hash / decor set / spawn pattern /
# parallax factors / particle budget / pool reuse), not loose counts.
# Exits 1 on any failure so CI-style runs see RED vs GREEN.

const MAP_PATHS := [
	"res://scenes/maps/map_template.tscn",
	"res://scenes/maps/map_dunes.tscn",
	"res://scenes/maps/map_grove.tscn",
]

# Every .gd script touched by W5 must parse + instantiate (W2 lesson).
const TOUCHED_SCRIPTS := [
	"res://assets/scripts/fx_pool.gd",
	"res://assets/scripts/scenes.gd",
	"res://entities/projectiles/projectile.gd",
	"res://entities/shooter.gd",
	"res://interfaces/HUD/hud.gd",
	"res://interfaces/UI/menu/menu.gd",
	"res://scenes/maps/map.gd",
	"res://scenes/maps/fx/ambient_fx.gd",
	"res://scenes/maps/spawner/spawner.gd",
	"res://tools/w5_probe.gd",
]

var _checks := 0
var _failures := 0


func _ready() -> void:
	await _run()
	print("W5_TEST checks=%d failures=%d" % [_checks, _failures])
	if _failures == 0:
		print("W5_TEST RESULT=PASS")
	else:
		print("W5_TEST RESULT=FAIL")
	get_tree().quit(1 if _failures > 0 else 0)


func _ok(cond: bool, label: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		printerr("W5_TEST FAIL: %s" % label)
	else:
		print("W5_TEST ok: %s" % label)


func _run() -> void:
	# ---- 1. script parse gate ----
	for path in TOUCHED_SCRIPTS:
		var s: Variant = load(path) if ResourceLoader.exists(path) else null
		_ok(s != null and s is GDScript and (s as GDScript).can_instantiate(),
				"parse gate %s" % path)

	# ---- 2. per-map structural fingerprints ----
	var fingerprints := []
	for path in MAP_PATHS:
		var fp := await _map_fingerprint(path)
		fingerprints.append(fp)
		if fp.is_empty():
			continue
		_ok(fp.get("slots", 0) >= 8, "%s slots>=8" % path)
		_ok(fp.get("ground_spawns", 0) >= 1, "%s ground spawns>=1" % path)
		_ok(fp.get("air_spawns", 0) >= 1, "%s air spawns>=1" % path)
		_ok(fp.get("parallax_factors", []).size() >= 2, "%s parallax>=2 layers" % path)
		var factors: Array = fp.get("parallax_factors", [])
		if factors.size() >= 2:
			_ok(factors[0] != factors[1], "%s parallax rates differ" % path)
		_ok(fp.get("particles", 0) >= 1, "%s ambient particles present" % path)
		_ok(fp.get("particles", 0) <= fp.get("particle_budget", 0),
				"%s particle budget capped" % path)
		_ok(fp.get("lights", 0) >= 1, "%s point lights>=1" % path)
		_ok(fp.get("has_modulate", false), "%s canvas modulate present" % path)
		_ok(fp.get("spawn_rate", 0.0) >= 0.5, "%s spawn_rate floor" % path)
		_ok(fp.get("wave_count", 0) >= 3, "%s wave_count floor" % path)

	# ---- 3. pairwise distinctness (layout / decor / spawn / tint) ----
	var valid := fingerprints.filter(func(f): return not f.is_empty())
	_ok(valid.size() == MAP_PATHS.size(), "all 3 maps load")
	if valid.size() == MAP_PATHS.size():
		for i in 3:
			for j in range(i + 1, 3):
				_ok(valid[i]["layout_hash"] != valid[j]["layout_hash"],
						"layout hash %d!=%d" % [i, j])
				_ok(valid[i]["decor_hash"] != valid[j]["decor_hash"],
						"decor hash %d!=%d" % [i, j])
				_ok(valid[i]["spawn_pattern"] != valid[j]["spawn_pattern"],
						"spawn pattern %d!=%d" % [i, j])
				_ok(valid[i]["tint"] != valid[j]["tint"], "tint %d!=%d" % [i, j])

	# ---- 4. projectile pool reuse (no per-shot instantiate) ----
	var pool := get_node_or_null("/root/FxPool")
	_ok(pool != null, "FxPool autoload exists")
	if pool != null:
		var ppath := "res://entities/projectiles/bullet/bullet.tscn"
		var p1: Node = pool.acquire(ppath)
		_ok(p1 != null, "pool acquire #1")
		pool.release(p1)
		var p2: Node = pool.acquire(ppath)
		_ok(p2 == p1, "pool reuses released instance")
		pool.release(p2)

	# ---- 5. shooter: no unconditional per-frame queue_redraw ----
	var shooter_src := _read("res://entities/shooter.gd")
	var phys_body := _func_body(shooter_src, "_physics_process")
	var redraw_guarded := false
	var plines := phys_body.split("\n")
	var qi := -1
	for i in plines.size():
		if plines[i].contains("queue_redraw"):
			qi = i
			break
	if qi >= 0:
		var qindent := _indent_of(plines[qi])
		for j in range(qi - 1, -1, -1):
			var stripped := plines[j].strip_edges()
			if stripped.is_empty():
				continue
			var li := _indent_of(plines[j])
			if li < qindent:
				redraw_guarded = stripped.begins_with("if ")
				break
	_ok(phys_body != "" and redraw_guarded,
			"shooter _physics_process queue_redraw is hover-guarded")

	# ---- 6. hud: change-guarded money label + feedback methods ----
	var hud_src := _read("res://interfaces/HUD/hud.gd")
	_ok(hud_src.contains("_last_money"), "hud money change guard")
	_ok(hud_src.contains("func _flash_money"), "hud _flash_money exists")
	_ok(hud_src.contains("func _pulse_wave_label"), "hud _pulse_wave_label exists")

	# ---- 7. menu: map select with 3 buttons ----
	var menu_scene: PackedScene = load("res://interfaces/UI/menu/menu.tscn")
	_ok(menu_scene != null, "menu scene loads")
	if menu_scene != null:
		var menu := menu_scene.instantiate()
		add_child(menu)
		var sel := menu.get_node_or_null("PanelContainer/Sections/MapSelect")
		_ok(sel != null, "menu MapSelect container exists")
		if sel != null:
			var btns := 0
			for c in sel.get_children():
				if c is Button:
					btns += 1
			_ok(btns == 3, "menu MapSelect has 3 buttons")
		_ok(_read("res://interfaces/UI/menu/menu.gd").contains("_on_map_pressed"),
				"menu _on_map_pressed exists")
		menu.queue_free()

	# ---- 8. difficulty floor: reaction windows ----
	var spawner_src := _read("res://scenes/maps/spawner/spawner.gd")
	_ok(spawner_src.contains("const INITIAL_WAIT := 5.0"),
			"spawner INITIAL_WAIT >= 5.0")

	# ---- 9. walkability guard: ground enemies make progress on every map ----
	for path in MAP_PATHS:
		if not ResourceLoader.exists(path):
			_ok(false, "%s exists (walkability guard)" % path)
			continue
		var moved := await _walkability(path)
		_ok(moved > 64.0, "%s ground enemy moves >64px (moved=%.1f)" % [path, moved])


func _map_fingerprint(path: String) -> Dictionary:
	if not ResourceLoader.exists(path):
		printerr("W5_TEST FAIL: missing map %s" % path)
		return {}
	var packed: PackedScene = load(path)
	var inst := packed.instantiate()
	add_child(inst)
	for _i in 4:
		await get_tree().process_frame
	var fp := {}
	var tilemap := inst.get_node_or_null("TileMap") as TileMap
	_ok(tilemap != null, "%s has TileMap" % path)
	if tilemap == null:
		inst.queue_free()
		return {}
	# layout hash over every painted cell of both layers
	var cells := []
	for layer in 2:
		for coord in tilemap.get_used_cells(layer):
			cells.append([coord.x, coord.y,
					tilemap.get_cell_source_id(layer, coord),
					tilemap.get_cell_atlas_coords(layer, coord).x,
					tilemap.get_cell_atlas_coords(layer, coord).y,
					tilemap.get_cell_alternative_tile(layer, coord)])
	cells.sort()
	fp["layout_hash"] = _fnv(cells)
	# decor set: layer_1 source-0 atlas coords (visual decor fingerprint)
	var decor := []
	for coord in tilemap.get_used_cells(1):
		if tilemap.get_cell_source_id(1, coord) == 0:
			var a := tilemap.get_cell_atlas_coords(1, coord)
			decor.append([a.x, a.y])
	decor.sort()
	fp["decor_hash"] = _fnv(decor)
	# turret slots (scene tiles, source 1)
	var slots := 0
	for coord in tilemap.get_used_cells(1):
		if tilemap.get_cell_source_id(1, coord) == 1:
			slots += 1
	fp["slots"] = slots
	# spawner fingerprint
	var spawner := inst.get_node_or_null("Spawner")
	_ok(spawner != null, "%s has Spawner" % path)
	if spawner != null:
		var spawns := []
		var ground := 0
		var air := 0
		for m in spawner.get_node("SpawnsContainer").get_children():
			spawns.append([int(m.position.x), int(m.position.y),
					(m as SpawnLocation).spawn_type])
			if (m as SpawnLocation).spawn_type == 0:
				ground += 1
			else:
				air += 1
		spawns.sort()
		var mix := []
		for k in (spawner.enemies as Dictionary).keys():
			mix.append([k, (spawner.enemies as Dictionary)[k]])
		mix.sort()
		fp["spawn_pattern"] = _fnv([spawns, mix, spawner.enemy_count,
				spawner.wave_count])
		fp["ground_spawns"] = ground
		fp["air_spawns"] = air
		fp["spawn_rate"] = spawner.spawn_rate
		fp["wave_count"] = spawner.wave_count
	# objective position
	var obj := inst.get_node_or_null("Objective")
	fp["objective_pos"] = obj.position if obj != null else Vector2.ZERO
	# fx / lighting fingerprint
	var fx := inst.get_node_or_null("AmbientFx")
	_ok(fx != null, "%s AmbientFx present" % path)
	var factors := []
	var particles := [0]
	var lights := [0]
	var mod_box := [null]
	_walk_fx(inst, factors, particles, lights, mod_box)
	fp["parallax_factors"] = factors
	fp["particles"] = particles[0]
	fp["lights"] = lights[0]
	fp["has_modulate"] = mod_box[0] != null
	fp["tint"] = mod_box[0].color if mod_box[0] != null else Color.MAGENTA
	var ambient_src := _read("res://scenes/maps/fx/ambient_fx.gd")
	var budget := 0
	var m := RegEx.new()
	m.compile("AMBIENT_PARTICLE_BUDGET := (\\d+)")
	var bm := m.search(ambient_src)
	if bm != null:
		budget = int(bm.get_string(1))
	fp["particle_budget"] = budget
	inst.queue_free()
	await get_tree().process_frame
	return fp


func _walk_fx(n: Node, factors: Array, particles: Array, lights: Array,
		modulate: Array) -> void:
	if n.has_meta("parallax_factor"):
		factors.append(n.get_meta("parallax_factor"))
	if n is GPUParticles2D or n is CPUParticles2D:
		particles[0] += 1
	if n is PointLight2D:
		lights[0] += 1
	if n is CanvasModulate:
		modulate[0] = n
	for c in n.get_children():
		_walk_fx(c, factors, particles, lights, modulate)


## Spawn one infantry at the first ground spawn and measure progress toward
## the objective over 90 physics frames. Guards the difficulty floor: a map
## whose path is broken would fail here.
func _walkability(path: String) -> float:
	var packed: PackedScene = load(path)
	var inst := packed.instantiate()
	add_child(inst)
	for _i in 4:
		await get_tree().process_frame
	var spawner := inst.get_node_or_null("Spawner")
	var obj := inst.get_node_or_null("Objective")
	if spawner == null or obj == null:
		inst.queue_free()
		return 0.0
	var ground := []
	for m in spawner.get_node("SpawnsContainer").get_children():
		if (m as SpawnLocation).spawn_type == 0:
			ground.append(m)
	if ground.is_empty():
		inst.queue_free()
		return 0.0
	var enemy: Enemy = load("res://entities/enemies/infantry/infantry_t1.tscn") \
			.instantiate()
	spawner.get_node("EnemyContainer").add_child(enemy)
	enemy.global_position = ground[0].global_position
	enemy.move_to(obj.global_position)
	var start := enemy.global_position
	for _i in 90:
		await get_tree().physics_frame
	var moved := enemy.global_position.distance_to(start)
	enemy.queue_free()
	inst.queue_free()
	await get_tree().process_frame
	return moved


func _read(path: String) -> String:
	if not ResourceLoader.exists(path):
		return ""
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return ""
	return f.get_as_text()


func _func_body(src: String, name: String) -> String:
	var lines := src.split("\n")
	var out := []
	var inside := false
	for line in lines:
		if line.begins_with("func " + name):
			inside = true
			continue
		if inside:
			if line.begins_with("func ") or line.begins_with("static func "):
				break
			out.append(line)
	return "\n".join(out)


func _indent_of(line: String) -> int:
	var n := 0
	for ch in line:
		if ch == "\t" or ch == " ":
			n += 1
		else:
			break
	return n


func _fnv(data: Array) -> int:
	var h := 2166136261
	for item in data:
		var v: int
		if item is Array:
			v = _fnv(item)
		else:
			v = int(item)
		h = (h ^ (v & 0xFFFFFFFF)) & 0xFFFFFFFF
		h = (h * 16777619) & 0xFFFFFFFF
	return h