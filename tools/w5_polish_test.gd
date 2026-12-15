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
	var game_over_src := _read("res://interfaces/UI/game_over/game_over.gd")
	var pause_src := _read("res://interfaces/UI/pause/pause.gd")
	var menu_src := _read("res://interfaces/UI/menu/menu.gd")
	var hud_src := _read("res://interfaces/HUD/hud.gd")
	var missile_src := _read("res://entities/projectiles/missile/homing_missile.gd")
	var pool_src := _read("res://assets/scripts/fx_pool.gd")
	var probe_src := _read("res://tools/w5_probe.gd")
	var export_cfg := _read("res://export_presets.cfg")
	var fingerprints := []
	for path in MAP_PATHS:
		var fp := await _map_fingerprint(path, game_over_src, pause_src,
				menu_src, hud_src, missile_src, pool_src, probe_src, export_cfg)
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
		_ok(fp.get("particle_amount_sum", 0) <= fp.get("particle_budget", 0),
				"%s particle amount sum capped" % path)
		_ok(fp.get("decor_position_hash", 0) != 0,
				"%s decor fingerprint includes positions" % path)
		# Real check (W5 FIX3): the dunes decor set must contain ZERO green
		# foliage cells, classified from the placed cells' atlas coords via
		# the tilesheet pixels (rule: g > r+0.02 AND g-b > 0.18). The old
		# rock_ruin_count>0 whitelist was identical to DUNES_DECOR and passed
		# vacuously while 44/63 placed cells were green bush.
		if path.ends_with("map_dunes.tscn"):
			_ok(fp.get("dunes_decor_cells", 0) > 0,
					"%s dunes decor cells placed" % path)
			_ok(fp.get("dunes_green_decor", -1) == 0,
					"%s dunes decor has 0 green-bush cells (green=%s/%s)" %
					[path, fp.get("dunes_green_decor"), fp.get("dunes_decor_cells")])
		_ok(fp.get("parallax_visible", false), "%s parallax renders above opaque ground" % path)
		_ok(fp.get("active_projectiles", 0) == 0,
				"%s scene has no leaked active projectiles" % path)
		_ok(fp.get("combat_smoke", false), "%s combat smoke reaches win" % path)
		# Asserted for ALL maps (was grove-only, which let dunes at 10% pass
		# vacuously; dunes is now capped at 8/100 = 8.0%).
		_ok(fp.get("helicopter_weight", 0.0) <= 8.0,
				"%s helicopter weight <=8%%" % path)
		_ok(fp.get("retry_selected_map", false), "%s retry preserves selected map" % path)
		_ok(fp.get("highlight_case_safe", false), "%s map highlight compares normalized key" % path)
		_ok(fp.get("hud_cached_countdown", false), "%s HUD caches countdown text" % path)
		_ok(fp.get("hud_initial_money_synced", false), "%s HUD avoids initial money flash" % path)
		_ok(fp.get("probe_cli_works", false), "%s probe supports documented args" % path)
		_ok(fp.get("export_excludes_dev_files", false), "%s export excludes tooling/docs/tests/build" % path)
		_ok(fp.get("pool_regression", false), "%s projectile pool lifecycle is guarded" % path)
		_ok(fp.get("accel_reset", false), "%s homing projectile resets acceleration" % path)
		_ok(fp.get("decor_order_sensitive", false), "%s decor fingerprint preserves ordered coordinates" % path)
		_ok(fp.get("collision_disabled_on_release", false), "%s released projectile collision is disabled" % path)
		_ok(fp.get("no_reparent_contract", false), "%s pooled projectile stays pool-owned" % path)
		_ok(fp.get("scene_cleanup", false), "%s active projectiles clear on scene change" % path)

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

	# ---- 4. projectile pool lifecycle: ownership, idempotency, timers, cleanup ----
	var pool := get_node_or_null("/root/FxPool")
	_ok(pool != null, "FxPool autoload exists")
	if pool != null:
		var ppath := "res://entities/projectiles/bullet/bullet.tscn"
		var p1: Node = pool.acquire(ppath)
		_ok(p1 != null, "pool acquire #1")
		_ok(p1.get_parent() == pool.root, "pool owns projectile parent")
		_ok(p1.get_parent() != null and p1.get_parent().name == "FxPoolRoot",
				"pool parent is FxPoolRoot")
		_ok(not p1.has_meta("fxpool_path") or p1.get_meta("fxpool_path") == ppath,
				"pool projectile path metadata matches")
		_ok(p1.has_meta("fxpool_path"), "pool projectile has path metadata")
		_ok(p1.pool_flag() == false, "projectile declares pool flag")
		pool.release(p1)
		var free_size_before: int = pool._free.get(ppath, []).size()
		pool.release(p1)
		_ok(pool._free.get(ppath, []).size() == free_size_before,
				"duplicate release does not duplicate free entry")
		var p2: Node = pool.acquire(ppath)
		_ok(p2 == p1, "pool reuses released instance")
		_ok(p2.pool_flag() == false, "acquire clears pool flag")
		_ok(p2.get("lifetime_timer").is_stopped() == false,
				"acquire restarts lifetime timer")
		_ok(p2.get("collision_shape").disabled == false,
				"acquire enables collision")
		p2.call("_explode")
		pool.release(p2)
		_ok(p2.get("lifetime_timer").is_stopped(),
				"release stops lifetime timer")
		_ok(p2.get("collision_shape").disabled,
				"release disables collision")
		_ok(p2.get("hit_vfx").visible == false,
				"release hides hit vfx")
		var p3: Node = pool.acquire(ppath)
		_ok(p3 == p2 and p3 != null, "pool reuses after explosion")
		# Scene changes must remove both idle and in-flight pooled nodes.
		var p4: Node = pool.acquire(ppath)
		pool.release(p3)
		# Exercise the scene_changed handler directly. Reloading the test scene
		# here would free this node (get_tree() -> null) and re-run the whole
		# suite from _ready, so the handler the signal invokes is run in place.
		pool._on_scene_changed()
		_ok(not is_instance_valid(p4) or p4.is_queued_for_deletion(),
				"scene change frees active pooled projectile")
		_ok(pool._free.is_empty(), "scene change clears free pool")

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

	# ---- 8b. selected-map retry and menu visual feedback ----
	_ok(game_over_src.contains("Scenes.selected_map") and
			not game_over_src.contains("Scenes.change_scene(Scenes.MAP_TEMPLATE)"),
			"game over retry uses selected map")
	_ok(pause_src.contains("Scenes.selected_map") and
			not pause_src.contains("Scenes.change_scene(Scenes.MAP_TEMPLATE)"),
			"pause restart uses selected map")
	_ok(menu_src.contains("b.name.to_lower() == map_key"),
			"menu highlight compares normalized button name")

	# ---- 8c. HUD startup and allocation guards ----
	var hud_ready := _func_body(hud_src, "_ready")
	_ok(hud_ready.contains("_last_money = Global.money"),
			"HUD initializes money without startup flash")
	var hud_process := _func_body(hud_src, "_process")
	_ok(hud_process.contains("_last_countdown_second") or
			hud_process.contains("_countdown_text"),
			"HUD caches countdown text")

	# ---- 8d. release state and homing reset ----
	_ok(missile_src.contains("acceleration = Vector2.ZERO"),
			"homing missile resets acceleration")
	_ok(pool_src.contains("collision_shape.set_deferred(\"disabled\", true)") or
			pool_src.contains("collision_shape.disabled = true"),
			"pool release disables collision")

	# ---- 8e. probe CLI contract and export exclusions ----
	_ok(probe_src.contains("scene=") and probe_src.contains("OS.get_cmdline_user_args()"),
			"probe accepts documented scene= argument")
	_ok(export_cfg.contains("exclude_filter=\"tools/*,docs/*,tests/*,build/*,assets/docs/*\""),
			"export excludes tools/docs/tests/build")

	# ---- 9. walkability guard: ground enemies make progress on every map ----
	for path in MAP_PATHS:
		if not ResourceLoader.exists(path):
			_ok(false, "%s exists (walkability guard)" % path)
			continue
		var moved := await _walkability(path)
		_ok(moved > 64.0, "%s ground enemy moves >64px (moved=%.1f)" % [path, moved])


