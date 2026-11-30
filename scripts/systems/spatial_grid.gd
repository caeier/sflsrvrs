extends RefCounted

const EnemyScript = preload("res://scripts/entities/enemy.gd")

## Zero-allocation flat Spatial Hash Grid for O(N) enemy separation,
## segment-circle projectile queries, AoE queries, and ring-expanding nearest search.

const CELL_SIZE: float = 64.0
const INV_CELL: float = 1.0 / 64.0
const BUCKET_COUNT: int = 2048
const BUCKET_MASK: int = 2047
const MAX_REGULAR_RADIUS: float = 24.0

var head: PackedInt32Array = PackedInt32Array()
var next: PackedInt32Array = PackedInt32Array()
var cell_x: PackedInt32Array = PackedInt32Array()
var cell_y: PackedInt32Array = PackedInt32Array()
var boss_indices: PackedInt32Array = PackedInt32Array()
var boss_count: int = 0

var result_buf: PackedInt32Array = PackedInt32Array()
var result_count: int = 0

var sep_buf: PackedInt32Array = PackedInt32Array()
var sep_count: int = 0

var _visited_buckets: PackedInt32Array = PackedInt32Array()
var _query_stamp: int = 0


func _init() -> void:
	head.resize(BUCKET_COUNT)
	head.fill(-1)
	_visited_buckets.resize(BUCKET_COUNT)
	_visited_buckets.fill(0)
	result_buf.resize(128)
	sep_buf.resize(64)
	next.resize(256)
	cell_x.resize(256)
	cell_y.resize(256)
	boss_indices.resize(16)


func rebuild(enemies: Array) -> void:
	head.fill(-1)
	boss_count = 0
	var n: int = enemies.size()
	if next.size() < n:
		var new_cap: int = maxi(n, next.size() * 2)
		next.resize(new_cap)
		cell_x.resize(new_cap)
		cell_y.resize(new_cap)

	for i in range(n):
		var e: EnemyScript = enemies[i] as EnemyScript
		if e == null or not e.alive:
			continue
		var rad: float = e.radius
		if rad > MAX_REGULAR_RADIUS:
			if boss_count >= boss_indices.size():
				boss_indices.resize(boss_indices.size() * 2)
			boss_indices[boss_count] = i
			boss_count += 1
			continue
		var pos: Vector2 = e.position
		var cx: int = int(floor(pos.x * INV_CELL))
		var cy: int = int(floor(pos.y * INV_CELL))
		cell_x[i] = cx
		cell_y[i] = cy
		var b: int = ((cx * 73856093) ^ (cy * 19349663)) & BUCKET_MASK
		next[i] = head[b]
		head[b] = i


func _next_stamp() -> int:
	_query_stamp += 1
	if _query_stamp >= 2000000000:
		_visited_buckets.fill(0)
		_query_stamp = 1
	return _query_stamp


func query_circle(center: Vector2, radius: float) -> void:
	var pad: float = radius + MAX_REGULAR_RADIUS
	query_aabb(center - Vector2(pad, pad), center + Vector2(pad, pad))


func query_aabb(min_p: Vector2, max_p: Vector2) -> void:
	result_count = 0
	var min_cx: int = int(floor(min_p.x * INV_CELL))
	var max_cx: int = int(floor(max_p.x * INV_CELL))
	var min_cy: int = int(floor(min_p.y * INV_CELL))
	var max_cy: int = int(floor(max_p.y * INV_CELL))
	var stamp: int = _next_stamp()

	for b_i in range(boss_count):
		var bi: int = boss_indices[b_i]
		if result_count >= result_buf.size():
			result_buf.resize(result_buf.size() * 2)
		result_buf[result_count] = bi
		result_count += 1

	for cx in range(min_cx, max_cx + 1):
		var hx: int = cx * 73856093
		for cy in range(min_cy, max_cy + 1):
			var b: int = (hx ^ (cy * 19349663)) & BUCKET_MASK
			if _visited_buckets[b] == stamp:
				continue
			_visited_buckets[b] = stamp
			var idx: int = head[b]
			while idx != -1:
				if cell_x[idx] >= min_cx and cell_x[idx] <= max_cx and cell_y[idx] >= min_cy and cell_y[idx] <= max_cy:
					if result_count >= result_buf.size():
						result_buf.resize(result_buf.size() * 2)
					result_buf[result_count] = idx
					result_count += 1
				idx = next[idx]


