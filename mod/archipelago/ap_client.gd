extends Node
## Archipelago network client for Godot 4.
## Game-independent: talks the Archipelago JSON-over-WebSocket protocol and
## exposes signals the game bridge listens to.
##
## Usage (from the bridge):
##   ap.item_received.connect(_on_item)
##   ap.connect_to_server("archipelago.gg:38281", "SlotName", "")
##   ap.send_checks([location_id])
##   ap.send_goal()

const GAME := "Selkie's Salvage&Co."
const AP_VERSION := {"major": 0, "minor": 6, "build": 0, "class": "Version"}
const ITEMS_HANDLING := 0b111  # receive own items, remote items, and starting inventory

signal connected(slot_data: Dictionary)
signal disconnected(reason: String)
signal connection_refused(errors: Array)
## Fired once per item that has not been applied to this save yet.
signal item_received(item_id: int, item_name: String, sender_name: String)
## Fired after any ReceivedItems packet, once received_items is up to date.
signal items_updated()
## Answer to scout(): location id -> {"item": id, "player": slot}
signal scouted(results: Dictionary)
## Human-readable log line (chat, item sends, hints...).
signal message(text: String)

var socket := WebSocketPeer.new()
var _state := WebSocketPeer.STATE_CLOSED
var _url_candidates: Array[String] = []
var _slot := ""
var _password := ""
var _was_open := false

var is_connected_to_ap := false
var seed_name := ""
var slot_id := -1
var team := 0
var slot_data: Dictionary = {}
var checked_locations := {}  # id -> true
var missing_locations := {}  # id -> true

var player_names := {}  # slot id -> alias
var item_names := {}  # game -> {id: name}
var location_names := {}  # game -> {id: name}
var player_games := {}  # slot id -> game name
var _item_ids := {}  # our game's item name -> id
var _location_ids := {}  # our game's location name -> id

## Number of ReceivedItems already applied to this save. Persisted.
var items_applied := 0
## Every item received this slot, in order: [{item, player}, ...]
var received_items: Array = []
var _pending_checks := {}  # sent while offline, flushed on connect


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	socket.inbound_buffer_size = 16 * 1024 * 1024  # DataPackage can be large
	socket.outbound_buffer_size = 1024 * 1024
	socket.max_queued_packets = 4096


# ---------------------------------------------------------------- public API

func connect_to_server(address: String, slot: String, password: String = "") -> void:
	disconnect_from_server()
	_slot = slot.strip_edges()
	_password = password
	address = address.strip_edges()
	if address == "":
		address = "archipelago.gg:38281"
	_url_candidates.clear()
	if address.begins_with("ws://") or address.begins_with("wss://"):
		_url_candidates.append(address)
	else:
		_url_candidates.append("wss://" + address)
		_url_candidates.append("ws://" + address)
	_try_next_url()


func disconnect_from_server() -> void:
	if socket.get_ready_state() != WebSocketPeer.STATE_CLOSED:
		socket.close()
	is_connected_to_ap = false


func send_checks(location_ids: Array) -> void:
	var fresh: Array = []
	for id in location_ids:
		id = int(id)
		if checked_locations.has(id):
			continue
		checked_locations[id] = true
		missing_locations.erase(id)
		_pending_checks[id] = true
		fresh.append(id)
	if fresh.is_empty():
		return
	_save_progress()
	if is_connected_to_ap:
		_flush_checks()


## Ask the server what items are at these locations (no hint is created).
func scout(location_ids: Array) -> void:
	_send([{"cmd": "LocationScouts", "locations": location_ids, "create_as_hint": 0}])


func send_goal() -> void:
	_send([{"cmd": "StatusUpdate", "status": 30}])


func say(text: String) -> void:
	_send([{"cmd": "Say", "text": text}])


func count_received(item_id: int) -> int:
	var n := 0
	for it in received_items:
		if it["item"] == item_id:
			n += 1
	return n


func item_id(name: String) -> int:
	return _item_ids.get(name, -1)


func location_id(name: String) -> int:
	return _location_ids.get(name, -1)


func item_name(game: String, id: int) -> String:
	return item_names.get(game, {}).get(id, "Unknown item %d" % id)


func location_name(game: String, id: int) -> String:
	return location_names.get(game, {}).get(id, "Unknown location %d" % id)


func player_name(slot: int) -> String:
	if slot == 0:
		return "Archipelago"
	return player_names.get(slot, "Player %d" % slot)


# ---------------------------------------------------------------- socket loop

func _process(_delta: float) -> void:
	socket.poll()
	var st := socket.get_ready_state()
	if st == WebSocketPeer.STATE_OPEN:
		_was_open = true
		while socket.get_available_packet_count() > 0:
			var raw := socket.get_packet().get_string_from_utf8()
			var parsed = JSON.parse_string(raw)
			if parsed is Array:
				for packet in parsed:
					if packet is Dictionary:
						_handle(packet)
	elif st == WebSocketPeer.STATE_CLOSED and _state != WebSocketPeer.STATE_CLOSED:
		if not _was_open and not _url_candidates.is_empty():
			_try_next_url()  # wss failed, fall back to ws
		else:
			is_connected_to_ap = false
			var reason := socket.get_close_reason()
			disconnected.emit(reason if reason != "" else "Connection closed")
			message.emit("[AP] Disconnected.")
	_state = socket.get_ready_state()


func _try_next_url() -> void:
	if _url_candidates.is_empty():
		disconnected.emit("Could not reach server")
		return
	var url: String = _url_candidates.pop_front()
	_was_open = false
	message.emit("[AP] Connecting to %s ..." % url)
	var err := socket.connect_to_url(url)
	if err != OK:
		_try_next_url()
	_state = socket.get_ready_state()