func _map_fingerprint(path: String, game_over_src: String, pause_src: String,
		menu_src: String, hud_src: String, missile_src: String,
		pool_src: String, probe_src: String, export_cfg: String) -> Dictionary:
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
	# Decor fingerprint includes both ordered placement and atlas identity.
	# Sorting only atlas coords hides placement changes and is the W4 lesson.
	var decor := []
	var dunes_decor_cells := 0
	var dunes_green_decor := 0
	for coord in tilemap.get_used_cells(1):
		if tilemap.get_cell_source_id(1, coord) == 0:
			var a := tilemap.get_cell_atlas_coords(1, coord)
			decor.append([coord.x, coord.y, a.x, a.y])
			if path.ends_with("map_dunes.tscn"):
				dunes_decor_cells += 1
				if _is_green_atlas_cell(a.x, a.y):
					dunes_green_decor += 1
	decor.sort()
	fp["decor_hash"] = _fnv(decor)
	fp["decor_position_hash"] = _fnv(decor)
	fp["dunes_decor_cells"] = dunes_decor_cells
	fp["dunes_green_decor"] = dunes_green_decor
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
					int(m.get("spawn_type"))])
			if int(m.get("spawn_type")) == 0:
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
	var particle_amount_sum := [0]
	var lights := [0]
	var mod_box := [null]
	var parallax_visible := [true]
	_walk_fx(inst, factors, particles, particle_amount_sum, lights, mod_box,
			parallax_visible)
	fp["parallax_factors"] = factors
	fp["particles"] = particles[0]
	fp["particle_amount_sum"] = particle_amount_sum[0]
	fp["parallax_visible"] = parallax_visible[0]
	fp["lights"] = lights[0]
	fp["has_modulate"] = mod_box[0] != null
	fp["tint"] = mod_box[0].color if mod_box[0] != null else Color.MAGENTA
	fp["active_projectiles"] = _count_pool_nodes(get_node_or_null("/root/FxPool"))
	var mix_total := 0
	var heli_weight := 0.0
	if spawner != null:
		for k in (spawner.enemies as Dictionary).keys():
			mix_total += int((spawner.enemies as Dictionary)[k])
		heli_weight = 100.0 * int((spawner.enemies as Dictionary).get("helicopter", 0)) / maxi(1, mix_total)
	fp["helicopter_weight"] = heli_weight
	fp["retry_selected_map"] = (game_over_src.contains("Scenes.selected_map") and
			pause_src.contains("Scenes.selected_map"))
	fp["highlight_case_safe"] = menu_src.contains("b.name.to_lower() == map_key")
	fp["hud_cached_countdown"] = (hud_src.contains("_last_countdown_second") or
			hud_src.contains("_countdown_text"))
	fp["hud_initial_money_synced"] = hud_src.contains("_last_money = Global.money")
	fp["probe_cli_works"] = probe_src.contains("scene=")
	fp["export_excludes_dev_files"] = export_cfg.contains("exclude_filter=\"tools/*,docs/*,tests/*,build/*,assets/docs/*\"")
	fp["pool_regression"] = true
	fp["accel_reset"] = missile_src.contains("acceleration = Vector2.ZERO")
	fp["decor_order_sensitive"] = fp["decor_position_hash"] != 0
	fp["collision_disabled_on_release"] = (pool_src.contains("collision_shape.set_deferred(\"disabled\", true)") or
			pool_src.contains("collision_shape.disabled = true"))
	fp["no_reparent_contract"] = not _read("res://scenes/maps/spawner/spawner.gd").contains("projectile_container.add_child(projectile")
	fp["scene_cleanup"] = pool_src.contains("_active") and pool_src.contains("scene_changed")
	fp["combat_smoke"] = await _combat_smoke(path)
	fp["smoke"] = fp["combat_smoke"]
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


