class_name InviteCode
extends RefCounted
## Invite codes. The code carries the host's address itself, so friends never see an IP number and nothing
## is looked up anywhere. There are two kinds:
## - 16 characters, XXXX-XXXX-XXXX-XXXX: the address on the internet, the address at home and the port that
##   is open on the router. It works for friends anywhere and on the same network. It ends in a check, so
##   nearly every typing mistake is noticed at once.
## - 12 letters, XXXX-XXXX-XXXX: one address and its port, for when there is only one (home or Tailscale).

const LETTERS := "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
const CODE_LETTERS := 12
const MAX_VALUE := 1 << 48          # 4 address bytes and 2 port bytes
const PAIR_LETTERS := "0123456789ABCDEFGHJKMNPQRSTVWXYZ"     # 32 characters, without I, L, O and U
const PAIR_LENGTH := 16
const GAME_PORT := 7777             # inside the home network the port is always this one
const CHECK_SIZE := 127
# The three ranges home networks use, counted after each other so that a home address fits in 25 bits.
const HOME_RANGES := [[0x0A000000, 1 << 24], [0xAC100000, 1 << 20], [0xC0A80000, 1 << 16]]
# Addresses nobody on the internet can reach: [first, bits that count]. 100.64 is shared by an internet
# provider's customers, and also used by Tailscale.
const NOT_PUBLIC := [[0x00000000, 8], [0x0A000000, 8], [0x64400000, 10], [0x7F000000, 8], [0xA9FE0000, 16],
	[0xAC100000, 12], [0xC0000000, 24], [0xC0000200, 24], [0xC0A80000, 16], [0xC6120000, 15], [0xC6336400, 24],
	[0xCB007100, 24], [0xE0000000, 3]]
# Words in the names of network adapters that don't lead to the home network.
const VIRTUAL_NAMES := ["virtual", "vbox", "vmware", "vmnet", "vethernet", "hyper-v", "wsl", "docker", "veth",
	"virbr", "br-", "tun", "tap", "wg", "wireguard", "vpn", "nord", "proton", "mullvad", "zerotier", "hamachi",
	"radmin", "tailscale", "ppp", "bluetooth", "loopback"]
const HOME_SEC := 3.0               # a computer on the same network answers at once, or not at all
const AWAY_SEC := 6.0


## "192.168.1.20", 7777 -> "QHZX-MKRA-TPWB". Returns "" if the address or port is not valid.
static func encode(ip: String, port: int) -> String:
	var number := _to_number(ip)
	if number < 0 or port < 1 or port > 65535:
		return ""
	var value := number * 65536 + port
	var letters := ""
	for i in CODE_LETTERS:
		letters = LETTERS[value % 26] + letters
		value = value / 26
	return "%s-%s-%s" % [letters.substr(0, 4), letters.substr(4, 4), letters.substr(8, 4)]


## Packs the internet address, the home address and the router's outside port into one 16-character code.
## Returns "" if one of them is not valid. The home address must be in a range that home networks use.
static func encode_pair(public_ip: String, home_ip: String, port: int) -> String:
	var away := _to_number(public_ip)
	var home := _home_to_index(_to_number(home_ip))
	if away < 0 or home < 0 or port < 1 or port > 65535:
		return ""
	# 80 bits in two halves of 40: internet address and the top 8 bits of the rest, then what is left.
	var rest := (home << 23) | (port << 7) | _check(away, home, port)
	var halves := [(away << 8) | (rest >> 40), rest & 0xFFFFFFFFFF]
	var out := ""
	for half: int in halves:
		for i in 8:
			out += PAIR_LETTERS[(half >> (35 - i * 5)) & 31]
	return "%s-%s-%s-%s" % [out.substr(0, 4), out.substr(4, 4), out.substr(8, 4), out.substr(12, 4)]


## Returns {"ip": String, "port": int, "home": String}, or an empty dictionary if the code is not valid.
## "home" is empty for a code with one address. Case, dashes and spaces do not matter. A plain address
## such as 81.2.69.142 or 81.2.69.142:7777 is accepted too, for hosts who opened the port by hand.
static func decode(code: String) -> Dictionary:
	var letters := code.strip_edges().to_upper().replace("-", "").replace(" ", "")
	if "." in letters:
		var port := int(letters.get_slice(":", 1)) if ":" in letters else GAME_PORT
		var plain := letters.get_slice(":", 0)
		if _to_number(plain) < 0 or port < 1 or port > 65535:
			return {}
		return {"ip": plain, "port": port, "home": ""}
	if letters.length() == PAIR_LENGTH:
		return _decode_pair(letters)
	if letters.length() != CODE_LETTERS:
		return {}
	var value := 0
	for i in letters.length():
		var index := LETTERS.find(letters[i])
		if index < 0:
			return {}
		value = value * 26 + index
	if value >= MAX_VALUE or value % 65536 < 1:
		return {}
	return {"ip": _to_ip(value / 65536), "port": value % 65536, "home": ""}


