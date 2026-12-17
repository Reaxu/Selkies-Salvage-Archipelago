extends Node
## Glue between the Archipelago client and Selkie's Salvage&Co.
## Loaded as an autoload through override.cfg, after the game's own autoloads.
##
## How it works: instead of patching the game's scripts, it watches the game's
## state every frame and nudges it:
##  - Shop: buying an upgrade sends a check instead. Your real upgrade levels are
##    whatever Archipelago has sent you. Prices keep rising with each check bought.
##  - Fishing up a treasure ring sends that ring's check; the trinket you
##    actually own is whatever Archipelago has sent you.
##  - Every cleared ocean cell sends its check.
##  - Firing the Heaven Buster sends its check; goals are reported automatically.

const APClient := preload("ap_client.gd")
const APUI := preload("ap_ui.gd")
const APItemModel := preload("ap_item_model.gd")

const HEAVEN_BUSTER := "Heaven Buster"
const UPG_MEGA_WEAPON := 63
const UPG_AUTO_CATCHERS := 17
const UPG_FRENZY := 38
const UPG_MAGNETIC_GRINDER := 23
const UPG_NG_START_WITH_MAGNET := 53
const UPG_NG_START_WITH_OVERCLOCK := 54

# Trinket enum id -> AP name. Must match data.py.
const TRINKETS := [
	"Glowing Ore", "Wolf Figure", "Dragon Figure", "Rabbit Figure", "Avian Figure",
	"Chessboard", "Die", "Lava Lamp", "Four Leaf Clover Pin", "Basketball",
	"Drill Trinket", "Fishing Net Trinket", "Metal Detector", "Magnet", "Chair",
	"Satellite", "Conductor Hat", "Recycling for Dummies", "Ship's Wheel", "Dart",
]

const GOLD_BUNDLE := "Gold Bundle"
const TREASURE_POINT := "Treasure Point"
const AP_COLOR := Color(1.0, 0.25, 0.25)

enum Goal { HEAVEN_BUSTER, OCEAN, SKY, OCEAN_AND_SKY }

var ap: Node
var ui: CanvasLayer

var _active := false  # true once we've connected this session
var _tick := 0.0
var _slow_tick := 0.0
var _goal_sent := false
var _pending_filler: Array[String] = []

# From slot_data: upgrade id -> {name, levels, slots, ng, checks}
var _lines := {}
var _counts := {}  # item name -> how many received
var _bought := {}  # upgrade id -> shop checks bought so far
var _next_slot := {}  # upgrade id -> location id of the next unsent shop check, or -1 when none are left

var _line_order: Array = []
var _runs := 1  # runs (first, NG+, NG++) that have cell checks
var _fires := 1  # Heaven Buster items in the game = firings that are checks
var _clean_before_fire := false  # ocean_and_sky: Heaven Buster needs a clean ocean
var _fire_sends_cells := false  # sky: firing sends the run's remaining cell checks
const RUN_PREFIX := ["", "NG+ ", "NG++ "]
var _open_shop := true
# Right after connecting, the server may not have sent our items yet. Until it has
# (or 2 seconds pass with nothing to send), changes in the game are not treated as
# purchases; the first pass just lines the game up with Archipelago.
var _items_ready := false
var _baseline_done := false
var _sync_wait := 0.0

var _scouts := {}  # location id -> {item, player}: what's in each treasure ring
var _trinket_orig := {}  # trinket id -> [cutsceneText, description]
var _ap_catch := {}  # trinket ids being reeled in from an unchecked ring right now
var _dressed := {}  # trinket id -> currently showing as an Archipelago item
var _just_bought := false  # a check was bought this frame
var _shop_buttons: Array = []
var _shop_originals := {}  # button instance id -> [name, description, maxUpgrades, basePrice]


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	ap = APClient.new()
	ap.name = "APClient"
	add_child(ap)
	ui = APUI.new()
	ui.ap = ap
	add_child(ui)
	ap.connected.connect(_on_connected)
	ap.item_received.connect(_on_item_received)
	ap.items_updated.connect(_on_items_updated)
	ap.scouted.connect(func(results: Dictionary): _scouts.merge(results, true))
	print("[Archipelago] mod loaded - press F8 in game to connect")


# ------------------------------------------------------------------ events

