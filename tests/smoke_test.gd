extends SceneTree
## Integration checks use a separate profile. Omit --headless for UI captures.

const GameScene := preload("res://scenes/main.tscn")
var checks := 0
var failures := 0
var game: Node2D
var test_path := "user://starling-smoke-%d.cfg" % OS.get_process_id()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var legacy := ConfigFile.new()
	legacy.set_value("mission", "best", 1234)
	legacy.save(test_path)
	game = GameScene.instantiate()
	game.profile.path = test_path
	game.auto_pause = false
	root.add_child(game)
	await process_frame
	game.profile.muted = true
	game.sound.muted = true
	_check(game.state == "menu" and game.profile.best == 1234, "Title screen loads an existing legacy best score")
	await _capture("roost")
	_test_meta()
	_test_rules()
	game.rng.seed = 20261030
	await _click_button(game.hud.screens.button)
	_freeze_hazards()
	await physics_frame
	_check(game.state == "running" and _cores().size() == 8, "A routed mouse click launches sector one with eight cores")
	_check(game.pilot.health == 3 and game.pilot.active, "New expedition starts with a fresh ship")
	var start: Vector2 = game.pilot.position
	Input.action_press("move_right")
	await create_timer(0.15).timeout
	Input.action_release("move_right")
	_check(game.pilot.position.x > start.x + 10, "Movement input advances the ship")
	game.pilot.position.x = 5000
	await _physics_steps()
	_check(game.pilot.position.x <= 1222, "Ship stays inside the arena")
	game.pilot.position = Vector2(300, 400)
	await _action("dash")
	_check(game.pilot.dash_remaining > 0 and game.pilot.cooldown > 0, "Dash input activates the ability and recharge")
	game.pilot.hit()
	_check(game.pilot.health == 3, "Dash protects the hull")
	await create_timer(0.23).timeout
	await _action("dash")
	_check(game.pilot.dash_remaining == 0, "An uncharged dash cannot be activated again")
	game.pilot.position = Vector2(300, 400)
	var rock: Debris = _actors("Debris")[0]
	rock.position = Vector2(365, 400)
	var core: SalvageCore = _cores()[0]
	core.position = Vector2(440, 400)
	await _action("pulse")
	_check(game.pilot.pulse_cooldown > 0 and rock.velocity.length() > 200 and core.pull_boost > 0, "Pulse scatters debris and pulls nearby cargo")
	await _capture("pulse")
	await create_timer(0.4).timeout
	rock.position = game.pilot.position
	rock.velocity = Vector2.ZERO
	rock.set_physics_process(true)
	await create_timer(0.08).timeout
	_check(game.pilot.health == 2, "A real debris overlap damages the hull")
	game.pilot.hit()
	_check(game.pilot.health == 2, "Recovery shield prevents repeated damage")
	var before_shatter: int = game.run.score
	var shatters := [0]
	rock.shattered.connect(func(_point: Vector2) -> void: shatters[0] += 1)
	game.pilot.dash_remaining = 0.15
	await _physics_steps()
	_check(not is_instance_valid(rock) and shatters[0] == 1 and game.run.score >= before_shatter + 75, "Dashing through debris destroys it and awards points once")
	await _key(KEY_P)
	var frozen_time: float = game.time_left
	var frozen_position: Vector2 = game.pilot.position
	var frozen_pulse: float = game.pilot.pulse_cooldown
	var frozen_chain: float = game.run.chain_left
	await create_timer(0.08).timeout
	_check(game.state == "paused" and game.time_left == frozen_time and game.pilot.position == frozen_position and game.pilot.pulse_cooldown == frozen_pulse and game.run.chain_left == frozen_chain, "Keyboard pause freezes the entire simulation")
	await _capture("pause")
	await _key(KEY_ESCAPE)
	_check(game.state == "running" and game.pilot.active, "Escape resumes gameplay")
	game.auto_pause = true
	game._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	game.auto_pause = false
	_check(game.state == "paused", "Switching away from the game automatically pauses it")
	var logical_enter := InputEventKey.new()
	logical_enter.keycode = KEY_ENTER
	logical_enter.pressed = true
	Input.parse_input_event(logical_enter)
	await process_frame
	logical_enter = logical_enter.duplicate()
	logical_enter.pressed = false
	Input.parse_input_event(logical_enter)
	await process_frame
	_check(game.state == "running", "Logical-only Enter events resume the game")
	game.start_mission()
	_freeze_hazards()
	game.pilot.invulnerability = 999
	var first_two := _cores().slice(0, 2)
	for item in first_two:
		game.pilot.position = item.position
		await create_timer(0.05).timeout
	_check(game.run.cargo == 2 and game.run.banked == 0, "Collected cargo remains aboard until docked")
	game.pilot.position = game.BEACON
	await create_timer(0.18).timeout
	_check(game.dock_progress > 0 and game.run.cargo == 2, "Docking visibly takes time")
	game.pilot.position += Vector2(110, 0)
	await process_frame
	await process_frame
	_check(game.dock_progress == 0, "Leaving the dock cancels delivery progress")
	await _dock()
	_check(game.run.banked == 2 and game.run.cargo == 0 and game.state == "running", "Partial delivery banks cargo without ending the sector")
	await _collect_all()
	_check(game.run.banked + game.run.cargo == 8 and game.state == "running", "Every core is collected once and returning home is still required")
	game.pilot.health = 1
	_prepare_offer("hull")
	await _dock()
	_check(game.state == "upgrade" and not game.pilot.active and game.run.last_bonus > 0, "Sector delivery stops play and offers upgrades with a landing bonus")
	await _capture("upgrades")
	var sector_score: int = game.run.score
	await _key(KEY_ENTER)
	game.choose_upgrade("invalid")
	_check(game.state == "upgrade" and game.run.sector_index == 0, "Enter and invalid choices cannot skip an upgrade")
	var drafted: Array = game.run.upgrade_offers()
	game.profile.scrap = 170
	await _key(KEY_R)
	var rerolled: Array = game.run.upgrade_offers()
	_check(game.state == "upgrade" and game.profile.scrap == 120 and rerolled.any(func(id: String) -> bool: return not id in drafted), "R rerolls the draft for 50 Scrap and deals the card left out (%s → %s)" % [drafted, rerolled])
	var reroll_buttons: Array = game.hud.screens.upgrades_root.find_children("*", "Button", true, false).filter(func(n: Node) -> bool: return "REROLL" in n.text)
	_check(not reroll_buttons.is_empty(), "The upgrade screen offers a reroll button")
	if not reroll_buttons.is_empty():
		await _click_button(reroll_buttons[0])
	var redrawn: Array = game.run.upgrade_offers()
	_check(game.profile.scrap == 20 and redrawn != rerolled, "The reroll button deals again for 100 Scrap, double the first")
	await _key(KEY_R)
	_check(game.profile.scrap == 20 and game.run.upgrade_offers() == redrawn and game.state == "upgrade", "A third reroll costs 200, so 20 Scrap is refused")
	game.profile.scrap = 0
	_prepare_offer("hull")
	await _key(KEY_1 + game.run.upgrade_offers().find("hull"))
	_freeze_hazards()
	_check(game.state == "running" and game.run.sector_index == 1 and game.run.score == sector_score and game.run.upgrades.hull == 1, "Keyboard upgrade choice advances the expedition and preserves score")
	_check(game.pilot.max_health == 4 and game.pilot.health == 3, "Hull upgrade adds capacity and repairs damage at the jump")
	_check(_actors("SentryDrone").size() == 2 and _cores().size() == 10, "Sector two introduces sentries and a larger quota")
	game.pilot.invulnerability = 999
	var drone: SentryDrone = _actors("SentryDrone")[0]
	game.pilot.position = drone.position + Vector2(70, 0)
	await _action("pulse")
	_check(drone.stunned > 3.5, "Ion pulse stuns a nearby sentry")
	drone.stunned = 0
	drone.cycle = 0
	drone.set_physics_process(true)
	await _physics_steps()
	_check(drone.windup > 0 and drone.charging == 0, "Sentry warns before committing to a lunge")
	var locked: Vector2 = drone.heading
	game.pilot.position += Vector2(0, 100)
	await create_timer(0.12).timeout
	_check(drone.heading == locked, "Sentry locks its direction so the attack can be dodged")
	await _capture("sentries")
	await create_timer(1.05).timeout
	_check(drone.charging > 0, "Warned sentry attack becomes a charge")
	drone.set_physics_process(false)
	await _collect_all()
	_prepare_offer("pulse")
	await _dock()
	_check(game.state == "upgrade", "Second sector reaches the next upgrade dock")
	_check(game.run.reroll_cost() == 50, "Reroll prices reset to 50 at the next dock")
	await _key(KEY_1 + game.run.upgrade_offers().find("pulse"))
	_freeze_hazards()
	_check(game.run.sector_index == 2 and game.run.upgrades.pulse == 1 and game.pilot.pulse_radius == 265 and game.pilot.pulse_cooldown_max == 6, "Ion resonator applies its range and recharge improvements")
	_check(_cores().size() == 12 and _actors("MeteorStorm").size() == 1, "Final sector includes twelve cores and a meteor storm")
	var storm: MeteorStorm = _actors("MeteorStorm")[0]
	storm.begin_warning()
	_check(storm.warning > 0 and storm.flight == 0, "Meteor lane warns before becoming dangerous")
	await _capture("storm-warning")
	storm.set_physics_process(true)
	game.pilot.position = game.BEACON
	await create_timer(1.7).timeout
	_check(storm.flight > 0 and game.pilot.health > 0, "Warned meteor crosses its lane while the home dock stays safe")
	game.pilot.invulnerability = 999
	game.pilot.position = storm.meteor_position + Vector2(0, 65)
	await _action("pulse")
	_check(storm.flight == 0, "Pulse deflects a nearby live meteor")
	storm.set_physics_process(false)
	await _collect_all()
	await _dock()
	_check(game.state == "won" and game.run.total_banked == 30 and not game.pilot.active, "Full three-sector expedition banks thirty cores and wins")
	_check(game.profile.victories == 1 and game.profile.runs == 1 and game.profile.best == game.run.score and game.profile.owns("charts"), "Victory updates local expedition records")
	var rank: String = game.run.rank()
	var rank_scrap: int = {"S": 150, "A": 100, "B": 50, "C": 0}[rank]
	var shown: String = game.hud.screens.description.text
	_check(game.profile.last_scrap == 510 + rank_scrap and (rank == "C" or "RANK %s +%d" % [rank, rank_scrap] in shown), "A rank %s Survey win pays 510 + %d Scrap and the results say why (got %d: %s)" % [rank, rank_scrap, game.profile.last_scrap, shown.replace("\n", " / ")])
	var loaded := FlightProfile.new()
	loaded.path = test_path
	loaded.load_profile()
	_check(loaded.best == game.run.score and loaded.victories == 1 and loaded.muted, "Best score, victories, and settings persist across profile reloads")
	await _capture("victory")
	await _key(KEY_R)
	_freeze_hazards()
	_check(game.run.sector_index == 0 and game.run.score == 0 and game.pilot.health == 3 and game.run.upgrades.hull == 0 and game.run.total_banked == 0, "Restart clears the expedition and temporary upgrades")
	await _capture("gameplay")
	await _key(KEY_F2)
	game.shake = 6
	await process_frame
	_check(game.profile.reduced_motion and game.stage.position == Vector2.ZERO, "Reduced-motion option disables camera shake")
	if DisplayServer.get_name() != "headless":
		root.size = Vector2i(960, 600)
		await _capture("small-window")
	game.time_left = 0.001
	await create_timer(0.03).timeout
	_check(game.state == "lost" and game.profile.runs == 2, "An expired clock ends and records the run exactly once")
	game.start_mission()
	_freeze_hazards()
	for i in 3:
		game.pilot.invulnerability = 0
		game.pilot.hit()
	_check(game.state == "lost" and game.pilot.health == 0 and game.profile.runs == 3, "Three unshielded hits end a fresh expedition")
	await _capture("loss")
	game.start_mission()
	await _key(KEY_P)
	game.hud.screens.secondary.pressed.emit()
	_check(game.state == "lost" and game.profile.runs == 4, "Ending an expedition from pause returns to a result screen")
	await _test_expansion()
	game.queue_free()
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(test_path))
	print("STARLING EXPEDITION TEST: %d/%d checks passed" % [checks - failures, checks])
	quit(1 if failures else 0)


