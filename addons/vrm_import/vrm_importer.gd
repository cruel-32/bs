@tool
extends EditorSceneFormatImporter
## .vrm → 장면. 메시·뼈·텍스처는 Godot 기본 glTF 가져오기를 그대로 쓰고,
## VRM 휴머노이드 표(어느 뼈가 hips/leftUpperLeg 인지)와 VRM 버전을 루트 노드 meta 로 남긴다.
## (MToon 재질·스프링 본·표정은 다루지 않음 — 툰 재질은 게임에서 spw 셰이더로 바꿈)


func _get_extensions() -> PackedStringArray:
	return PackedStringArray(["vrm"])


func _get_import_flags() -> int:
	return IMPORT_SCENE


func _import_scene(path: String, flags: int, options: Dictionary) -> Object:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_file(path, state, flags)
	if err != OK:
		push_error("VRM 가져오기 실패: %s (%s)" % [path, error_string(err)])
		return null
	var root := doc.generate_scene(state, float(options.get("animation/fps", 30.0)))
	if root == null:
		return null

	var ext: Dictionary = state.json.get("extensions", {})
	var nodes := state.get_nodes()
	var humanoid := {}
	var spec := 0
	if ext.has("VRMC_vrm"):
		spec = 1
		var hb: Dictionary = ext.VRMC_vrm.get("humanoid", {}).get("humanBones", {})
		for bone in hb:
			var ni := int(hb[bone].get("node", -1))
			if ni >= 0 and ni < nodes.size():
				humanoid[bone] = nodes[ni].resource_name
	elif ext.has("VRM"):
		for entry in ext.VRM.get("humanoid", {}).get("humanBones", []):
			var ni := int(entry.get("node", -1))
			if ni >= 0 and ni < nodes.size():
				humanoid[String(entry.get("bone", ""))] = nodes[ni].resource_name
	root.set_meta("vrm_spec", spec)
	root.set_meta("vrm_humanoid", humanoid)
	return root