static func _decode_pair(letters: String) -> Dictionary:
	# These look alike, so either one is fine.
	letters = letters.replace("O", "0").replace("I", "1").replace("L", "1").replace("U", "V")
	var halves := [0, 0]
	for i in PAIR_LENGTH:
		var index := PAIR_LETTERS.find(letters[i])
		if index < 0:
			return {}
		halves[i / 8] = halves[i / 8] * 32 + index
	var away: int = halves[0] >> 8
	var rest: int = ((halves[0] & 255) << 40) | halves[1]
	var home := rest >> 23
	var port := (rest >> 7) & 0xFFFF
	var home_number := _index_to_home(home)
	if port < 1 or home_number < 0 or (rest & 127) != _check(away, home, port):
		return {}
	return {"ip": _to_ip(away), "port": port, "home": _to_ip(home_number)}


## A small sum over everything in the code. Nearly every wrong or swapped character changes it.
static func _check(away: int, home: int, port: int) -> int:
	return (away % CHECK_SIZE * 3 + home % CHECK_SIZE * 5 + port % CHECK_SIZE * 7 + 11) % CHECK_SIZE


## The addresses a joining player should try, in order. Each is {"ip", "port", "sec", "text"}: how long to wait
## for an answer, and what to tell the player meanwhile. The home address goes first only when this computer is on
## a network with the same first three numbers.
static func targets(info: Dictionary, my_addresses: PackedStringArray) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if info.get("home", "") == "":
		out.append({"ip": info["ip"], "port": info["port"], "sec": AWAY_SEC, "text": "Connecting to your friend..."})
		return out
	var home := {"ip": info["home"], "port": GAME_PORT, "sec": HOME_SEC, "text": "Looking for your friend on your network..."}
	var away := {"ip": info["ip"], "port": info["port"], "sec": AWAY_SEC, "text": "Looking for your friend over the internet..."}
	var near := false
	for ip in my_addresses:
		near = near or _same_network(ip, info["home"])
	out.append(home if near else away)
	out.append(away if near else home)
	return out


static func _same_network(a: String, b: String) -> bool:
	return _to_number(a) >= 0 and _to_number(a) >> 8 == _to_number(b) >> 8


## True for an address that can be reached from anywhere on the internet.
static func is_public(ip: String) -> bool:
	var number := _to_number(ip)
	if number < 0:
		return false
	for block in NOT_PUBLIC:
		var shift: int = 32 - block[1]
		if number >> shift == block[0] >> shift:
			return false
	return true


## This computer's Tailscale address (100.64.0.0 to 100.127.255.255), or "".
static func tailscale_address() -> String:
	for ip in IP.get_local_addresses():
		var number := _to_number(ip)
		if number >= 0 and number >> 22 == 0x64400000 >> 22:
			return ip
	return ""


## This computer's address in the home network, as well as can be guessed without asking the router.
static func home_address() -> String:
	var all := home_addresses()
	return all[0] if not all.is_empty() else "127.0.0.1"


## All addresses that could be the one in the home network, the likeliest first.
static func home_addresses(adapters: Array = IP.get_local_interfaces()) -> PackedStringArray:
	var found: Array = []
	for adapter: Dictionary in adapters:
		var label := ("%s %s" % [adapter.get("name", ""), adapter.get("friendly", "")]).to_lower()
		for ip: String in adapter.get("addresses", []):
			var number := _to_number(ip)
			# Not this computer itself, not "no network found", not Tailscale or a provider's shared range.
			if number < 0 or number >> 24 == 127 or number >> 16 == 0xA9FE or number >> 22 == 0x64400000 >> 22:
				continue
			var score := 0.0
			if number >> 16 == 0xC0A8:
				score = 3.0
			elif number >> 24 == 10:
				score = 2.0
			elif number >> 20 == 0xAC1:
				score = 1.0
			if number & 255 == 1:
				score -= 4.0              # .1 is the router's own number, or a virtual network on this computer
			if number >> 8 == 0xC0A838:
				score -= 4.0              # 192.168.56 is VirtualBox's own network
			for word: String in VIRTUAL_NAMES:
				if word in label:
					score -= 10.0
					break
			found.append([score - found.size() * 0.01, ip])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	return PackedStringArray(found.map(func(entry: Array) -> String: return entry[1]))


## "1.2.3.4" as one number, or -1 when it isn't an address like that.
static func _to_number(ip: String) -> int:
	var parts := ip.split(".")
	if parts.size() != 4:
		return -1
	var number := 0
	for part in parts:
		if not part.is_valid_int() or int(part) < 0 or int(part) > 255:
			return -1
		number = number * 256 + int(part)
	return number


static func _to_ip(number: int) -> String:
	return "%d.%d.%d.%d" % [(number >> 24) & 255, (number >> 16) & 255, (number >> 8) & 255, number & 255]


static func _home_to_index(number: int) -> int:
	var before := 0
	for block in HOME_RANGES:
		if number >= block[0] and number < block[0] + block[1]:
			return before + number - block[0]
		before += block[1]
	return -1


static func _index_to_home(index: int) -> int:
	for block in HOME_RANGES:
		if index < block[1]:
			return block[0] + index
		index -= block[1]
	return -1