func _test_rules() -> void:
	var expedition := Expedition.new()
	var points := 0
	for i in 9:
		points += expedition.collect()
	_check(expedition.multiplier() == 4 and expedition.peak_multiplier == 4 and points > 900, "Linked pickups grow to a capped x4 multiplier")
	expedition.tick(Expedition.CHAIN_WINDOW + 0.1)
	_check(expedition.chain == 0 and expedition.multiplier() == 1, "An expired chain returns the multiplier to x1")
	expedition.bank_cargo()
	var offered := expedition.upgrade_offers()
	var chosen := offered[0]
	_check(expedition.advance(chosen) and chosen in expedition.upgrade_offers(), "The next dock offers specialization of the chosen build")
	var configured := Pilot.new()
	configured.configure({"magnet": 2, "dash": 2, "hull": 2, "pulse": 2}, 99)
	_check(configured.max_health == 5 and configured.health == 5 and configured.magnet_radius == 175 and configured.cooldown_max < 0.8 and configured.speed_multiplier > 1.1, "Stacked upgrade builds apply and clamp hull correctly")
	configured.free()


func _freeze_hazards() -> void:
	for actor in game.world.get_children():
		if actor is Debris or actor is SentryDrone or actor is MeteorStorm:
			actor.set_physics_process(false)