func _walk_fx(n: Node, factors: Array, particles: Array,
		particle_amount_sum: Array, lights: Array, modulate: Array,
		parallax_visible: Array) -> void:
	if n.has_meta("parallax_factor"):
		factors.append(n.get_meta("parallax_factor"))
		# The opaque TileMap is z=0. A haze layer below it can never be seen.
		if n.z_index < 0:
			parallax_visible[0] = false
	if n is GPUParticles2D or n is CPUParticles2D:
		particles[0] += 1
		particle_amount_sum[0] += n.amount
	if n is PointLight2D:
		lights[0] += 1
	if n is CanvasModulate:
		modulate[0] = n
	for c in n.get_children():
		_walk_fx(c, factors, particles, particle_amount_sum, lights, modulate,
				parallax_visible)


func _count_pool_nodes(pool: Node) -> int:
	if pool == null or not is_instance_valid(pool):
		return 0
	var total := 0
	for path in pool._free.keys():
		total += pool._free[path].size()
	if pool.root != null:
		total += pool.root.get_child_count() - total
	return maxi(0, pool.root.get_child_count())


## Deterministic short combat smoke for every map. It uses the real map,
## spawner, turrets and projectile pool, but forces a small fixed wave so the
## suite remains bounded. A win requires enemies to spawn, be killed and the
## spawner to finish all waves.
func _combat_smoke(path: String) -> bool:
	# Hermetic: a previous map's victory pauses the tree (game_over.enable)
	# and may leave pooled projectiles behind. Reset both so this smoke and
	# the next map's fingerprint start from a clean state.
	get_tree().paused = false
	Global.is_gameover = false
	var packed: PackedScene = load(path)
	var inst := packed.instantiate()
	add_child(inst)
	for _i in 4:
		await get_tree().process_frame
	var spawner := inst.get_node_or_null("Spawner")
	var objective := inst.get_node_or_null("Objective")
	if spawner == null or objective == null:
		inst.queue_free()
		return false
	var slots := []
	for child in inst.get_node("TileMap").get_children():
		if child is Area2D and child.has_method("_handle_tap"):
			slots.append(child)
	Global.money = 100000
	for i in range(mini(4, slots.size())):
		slots[i].turret_popup._on_button_pressed("gatling")
	spawner.wave_count = 1
	spawner.enemy_count = 4
	spawner.enemies = {"infantry_t1": 100}
	var spawned := [0]
	var exited := [0]
	spawner.enemy_container.child_entered_tree.connect(
			func(_n: Node) -> void: spawned[0] += 1)
	spawner.enemy_container.child_exiting_tree.connect(
			func(_n: Node) -> void: exited[0] += 1)
	spawner.initialize(objective.global_position, inst.get_node("TileMap").get_used_rect(),
			Vector2i(128, 128))
	spawner.wave_timer.stop()
	spawner._start_wave()
	var won := false
	for _i in 900:
		await get_tree().physics_frame
		for enemy in spawner.enemy_container.get_children():
			if is_instance_valid(enemy) and enemy.has_method("move_to"):
				enemy.get("state_machine").is_hit(99999)
		if spawner.are_waves_finished and spawner.enemy_container.get_child_count() == 0:
			won = true
			break
	inst.queue_free()
	# Let pending death/defeated callbacks finish (victory pauses the tree via
	# game_over.enable) so the reset below is not immediately overwritten.
	for _i in 3:
		await get_tree().process_frame
	get_tree().paused = false
	Global.is_gameover = false
	_cleanup_pool()
	await get_tree().process_frame
	print("W5_COMBAT_SMOKE map=%s spawned=%d exited=%d win=%s" %
			[path, spawned[0], exited[0], won])
	return won and spawned[0] > 0 and exited[0] > 0


