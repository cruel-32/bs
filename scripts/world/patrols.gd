extends RefCounted
## 길목마다 개별 재등장 시간을 둔다. 수동으로 소환한 적은 보상을 주지 않는다.
const POSTS := [
	[Vector2(58,-9),"melee","야영지 경비병"],
	[Vector2(68,55),"slinger","호숫길 새총꾼"],
	[Vector2(-121,-16),"melee","서부 약탈자"],
	[Vector2(-45,94),"melee","남부 척후병"],
	[Vector2(105,-256),"slinger","북부 사냥꾼"],
	[Vector2(640,151),"slinger","동부 매복병"],
	[Vector2(-656,-211),"melee","서부 파수꾼"],
	[Vector2(223,-701),"slinger","북부 초병"],
	[Vector2(-156,670),"melee","남부 파수꾼"],
	[Vector2(1500,343),"melee","관문 수비병"],
	[Vector2(-1446,-471),"slinger","제단 사냥꾼"],
	[Vector2(414,-1564),"slinger","서리 초병"],
	[Vector2(-345,1404),"melee","신전 약탈자"]
]
var active := {}
var cooldown := {}


func stream(field: Node, pos: Vector2, delta: float) -> void:
	for id in POSTS.size():
		if cooldown.has(id):
			cooldown[id] -= delta
			if cooldown[id] > 0:
				continue
			cooldown.erase(id)
		var p: Vector2 = POSTS[id][0]
		var distance := pos.distance_to(p)
		if active.has(id) and not is_instance_valid(active[id]):
			active.erase(id)
		if active.has(id):
			if distance > 90:
				active[id].queue_free()
				active.erase(id)
			continue
		var at := Vector3(p.x,0,p.y)
		if distance < 48 and field.terrain.ground_loaded(at):
			var enemy = field.spawn_goblin(at,POSTS[id][1],POSTS[id][2])
			active[id] = enemy
			enemy.defeated.connect(_reward.bind(field,id),CONNECT_ONE_SHOT)
			break


func _reward(field: Node,id: int) -> void:
	active.erase(id)
	cooldown[id] = 90.0
	field.bag.reward()
	field.meadow._notify("금화 +%d   ·   보유 %d G" % [field.bag.BOUNTY,field.bag.gold])
