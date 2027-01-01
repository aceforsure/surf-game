extends SceneTree
## Checks the invite codes: every address and port round-trips, mistypes and bad codes are refused, and a
## joining player tries the addresses in the right order.
## godot --headless --path . --script res://tests/invite_test.gd   (exits with the number of failures)

var _failures := 0


func _init() -> void:
	_one_address()
	_two_addresses()
	_order()
	_own_addresses()
	print("%d failures" % _failures)
	quit(_failures)


func _one_address() -> void:
	var cases := [["192.168.1.20", 7777], ["10.0.0.1", 1], ["100.101.102.103", 65535], ["0.0.0.0", 2], ["255.255.255.255", 7777]]
	for c in cases:
		var code: String = InviteCode.encode(c[0], c[1])
		_check("encodes %s:%d to 14 characters" % [c[0], c[1]], code.length() == 14 and code.count("-") == 2)
		var back := InviteCode.decode(code)
		_check("round-trips %s:%d (%s)" % [c[0], c[1], code], back.get("ip", "") == c[0] and back.get("port", 0) == c[1] and back.get("home", "x") == "")
	_check("a code from version 0.11 still works", InviteCode.decode("ABNA-JPUI-TNDH") == InviteCode.decode(InviteCode.encode("192.168.1.20", 7777)))
	var sample := InviteCode.encode("192.168.1.20", 7777)
	_check("spaces, lowercase and missing dashes are fine", InviteCode.decode("  " + sample.to_lower().replace("-", " ") + " ") == InviteCode.decode(sample))
	_check("empty code is refused", InviteCode.decode("").is_empty())
	_check("short code is refused", InviteCode.decode("ABCD-EFGH").is_empty())
	_check("digits are refused", InviteCode.decode("1234-5678-9012").is_empty())
	_check("a bad address is not encoded", InviteCode.encode("1.2.3", 7777) == "" and InviteCode.encode("1.2.3.999", 7777) == "")
	_check("a bad port is not encoded", InviteCode.encode("1.2.3.4", 0) == "" and InviteCode.encode("1.2.3.4", 70000) == "")
	_check("a plain address is accepted", InviteCode.decode("81.2.69.142") == {"ip": "81.2.69.142", "port": 7777, "home": ""} and InviteCode.decode("81.2.69.142:7780")["port"] == 7780)
	_check("a bad plain address is refused", InviteCode.decode("81.2.69").is_empty() and InviteCode.decode("81.2.69.300").is_empty())


func _two_addresses() -> void:
	var publics := ["81.2.69.142", "1.1.1.1", "223.255.255.254"]
	var homes := ["192.168.1.20", "192.168.255.255", "10.0.0.0", "10.255.255.255", "172.16.0.0", "172.31.255.255"]
	var good := true
	for away: String in publics:
		for home: String in homes:
			for port in [1, 7777, 7786, 65535]:
				var code := InviteCode.encode_pair(away, home, port)
				good = good and code.length() == 19 and code.count("-") == 3
				good = good and InviteCode.decode(code) == {"ip": away, "port": port, "home": home}
	_check("two addresses and a port round-trip", good)
	var sample := InviteCode.encode_pair("81.2.69.142", "192.168.1.20", 7777)
	var want := InviteCode.decode(sample)
	print("     a code looks like %s" % sample)
	_check("only clear characters", sample.replace("-", "").length() == 16 and not RegEx.create_from_string("[ILOU]").search(sample))
	_check("O for 0, and I or L for 1, are understood", InviteCode.decode(sample.replace("0", "O").replace("1", "l")) == want and InviteCode.decode(sample.replace("1", "i").to_lower()) == want)
	_check("without dashes too", InviteCode.decode(sample.replace("-", "")) == want)
	var missed := 0
	var typed := sample.replace("-", "")
	var tried := 0
	for i in 16:
		for letter in InviteCode.PAIR_LETTERS:
			if letter != typed[i]:
				tried += 1
				missed += 0 if InviteCode.decode(typed.left(i) + letter + typed.substr(i + 1)).is_empty() else 1
	_check("one wrong character is noticed (%d of %d slip through)" % [missed, tried], missed * 50 < tried)
	_check("a home address that isn't one is not encoded", InviteCode.encode_pair("81.2.69.142", "8.8.8.8", 7777) == "")


func _order() -> void:
	var info := InviteCode.decode(InviteCode.encode_pair("81.2.69.142", "192.168.1.20", 7779))
	var near := InviteCode.targets(info, ["10.0.0.5", "192.168.1.77"])
	_check("on the same network: home first, on the game's own port", near[0]["ip"] == "192.168.1.20" and near[0]["port"] == 7777 and near[1]["ip"] == "81.2.69.142" and near[1]["port"] == 7779)
	var far := InviteCode.targets(info, ["192.168.2.77"])
	_check("elsewhere: internet first, on the router's port", far[0]["ip"] == "81.2.69.142" and far[0]["port"] == 7779 and far[1]["ip"] == "192.168.1.20")
	_check("one address: one try", InviteCode.targets(InviteCode.decode(InviteCode.encode("100.101.102.103", 7777)), []).size() == 1)


func _own_addresses() -> void:
	for ip in ["0.0.0.0", "10.1.1.1", "100.64.0.1", "100.127.255.255", "127.0.0.1", "169.254.1.1", "172.16.0.1", "172.31.9.9", "192.168.0.1", "224.0.0.1", "255.255.255.255", "", "x"]:
		_check("'%s' is not an internet address" % ip, not InviteCode.is_public(ip))
	for ip in ["81.2.69.142", "100.63.255.255", "100.128.0.0", "172.15.0.1", "172.32.0.1", "192.167.1.1", "192.169.1.1"]:
		_check("%s is an internet address" % ip, InviteCode.is_public(ip))
	var windows := [
		{"name": "1", "friendly": "vEthernet (WSL)", "addresses": ["fe80::1", "172.28.64.1"]},
		{"name": "2", "friendly": "Ethernet 3", "addresses": ["192.168.56.1"]},
		{"name": "3", "friendly": "VMware Network Adapter VMnet8", "addresses": ["192.168.190.1"]},
		{"name": "4", "friendly": "Tailscale", "addresses": ["100.101.102.103"]},
		{"name": "5", "friendly": "Bluetooth Network Connection", "addresses": ["169.254.7.7"]},
		{"name": "6", "friendly": "NordLynx", "addresses": ["10.5.0.2"]},
		{"name": "7", "friendly": "Wi-Fi", "addresses": ["fe80::2", "10.0.0.14"]},
		{"name": "8", "friendly": "Loopback Pseudo-Interface 1", "addresses": ["127.0.0.1"]}]
	_check("the real adapter is picked among virtual ones", InviteCode.home_addresses(windows)[0] == "10.0.0.14")
	_check("two real adapters: the usual home range first", InviteCode.home_addresses([{"friendly": "Ethernet", "addresses": ["172.20.1.9"]}, {"friendly": "Wi-Fi", "addresses": ["192.168.0.9"]}])[0] == "192.168.0.9")
	_check("no adapter at all", InviteCode.home_addresses([]).is_empty())


func _check(label: String, ok: bool) -> void:
	print("%s %s" % ["PASS" if ok else "FAIL", label])
	if not ok:
		_failures += 1
