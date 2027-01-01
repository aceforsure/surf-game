class_name PortOpener
extends Node
## Lets friends outside the host's home reach the game. Most home routers can be asked to open a port
## (this is called UPnP). At the start of the game this only looks: which router is there, and what is its
## address on the internet? The port is opened when hosting starts, and closed again when hosting stops.
## Routers can take seconds to answer, so all of it runs in a thread and the game never waits for it.

signal changed        # the state or an address is new

enum State {
	LOOKING,          # no answer yet
	READY,            # router found, nothing opened
	OPENING,          # hosting, waiting for the router
	OPEN,             # friends anywhere can join
	REFUSED,          # the router is there but won't open the port
	SHARED,           # the line has no address of its own on the internet, so opening a port would not help
	NO_ROUTER,        # no router answered
}

const LABEL := "Surfside"          # the name of our entry in the router's list
const TRIES := 10                  # outside ports to try, from the game's own port upwards
const LEASE_SEC := 86400           # the router forgets our entry after a day, if the game could not remove it
const QUIT_WAIT_MSEC := 1000

var state := State.LOOKING
var public_ip := ""                # the router's address on the internet; empty when unknown or useless
var home_ip := ""                  # this computer's address in the home network
var outside_port := 0              # the port friends outside must use; 0 while nothing is open
var _router: Router
var _thread: Thread
var _seen := 0
var _hosting_port := 0
var _may_be_open := false


func _ready() -> void:
	home_ip = InviteCode.home_address()
	_router = Router.new()
	_router.adapters = InviteCode.home_addresses()
	_thread = Thread.new()
	_thread.start(_router.run)


## Asks the router to let friends in on this port. The answer comes later, with `changed`.
func open(port: int) -> void:
	_hosting_port = port
	_may_be_open = true
	state = State.OPENING
	_router.ask_for(port)
	changed.emit()


## Closes the port again. Does nothing when it was never opened.
func close() -> void:
	if _hosting_port == 0:
		return
	_hosting_port = 0
	_router.ask_for(0)


## Call before quitting. Closes the port and ends the thread, but waits no longer than about a second, and
## not at all when nothing was opened. False means the thread is still waiting for a router.
func finish() -> bool:
	if _thread == null:
		return true
	_hosting_port = 0
	_router.stop()
	var limit := Time.get_ticks_msec() + (QUIT_WAIT_MSEC if _may_be_open else 50)
	while _thread.is_alive() and Time.get_ticks_msec() < limit:
		OS.delay_msec(5)
	if _thread.is_alive():
		return false
	_thread.wait_to_finish()
	_thread = null
	return true


## Only tests and tools end this way, the game itself ends in main's _quit. Godot crashes when it shuts down
## under a running thread, so here the last question to the router is waited for (four seconds at most).
func _exit_tree() -> void:
	if not finish():
		_thread.wait_to_finish()
		_thread = null


func _process(_delta: float) -> void:
	var news := _router.news(_seen)
	if news.is_empty():
		return
	_seen = news["serial"]
	public_ip = news["public_ip"]
	if news["home_ip"] != "":
		home_ip = news["home_ip"]
	outside_port = news["outside_port"]
	_may_be_open = _hosting_port != 0 or outside_port != 0
	# While hosting, only the answer to "please open" counts, not the first look around.
	state = State.OPENING if _hosting_port != 0 and news["asked"] != _hosting_port else news["state"]
	changed.emit()


## The code to send to friends, from what is known right now.
func invite_code(port: int) -> String:
	var tailscale := InviteCode.tailscale_address()
	if public_ip != "" and (state != State.REFUSED or tailscale == ""):
		var outside := outside_port if outside_port != 0 else port
		var both := InviteCode.encode_pair(public_ip, home_ip, outside)
		return both if both != "" else InviteCode.encode(public_ip, outside)
	return InviteCode.encode(tailscale if tailscale != "" else home_ip, port)


## Who can join, in plain words, for the lobby.
func explain() -> String:
	if _hosting_port == 0:
		return "Press Host a game, then send this code to your friends."
	if state == State.LOOKING or state == State.OPENING:
		return "Asking your router to let friends in..."
	if anywhere():
		return "Friends anywhere can join with this code."
	if InviteCode.tailscale_address() != "":
		return "Friends on your Tailscale can join with this code."
	if state == State.SHARED:
		return "Your internet line can't be reached from outside, so only people on your network can join. Let a friend host, or use Tailscale."
	return "Your router didn't open the door, so only people on your network can join. Let a friend host, turn on UPnP in the router, forward UDP port %d, or use Tailscale." % _hosting_port