func _on_connected(slot_data: Dictionary) -> void:
	_lines.clear()
	var ng_checks := bool(slot_data.get("ng_plus_shop_checks", true))
	_open_shop = bool(slot_data.get("open_shop", false))
	_runs = int(slot_data.get("cell_check_runs", 1))
	_fires = int(slot_data.get("heaven_busters", 1))
	_clean_before_fire = bool(slot_data.get("clean_before_fire", false))
	_fire_sends_cells = bool(slot_data.get("fire_sends_cells", false))
	var shop: Dictionary = slot_data.get("shop", {})
	for key in shop:
		var row: Array = shop[key]
		var ng := bool(row[3])
		_lines[int(key)] = {"name": str(row[0]), "levels": int(row[1]), "slots": int(row[2]),
			"ng": ng, "checks": ng_checks or not ng}
	# NG+ lines first: two of them grant base upgrades for free.
	_line_order = _lines.keys()
	_line_order.sort_custom(func(a, b): return int(_lines[a]["ng"]) > int(_lines[b]["ng"]))
	_active = true
	_goal_sent = false
	_items_ready = false
	_baseline_done = false
	_sync_wait = 2.0
	_shop_buttons.clear()
	_rebuild_counts()
	_recount_bought()
	# Find out what's in each treasure ring, for the reel-in cutscene.
	var ids: Array = []
	for t in TRINKETS:
		var id: int = ap.location_id("Trinket: " + t)
		if id >= 0:
			ids.append(id)
	ap.scout(ids)


func _on_item_received(_id: int, item_name: String, sender: String) -> void:
	if item_name == GOLD_BUNDLE or item_name == TREASURE_POINT:
		_pending_filler.append(item_name)  # its popup says how much it gave
	else:
		_popup("%s from %s" % [item_name, sender])


func _on_items_updated() -> void:
	_items_ready = true
	_rebuild_counts()


func _rebuild_counts() -> void:
	_counts.clear()
	for it in ap.received_items:
		var n: String = ap.item_name(ap.GAME, it["item"])
		_counts[n] = _counts.get(n, 0) + 1


# ------------------------------------------------------------------ loop

func _process(delta: float) -> void:
	if not _active or not _in_game():
		return
	if not _items_ready:
		_sync_wait -= delta
		if _sync_wait > 0:
			return
		_items_ready = true
	if not _baseline_done:
		_baseline_done = true
		_enforce_upgrades(true)
		_enforce_trinkets(true)
	_enforce_upgrades(false)
	_tune_shop_buttons()
	_watch_catch()
	if _just_bought:
		_just_bought = false
		_describe_shop_buttons()
		_refresh_hover_text()
	_tick += delta
	_slow_tick += delta
	if _tick >= 0.2:
		_tick = 0.0
		_enforce_trinkets(false)
		_give_filler()
	if _slow_tick >= 1.0:
		_slow_tick = 0.0
		_find_shop_buttons()
		_describe_shop_buttons()
		_recount_bought()
		_check_cells()
		_check_heaven_buster()
		_check_goal()


func _in_game() -> bool:
	return is_instance_valid(ScGameManager.playerObject) \
		and is_instance_valid(ScGameManager.boatObject) \
		and is_instance_valid(ScGameManager.oceanObject)


# ------------------------------------------------------------------ shop

## Upgrade level you actually have: what Archipelago has sent you. Bundled lines
## (more levels than checks) give several levels per item.
func _target_level(u: int) -> int:
	var line: Dictionary = _lines[u]
	var k: int = min(_counts.get(line["name"], 0), line["slots"])
	var level: int = k * line["levels"] / line["slots"]
	# NG+ starter upgrades hand these out for free; don't treat that as a purchase.
	if u == UPG_MAGNETIC_GRINDER and ScGameManager.upgradeArray[UPG_NG_START_WITH_MAGNET] > 0:
		level = max(level, 1)
	if u == UPG_FRENZY and ScGameManager.upgradeArray[UPG_NG_START_WITH_OVERCLOCK] > 0:
		level = max(level, 1)
	return level


