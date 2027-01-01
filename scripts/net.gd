class_name Net
extends Node
## Multiplayer for Surfside. One player hosts: their game is the server (peer id 1), and
## friends join it with an invite code (see invite_code.gd). Every player moves on their own machine. About 20 times a
## second each player sends its position and heading, and the server passes them on to the
## others. Course changes, joins, leaves and finish times go the same way.
## The server keeps every player's best time on each course, and decides when the lead changes
## hands: a finish is a lead change when it is the fastest time on that course and the player
## who set the previous fastest time is someone else (or nobody has a time yet).
## Every machine must have this node named "Net" under the Main node, because the messages
## find it by that path.

signal status_changed(text: String)
signal joined
signal connection_lost(reason: String)
signal lead_taken(course: int, id: int, seconds: float)

const MAX_PLAYERS := 16
const SEND_HZ := 20.0
const DEFAULT_NAME := "Surfer"

var online := false
var my_name := DEFAULT_NAME
var names: Dictionary = {}      # peer id -> display name, including ourselves
var bests: Dictionary = {}      # peer id -> { course index -> best time in seconds }
var remotes: Dictionary = {}    # peer id -> RemotePlayer node, for every other player
var lead_events: Array = []     # [course, peer id, seconds] for each lead change, in order
var finish_count := 0           # every finish announced so far (used by the tests)
var _main
var _send_left := 0.0


func _ready() -> void:
	_main = get_parent()
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


static func clean_name(raw: String) -> String:
	var cleaned := raw.strip_edges().left(16)
	return cleaned if cleaned != "" else DEFAULT_NAME


func my_id() -> int:
	return multiplayer.get_unique_id()


## Starts a server on this port. Returns OK, or an error code.
func host(port: int, player_name: String) -> int:
	leave()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, MAX_PLAYERS)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	online = true
	my_name = clean_name(player_name)
	names = {1: my_name}
	bests = {1: _main.local_bests()}
	status_changed.emit("Hosting. Share your invite code from the lobby.")
	return OK


## Connects to a host by IP address. Returns OK, or an error code.
func join(ip: String, port: int, player_name: String) -> int:
	leave()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(ip, port)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	online = true
	my_name = clean_name(player_name)
	names = {}
	bests = {}
	return OK


## Closes the connection and removes the other players. Safe to call when offline.
func leave() -> void:
	if online and multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	online = false
	names.clear()
	bests.clear()
	_clear_remotes()


## Anyone can ask for a course. The host decides and tells everyone.
func request_course(index: int) -> void:
	if not online:
		_main.load_map(index)
	elif multiplayer.is_server():
		rpc("_set_course", index)
	else:
		rpc_id(1, "_request_course", index)


## Tells the others that this player finished the course in `seconds`.
func report_finish(course: int, seconds: float) -> void:
	if not online:
		return
	if multiplayer.is_server():
		_announce_finish(1, course, seconds)
	else:
		rpc_id(1, "_report_finish", course, seconds)


func _process(delta: float) -> void:
	if not online or _main == null:
		return
	if multiplayer.multiplayer_peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return
	_send_left -= delta
	if _send_left > 0.0:
		return
	_send_left = 1.0 / SEND_HZ
	var p = _main.get_player()
	if p == null:
		return
	if multiplayer.is_server():
		_relay(1, p.global_position, p.rotation.y)
	else:
		rpc_id(1, "_client_state", p.global_position, p.rotation.y)


func _on_connected_to_server() -> void:
	status_changed.emit("Connected. Waiting for the host...")
	rpc_id(1, "_hello", my_name, _main.local_bests())


func _on_connection_failed() -> void:
	leave()
	connection_lost.emit("Could not reach the host. Check the invite code and try again.")


func _on_server_disconnected() -> void:
	leave()
	connection_lost.emit("The host left the game.")


func _on_peer_disconnected(id: int) -> void:
	if multiplayer.is_server():
		rpc("_player_left", id)


# ---- Joining ------------------------------------------------------------------------------

@rpc("any_peer", "reliable")
func _hello(player_name: String, my_bests: Dictionary) -> void:
	if not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	names[id] = clean_name(player_name)
	bests[id] = _clean_bests(my_bests)
	rpc_id(id, "_welcome", names, bests, _main.map_index)
	for other in multiplayer.get_peers():
		if other != id:
			rpc_id(other, "_player_joined", id, names[id], bests[id])
	_main.show_message("%s joined" % names[id])


@rpc("authority", "reliable")
func _welcome(all_names: Dictionary, all_bests: Dictionary, course: int) -> void:
	names = all_names
	bests = all_bests
	_refresh_labels()
	_main.load_map(course)
	joined.emit()
	_main.show_message("Connected as %s" % my_name)


