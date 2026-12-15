extends RefCounted
## Atelier v4 캐릭터 (사용자 제공 모델, assets/characters/atelier/)
## 네 GLB(공통 바디·오피스·스포츠·액티브)는 같은 뼈 53개와 바인드 자세를 쓴다.
## 공통 바디(속옷 차림)를 바탕으로 두고, 다른 세 파일에서는 옷 메시(+ 옷에 맞춘 목)만 떼어 와
## 같은 Skeleton3D 에 붙인다 → 복장은 메시를 켜고 끄기만 하면 되고, 뼈 움직임(VrmGirl)은 하나로 공유.
##
## 사용: var a := AtelierGirl.new(); var root := a.build(); VrmGirl.setup(root); a.apply()
## 보기 상태: outfit(복장 번호), clothes_only(옷만 보기), glasses(안경), hidden(파츠별로 끈 메시 이름)

const DIR := "res://assets/characters/atelier/"
const BASE_FILE := "00_Common_Body_v4.glb"

## 복장: [보이는 이름, 파일(기본은 바탕 파일), 이 복장 메시 이름 앞부분]
## 이 모델은 발 간격이 좁아 서 있으면 두 신발이 겹침 → 다리를 바깥으로 이만큼(라디안) 벌림 (VrmGirl.leg_spread)
const LEG_SPREAD := 0.04
const OUTFITS := [
	["기본(속옷)", "", "Ivory_"],
	["오피스", "01_Office_v4.glb", "Office_"],
	["스포츠", "02_Sport_v4.glb", "Sport_"],
	["액티브", "03_Active_v4.glb", "Active_"],
]
## 맨몸 메시 (기본 복장일 때만 보임: 다른 복장 파일은 옷 안에 필요한 피부를 옷 메시에 포함)
const BARE_BODY := ["Body_Upper", "Body_Lower", "Feet"]
const GLASSES := ["Glasses_Frame", "Glasses_Hinges"]

## 파츠 목록에 보일 분류 (메시 이름 앞부분 → 분류 이름)
const GROUPS := [
	["머리카락", ["Hair_"]],
	["얼굴", ["Face", "Eye_", "Iris_", "Lashes_", "Brow_"]],
	["안경", ["Glasses_"]],
	["몸", ["Neck", "Forearms", "Body_", "Feet"]],
	["옷", ["Ivory_", "Office_", "Sport_", "Active_"]],
]
## 파츠 이름 한국어
const PART_NAMES := {
	"Hair_Bun": "올림머리", "Hair_Back": "뒷머리", "Hair_Fringe": "앞머리", "Hair_Side_L": "왼쪽 옆머리", "Hair_Side_R": "오른쪽 옆머리",
	"Face": "얼굴", "Face_Mid": "눈가", "Eye_L": "왼쪽 눈", "Eye_R": "오른쪽 눈", "Iris_L": "왼쪽 눈동자", "Iris_R": "오른쪽 눈동자",
	"Lashes_L": "왼쪽 속눈썹", "Lashes_R": "오른쪽 속눈썹", "Brow_L": "왼쪽 눈썹", "Brow_R": "오른쪽 눈썹",
	"Glasses_Frame": "안경테", "Glasses_Hinges": "안경 경첩",
	"Neck": "목", "Forearms": "팔", "Body_Upper": "상체", "Body_Lower": "하체", "Feet": "발",
	"Ivory_Top": "브라", "Ivory_Bottom": "팬티",
	"Office_Blouse": "블라우스", "Office_Skirt_Hosiery": "스커트·스타킹", "Office_Heels": "하이힐",
	"Sport_Tank": "나시", "Sport_Shorts": "반바지", "Sport_Slides": "슬리퍼",
	"Active_Tee": "반팔티", "Active_Leggings": "레깅스", "Active_Sneakers": "운동화",
}

