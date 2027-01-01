extends SceneTree
## Checks the invite codes: every address and port round-trips, and bad codes are refused.
## godot --headless --path . --script res://tests/invite_test.gd   (exits with the number of failures)

var _failures := 0


func _init() -> void:
	var cases := [["192.168.1.20", 7777], ["10.0.0.1", 1], ["100.101.102.103", 65535], ["0.0.0.0", 2], ["255.255.255.255", 7777]]
	for c in cases:
		var code: String = InviteCode.encode(c[0], c[1])
		_check("encodes %s:%d to 14 characters" % [c[0], c[1]], code.length() == 14 and code.count("-") == 2)
		var back := InviteCode.decode(code)
		_check("round-trips %s:%d (%s)" % [c[0], c[1], code], back.get("ip", "") == c[0] and back.get("port", 0) == c[1])
	_check("spaces around the code are accepted", InviteCode.decode("  " + InviteCode.encode("192.168.1.20", 7777) + " ") == InviteCode.decode(InviteCode.encode("192.168.1.20", 7777)))
	var sample := InviteCode.encode("192.168.1.20", 7777)
	_check("lowercase decodes the same", InviteCode.decode(sample.to_lower()) == InviteCode.decode(sample))
	_check("no dashes decodes the same", InviteCode.decode(sample.replace("-", "")) == InviteCode.decode(sample))
	_check("empty code is refused", InviteCode.decode("").is_empty())
	_check("short code is refused", InviteCode.decode("ABCD-EFGH").is_empty())
	_check("digits are refused", InviteCode.decode("1234-5678-9012").is_empty())
	_check("a bad address is not encoded", InviteCode.encode("1.2.3", 7777) == "" and InviteCode.encode("1.2.3.999", 7777) == "")
	_check("a bad port is not encoded", InviteCode.encode("1.2.3.4", 0) == "" and InviteCode.encode("1.2.3.4", 70000) == "")
	var best := InviteCode.best_address()
	_check("best address is an IPv4 address", best.split(".").size() == 4)
	print("%d failures" % _failures)
	quit(_failures)


func _check(label: String, ok: bool) -> void:
	print("%s %s" % ["PASS" if ok else "FAIL", label])
	if not ok:
		_failures += 1
