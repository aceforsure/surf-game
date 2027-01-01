class_name Net
extends Node
## Multiplayer for Surfside. One player hosts: their game is the server (peer id 1), and
## friends join it with an invite code (see invite_code.gd). port_opener.gd asks the router to let them in.
## A code can hold two addresses; joining tries them one after the other. Every player moves on their own machine. About 20 times a
## second each player sends its position and heading, and the server passes them on to the
## others. Course changes, joins, leaves and finish times go the same way.
## The server keeps every player's best time on each course, and decides when the lead changes
## hands: a finish is a lead change when it is the fastest time on that course and the player
## who set the previous fastest time is someone else (or nobody has a time yet).
## Every machine must have this node named "Net" under the Main node, because the messages
## find it by that path.

signal status_changed(text: String)
signal joined
signal join_progress(text: String)      # what joining is doing right now, for the lobby
signal connection_lost(reason: String)
signal lead_taken(course: int, id: int, seconds: float)

const MAX_PLAYERS := 16
const SEND_HZ := 20.0
const DEFAULT_NAME := "Surfer"
const WELCOME_SEC := 5.0        # a host of the same version answers our greeting well within this
const KICK_SEC := 1.0
const NO_ANSWER := "Your friend's game didn't answer. They must have pressed Host a game and still be in it, and Windows must allow Surfside on their computer (tick both Private and Public). Otherwise let someone else host, or both use Tailscale."
const OTHER_VERSION := "You and the host have different versions. Both open the launcher and press Update."

var online := false
var my_name := DEFAULT_NAME
var names: Dictionary = {}      # peer id -> display name, including ourselves
var bests: Dictionary = {}      # peer id -> { course index -> best time in seconds }
var remotes: Dictionary = {}    # peer id -> RemotePlayer node, for every other player
var lead_events: Array = []     # [course, peer id, seconds] for each lead change, in order
var finish_count := 0           # every finish announced so far (used by the tests)
var version := ""                # sent along when joining: both sides must have the same one
var opener := PortOpener.new()
var _main
var _send_left := 0.0
var _targets: Array[Dictionary] = []    # addresses still to try while joining
var _joining := false
var _step_left := 0.0            # seconds left for the current address, and then for the host's welcome


func _ready() -> void:
	_main = get_parent()
	version = FileAccess.get_file_as_string("res://version.txt").strip_edges()
	add_child(opener)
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
	opener.open(port)
	return OK


## Connects to a host by IP address. Returns OK, or an error code.
func join(ip: String, port: int, player_name: String) -> int:
	return join_any([{"ip": ip, "port": port, "sec": InviteCode.AWAY_SEC, "text": "Connecting to your friend..."}], player_name)


## Tries these addresses (from InviteCode.targets) one after the other until one answers.
func join_any(targets: Array[Dictionary], player_name: String) -> int:
	leave()
	my_name = clean_name(player_name)
	_targets = targets.duplicate()
	return _try_next()


## Starts connecting to the next address. Returns an error code when there is none left to try.
func _try_next() -> int:
	var err: int = ERR_CANT_CONNECT
	while not _targets.is_empty():
		var target: Dictionary = _targets.pop_front()
		var peer := ENetMultiplayerPeer.new()
		err = peer.create_client(target["ip"], target["port"])
		if err != OK:
			continue
		if online:
			multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = peer
		online = true
		_joining = true
		_step_left = target["sec"]
		join_progress.emit(target["text"])
		return OK
	return err


func is_hosting() -> bool:
	return online and multiplayer.is_server()


## Closes the connection and removes the other players. Safe to call when offline.
func leave() -> void:
	if online and multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	online = false
	_joining = false
	_targets.clear()
	opener.close()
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
	if _joining:
		_step_left -= delta
		if _step_left <= 0.0:
			_join_step_failed()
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
	join_progress.emit("Connected. Waiting for the host...")
	_step_left = WELCOME_SEC
	rpc_id(1, "_hello", my_name, _main.local_bests(), version)


## Nothing answered at this address, so try the next one in the next frame.
func _on_connection_failed() -> void:
	_step_left = 0.0


## The time for this step is over: either no answer from an address, or no welcome from a connected host.
## A host that connects but never welcomes us has an older version, which does not understand our greeting.
func _join_step_failed() -> void:
	if multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		_give_up(OTHER_VERSION)
	elif _try_next() != OK:
		_give_up(NO_ANSWER)


func _give_up(reason: String) -> void:
	leave()
	connection_lost.emit(reason)


func _on_server_disconnected() -> void:
	_give_up("The host left the game.")


func _on_peer_disconnected(id: int) -> void:
	if multiplayer.is_server() and names.has(id):
		rpc("_player_left", id)


# ---- Joining ------------------------------------------------------------------------------

## These messages keep their names and order from version to version, so that a player with an older game gets
## as far as being told to update. Version 0.11 and older send no version here.
@rpc("any_peer", "reliable")
func _hello(player_name: String, my_bests: Dictionary, its_version := "") -> void:
	if not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	if its_version != version:
		_main.show_message("%s has another version. Both open the launcher and press Update." % clean_name(player_name))
		if its_version != "":
			rpc_id(id, "_welcome", {}, {}, 0, version)     # tells them which version we have
		get_tree().create_timer(KICK_SEC).timeout.connect(_kick.bind(id, multiplayer.multiplayer_peer))
		return
	names[id] = clean_name(player_name)
	bests[id] = _clean_bests(my_bests)
	rpc_id(id, "_welcome", names, bests, _main.map_index, version)
	for other in multiplayer.get_peers():
		if other != id:
			rpc_id(other, "_player_joined", id, names[id], bests[id])
	_main.show_message("%s joined" % names[id])


## Ends the connection of a player with another version, if they are still there.
func _kick(id: int, peer: MultiplayerPeer) -> void:
	if is_hosting() and multiplayer.multiplayer_peer == peer and id in multiplayer.get_peers():
		peer.disconnect_peer(id)


@rpc("authority", "reliable")
func _welcome(all_names: Dictionary, all_bests: Dictionary, course: int, its_version := "") -> void:
	if its_version != version:
		_give_up.call_deferred(OTHER_VERSION)
		return
	_joining = false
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
	if not multiplayer.is_server() or not names.has(multiplayer.get_remote_sender_id()):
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
