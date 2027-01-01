class_name InviteCode
extends RefCounted
## Invite codes. A host's address and port are packed into 12 letters, shown as XXXX-XXXX-XXXX.
## Nothing is looked up on the internet: the code carries the address itself, so friends never see
## an IP number. A Tailscale address is used when the host has one, because it reaches friends
## anywhere. Otherwise the local network address is used.

const LETTERS := "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
const CODE_LETTERS := 12
const MAX_VALUE := 1 << 48          # 4 address bytes and 2 port bytes


## "192.168.1.20", 7777 -> "QHZX-MKRA-TPWB". Returns "" if the address or port is not valid.
static func encode(ip: String, port: int) -> String:
	var parts := ip.split(".")
	if parts.size() != 4 or port < 1 or port > 65535:
		return ""
	var value := 0
	for part in parts:
		if not part.is_valid_int():
			return ""
		var octet := int(part)
		if octet < 0 or octet > 255:
			return ""
		value = value * 256 + octet
	value = value * 65536 + port
	var letters := ""
	for i in CODE_LETTERS:
		letters = LETTERS[value % 26] + letters
		value = value / 26
	return "%s-%s-%s" % [letters.substr(0, 4), letters.substr(4, 4), letters.substr(8, 4)]


## Returns {"ip": String, "port": int}, or an empty dictionary if the code is not valid.
## Case, dashes and spaces do not matter.
static func decode(code: String) -> Dictionary:
	var letters := code.strip_edges().to_upper().replace("-", "").replace(" ", "")
	if letters.length() != CODE_LETTERS:
		return {}
	var value := 0
	for i in letters.length():
		var index := LETTERS.find(letters[i])
		if index < 0:
			return {}
		value = value * 26 + index
	if value >= MAX_VALUE:
		return {}
	var port := value % 65536
	var packed := value / 65536
	if port < 1:
		return {}
	var ip := "%d.%d.%d.%d" % [(packed >> 24) & 255, (packed >> 16) & 255, (packed >> 8) & 255, packed & 255]
	return {"ip": ip, "port": port}


## The address a friend should use to reach this machine: Tailscale first, then the local network.
static func best_address() -> String:
	var lan := ""
	for ip in IP.get_local_addresses():
		var parts := ip.split(".")
		if parts.size() != 4:
			continue
		# Tailscale uses 100.64.0.0 to 100.127.255.255.
		if parts[0] == "100" and int(parts[1]) >= 64 and int(parts[1]) <= 127:
			return ip
		if lan.is_empty() and (ip.begins_with("192.168.") or ip.begins_with("10.") or ip.begins_with("172.")):
			lan = ip
	return lan if not lan.is_empty() else "127.0.0.1"
