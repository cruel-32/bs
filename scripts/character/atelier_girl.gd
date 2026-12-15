extends RefCounted
## 사용자 제공 캐릭터 (assets/characters/hero/). 예전엔 Atelier v4(공통 바디+옷)였고 구조를 그대로 씀.
## 바탕 파일을 두고, 다른 복장 파일에서는 그 복장 메시만 떼어 와
## 같은 Skeleton3D 에 붙인다 → 복장은 메시를 켜고 끄기만 하면 되고, 뼈 움직임(VrmGirl)은 하나로 공유.
##
## 사용: var a := AtelierGirl.new(); var root := a.build(); VrmGirl.setup(root); a.apply()
## 보기 상태: outfit(복장 번호), clothes_only(옷만 보기), glasses(안경), hidden(파츠별로 끈 메시 이름)

const DIR := "res://assets/characters/hero/"
const BASE_FILE := "office.glb"

## 사용자 제공 캐릭터 3벌(12-15 교체, 원본 Office·Dolphin·Leggings GLB → tools/blender/process_hero.py).
## 세 파일은 같은 뼈 78개·바인드 자세를 쓰고, 복장마다 몸·얼굴·옷이 한 메시(<앞부분>Body)에 들어 있다.
## 복장: [보이는 이름, 파일(기본은 바탕 파일), 이 복장 메시 이름 앞부분]
## 이 모델은 휴식 자세에서 발을 어깨보다 넓게 벌리고 서 있음 → 다리를 몸 안쪽으로 모아 엉덩이 아래에 발이 오게 (음수 = 안쪽)
const LEG_SPREAD := -0.1
const OUTFITS := [
	["오피스룩", "", "Office_"],
	["나시+돌핀팬츠", "dolphin.glb", "Dolphin_"],
	["흰티+레깅스", "leggings.glb", "Leggings_"],
]
## 맨몸·안경 메시는 따로 없음 (한 메시)
const BARE_BODY := []
const GLASSES := []

## 파츠 목록에 보일 분류 (메시 이름 앞부분 → 분류 이름)
const GROUPS := [
	["캐릭터", ["Office_", "Dolphin_", "Leggings_"]],
]
## 파츠 이름 한국어
const PART_NAMES := {
	"Office_Body": "오피스룩 전체", "Dolphin_Body": "나시+돌핀팬츠 전체", "Leggings_Body": "흰티+레깅스 전체",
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