func _actors(type: String) -> Array:
	var result: Array = []
	for actor in game.world.get_children():
		if (type == "Debris" and actor is Debris) or (type == "SentryDrone" and actor is SentryDrone) or (type == "MeteorStorm" and actor is MeteorStorm):
			result.append(actor)
	return result


func _cores() -> Array[SalvageCore]:
	var result: Array[SalvageCore] = []
	for actor in game.world.get_children():
		if actor is SalvageCore and not actor.taken:
			result.append(actor)
	return result


func _collect_all() -> void:
	game.pilot.invulnerability = 999
	for item in _cores():
		if is_instance_valid(item):
			game.pilot.position = item.position
			await create_timer(0.05).timeout
	_freeze_hazards()


func _dock() -> void:
	game.pilot.velocity = Vector2.ZERO
	game.pilot.position = game.BEACON
	await create_timer(game.run.bank_seconds() + 0.08).timeout


func _physics_steps() -> void:
	await physics_frame
	await physics_frame


func _action(action: String) -> void:
	Input.action_press(action)
	await _physics_steps()
	Input.action_release(action)


func _key(code: int) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = true
	Input.parse_input_event(event)
	await process_frame
	event = event.duplicate()
	event.pressed = false
	Input.parse_input_event(event)
	await process_frame


