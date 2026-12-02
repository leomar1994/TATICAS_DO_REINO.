extends RefCounted
## Modelos animados (Mixamo, FBX) da pasta res://modelos, com as animações de res://modelos/anim
## (parado, andar, correr, atacar, defender) reaproveitadas no esqueleto de cada modelo.
## Se um arquivo não existir, a unidade usa o boneco feito de formas.

const ARQUIVOS := {
	"guerreiro": ["res://modelos/heroi_guerreiro_mixamo.fbx", 1.75],
	"ladino": ["res://modelos/heroi_ladino_mixamo.fbx", 1.7],
	"mago": ["res://modelos/heroi_mago_mixamo.fbx", 1.75],
	"clerigo": ["res://modelos/heroi_clerigo_mixamo.fbx", 1.7],
	"goblin": ["res://modelos/mon_goblin_mixamo.fbx", 1.5],
	"orc": ["res://modelos/mon_orc_mixamo.fbx", 1.9],
	"capitao": ["res://modelos/mon_orc_mixamo.fbx", 1.9],
}

static var _fontes: Dictionary = {}


static func carregar(chave: String) -> Node3D:
	if not ARQUIVOS.has(chave):
		return null
	var caminho: String = ARQUIVOS[chave][0]
	var altura: float = ARQUIVOS[chave][1]
	if not ResourceLoader.exists(caminho):
		return null
	var ps = load(caminho)
	if not (ps is PackedScene):
		return null
	var inst := (ps as PackedScene).instantiate() as Node3D
	if inst == null:
		return null
	# arquivos exportados às vezes trazem luz, câmera ou ambiente junto: tira para não estragar a iluminação do jogo
	for tipo_no in ["Light3D", "Camera3D", "WorldEnvironment"]:
		for n in inst.find_children("*", tipo_no, true, false):
			n.get_parent().remove_child(n)
			n.queue_free()
	var acc: Array = []
	_aabb_rec(inst, Transform3D.IDENTITY, acc)
	var k := 1.0
	var centro := Vector3.ZERO
	var base := 0.0
	if not acc.is_empty():
		var bb: AABB = acc[0]
		if bb.size.y > 0.0001:
			k = altura / bb.size.y
		centro = bb.get_center()
		base = bb.position.y
	inst.scale = Vector3(k, k, k)
	inst.position = Vector3(-centro.x * k, -base * k, -centro.z * k)
	var envo := Node3D.new()
	envo.add_child(inst)
	envo.rotation_degrees = Vector3(0, 180, 0)   # o Mixamo olha para +Z; no jogo a frente é -Z
	var ap := _anim_fbx(inst)
	if ap != null:
		envo.set_meta("ap", ap)
	var ms: Array = []
	_coletar(envo, ms)
	envo.set_meta("meshes", ms)
	return envo


static func _aabb_rec(n: Node, xf: Transform3D, acc: Array) -> void:
	for f in n.get_children():
		var xf2 := xf
		if f is Node3D:
			xf2 = xf * (f as Node3D).transform
		if f is MeshInstance3D and (f as MeshInstance3D).mesh != null:
			var b: AABB = xf2 * (f as MeshInstance3D).mesh.get_aabb()
			if acc.is_empty():
				acc.append(b)
			else:
				acc[0] = (acc[0] as AABB).merge(b)
		_aabb_rec(f, xf2, acc)


static func _coletar(no: Node, saida: Array) -> void:
	for f in no.get_children():
		if f is MeshInstance3D:
			saida.append(f)
		_coletar(f, saida)


## Carrega (uma única vez) cada animação e as rotações de repouso do esqueleto dela.
static func _fonte(tipo: String) -> Dictionary:
	if _fontes.has(tipo):
		return _fontes[tipo]
	var res := {}
	var cam := "res://modelos/anim/%s.fbx" % tipo
	if ResourceLoader.exists(cam):
		var ps = load(cam)
		if ps is PackedScene:
			var tmp := (ps as PackedScene).instantiate()
			var aps := tmp.find_children("*", "AnimationPlayer", true, false)
			var sks2 := tmp.find_children("*", "Skeleton3D", true, false)
			if aps.size() > 0:
				var ap2: AnimationPlayer = aps[0]
				for nm in ap2.get_animation_list():
					if String(nm) != "RESET":
						res["anim"] = ap2.get_animation(nm)
						break
				var rest := {}
				if sks2.size() > 0:
					var sk2: Skeleton3D = sks2[0]
					for i in sk2.get_bone_count():
						rest[String(sk2.get_bone_name(i))] = sk2.get_bone_rest(i).basis.orthonormalized().get_rotation_quaternion()
				res["rest"] = rest
			tmp.queue_free()
	_fontes[tipo] = res
	return res


## Copia as animações para o esqueleto do modelo (só rotações dos ossos, com a pose de repouso corrigida).
static func _anim_fbx(inst: Node) -> AnimationPlayer:
	var sks := inst.find_children("*", "Skeleton3D", true, false)
	if sks.is_empty():
		return null
	var sk: Skeleton3D = sks[0]
	var mapa := {}
	for i in sk.get_bone_count():
		mapa[String(sk.get_bone_name(i)).to_lower().replace(":", "_")] = String(sk.get_bone_name(i))
	var sk_path := String(inst.get_path_to(sk))
	var ap := AnimationPlayer.new()
	var lib := AnimationLibrary.new()
	var total := 0
	for tipo in ["parado", "andar", "correr", "atacar", "defender"]:
		var fonte := _fonte(tipo)
		if not fonte.has("anim"):
			continue
		var orig: Animation = fonte["anim"]
		var rest_a: Dictionary = fonte.get("rest", {})
		var anim := Animation.new()
		anim.length = orig.length
		anim.loop_mode = Animation.LOOP_NONE if (tipo == "atacar" or tipo == "defender") else Animation.LOOP_LINEAR
		var ok := 0
		for t in orig.get_track_count():
			if orig.track_get_type(t) != Animation.TYPE_ROTATION_3D:
				continue
			var osso_a := String(orig.track_get_path(t).get_concatenated_subnames())
			var osso := osso_a.to_lower().replace(":", "_")
			if not mapa.has(osso):
				continue
			var nt := anim.add_track(Animation.TYPE_ROTATION_3D)
			anim.track_set_path(nt, NodePath("%s:%s" % [sk_path, mapa[osso]]))
			var dq := Quaternion.IDENTITY
			var i_h := sk.find_bone(mapa[osso])
			if i_h >= 0 and rest_a.has(osso_a):
				var rest_h: Quaternion = sk.get_bone_rest(i_h).basis.orthonormalized().get_rotation_quaternion()
				dq = rest_h * (rest_a[osso_a] as Quaternion).inverse()
			for kk in orig.track_get_key_count(t):
				var qk: Quaternion = orig.track_get_key_value(t, kk)
				anim.rotation_track_insert_key(nt, orig.track_get_key_time(t, kk), (dq * qk).normalized())
			ok += 1
		if ok > 15:
			lib.add_animation(tipo, anim)
			total += 1
	if total < 3:
		ap.queue_free()
		return null
	ap.add_animation_library("", lib)
	inst.add_child(ap)
	return ap