func query_separation(pos: Vector2, min_radius: float) -> void:
	sep_count = 0
	var pad: float = min_radius + MAX_REGULAR_RADIUS
	var min_cx: int = int(floor((pos.x - pad) * INV_CELL))
	var max_cx: int = int(floor((pos.x + pad) * INV_CELL))
	var min_cy: int = int(floor((pos.y - pad) * INV_CELL))
	var max_cy: int = int(floor((pos.y + pad) * INV_CELL))
	var stamp: int = _next_stamp()

	for b_i in range(boss_count):
		var bi: int = boss_indices[b_i]
		if sep_count >= sep_buf.size():
			sep_buf.resize(sep_buf.size() * 2)
		sep_buf[sep_count] = bi
		sep_count += 1

	for cx in range(min_cx, max_cx + 1):
		var hx: int = cx * 73856093
		for cy in range(min_cy, max_cy + 1):
			var b: int = (hx ^ (cy * 19349663)) & BUCKET_MASK
			if _visited_buckets[b] == stamp:
				continue
			_visited_buckets[b] = stamp
			var idx: int = head[b]
			while idx != -1:
				if cell_x[idx] >= min_cx and cell_x[idx] <= max_cx and cell_y[idx] >= min_cy and cell_y[idx] <= max_cy:
					if sep_count >= sep_buf.size():
						sep_buf.resize(sep_buf.size() * 2)
					sep_buf[sep_count] = idx
					sep_count += 1
				idx = next[idx]


func find_nearest_index(origin: Vector2, max_range: float, enemies: Array) -> int:
	var best_idx: int = -1
	var best_d_sq: float = max_range * max_range
	var ocx: int = int(floor(origin.x * INV_CELL))
	var ocy: int = int(floor(origin.y * INV_CELL))
	var max_ring: int = int(ceil((max_range + MAX_REGULAR_RADIUS) * INV_CELL)) + 1
	var stamp: int = _next_stamp()

	for b_i in range(boss_count):
		var bi: int = boss_indices[b_i]
		var be: EnemyScript = enemies[bi] as EnemyScript
		if be != null and be.alive:
			var bd_sq: float = origin.distance_squared_to(be.position)
			if bd_sq <= best_d_sq:
				best_d_sq = bd_sq
				best_idx = bi

	for ring in range(max_ring + 1):
		var min_cx: int = ocx - ring
		var max_cx: int = ocx + ring
		var min_cy: int = ocy - ring
		var max_cy: int = ocy + ring

		for cx in range(min_cx, max_cx + 1):
			var hx: int = cx * 73856093
			for cy in range(min_cy, max_cy + 1):
				if ring > 0 and cx != min_cx and cx != max_cx and cy != min_cy and cy != max_cy:
					continue
				var b: int = (hx ^ (cy * 19349663)) & BUCKET_MASK
				if _visited_buckets[b] == stamp:
					continue
				_visited_buckets[b] = stamp
				var idx: int = head[b]
				while idx != -1:
					if cell_x[idx] == cx and cell_y[idx] == cy:
						var e: EnemyScript = enemies[idx] as EnemyScript
						if e != null and e.alive:
							var d_sq: float = origin.distance_squared_to(e.position)
							if d_sq <= best_d_sq:
								best_d_sq = d_sq
								best_idx = idx
					idx = next[idx]

		if best_idx != -1 and ring >= 1:
			var min_next_dist: float = float(ring) * CELL_SIZE
			if best_d_sq <= min_next_dist * min_next_dist:
				return best_idx

	return best_idx