func _click_button(button: Button) -> void:
	# parse_input_event receives window coordinates, including viewport scaling.
	var point := root.get_final_transform() * button.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	Input.parse_input_event(motion)
	await process_frame
	var event := InputEventMouseButton.new()
	event.position = point
	event.global_position = point
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	Input.parse_input_event(event)
	await process_frame
	event = event.duplicate()
	event.pressed = false
	Input.parse_input_event(event)
	await process_frame


func _check(condition: bool, message: String) -> void:
	checks += 1
	if condition:
		print("PASS: " + message)
	else:
		failures += 1
		push_error("FAIL: " + message)


func _capture(label: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	for i in 3:
		await process_frame
		RenderingServer.force_draw()
	# macOS can stop normal draws for an occluded window; force this capture.
	RenderingServer.force_draw()
	var path := "/tmp/starling-v2-%s.png" % label
	root.get_texture().get_image().save_png(path)
	print("SCREENSHOT: " + path)


func _prepare_offer(id: String) -> void:
	for seed_value in 100:
		game.run.rng.seed = seed_value
		game.run.cached_offers.clear()
		if id in game.run.upgrade_offers():
			return


func _test_meta() -> void:
	var cli_output: Array = []
	var exit_code := OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", "tests/preview_flag.gd", "--", "--unlock-all"], cli_output, true)
	_check(exit_code == 0 and "PREVIEW FLAG: PASS" in str(cli_output), "The actual --unlock-all CLI flag isolates the save in a child engine process")
	var p := FlightProfile.new()
	p.path = test_path + "-meta"
	_check(p.payout(30, 3, true, "survey") == 510 and p.payout(5, 0, false, "survey") == 40, "Scrap pays the exact Survey win and early-loss formulas")
	_check(p.payout(42, 4, true, "deep") == 808, "Deep Orbit applies its 1.25 payout multiplier with nearest-integer rounding")
	var ranked := []
	for rank in ["S", "A", "B", "C"]:
		ranked.append(p.payout(30, 3, true, "survey", rank))
	_check(ranked == [660, 610, 560, 510] and p.payout(42, 4, true, "deep", "S") == 995, "Rank S / A / B adds 150 / 100 / 50 Scrap before the route multiplier (got %s)" % [ranked])
	_check(p.payout(42, 4, true, "deep", "C", 0.3) == 1050 and p.payout(42, 4, true, "deep", "S", 1.2) == 2189 and p.payout(42, 4, false, "deep", "C", 1.2) == 620, "Contract bonuses multiply a Deep Orbit victory's Scrap and skip losses")
	_check(not p.purchase("chain") and not p.purchase("missing"), "Unaffordable and unknown purchases are rejected")
	p.scrap = 1000
	_check(p.purchase("chain") and p.scrap == 880 and not p.purchase("chain"), "Purchasing deducts the cost exactly once")
	var loaded := FlightProfile.new()
	loaded.path = p.path
	loaded.load_profile()
	_check(loaded.scrap == 880 and loaded.owns("chain"), "Workshop balance and ownership survive reload")
	_check(not p.purchase("broker2") and p.purchase("broker1") and p.purchase("broker2") and p.broker_level() == 2 and p.payout(30, 3, true, "survey") == 663, "Broker levels require their predecessor and multiply Scrap correctly")
	_check(p.payout(30, 3, true, "survey", "A") == 793, "Broker multiplies rank Scrap too (got %d)" % p.payout(30, 3, true, "survey", "A"))
	var legacy_winner := ConfigFile.new()
	legacy_winner.set_value("mission", "victories", 2)
	legacy_winner.save(p.path)
	loaded.load_profile()
	_check(loaded.victories == 2 and loaded.owns("charts"), "Legacy Survey victories receive their free Deep Orbit Charts")
	var licenses := FlightProfile.new()
	licenses.path = test_path + "-licenses"
	licenses.scrap = 5000
	var needs_charts := not licenses.can_buy("storm") and not licenses.purchase("heavy")
	licenses.purchase("charts")
	var workshop_total := 0
	for id in FlightProfile.ITEMS:
		workshop_total += int(FlightProfile.ITEMS[id].cost)
	_check(needs_charts and licenses.purchase("storm") and licenses.scrap == 4450 and workshop_total == 3960, "Contract licenses need Charts first and the Workshop totals 3,960 Scrap (got %d)" % workshop_total)
	licenses.toggle_contract("silent")
	licenses.toggle_contract("storm")
	var picked := licenses.selected_contracts.duplicate()
	licenses.toggle_contract("storm")
	licenses.toggle_contract("storm")
	var reloaded := FlightProfile.new()
	reloaded.path = licenses.path
	reloaded.load_profile()
	_check(picked == ["storm"] and reloaded.selected_contracts == ["storm"], "Only licensed contracts toggle, and the selection survives reload (%s / %s)" % [picked, reloaded.selected_contracts])
	licenses.record_run(22000, true, "deep", 42, 4, "S", ["storm", "heavy"])
	var contract_pay := licenses.last_scrap
	licenses.record_run(5000, false, "deep", 10, 1, "C", ["silent"])
	reloaded.load_profile()
	_check(contract_pay == 1791 and licenses.last_scrap == 150 and reloaded.contract_wins == {"storm": 1, "silent": 0, "heavy": 1}, "A Deep win under Storm and Heavy pays +80%% and counts both; a loss counts none (paid %d, wins %s)" % [contract_pay, reloaded.contract_wins])
	var messy := ConfigFile.new()
	messy.set_value("workshop", "owned", ["charts", "heavy"])
	messy.set_value("settings", "contracts", ["heavy", "heavy", "storm", "bogus", 42])
	messy.set_value("mission", "contract_wins", {"heavy": 2, "storm": -1, "silent": "x", "bogus": 5})
	messy.save(licenses.path)
	reloaded.load_profile()
	var tidy := reloaded.selected_contracts == ["heavy"] and reloaded.contract_wins == {"storm": 0, "silent": 0, "heavy": 2}
	messy.set_value("settings", "contracts", 42)
	messy.set_value("mission", "contract_wins", "broken")
	messy.save(licenses.path)
	reloaded.load_profile()
	_check(tidy and reloaded.selected_contracts.is_empty() and reloaded.contract_wins == {"storm": 0, "silent": 0, "heavy": 0}, "Malformed contract saves keep only licensed, known, unique picks and whole win counts")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(licenses.path))
	var heavy_run := Expedition.new()
	heavy_run.route = "deep"
	heavy_run.contracts.assign(["heavy"])
	var heavy_quotas := []
	for i in 4:
		heavy_run.sector_index = i
		heavy_quotas.append(heavy_run.quota())
	var survey_heavy := Expedition.new()
	survey_heavy.contracts.assign(["heavy"])
	_check(heavy_quotas == [14, 15, 17, 18] and heavy_run.loose_cores() == 9 and heavy_run.sector_seconds() == 95.0 and survey_heavy.quota() == 8, "Heavy Haul raises Deep quotas and the Leviathan's loose cores by half, rounded up, adds 15s, and leaves Survey alone (%s)" % [heavy_quotas])
	var silent_profile := FlightProfile.new()
	silent_profile.owned.assign(FlightProfile.ITEMS.keys())
	silent_profile.selected_route = "deep"
	silent_profile.selected_contracts.assign(["silent"])
	var silenced := true
	for seed_value in 60:
		var quiet := Expedition.new()
		quiet.configure(silent_profile, seed_value)
		var quiet_deal := quiet.upgrade_offers()
		silenced = silenced and not quiet.pulse_allowed() and int(quiet.upgrades.pulse) + int(quiet.upgrades.overdrive) == 0 and not "pulse" in quiet_deal and not "overdrive" in quiet_deal
	_check(silenced, "Silent Running removes the pulse and keeps Ion Resonator and Overdrive out of the draft and the Launch Rig across 60 seeds")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(p.path))
	_check(game.profile.scrap == 0 and game.profile.owned.is_empty() and not game.profile.view_3d, "Legacy saves without meta keys load safe defaults")
	var rig_profile := FlightProfile.new()
	rig_profile.owned.assign(FlightProfile.ITEMS.keys())
	var a := Expedition.new()
	var b := Expedition.new()
	a.configure(rig_profile, 571)
	b.configure(rig_profile, 571)
	_check(a.upgrades == b.upgrades and a.upgrades.values().count(1) == 1, "Launch Rig seeds one random unlocked card deterministically")
	_check(a.upgrade_offers() == b.upgrade_offers() and a.upgrade_offers() == a.upgrade_offers(), "Fixed seeds produce stable deterministic offers")
	var distinct := true
	var owned_rule := true
	var locked_rule := true
	for seed_value in 80:
		var draft := Expedition.new()
		draft.rng.seed = seed_value
		draft.upgrades.dash = 1
		var offers := draft.upgrade_offers()
		distinct = distinct and offers.size() == 3 and offers[0] != offers[1] and offers[0] != offers[2] and offers[1] != offers[2]
		owned_rule = owned_rule and "dash" in offers
		for id in offers:
			locked_rule = locked_rule and id in ["magnet", "dash", "hull", "pulse"]
		draft.upgrades.dash = 2
		draft.cached_offers.clear()
		locked_rule = locked_rule and not "dash" in draft.upgrade_offers()
	_check(distinct and owned_rule and locked_rule, "Drafts are distinct, include an owned card when possible, exclude locked and maxed cards across 80 seeds")
	var wide := Expedition.new()
	wide.rng.seed = 7
	wide.unlocked.assign(Expedition.UPGRADES.keys())
	var on_table := wide.upgrade_offers()
	var redealt := wide.reroll_offers()
	_check(redealt.size() == 3 and redealt.all(func(id: String) -> bool: return not id in on_table) and wide.reroll_cost() == 100, "With ten cards a reroll deals three unseen cards and doubles the next price (%s → %s)" % [on_table, redealt])
	var narrow := Expedition.new()
	narrow.rng.seed = 7
	var first_deal := narrow.upgrade_offers()
	var left_out: Array = narrow.unlocked.filter(func(id: String) -> bool: return not id in first_deal)
	var second_deal := narrow.reroll_offers()
	_check(second_deal.size() == 3 and left_out.size() == 1 and left_out[0] in second_deal, "With four cards a reroll deals the card left out and tops up from the rest (%s → %s)" % [first_deal, second_deal])
	var capped := Expedition.new()
	capped.upgrades.dash = 2
	capped.upgrade_offers()
	_check(narrow.can_reroll() and not capped.can_reroll(), "No reroll is sold when every eligible card is already on the table")
	var cards := Expedition.new()
	cards.upgrades.chain = 2
	for i in 12:
		cards.collect()
	_check(cards.chain_window() == 7.5 and cards.multiplier() == 5, "Chain Battery extends the window and unlocks x5 at level two")
	cards.upgrades.ballast = 2
	cards.upgrades.chrono = 2
	_check(is_equal_approx(cards.bank_seconds(), 0.3) and cards.sector_seconds() == 81, "Ballast reduces bank time per level and Chronometer extends sector clocks")
	cards.upgrades.overdrive = 2
	cards.chain = 3
	var early_pulse := cards.free_pulse_due()
	cards.collect()
	_check(not early_pulse and cards.free_pulse_due(), "Overdrive level two waits for the fourth linked pickup")
	for id in FlightProfile.FRAMES:
		var ship := Pilot.new()
		ship.configure(cards.upgrades, 99, id)
		var data: Dictionary = FlightProfile.FRAMES[id]
		_check(ship.max_health == data.hull and ship.health == data.hull and ship.speed_multiplier == data.speed and ship.cooldown_max == data.recharge and ship.magnet_radius == data.magnet and ship.hit_radius == data.radius, "%s applies every frame stat" % id.to_upper())
		ship.configure({"ram": 2, "ballast": 1}, 99, id, true)
		_check(ship.max_health == int(data.hull) + 1 and is_equal_approx(ship.dash_duration, 0.38) and ship.cargo_drag == 0, "%s combines permanent plating, Ram immunity and Ballast drag removal" % id.to_upper())
		ship.free()
	var heavy := Pilot.new()
	heavy.configure({}, 4, "albatross")
	_check(heavy.cargo_drag == 0.5, "Albatross halves cargo slowdown")
	heavy.free()
	cards.route = "deep"
	var ranks := []
	for score in [22000, 21999, 17000, 16999, 12000, 11999]:
		cards.score = score
		ranks.append(cards.rank())
	_check(ranks == ["S", "A", "A", "B", "B", "C"], "Deep Orbit ranks S at 22,000, A at 17,000 and B at 12,000 (got %s)" % [ranks])
	var survey_haul := Expedition.new()
	survey_haul.cargo = 7
	survey_haul.bank_cargo()
	var deep_haul := Expedition.new()
	deep_haul.route = "deep"
	deep_haul.cargo = 7
	deep_haul.bank_cargo()
	_check(survey_haul.score == 7 * 50 and deep_haul.score == 7 * 200, "Deep Orbit pays the haul multiplier while Survey keeps a flat 50 per core (survey %d, deep %d)" % [survey_haul.score, deep_haul.score])