func _send(packets: Array) -> void:
	if socket.get_ready_state() == WebSocketPeer.STATE_OPEN:
		socket.send_text(JSON.stringify(packets))


func _flush_checks() -> void:
	if _pending_checks.is_empty():
		return
	_send([{"cmd": "LocationChecks", "locations": _pending_checks.keys()}])
	_pending_checks.clear()


# ---------------------------------------------------------------- packets

func _handle(p: Dictionary) -> void:
	match p.get("cmd", ""):
		"RoomInfo":
			seed_name = str(p.get("seed_name", ""))
			_load_progress()
			var games: Array = p.get("games", [])
			_send([{"cmd": "GetDataPackage", "games": games}])
		"DataPackage":
			var games: Dictionary = p.get("data", {}).get("games", {})
			for g in games:
				var items := {}
				for n in games[g].get("item_name_to_id", {}):
					items[int(games[g]["item_name_to_id"][n])] = n
				var locs := {}
				for n in games[g].get("location_name_to_id", {}):
					locs[int(games[g]["location_name_to_id"][n])] = n
				item_names[g] = items
				location_names[g] = locs
				if g == GAME:
					for id in items:
						_item_ids[items[id]] = id
					for id in locs:
						_location_ids[locs[id]] = id
			_send([{
				"cmd": "Connect",
				"password": _password,
				"game": GAME,
				"name": _slot,
				"uuid": _uuid(),
				"version": AP_VERSION,
				"items_handling": ITEMS_HANDLING,
				"tags": [],
				"slot_data": true,
			}])
		"Connected":
			is_connected_to_ap = true
			team = int(p.get("team", 0))
			slot_id = int(p.get("slot", -1))
			slot_data = p.get("slot_data", {})
			for pl in p.get("players", []):
				player_names[int(pl["slot"])] = str(pl.get("alias", pl.get("name", "")))
			var info: Dictionary = p.get("slot_info", {})
			for k in info:
				player_games[int(k)] = str(info[k].get("game", ""))
			for id in p.get("checked_locations", []):
				checked_locations[int(id)] = true
			missing_locations.clear()
			for id in p.get("missing_locations", []):
				if not checked_locations.has(int(id)):
					missing_locations[int(id)] = true
			# Re-send anything we checked while offline or the server lacks.
			for id in checked_locations:
				if missing_locations.has(id):
					_pending_checks[id] = true
					missing_locations.erase(id)
			_flush_checks()
			message.emit("[AP] Connected as %s." % _slot)
			connected.emit(slot_data)
		"ConnectionRefused":
			var errs: Array = p.get("errors", [])
			message.emit("[AP] Connection refused: %s" % ", ".join(errs))
			connection_refused.emit(errs)
			socket.close()
		"ReceivedItems":
			var index := int(p.get("index", 0))
			if index == 0:
				received_items.clear()
			elif index != received_items.size():
				_send([{"cmd": "Sync"}])  # we missed some; ask for the full list
				return
			for it in p.get("items", []):
				received_items.append({"item": int(it.get("item", 0)), "player": int(it.get("player", 0))})
			# Only announce/apply items this save hasn't processed yet.
			while items_applied < received_items.size():
				_apply_item(received_items[items_applied])
				items_applied += 1
			_save_progress()
			items_updated.emit()
		"RoomUpdate":
			for id in p.get("checked_locations", []):
				checked_locations[int(id)] = true
				missing_locations.erase(int(id))
			for pl in p.get("players", []):
				player_names[int(pl["slot"])] = str(pl.get("alias", pl.get("name", "")))
		"LocationInfo":
			var results := {}
			for it in p.get("locations", []):
				results[int(it.get("location", 0))] = {"item": int(it.get("item", 0)), "player": int(it.get("player", 0))}
			scouted.emit(results)
		"PrintJSON":
			message.emit(_render_print_json(p.get("data", [])))
		_:
			pass


func _apply_item(it: Dictionary) -> void:
	var id := int(it.get("item", 0))
	var sender := player_name(int(it.get("player", 0)))
	item_received.emit(id, item_name(GAME, id), sender)


func _render_print_json(parts: Array) -> String:
	var out := ""
	for part in parts:
		var t := str(part.get("type", "text"))
		var text := str(part.get("text", ""))
		match t:
			"player_id":
				out += player_name(int(text))
			"item_id":
				var who := int(part.get("player", 0))
				out += item_name(player_games.get(who, ""), int(text))
			"location_id":
				var who := int(part.get("player", 0))
				out += location_name(player_games.get(who, ""), int(text))
			_:
				out += text
	return out


# ---------------------------------------------------------------- persistence

func _progress_path() -> String:
	var safe := (seed_name + "_" + _slot).validate_filename()
	return "user://archipelago_%s.json" % safe


func _load_progress() -> void:
	items_applied = 0
	checked_locations.clear()
	var f := FileAccess.open(_progress_path(), FileAccess.READ)
	if f == null:
		return
	var d = JSON.parse_string(f.get_as_text())
	if d is Dictionary:
		items_applied = int(d.get("items_applied", 0))
		for id in d.get("checked", []):
			checked_locations[int(id)] = true


func _save_progress() -> void:
	if seed_name == "":
		return
	var f := FileAccess.open(_progress_path(), FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify({
		"items_applied": items_applied,
		"checked": checked_locations.keys(),
	}))


func _uuid() -> String:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var s := ""
	for i in 16:
		s += "%02x" % rng.randi_range(0, 255)
	return s