func _enforce_upgrades(baseline: bool) -> void:
	var stats_changed := false
	var fishers_changed := false
	for u in _line_order:
		var target := _target_level(u)
		var cur: int = ScGameManager.upgradeArray[u]
		if cur == target:
			continue
		if cur > target and not baseline:
			# The shop just sold a level: turn it into a check instead.
			for i in cur - target:
				_buy_check(u)
		ScGameManager.upgradeArray[u] = target
		stats_changed = true
		if u == UPG_AUTO_CATCHERS:
			fishers_changed = true
	if stats_changed:
		ScGameManager.playerObject.calculate_stats()
		# Buying a check briefly raised a level, which can reveal buttons that need it;
		# redraw the shop now that the level is back where Archipelago says.
		for b in _shop_buttons:
			if is_instance_valid(b) and b.is_visible_in_tree():
				b.update_visuals()
	if fishers_changed:
		ScGameManager.boatObject.update_fishers()


## A purchase sends this upgrade's lowest-numbered check that hasn't been sent yet,
## so it can never re-send one that's already done.
func _buy_check(u: int) -> void:
	if not _lines[u]["checks"]:
		return
	var id: int = _next_slot.get(u, -1)
	if id < 0:
		return
	ap.send_checks([id])
	_just_bought = true
	_recount_line(u)


func _recount_bought() -> void:
	for u in _lines:
		_recount_line(u)


## How many of this upgrade's shop checks are sent, and which one is next.
## Only counts checks that exist in this seed.
func _recount_line(u: int) -> void:
	var line: Dictionary = _lines[u]
	var n := 0
	var next := -1
	for s in range(1, line["slots"] + 1):
		var id: int = ap.location_id("Shop: %s %d" % [line["name"], s])
		if id < 0:
			continue
		if ap.checked_locations.has(id):
			n += 1
		elif next < 0:
			next = id
	_bought[u] = n
	_next_slot[u] = next


## Price of the next check: the game's own price for the level it stands for.
func _slot_price(u: int, slot: int, base: float) -> float:
	var line: Dictionary = _lines[u]
	var q: int = slot * line["levels"] / line["slots"]
	if line["ng"]:
		return base * 3.0 * (1.0 + 0.5 * q)
	return base * (1.0 + q + q * q)


func _find_shop_buttons() -> void:
	if not _shop_buttons.is_empty() and is_instance_valid(_shop_buttons[0]):
		return
	_shop_buttons.clear()
	var hud = ScHUD.hudRef
	if not (is_instance_valid(hud) and is_instance_valid(hud.shoproot) and is_instance_valid(hud.shoproot.button_holder)):
		return
	for b in hud.shoproot.button_holder.get_children():
		if "myUpgrade" in b and "maxUpgrades" in b:
			if _lines.has(b.myUpgrade) or b.myUpgrade == UPG_MEGA_WEAPON:
				_shop_buttons.append(b)
				_shop_originals[b.get_instance_id()] = [b.upgradeName, b.upgradeDescription, b.maxUpgrades, b.basePrice]
	if not _shop_buttons.is_empty():
		ap.message.emit("[AP] Shop: %d upgrades now send checks." % _shop_buttons.size())


## Every frame: set each button's max and price so the game sells exactly the
## next check at the right price. The game recalculates these constantly.
func _tune_shop_buttons() -> void:
	for b in _shop_buttons:
		if not is_instance_valid(b):
			continue
		var orig: Array = _shop_originals[b.get_instance_id()]
		var u: int = b.myUpgrade
		var new_max: int
		var locked := false
		if u == UPG_MEGA_WEAPON:
			locked = not _heaven_buster_unlocked()
			new_max = 0 if locked else orig[2]
		else:
			var line: Dictionary = _lines[u]
			var target := _target_level(u)
			var p: int = _bought.get(u, 0)
			# Buyable only while an unsent check is left; then it stays at MAX.
			if line["checks"] and _next_slot.get(u, -1) >= 0:
				new_max = target + 1
				var t := float(target)
				var want := _slot_price(u, p, orig[3])
				if line["ng"]:
					b.basePrice = want / (3.0 * (1.0 + 0.5 * t))
				else:
					b.basePrice = want / (1.0 + t + t * t)
			else:
				new_max = target
				locked = not line["checks"]
		if b.maxUpgrades != new_max:
			b.maxUpgrades = new_max
			if b.is_visible_in_tree():
				b.update_visuals()
		# Open shop: drop the game's "unlock X first" requirement, so the game itself
		# shows every button. (0 = MAX_ENERGY, which the game treats as "no requirement".)
		if _open_shop and b.requiredUpgrade != 0:
			b.requiredUpgrade = 0
			if b.is_visible_in_tree():
				b.update_visuals()
		if locked and b.is_visible_in_tree():
			# The game says "Max. Acquired!" for anything it can't sell; say LOCKED instead
			# while this button is the one being hovered.
			var menu = ScHUD.currentMenuRoot
			if is_instance_valid(menu) and menu.menuNameLabel and menu.costLabel \
					and menu.menuNameLabel.text == b.upgradeName and menu.costLabel.text != "LOCKED":
				menu.costLabel.text = "LOCKED"
			var label = b.textRenderers[0]
			if label.text != "AP":
				label.text = "AP"
			b.modulate = AP_COLOR