@rpc("authority", "reliable")
func _player_joined(id: int, player_name: String, its_bests: Dictionary) -> void:
	names[id] = player_name
	bests[id] = its_bests
	_refresh_labels()
	_main.show_message("%s joined" % player_name)


@rpc("authority", "call_local", "reliable")
func _player_left(id: int) -> void:
	var player_name: String = names.get(id, DEFAULT_NAME)
	names.erase(id)
	bests.erase(id)
	if remotes.has(id):
		remotes[id].queue_free()
		remotes.erase(id)
	_main.show_message("%s left" % player_name)


# ---- Course ------------------------------------------------------------------------------

@rpc("any_peer", "reliable")
func _request_course(index: int) -> void:
	if multiplayer.is_server():
		rpc("_set_course", index)


@rpc("authority", "call_local", "reliable")
func _set_course(index: int) -> void:
	_main.load_map(clampi(index, 0, _main.course_count() - 1))


# ---- Positions ---------------------------------------------------------------------------

@rpc("any_peer", "unreliable")
func _client_state(pos: Vector3, yaw: float) -> void:
	if not multiplayer.is_server():
		return
	_relay(multiplayer.get_remote_sender_id(), pos, yaw)


## Server only: passes one player's position on to everyone else, and shows it on the host too.
func _relay(id: int, pos: Vector3, yaw: float) -> void:
	if id != 1:
		_apply_remote(id, pos, yaw)
	for peer in multiplayer.get_peers():
		if peer != id:
			rpc_id(peer, "_remote_state", id, pos, yaw)


@rpc("authority", "unreliable")
func _remote_state(id: int, pos: Vector3, yaw: float) -> void:
	_apply_remote(id, pos, yaw)


func _apply_remote(id: int, pos: Vector3, yaw: float) -> void:
	if id == my_id():
		return
	var rp: RemotePlayer = remotes.get(id)
	if rp == null:
		rp = RemotePlayer.new()
		rp.display_name = names.get(id, DEFAULT_NAME)
		add_child(rp)
		rp.snap_to(pos, yaw)
		remotes[id] = rp
	rp.set_target(pos, yaw)


# ---- Finishes and bests ------------------------------------------------------------------

@rpc("any_peer", "reliable")
func _report_finish(course: int, seconds: float) -> void:
	if multiplayer.is_server():
		_announce_finish(multiplayer.get_remote_sender_id(), course, seconds)


## Server only: works out whether this run takes the lead, then tells everyone.
func _announce_finish(id: int, course: int, seconds: float) -> void:
	var took_lead := _takes_lead(id, course, seconds)
	rpc("_finished", id, course, seconds, took_lead)


## Server only. True when this time is the fastest on the course and the fastest time came from
## someone else (or nobody had a time on this course yet). A leader who beats their own time
## keeps the lead without a new announcement.
func _takes_lead(id: int, course: int, seconds: float) -> bool:
	var leader := -1
	var leader_time := INF
	for pid in bests:
		var t: float = bests[pid].get(course, -1.0)
		if t > 0.0 and t < leader_time:
			leader_time = t
			leader = pid
	if leader == -1:
		return true
	if leader == id:
		return false
	return seconds < leader_time


@rpc("authority", "call_local", "reliable")
func _finished(id: int, course: int, seconds: float, took_lead: bool) -> void:
	finish_count += 1
	_store_best(id, course, seconds)
	if took_lead:
		lead_events.append([course, id, seconds])
		lead_taken.emit(course, id, seconds)
	elif id != my_id():
		var player_name: String = names.get(id, DEFAULT_NAME)
		_main.show_message("%s finished %s in %.2f s" % [player_name, _main.course_name(course), seconds])


func _store_best(id: int, course: int, seconds: float) -> void:
	if not bests.has(id):
		bests[id] = {}
	var previous: float = bests[id].get(course, -1.0)
	if previous < 0.0 or seconds < previous:
		bests[id][course] = seconds


## Keeps only sane entries from a client's saved best times: valid course numbers, positive times.
func _clean_bests(raw: Dictionary) -> Dictionary:
	var out := {}
	for key in raw:
		var course := int(key)
		var value = raw[key]
		if course >= 0 and course < _main.course_count() and (value is float or value is int) and float(value) > 0.0:
			out[course] = float(value)
	return out


# ---- Helpers -----------------------------------------------------------------------------

func _refresh_labels() -> void:
	for id in remotes:
		remotes[id].set_display_name(names.get(id, DEFAULT_NAME))


func _clear_remotes() -> void:
	for id in remotes:
		remotes[id].queue_free()
	remotes.clear()
