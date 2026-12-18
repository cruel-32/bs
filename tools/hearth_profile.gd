extends SceneTree
## 고정 위치의 환경 갱신 CPU 비용. 렌더링과 물리 시간은 제외한다.
func _initialize():
	call_deferred("run")


func run():
	var f = load("res://scenes/main.tscn").instantiate()
	root.add_child(f)
	var fx = f.ambience
	fx.set_process(false)
	fx.tier = f.quality
	f.meadow.detailed.show()
	for pos in [f.meadow.CENTER,fx.CAMP,Vector3(500,0,500)]:
		var samples := []
		fx._hearth(pos)
		for batch in 11:
			var start := Time.get_ticks_usec()
			for i in 1000:
				fx.clock += 1.0/60
				fx._hearth(pos)
			samples.append((Time.get_ticks_usec()-start)/1000.0)
		samples.sort()
		print(pos," median us ",samples[5])
	quit()