func _daily_setup(date: String) -> Dictionary:
	game.start_mission(date)
	var positions := []
	if game.run.route == "deep":
		for actor in game.flight.actors.get_children():
			if actor is FlightCore:
				positions.append(actor.position)
	else:
		for core in _cores():
			positions.append(core.position)
	var offers: Array = game.run.upgrade_offers()
	game.return_to_roost()
	return {"cores": positions, "draft": offers}


func _test_expansion() -> void:
	if DisplayServer.get_name() != "headless":
		root.size = Vector2i(1280, 800)
	game.return_to_roost()
	await _key(KEY_B)
	_check(game.hud.screens.hub_section == "workshop", "Keyboard opens the Workshop")
	game.profile.scrap = 5000
	game.hud.screens.workshop_index = FlightProfile.ITEMS.keys().find("kestrel")
	game._show_screen()
	await _key(KEY_SPACE)
	_check(game.profile.owns("kestrel") and game.profile.scrap == 4700, "Keyboard buys the selected Workshop item")
	game.hud.screens.workshop_index = FlightProfile.ITEMS.keys().find("wing")
	game._show_screen()
	await _click_button(game.hud.screens.hub_root.get_children().filter(func(n: Node) -> bool: return n is Button and "BUY" in n.text)[0])
	_check(game.profile.owns("wing"), "Mouse purchases a Workshop schematic")
	game.hud.screens.workshop_index = FlightProfile.ITEMS.keys().find("broker2")
	game._show_screen()
	var gated: Array = game.hud.screens.hub_root.get_children().filter(func(n: Node) -> bool: return n is Button and "REQUIRES SCRAP BROKER I" in n.text)
	_check(gated.size() == 1 and gated[0].disabled, "A Workshop item says which purchase it needs first")
	await _capture("workshop")
	await _key(KEY_L)
	await _key(KEY_F)
	_check(game.profile.selected_frame == "kestrel", "Keyboard cycles to the unlocked Kestrel frame")
	await process_frame
	var kestrel_module := ModelAssets.part(game.presenter.station, "Module_Kestrel")
	var fabricator_module := ModelAssets.part(game.presenter.station, "Module_Fabricator")
	var albatross_module := ModelAssets.part(game.presenter.station, "Module_Albatross")
	_check(kestrel_module != null and kestrel_module.visible and fabricator_module != null and fabricator_module.visible and albatross_module != null and not albatross_module.visible, "Purchased frame and schematic reveal their Roost modules while the unowned module stays hidden")
	await _capture("roost-upgraded")
	await _key(KEY_T)
	_check(game.hud.screens.hub_section == "records" and game.profile.route_records.has("survey"), "Records section exposes the saved per-route flight log")
	await _key(KEY_L)
	await _key(KEY_Y)
	for route in ["survey", "deep"]:
		game.profile.selected_route = route
		var first := _daily_setup("2026-12-31")
		var tomorrow := _daily_setup("2027-01-01")
		var replay := _daily_setup("2026-12-31")
		_check(first.cores != tomorrow.cores, "%s daily core layout changes at the UTC date boundary" % route)
		_check(first.cores == replay.cores, "%s daily restores the opening core positions after another launch" % route)
		_check(first.draft.size() == 3 and first.draft == replay.draft, "%s daily repeats the three-card draft" % route)
	await _key(KEY_Y)
	# Contracts: 1 / 2 / 3 or the mouse in Launch; an unlicensed one opens its license.
	game.profile.selected_route = "deep"
	game.profile.purchase("storm")
	game.profile.contract_wins.heavy = 2
	game._show_screen()
	await _key(KEY_1)
	var storm_on: bool = game.profile.selected_contracts == ["storm"]
	var storm_buttons: Array = game.hud.screens.hub_root.get_children().filter(func(n: Node) -> bool: return n is Button and "STORM" in n.text)
	_check(not storm_buttons.is_empty(), "Launch shows the Storm Chaser contract for Deep Orbit")
	if not storm_buttons.is_empty():
		await _click_button(storm_buttons[0])
	_check(storm_on and game.profile.selected_contracts.is_empty(), "Key 1 and the mouse toggle the licensed Storm Chaser contract")
	await _key(KEY_2)
	_check(game.hud.screens.hub_section == "workshop" and FlightProfile.ITEMS.keys()[game.hud.screens.workshop_index] == "silent" and game.profile.selected_contracts.is_empty(), "Key 2 on an unlicensed contract opens the Workshop at Silent Running")
	await _key(KEY_T)
	var record_lines: Array = game.hud.screens.hub_root.get_children().filter(func(n: Node) -> bool: return n is Label).map(func(n: Node) -> String: return n.text)
	_check(record_lines.any(func(text: String) -> bool: return "HEAVY HAUL 2" in text), "Records list contract wins")
	await _key(KEY_L)
	game.profile.selected_route = "survey"
	game.profile.selected_frame = "starling"
	game.start_mission()
	_freeze_hazards()
	var old_view: bool = game.profile.view_3d
	await _key(KEY_F3)
	_check(game.presenter.visible and game.profile.view_3d != old_view and not game.stage.visible, "F3 toggles Survey to 3D and hides the 2D drawing")
	var loaded := FlightProfile.new()
	loaded.path = test_path
	loaded.load_profile()
	_check(loaded.view_3d == game.profile.view_3d, "Survey view preference persists")
	var fallback_model := ModelAssets.model("missing-smoke-model", "missing-smoke-fallback")
	_check(fallback_model is MeshInstance3D, "Missing models fall back to a primitive without failing")
	fallback_model.free()
	_check(game.presenter.mirrors.size() == game.world.get_child_count(), "The presenter mirrors every simulation actor exactly once")
	var fits := true
	for point in [Vector2(40, 130), Vector2(1240, 130), Vector2(40, 736), Vector2(1240, 736)]:
		var projected: Vector2 = game.presenter.project(point)
		fits = fits and Rect2(0, 125, 1280, 620).has_point(projected)
	_check(fits, "Perspective camera keeps every playfield corner visible below the HUD")
	await _capture("survey-3d")
	var camera_position: Vector3 = game.presenter.camera.position
	game.pilot.position += Vector2(100, 100)
	await process_frame
	_check(game.presenter.camera.position == camera_position, "Reduced motion disables camera follow")
	await _key(KEY_F3)
	_check(not game.presenter.visible and game.stage.visible, "F3 returns to the original Survey presentation")
	# True 3D Deep Orbit is exercised in tests/flight3d_test.gd.
	await _test_card_actors()


