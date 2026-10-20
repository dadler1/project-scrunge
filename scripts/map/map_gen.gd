extends RefCounted
## Slay-the-Spire-style floor generation (host only; the result is synced through Run).
## MAP_PATHS walks climb from row 0 to the last row, each step moving to the column
## left, straight or right without crossing an earlier path. Every cell a walk touches
## becomes a room, and every room on the last row leads to the boss.
##
## Node: {"id", "row", "col", "x", "y", "type", "next": [ids]}
## x and y are 0..1 layout positions (row 0 at the bottom, boss at the top).


static func generate(_floor_num: int, rng: RandomNumberGenerator) -> Array:
	var rows: int = Data.MAP_ROWS
	var cols: int = Data.MAP_COLS
	var edges := {}  # Vector2i(row, col) -> Array of next cols
	var cells := {}  # Vector2i(row, col) -> true
	var first_start := -1
	for p in Data.MAP_PATHS:
		var c := rng.randi_range(0, cols - 1)
		if p == 1:
			while c == first_start:  # guarantee at least two starting rooms
				c = rng.randi_range(0, cols - 1)
		if p == 0:
			first_start = c
		cells[Vector2i(0, c)] = true
		for r in rows - 1:
			var options := [c - 1, c, c + 1].filter(func(x): return x >= 0 and x < cols)
			_shuffle(options, rng)
			var nc: int = options[0]
			for o in options:
				if not _crosses(edges, r, c, o):
					nc = o
					break
			var key := Vector2i(r, c)
			if not edges.has(key):
				edges[key] = []
			if not edges[key].has(nc):
				edges[key].append(nc)
			c = nc
			cells[Vector2i(r + 1, c)] = true

	# Ids in row order, left to right.
	var keys: Array = cells.keys()
	keys.sort_custom(func(a, b): return a.x < b.x or (a.x == b.x and a.y < b.y))
	var ids := {}
	var nodes: Array = []
	for k in keys:
		ids[k] = nodes.size()
		nodes.append({
			"id": nodes.size(), "row": k.x, "col": k.y, "type": "combat", "next": [],
			"x": (k.y + 0.5) / cols + rng.randf_range(-0.025, 0.025),
			"y": (k.x + 0.5) / (rows + 1) + rng.randf_range(-0.012, 0.012),
		})
	var boss := {"id": nodes.size(), "row": rows, "col": -1, "type": "boss", "next": [],
		"x": 0.5, "y": (rows + 0.6) / (rows + 1)}
	for k in keys:
		var n: Dictionary = nodes[ids[k]]
		if k.x == rows - 1:
			n.next = [boss.id]
		else:
			for nc in edges.get(k, []):
				n.next.append(ids[Vector2i(k.x + 1, nc)])
			n.next.sort()
	nodes.append(boss)
	_assign_types(nodes, rng)
	return nodes


## Moving from (r, c) to (r+1, nc) crosses an existing edge (r, nc) -> (r+1, c).
static func _crosses(edges: Dictionary, r: int, c: int, nc: int) -> bool:
	if nc == c:
		return false
	return edges.get(Vector2i(r, nc), []).has(c)


static func _shuffle(arr: Array, rng: RandomNumberGenerator) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t = arr[i]
		arr[i] = arr[j]
		arr[j] = t


static func _allowed(type: String, row: int) -> bool:
	return row >= Data.MAP_MIN_ROW.get(type, 1) and row <= Data.MAP_MAX_ROW.get(type, Data.MAP_ROWS - 2)


static func _assign_types(nodes: Array, rng: RandomNumberGenerator) -> void:
	var last_row: int = Data.MAP_ROWS - 1
	var parents := {}  # id -> [parent ids]
	for n in nodes:
		for nid in n.next:
			if not parents.has(nid):
				parents[nid] = []
			parents[nid].append(n.id)
	for n in nodes:
		if n.type == "boss":
			continue
		if n.row == 0:
			n.type = "combat"
		elif n.row == last_row:
			n.type = "rest"
		else:
			# Re-roll a few times to avoid the same special room twice in a row on a path.
			for attempt in 8:
				n.type = _weighted(n.row, rng)
				if n.type == "combat" or not parents.get(n.id, []).any(func(pid): return nodes[pid].type == n.type):
					break
	# Make sure every floor shows off each kind of room at least once.
	for t in Data.MAP_GUARANTEED:
		if nodes.any(func(n): return n.type == t):
			continue
		var spots := nodes.filter(func(n): return n.type == "combat" and n.row > 0 and _allowed(t, n.row))
		if not spots.is_empty():
			spots[rng.randi_range(0, spots.size() - 1)].type = t


static func _weighted(row: int, rng: RandomNumberGenerator) -> String:
	var pool := {}
	var total := 0
	for t in Data.MAP_WEIGHTS:
		if _allowed(t, row):
			pool[t] = Data.MAP_WEIGHTS[t]
			total += pool[t]
	var roll := rng.randi_range(0, total - 1)
	for t in pool:
		roll -= pool[t]
		if roll < 0:
			return t
	return "combat"
