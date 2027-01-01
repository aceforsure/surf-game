class_name MapList
extends RefCounted
## The maps a player can choose from in the lobby. To add a map, add one entry here: its name and
## its thumbnail (a small picture, about 16:9). Index 0 is the first map, the one loaded at start.
## A thumbnail that isn't in res:// yet shows a plain sky-coloured card instead.

const MAPS := [
	{"name": "Surfer's Paradise", "thumb": "res://art/maps/surfers_paradise.png"},
]


static func count() -> int:
	return MAPS.size()


static func name_of(index: int) -> String:
	return str(MAPS[index]["name"])


static func thumb_path(index: int) -> String:
	return str(MAPS[index]["thumb"])