## One Heaven Buster item per firing: buyable while you've found more than you've fired.
func _heaven_buster_unlocked() -> bool:
	if _clean_before_fire and _clean_cells() < 256:
		return false
	return _counts.get(HEAVEN_BUSTER, 0) > ScGameManager.ngPlusCount


## Cells cleared in this run (the game resets these at NG+).
func _clean_cells() -> int:
	var n := 0
	for col in ScGameManager.oceanObject.clearedArray:
		for c in col:
			if c:
				n += 1
	return n


## The game fills in the name/price/description when you hover a button, and again
## right after a purchase - while the level is briefly raised, so it would say
## "Max. Acquired!". Redo it for the hovered button with the real numbers.
func _refresh_hover_text() -> void:
	var menu = ScHUD.currentMenuRoot
	if not (is_instance_valid(menu) and menu.menuNameLabel and menu.costLabel and menu.descriptionLabel):
		return
	for b in _shop_buttons:
		if not is_instance_valid(b) or not b.is_visible_in_tree():
			continue
		var orig: Array = _shop_originals[b.get_instance_id()]
		# Match on the original name: the label may still show it from before.
		if menu.menuNameLabel.text != b.upgradeName and menu.menuNameLabel.text != orig[0]:
			continue
		menu.menuNameLabel.text = b.upgradeName
		menu.descriptionLabel.text = b.upgradeDescription + "\n"
		if ScGameManager.upgradeArray[b.myUpgrade] < b.maxUpgrades:
			var currency := "TP" if ScGameManager.onNGPlusShop else "G"
			menu.costLabel.text = str(b.calculate_price()) + currency
		else:
			menu.costLabel.text = "Max. Acquired!"
		return


func _describe_shop_buttons() -> void:
	for b in _shop_buttons:
		if not is_instance_valid(b):
			continue
		var orig: Array = _shop_originals[b.get_instance_id()]
		var u: int = b.myUpgrade
		if u == UPG_MEGA_WEAPON:
			var unlocked := _heaven_buster_unlocked()
			var found: int = _counts.get(HEAVEN_BUSTER, 0)
			var count_line := ""
			if _fires > 1:
				count_line = "Heaven Busters found: %d/%d, fired: %d\n" % [found, _fires, ScGameManager.ngPlusCount]
			if _clean_before_fire:
				count_line += "Ocean clean: %d/256 cells\n" % _clean_cells()
			b.upgradeName = orig[0] + ("" if unlocked else " [AP - LOCKED]")
			if unlocked:
				b.upgradeDescription = count_line + orig[1]
			elif found <= ScGameManager.ngPlusCount:
				b.upgradeDescription = count_line + "Find another Heaven Buster in the multiworld to unlock this."
			else:
				b.upgradeDescription = count_line + "Clean the whole ocean to unlock this."
			continue
		var line: Dictionary = _lines[u]
		var found: int = min(_counts.get(line["name"], 0), line["slots"])
		var extra := ""
		if line["levels"] > line["slots"]:
			extra = " (each item = %d levels)" % ceili(float(line["levels"]) / line["slots"])
		var shop_part := "Checks bought: %d/%d" % [_bought.get(u, 0), line["slots"]] if line["checks"] \
			else "No checks here: find these in the multiworld"
		b.upgradeName = orig[0] + " [AP]"
		b.upgradeDescription = "%s\nItems found: %d/%d%s\n%s" % [shop_part, found, line["slots"], extra, orig[1]]