## The same in a few words, for the screen while playing.
func explain_short() -> String:
	if _hosting_port == 0 or state == State.LOOKING or state == State.OPENING:
		return ""
	if anywhere():
		return "Friends anywhere can join"
	if InviteCode.tailscale_address() != "":
		return "Friends on your Tailscale can join"
	return "Only your own network can join. Press L to see why"


## True when friends outside can get in: the port is open, or this computer is on the internet directly.
func anywhere() -> bool:
	return state == State.OPEN or (state == State.NO_ROUTER and InviteCode.is_public(home_ip))


## The part that runs in the thread. It talks to the router, and leaves its news for the game to pick up.
class Router extends RefCounted:
	var adapters: PackedStringArray = []     # this computer's own addresses, the likeliest first
	var _lock := Mutex.new()
	var _bell := Semaphore.new()
	var _wanted := 0                         # the port that should be open; 0 for none
	var _stopping := false
	var _news := {"serial": 0}
	# Only the thread uses these.
	var _gateway: UPNPDevice
	var _looked_msec := -1000000
	var _shared := false
	var _public := ""
	var _home := ""
	var _opened := 0                         # the outside port that is open now; 0 for none
	var _ours := false                       # we made that entry, so we remove it

	func ask_for(port: int) -> void:
		_lock.lock()
		_wanted = port
		_lock.unlock()
		_bell.post()

	func stop() -> void:
		_lock.lock()
		_wanted = 0
		_stopping = true
		_lock.unlock()
		_bell.post()

	## What happened since `seen`, or an empty dictionary.
	func news(seen: int) -> Dictionary:
		_lock.lock()
		var out: Dictionary = _news.duplicate() if int(_news["serial"]) != seen else {}
		_lock.unlock()
		return out

	func run() -> void:
		_look(true)
		_tell(_after_look(), 0)
		while true:
			_bell.wait()
			var port := _want()
			if _opened != 0:
				_close()
			if port != 0:
				_tell(_open(port), port)
			else:
				_tell(_after_look(), 0)
			if _stopped():
				if _opened != 0:
					_close()
				return

	func _want() -> int:
		_lock.lock()
		var port := _wanted
		_lock.unlock()
		return port

	func _stopped() -> bool:
		_lock.lock()
		var yes := _stopping
		_lock.unlock()
		return yes

	func _tell(state: State, asked: int) -> void:
		_lock.lock()
		_news = {"serial": int(_news["serial"]) + 1, "state": state, "asked": asked,
			"public_ip": _public, "home_ip": _home, "outside_port": _opened}
		_lock.unlock()

	func _after_look() -> State:
		if _shared:
			return State.SHARED
		return State.READY if _gateway != null else State.NO_ROUTER

	## Finds the router and its address on the internet. Changes nothing on the router.
	## With several network adapters the question must go out on the right one, so they are tried in turn.
	func _look(thorough: bool) -> void:
		_gateway = null
		_shared = false
		_public = ""
		var ways: Array[String] = []
		for ip in adapters.slice(0, 2):
			ways.append(ip)
		if thorough or ways.is_empty():
			ways.append("")                  # let the system choose
		for way in ways:
			if _stopped():
				return
			var upnp := UPNP.new()
			upnp.discover_multicast_if = way
			upnp.discover(1000, 2, "InternetGatewayDevice")
			for i in upnp.get_device_count():
				var device := upnp.get_device(i)
				if device.is_valid_gateway():
					_gateway = device
					_shared = false
					_home = device.igd_our_addr
					_read_public()
					break
				# A router without a usable internet address of its own counts as not connected.
				if device.igd_status == UPNPDevice.IGD_STATUS_DISCONNECTED:
					_shared = true
			if _gateway != null or _shared:
				break
		_looked_msec = Time.get_ticks_msec()

	func _read_public() -> void:
		var ip := _gateway.query_external_address()
		_shared = ip != "" and not InviteCode.is_public(ip)
		_public = ip if InviteCode.is_public(ip) else ""

	func _open(port: int) -> State:
		if _gateway != null:
			_read_public()                   # it can be new since the last look
		if (_gateway == null or _public == "") and Time.get_ticks_msec() - _looked_msec > 5000:
			_look(false)
		if _shared:
			return State.SHARED
		if _gateway == null:
			return State.NO_ROUTER
		if _public == "":
			return State.REFUSED
		var refusals := 0
		for outside in range(port, mini(port + TRIES, 65536)):
			if _want() != port:
				return State.OPENING         # no longer hosting
			var entry := _entry(outside)
			var mine: bool = entry.get("client", "") == _home and int(entry.get("port", 0)) == port
			if entry.has("client") and not mine:
				continue                     # another device uses it
			if mine and entry["label"] != LABEL:
				_opened = outside            # the player opened it by hand: use it, and leave it there
				_ours = false
				return State.OPEN
			var result := _gateway.add_port_mapping(outside, port, LABEL, "UDP", LEASE_SEC)
			if result != UPNP.UPNP_RESULT_SUCCESS and result != UPNP.UPNP_RESULT_CONFLICT_WITH_OTHER_MAPPING:
				# Some routers only take entries without an end time.
				result = _gateway.add_port_mapping(outside, port, LABEL, "UDP", 0)
			if result == UPNP.UPNP_RESULT_SUCCESS or mine:
				_opened = outside            # `mine` is an entry left behind when the game crashed
				_ours = true
				return State.OPEN
			if result != UPNP.UPNP_RESULT_CONFLICT_WITH_OTHER_MAPPING:
				refusals += 1
				if refusals == 2:
					break
		return State.REFUSED

	func _close() -> void:
		if _ours and _gateway != null:
			_gateway.delete_port_mapping(_opened, "UDP")
		_opened = 0
		_ours = false

	## Asks the router who uses an outside port. Returns client, port and label, or nothing when the port is
	## free or the router doesn't say. Godot has no call for this question, so it is sent by hand.
	func _entry(outside: int) -> Dictionary:
		var service := _gateway.igd_service_type
		var body := ('<?xml version="1.0"?><s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/" '
			+ 's:encodingStyle="http://schemas.xmlsoap.org/soap/encoding/"><s:Body>'
			+ '<u:GetSpecificPortMappingEntry xmlns:u="%s"><NewRemoteHost></NewRemoteHost>' % service
			+ '<NewExternalPort>%d</NewExternalPort><NewProtocol>UDP</NewProtocol>' % outside
			+ '</u:GetSpecificPortMappingEntry></s:Body></s:Envelope>')
		var answer := _post(_gateway.igd_control_url, service + "#GetSpecificPortMappingEntry", body)
		var client := _value(answer, "NewInternalClient")
		if client == "":
			return {}
		return {"client": client, "port": int(_value(answer, "NewInternalPort")),
			"label": _value(answer, "NewPortMappingDescription")}

	## Sends one request and returns the answer's text, or "" after two seconds or any trouble.
	func _post(url: String, action: String, body: String) -> String:
		var rest := url.trim_prefix("http://")
		var host := rest.get_slice("/", 0)
		var path := rest.substr(host.length())
		var number := int(host.get_slice(":", 1)) if ":" in host else 80
		var limit := Time.get_ticks_msec() + 2000
		var http := HTTPClient.new()
		if http.connect_to_host(host.get_slice(":", 0), number) != OK:
			return ""
		var sent := false
		var out := PackedByteArray()
		while Time.get_ticks_msec() < limit:
			http.poll()
			match http.get_status():
				HTTPClient.STATUS_CONNECTED:
					if sent:
						break
					http.request(HTTPClient.METHOD_POST, path if path != "" else "/",
						["Content-Type: text/xml; charset=\"utf-8\"", "SOAPAction: \"%s\"" % action], body)
					sent = true
				HTTPClient.STATUS_BODY:
					out.append_array(http.read_response_body_chunk())
				HTTPClient.STATUS_RESOLVING, HTTPClient.STATUS_CONNECTING, HTTPClient.STATUS_REQUESTING:
					pass
				_:
					break
			OS.delay_msec(2)
		var code := http.get_response_code() if http.has_response() else 200
		http.close()
		return out.get_string_from_utf8() if code == 200 else ""

	func _value(xml: String, tag: String) -> String:
		var found := RegEx.create_from_string("<%s[^>]*>([^<]*)</%s>" % [tag, tag]).search(xml)
		return found.get_string(1).strip_edges().xml_unescape() if found else ""
