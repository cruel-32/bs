extends SceneTree
## 파일 단위 업데이트 자료 만들기 — CI 에서 내보낸 .pck 로 실행
##   godot --headless --path . -s tools/make_update.gd -- --pck build/BS.pck --out <폴더> \
##       --build 12 --commit abc123 --full /download/BS-windows.zip
## <폴더>/manifest.json  { build, engine, full, files: { 경로: {md5, sha256, size} } }
## <폴더>/files/<md5>     파일 내용 (내용이 같으면 한 번만)
## 게임(scripts/update/updater.gd)은 manifest 를 자기 파일과 비교해 다른 것만 files/ 에서 받는다.


func _initialize() -> void:
	var a := _args()
	if not a.has("pck") or not a.has("out"):
		_die("--pck 와 --out 이 필요함")
		return
	var entries := read_pck(String(a.pck))
	if entries.is_empty():
		_die("pck 를 읽을 수 없음: " + String(a.pck))
		return
	var out := String(a.out)
	DirAccess.make_dir_recursive_absolute(out + "/files")
	var src := FileAccess.open(String(a.pck), FileAccess.READ)
	var files := {}
	var total := 0
	for e in entries:
		src.seek(e.offset)
		var data := src.get_buffer(e.size)
		var md5: String = e.md5
		if data.size() != e.size:
			_die("pck 가 잘렸음: " + e.path)
			return
		var ctx := HashingContext.new()
		ctx.start(HashingContext.HASH_MD5)
		ctx.update(data)
		if ctx.finish().hex_encode() != md5:
			_die("md5 불일치: " + e.path)
			return
		ctx = HashingContext.new()
		ctx.start(HashingContext.HASH_SHA256)
		ctx.update(data)
		files[e.path] = {"md5": md5, "sha256": ctx.finish().hex_encode(), "size": e.size}
		var fp := out + "/files/" + md5
		if not FileAccess.file_exists(fp):
			var f := FileAccess.open(fp, FileAccess.WRITE)
			f.store_buffer(data)
			f.close()
		total += e.size
	var ev := Engine.get_version_info()
	var manifest := {
		"build": int(a.get("build", "0")),
		"commit": String(a.get("commit", "")),
		"engine": "%d.%d.%d" % [ev.major, ev.minor, ev.patch],
		"published": Time.get_datetime_string_from_system(true) + "Z",
		"full": String(a.get("full", "/")),
		"files_url": "files/",
		"files": files,
	}
	var mf := FileAccess.open(out + "/manifest.json", FileAccess.WRITE)
	mf.store_string(JSON.stringify(manifest, " "))
	mf.close()
	print("[make_update] %s: 빌드 %s, 파일 %d개, %.1f MB" % [out, manifest.build, files.size(), total / 1048576.0])
	quit(0)


## .pck 의 파일 목록 [{path, offset(파일 시작 절대 위치), size, md5}] — Godot 4 pck 형식 2~4
static func read_pck(path: String) -> Array:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_buffer(4).get_string_from_ascii() != "GDPC":
		return []
	var fmt := f.get_32()
	f.get_32(); f.get_32(); f.get_32()      # 엔진 버전
	var flags := 0
	var file_base := 0
	if fmt >= 2:
		flags = f.get_32()
		file_base = f.get_64()
	if flags & 1:
		return []       # 암호화된 디렉터리는 지원 안 함
	if fmt >= 3:
		var dir_offset := f.get_64()
		f.seek(dir_offset)
	else:
		for i in 16:
			f.get_32()
	var rel := (flags & 2) != 0       # 파일 위치가 file_base 기준
	var count := f.get_32()
	var out := []
	for i in count:
		var plen := f.get_32()
		var p := f.get_buffer(plen).get_string_from_utf8()
		var ofs := f.get_64()
		var size := f.get_64()
		var md5 := f.get_buffer(16).hex_encode()
		var fl := 0
		if fmt >= 2:
			fl = f.get_32()
		if fl & 1:
			return []   # 암호화된 파일
		if p.begins_with("res://"):
			p = p.substr(6)
		out.append({"path": p, "offset": ofs + (file_base if rel else 0), "size": size, "md5": md5})
	return out


func _args() -> Dictionary:
	var d := {}
	var args := OS.get_cmdline_user_args()
	var i := 0
	while i < args.size():
		if args[i].begins_with("--") and i + 1 < args.size():
			d[args[i].substr(2)] = args[i + 1]
			i += 2
		else:
			i += 1
	return d


func _die(msg: String) -> void:
	printerr("[make_update] " + msg)
	quit(1)