# ------------------------------------------------------------------ trinkets

func _enforce_trinkets(baseline: bool) -> void:
	var player = ScGameManager.playerObject
	var changed := false
	for t in TRINKETS.size():
		var owned: int = 1 if _counts.get(TRINKETS[t], 0) > 0 else 0
		var have: int = ScGameManager.trinketArray[t]
		if have > owned and not baseline:
			# The game just gave us this trinket from its ring: that's the check.
			_send_check("Trinket: " + TRINKETS[t])
		if have != owned:
			ScGameManager.trinketArray[t] = owned
			changed = true

	for ring in ScGameManager.boatObject.trinketRingList:
		if not is_instance_valid(ring) or ring.myTrinketSpot == null:
			continue
		var spot = ring.myTrinketSpot
		var t: int = spot.myTrinketId
		var obj = spot.trinketObject
		if is_instance_valid(obj) and player.treasureObject == obj:
			continue  # being reeled in right now
		# The ring stays out in the ocean until its check is sent.
		var ring_done: bool = _is_checked("Trinket: " + TRINKETS[t])
		if ring_done and ring.visible:
			ring.visible = false
			ring.process_mode = Node.PROCESS_MODE_DISABLED
			ring.audioStream.stop()
		elif not ring_done and not ring.visible:
			ring.visible = true
			ring.process_mode = Node.PROCESS_MODE_INHERIT
			ring.audioStream.play()
		if not is_instance_valid(obj):
			continue
		# The trinket on the shelf shows up only once Archipelago sends it.
		if ScGameManager.trinketArray[t] > 0:
			if not obj.visible:
				spot.visible = true
				obj.set_trinket_position()
		elif obj.visible:
			obj.visible = false
			obj.process_mode = Node.PROCESS_MODE_DISABLED

	if changed:
		player.calculate_stats()


## Every frame: while you reel in a ring whose check hasn't been sent, the trinket
## shows as an Archipelago item (model, description, Selkie's line). Anything else,
## like the trinkets on your shelf, looks normal.
func _watch_catch() -> void:
	var reeling = ScGameManager.playerObject.treasureObject
	for ring in ScGameManager.boatObject.trinketRingList:
		if not is_instance_valid(ring) or ring.myTrinketSpot == null:
			continue
		var spot = ring.myTrinketSpot
		var obj = spot.trinketObject
		if not is_instance_valid(obj):
			continue
		var t: int = spot.myTrinketId
		if is_instance_valid(reeling) and reeling == obj:
			# Decide once, when the catch starts: the check gets sent before it ends.
			if not _ap_catch.has(t) and not _is_checked("Trinket: " + TRINKETS[t]):
				_ap_catch[t] = true
		else:
			_ap_catch.erase(t)
		var as_ap := _ap_catch.has(t)
		if _dressed.get(t, false) != as_ap:
			_dress_as_ap_item(spot, obj, t, as_ap)
			_dressed[t] = as_ap


func _dress_as_ap_item(spot, obj, t: int, as_ap: bool) -> void:
	if not _trinket_orig.has(t):
		_trinket_orig[t] = [spot.cutsceneText, obj.description]
	var model: Node = obj.get_node_or_null("APItemModel")
	if model == null and as_ap:
		model = APItemModel.new()
		obj.add_child(model)
	if model:
		model.visible = as_ap
	# Hide/show the trinket's own meshes (everything but collision and our model).
	for c in obj.get_children():
		if c is Node3D and not (c is CollisionShape3D) and c != model and c.visible == as_ap:
			c.visible = not as_ap
	if as_ap:
		var what := _ring_contents(t)
		spot.cutsceneText = "An Archipelago item! Looks like it's %s." % what if what != "" \
			else "An Archipelago item! Wonder who it's for..."
		obj.description = "Archipelago item: " + (what if what != "" else "???")
	else:
		spot.cutsceneText = _trinket_orig[t][0]
		obj.description = _trinket_orig[t][1]


## "Grab Range for Tori" / "your own Grab Range", from scouting; "" if unknown yet.
func _ring_contents(t: int) -> String:
	var info: Dictionary = _scouts.get(ap.location_id("Trinket: " + TRINKETS[t]), {})
	if info.is_empty():
		return ""
	var who: int = info["player"]
	var item: String = ap.item_name(ap.player_games.get(who, ""), info["item"])
	if who == ap.slot_id:
		return "your own " + item
	return "%s for %s" % [item, ap.player_name(who)]