func _test_card_actors() -> void:
	game.profile.selected_route = "survey"
	game.start_mission()
	game.run.upgrades.wing = 2
	game.run.upgrades.overdrive = 1
	game.run.upgrades.ram = 2
	game.run.upgrades.ballast = 2
	game.run.upgrades.chrono = 2
	game._launch_sector()
	_check(game.time_left > 80, "Chronometer applies its extra time when a later sector actually launches")
	_freeze_hazards()
	var wings: Array = game.world.get_children().filter(func(n: Node) -> bool: return n is SalvageWing)
	_check(wings.size() == 2 and is_equal_approx(wings[0].position.distance_to(game.pilot.position), 70), "Salvage Wing level two creates two orbiting collectors")
	var wing: SalvageWing = wings[0]
	game.pilot.position = Vector2(500, 500)
	wing._physics_process(0)
	var core: SalvageCore = _cores()[0]
	core.position = wing.position
	var cargo: int = game.run.cargo
	await _physics_steps()
	_check(game.run.cargo == cargo + 1 and not is_instance_valid(core), "Salvage Wing collects cores through the normal pickup path")
	for actor in wings:
		actor.set_physics_process(false)
	game.run.chain = 5
	game.pilot.pulse_cooldown = 4
	var rock: Debris = _actors("Debris")[0]
	rock.position = game.pilot.position + Vector2(100, 0)
	core = _cores()[0]
	core.position = game.pilot.position
	await _physics_steps()
	_check(rock.velocity.length() > 200 and game.pilot.pulse_cooldown < 4, "Overdrive triggers a real free pulse without consuming the ability recharge")
	game.pilot.dash_remaining = 0.3
	rock.position = game.pilot.position
	rock.set_physics_process(true)
	var clock: float = game.time_left
	await _physics_steps()
	_check(not is_instance_valid(rock) and game.time_left > clock + 2.8, "Ram Plating adds 1.5 seconds per level for an actual dash-shatter")
	# Overdrive's attracted cores must not add cargo to the banking fixture.
	for loose in _cores():
		game.world.remove_child(loose)
		loose.queue_free()
	game.run.cargo = 2
	game.dock_progress = 0
	game.pilot.dash_remaining = 0
	game.pilot.position = game.BEACON
	game.pilot.velocity = Vector2.ZERO
	game.pilot.gravity_velocity = Vector2.ZERO
	var banked_before: int = game.run.banked
	var total_before: int = game.run.total_banked
	await create_timer(0.15).timeout
	_check(game.run.cargo == 2 and game.run.banked == banked_before, "Ballast does not bank before its dwell time")
	await create_timer(0.21).timeout
	_check(game.run.cargo == 0 and game.run.banked == banked_before + 2 and game.run.total_banked == total_before + 2, "Ballast level two banks exactly two cores after its 0.3 second dwell")