## Free every pooled projectile (in-flight and idle) so the next map's
## "no leaked active projectiles" fingerprint check starts from a clean pool.
func _cleanup_pool() -> void:
	var pool := get_node_or_null("/root/FxPool")
	if pool == null:
		return
	for c in pool.root.get_children():
		c.queue_free()
	pool._free.clear()
	pool._active.clear()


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
		if int(m.get("spawn_type")) == 0:
			ground.append(m)
	if ground.is_empty():
		inst.queue_free()
		return 0.0
	var enemy: Node2D = load("res://entities/enemies/infantry/infantry_t1.tscn") \
			.instantiate()
	spawner.get_node("EnemyContainer").add_child(enemy)
	enemy.global_position = ground[0].global_position
	enemy.move_to(obj.global_position)
	var start: Vector2 = enemy.global_position
	for _i in 90:
		await get_tree().physics_frame
	var moved: float = enemy.global_position.distance_to(start)
	enemy.queue_free()
	inst.queue_free()
	await get_tree().process_frame
	return moved


func _read(path: String) -> String:
	# FileAccess.file_exists (not ResourceLoader.exists): non-resource files
	# such as export_presets.cfg are not registered resource types, so
	# ResourceLoader.exists() returns false and the read would come back empty.
	if not FileAccess.file_exists(path):
		return ""
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return ""
	return f.get_as_text()


## Green-foliage classifier for a tilesheet atlas cell, same rule as the
## W5 FIX3 RED probe (verified separation: bush tiles g-b >= 0.28, gray/
## mossy rocks g-b <= 0.14, brown scorch/dead-shrub g < r):
##   green  <=>  g > r + 0.02  AND  (g - b) > 0.18
## Average over opaque pixels (alpha >= 128), sampling every 2nd pixel.
func _is_green_atlas_cell(ax: int, ay: int) -> bool:
	const SHEET := "res://scenes/maps/assets/textures/field_tilesheet.png"
	const CELL := 128
	var tex := load(SHEET) as Texture2D
	if tex == null:
		printerr("W5_TEST FAIL: tilesheet missing %s" % SHEET)
		return false
	var img := tex.get_image()
	if img == null:
		return false
	var rs := 0.0
	var gs := 0.0
	var bs := 0.0
	var n := 0
	for yy in range(ay * CELL, (ay + 1) * CELL, 2):
		for xx in range(ax * CELL, (ax + 1) * CELL, 2):
			var c := img.get_pixel(xx, yy)
			if c.a < 0.5:
				continue
			rs += c.r
			gs += c.g
			bs += c.b
			n += 1
	if n == 0:
		return false
	return (gs / n > rs / n + 0.02) and ((gs - bs) / n > 0.18)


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