# ------------------------------------------------------------------ checks

func _check_cells() -> void:
	var run: int = ScGameManager.ngPlusCount  # 0 = first run, 1 = NG+, 2 = NG++
	if run >= _runs:
		return
	var cleared: Array = ScGameManager.oceanObject.clearedArray
	var ids: Array = []
	for x in cleared.size():
		for y in cleared[x].size():
			if cleared[x][y]:
				var id: int = ap.location_id("%sCell %d,%d" % [RUN_PREFIX[run], x + 1, y + 1])
				if id >= 0 and not ap.checked_locations.has(id):
					ids.append(id)
	if not ids.is_empty():
		ap.send_checks(ids)


func _check_heaven_buster() -> void:
	# Firing opens the NG+ shop; ngPlusCount goes up when you press GO.
	if ScGameManager.onNGPlusShop:
		var n: int = ScGameManager.ngPlusCount + 1
		if n <= _fires:
			_send_check("Fire Heaven Buster" if n == 1 else "Fire Heaven Buster %d" % n)
		# sky goal: firing also sends this run's remaining cell checks.
		var run: int = ScGameManager.ngPlusCount
		if _fire_sends_cells and run < _runs:
			var ids: Array = []
			for x in 16:
				for y in 16:
					var id: int = ap.location_id("%sCell %d,%d" % [RUN_PREFIX[run], x + 1, y + 1])
					if id >= 0 and not ap.checked_locations.has(id):
						ids.append(id)
			if not ids.is_empty():
				ap.send_checks(ids)
				ap.message.emit("[AP] Heaven Buster sent %d cell checks." % ids.size())


func _check_goal() -> void:
	if _goal_sent:
		return
	var goal := int(ap.slot_data.get("goal", Goal.HEAVEN_BUSTER))
	var ocean := _all_cells_checked()
	var sky: bool = ScGameManager.ngPlusCount >= 3
	var done := false
	match goal:
		Goal.HEAVEN_BUSTER: done = _is_checked("Fire Heaven Buster")
		Goal.OCEAN: done = ocean
		Goal.SKY: done = sky
		Goal.OCEAN_AND_SKY: done = ocean and sky
	if done:
		_goal_sent = true
		ap.send_goal()
		_popup("Goal complete!")


func _all_cells_checked() -> bool:
	for run in _runs:
		for x in 16:
			for y in 16:
				if not _is_checked("%sCell %d,%d" % [RUN_PREFIX[run], x + 1, y + 1]):
					return false
	return true


func _is_checked(location: String) -> bool:
	return ap.checked_locations.has(ap.location_id(location))


func _send_check(location: String) -> void:
	var id: int = ap.location_id(location)
	if id >= 0:
		ap.send_checks([id])


# ------------------------------------------------------------------ filler + UI

func _give_filler() -> void:
	while not _pending_filler.is_empty():
		var item_name: String = _pending_filler.pop_front()
		if item_name == GOLD_BUNDLE:
			var gold: float = ScGameManager.resourceArray[0]
			var amount: float = max(50.0, snappedf(gold * 0.1, 1))
			ScGameManager.resourceArray[0] = gold + amount
			_popup("+%d G" % int(amount))
		else:
			ScGameManager.resourceArray[1] += 1
			_popup("+1 Treasure Point")
		ScGameManager.gotGold = true  # makes the shop refresh prices


## Big popup where the game shows its own notices - but not while the shop is
## open (it would cover the upgrade descriptions); the corner log has it anyway.
func _popup(text: String) -> void:
	if not _in_game() or _shop_open():
		return
	ScGFX.text_2dgfx(Vector2(960 * 0.5, 540 * 0.12), text, 1.6, 2, 0, 0, Color.GOLD, Color.BLACK)


func _shop_open() -> bool:
	var hud = ScHUD.hudRef
	if not (is_instance_valid(hud) and is_instance_valid(hud.shoproot)):
		return false
	# The game marks open menus with visibility layer bit 19 (see ScUIMenuRoot.open_menu).
	return hud.shoproot.get_visibility_layer_bit(19)
