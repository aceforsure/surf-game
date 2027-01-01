class_name IslandData
extends Resource
## The baked island (art/island/island.res), written by tools/bake_island.gd and read by Island.

@export var origin := Vector2.ZERO          # world x and z of the height map's first point
@export var heights: Image                  # one float per metre
@export var ground: Array[ArrayMesh] = []   # terrain tiles, in world space
@export var stream: ArrayMesh
@export var falls: Array = []               # {mesh, foot, out, width, height}
@export var plants: Dictionary = {}         # kind -> Array of PackedFloat32Array (x, y, z, yaw, size 0..1)
@export var meshes: Dictionary = {}         # kind -> Array of ArrayMesh variants
@export var course_key := ""                # the course this was baked for; a test compares it