var outfit := 0
var clothes_only := false
var glasses := true
var hidden := {}                 ## 파츠별로 끈 메시 이름 → true
var meshes := {}                 ## 메시 이름 → MeshInstance3D (복장 목은 "<앞부분>Neck")
var root: Node3D
var dir := DIR                   ## GLB 폴더. 절대 경로(/…)면 가져오기 없이 바로 읽음 (도구: 원본·줄인 모델 비교용)


## 바탕 모델에 다른 복장의 옷 메시를 붙인 장면을 만든다
func build() -> Node3D:
	root = _load(BASE_FILE)
	var skel := _find_skeleton(root)
	_collect(root)
	for o in OUTFITS:
		if o[1] == "":
			continue
		var other: Node = _load(o[1])
		var prefix: String = o[2]
		for mi in _all_meshes(other):
			var n := String(mi.name)
			if not (n.begins_with(prefix) or n == "Neck"):
				continue
			mi.owner = null
			mi.get_parent().remove_child(mi)
			if n == "Neck":
				mi.name = prefix + "Neck"   # 옷 깃에 맞춘 목 (오피스 목은 깃 안쪽까지 있음)
			skel.add_child(mi)
			mi.skeleton = mi.get_path_to(skel)
			meshes[String(mi.name)] = mi
		other.free()
	return root


## 지금 보기 상태대로 메시를 켜고 끈다
func apply() -> void:
	for n: String in meshes:
		(meshes[n] as MeshInstance3D).visible = is_shown(n)


## 지금 복장의 옷 메시인지 (목 제외)
func is_clothes(n: String) -> bool:
	return n.begins_with(String(OUTFITS[outfit][2])) and not n.ends_with("Neck")


## 이 복장·보기 상태에서 보일 수 있는 메시인지 (파츠별로 끈 것은 따로)
func available(n: String) -> bool:
	if is_clothes(n):
		return true
	for o in OUTFITS:
		if n.begins_with(String(o[2])) and String(o[2]) != String(OUTFITS[outfit][2]):
			return false    # 다른 복장의 옷·목
	if clothes_only:
		return false        # 옷만 보기: 몸·머리·얼굴·안경 숨김
	if n == "Neck" or n in BARE_BODY:
		return outfit == 0  # 맨몸은 기본(속옷) 복장에서만. 다른 복장은 옷 메시에 피부·목이 들어 있음
	if n in GLASSES:
		return glasses
	return true


func is_shown(n: String) -> bool:
	return available(n) and not hidden.has(n)


## 메시 분류 이름 (파츠 목록 묶음)
func category(n: String) -> String:
	if n.ends_with("Neck"):
		return "몸"
	for g in GROUPS:
		for p: String in g[1]:
			if n.begins_with(p):
				return g[0]
	return "기타"


## 파츠 목록에 띄울 메시들 (지금 보일 수 있는 것만): [[분류, [이름…]], …]
func part_list() -> Array:
	var out := []
	for g in GROUPS + [["기타", []]]:
		var names := []
		for n: String in meshes:
			if available(n) and category(n) == g[0]:
				names.append(n)
		if not names.is_empty():
			out.append([g[0], names])
	return out


func part_name(n: String) -> String:
	if n.ends_with("Neck"):
		return "목"
	return PART_NAMES.get(n, n)


func _load(file: String) -> Node3D:
	if dir.begins_with("/"):
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		doc.append_from_file(dir.path_join(file), state)
		return doc.generate_scene(state) as Node3D
	return (load(dir + file) as PackedScene).instantiate()


func _collect(n: Node) -> void:
	for mi in _all_meshes(n):
		meshes[String(mi.name)] = mi


static func _all_meshes(n: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if n is MeshInstance3D:
		out.append(n)
	for c in n.get_children():
		out.append_array(_all_meshes(c))
	return out


static func _find_skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n
	for c in n.get_children():
		var s := _find_skeleton(c)
		if s:
			return s
	return null
