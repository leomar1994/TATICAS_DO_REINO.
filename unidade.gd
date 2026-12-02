extends Node3D
## Uma unidade no campo de batalha (herói ou inimigo): ficha de D&D, estado do turno e visual montado com formas.

const COR_PA := Color("#f2c14e")
const Modelos = preload("res://modelos.gd")

var chave := ""
var dados: Dictionary = {}
var heroi := true
var nome := ""
var pv := 1
var pv_max := 1
var ca := 10
var mov := 6.0
var pa := 0
var pa_max := 3
var mod_des := 0
var chefe := false

var caido := false          # 0 PV. Herói: testes contra a morte. Inimigo: pode levar o Golpe de Misericórdia.
var morto := false
var caido_rodadas := 0      # inimigo caído: turnos até se levantar
var salv_ok := 0
var salv_falha := 0
var estavel := false
var recarga: Dictionary = {}
var prontidao := false
var pront_dir := Vector3.FORWARD
var pront_cargas := 0
var vant_prox := false      # Tiro Mirado: próximo ataque com vantagem
var furtivo_usado := false
var selecionado := false

var _visual: Node3D
var _esc := 1.0
var _mat: StandardMaterial3D        # material do tronco (pisca ao levar dano)
var _cor_mat := Color.WHITE
var _anel: MeshInstance3D
var _mat_anel: StandardMaterial3D
var _rotulo: Label3D
var _barra: Node3D
var _barra_fg: MeshInstance3D
var _pips: Array = []
var _modelo: Node3D = null          # modelo animado (Mixamo); sem ele, o boneco é feito de formas
var _ap: AnimationPlayer = null
var _meshes: Array = []


# ------------------------------------------------------------------ peças

func _m(cor: Color, metal: float = 0.0, rug: float = 0.8, emis: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = cor
	m.metallic = metal
	m.roughness = rug
	if emis > 0.0:
		m.emission_enabled = true
		m.emission = cor
		m.emission_energy_multiplier = emis
	return m


func _mat_ui(cor: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = cor
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.no_depth_test = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.render_priority = 10
	return m


func _caixa(x: float, y: float, z: float) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = Vector3(x, y, z)
	return b


func _esfera(r: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	return s


func _cil(rt: float, rb: float, h: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = rt
	c.bottom_radius = rb
	c.height = h
	return c


func _capsula(r: float, h: float) -> CapsuleMesh:
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = h
	return c


func _peca(mesh: Mesh, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.rotation_degrees = rot
	mi.material_override = mat
	_visual.add_child(mi)
	return mi


## Corpo básico: pernas, tronco, braços e cabeça. Frente do modelo = -Z.
func _humanoide(pele: Color, roupa: StandardMaterial3D, calca: Color, largo: float = 1.0, com_pernas: bool = true) -> void:
	var m_pele := _m(pele, 0.0, 0.7)
	var m_calca := _m(calca, 0.0, 0.9)
	if com_pernas:
		_peca(_capsula(0.1 * largo, 0.75), Vector3(-0.12 * largo, 0.38, 0), m_calca)
		_peca(_capsula(0.1 * largo, 0.75), Vector3(0.12 * largo, 0.38, 0), m_calca)
		_peca(_caixa(0.14 * largo, 0.08, 0.24), Vector3(-0.12 * largo, 0.04, -0.04), _m(Color("#2b241f")))
		_peca(_caixa(0.14 * largo, 0.08, 0.24), Vector3(0.12 * largo, 0.04, -0.04), _m(Color("#2b241f")))
	_mat = roupa
	_cor_mat = roupa.albedo_color
	_peca(_capsula(0.24 * largo, 0.8), Vector3(0, 1.02, 0), roupa)
	_peca(_capsula(0.08 * largo, 0.62), Vector3(-0.33 * largo, 1.02, -0.02), roupa, Vector3(0, 0, -8))
	_peca(_capsula(0.08 * largo, 0.62), Vector3(0.33 * largo, 1.02, -0.02), roupa, Vector3(0, 0, 8))
	_peca(_esfera(0.07 * largo), Vector3(-0.36 * largo, 0.7, -0.04), m_pele)
	_peca(_esfera(0.07 * largo), Vector3(0.36 * largo, 0.7, -0.04), m_pele)
	_peca(_esfera(0.17), Vector3(0, 1.55, 0), m_pele)


func _olhos(cor: Color) -> void:
	var m := _m(cor, 0.0, 0.5, 3.0)
	_peca(_esfera(0.025), Vector3(-0.06, 1.57, -0.155), m)
	_peca(_esfera(0.025), Vector3(0.06, 1.57, -0.155), m)


func _espada(x: float, comp: float, cor_lamina: Color) -> void:
	var aco := _m(cor_lamina, 0.85, 0.25)
	_peca(_caixa(0.06, 0.02, comp), Vector3(x, 0.72, -0.12 - comp / 2.0), aco)
	_peca(_caixa(0.24, 0.04, 0.05), Vector3(x, 0.72, -0.1), _m(Color("#7a5a2a"), 0.6, 0.4))
	_peca(_cil(0.02, 0.02, 0.18), Vector3(x, 0.72, 0.0), _m(Color("#3a2a1a")), Vector3(90, 0, 0))


func _arco(x: float) -> void:
	var madeira := _m(Color("#6b4a2a"), 0.0, 0.7)
	_peca(_caixa(0.035, 0.5, 0.035), Vector3(x, 1.15, -0.2), madeira, Vector3(-18, 0, 0))
	_peca(_caixa(0.035, 0.5, 0.035), Vector3(x, 0.7, -0.2), madeira, Vector3(18, 0, 0))
	_peca(_caixa(0.008, 0.9, 0.008), Vector3(x, 0.93, -0.12), _m(Color("#d8d2c0")))


func _montar_visual() -> void:
	match chave:
		"guerreiro":
			var aco := _m(Color("#8d939b"), 0.75, 0.35)
			_humanoide(Color("#d9a882"), aco, Color("#3b3630"))
			_peca(_caixa(0.36, 0.55, 0.05), Vector3(0, 0.95, -0.24), _m(Color("#8e2a20"), 0.0, 0.9))
			_peca(_esfera(0.195), Vector3(0, 1.58, 0), aco)
			_peca(_caixa(0.26, 0.05, 0.08), Vector3(0, 1.55, -0.17), _m(Color("#2a2a2e"), 0.6, 0.4))
			_peca(_caixa(0.05, 0.14, 0.34), Vector3(0, 1.8, 0.02), _m(Color("#b0302a")))
			_peca(_esfera(0.14), Vector3(-0.34, 1.32, 0), aco)
			_peca(_esfera(0.14), Vector3(0.34, 1.32, 0), aco)
			_espada(0.4, 0.85, Color("#d4d9df"))
			var escudo := _peca(_cil(0.32, 0.32, 0.05), Vector3(-0.44, 0.98, -0.14), _m(Color("#7a2018"), 0.2, 0.6), Vector3(90, 0, 10))
			escudo.name = "escudo"
			var aro := TorusMesh.new()
			aro.inner_radius = 0.29
			aro.outer_radius = 0.34
			_peca(aro, Vector3(-0.44, 0.98, -0.17), aco, Vector3(90, 0, 10))
		"ladino":
			var couro := _m(Color("#3b4a36"), 0.0, 0.8)
			_humanoide(Color("#e0b48f"), couro, Color("#2a2a26"))
			var capuz := _m(Color("#24301f"), 0.0, 0.95)
			_peca(_esfera(0.215), Vector3(0, 1.58, 0.02), capuz)
			_peca(_cil(0.0, 0.13, 0.22), Vector3(0, 1.75, 0.1), capuz, Vector3(25, 0, 0))
			_peca(_caixa(0.5, 0.95, 0.04), Vector3(0, 0.95, 0.24), capuz, Vector3(6, 0, 0))
			_peca(_caixa(0.5, 0.06, 0.3), Vector3(0, 0.82, 0), _m(Color("#2b1f16")))
			_arco(-0.42)
			_peca(_caixa(0.04, 0.02, 0.38), Vector3(0.4, 0.72, -0.3), _m(Color("#cfd4da"), 0.85, 0.25))
		"mago":
			var manto := _m(Color("#3f3178"), 0.0, 0.9)
			_humanoide(Color("#e8c4a0"), manto, Color("#2a2240"), 1.0, false)
			_peca(_cil(0.24, 0.44, 1.05), Vector3(0, 0.53, 0), manto)
			_peca(_caixa(0.16, 0.22, 0.06), Vector3(0, 1.38, -0.15), _m(Color("#d9d4c8")))
			_peca(_cil(0.38, 0.38, 0.03), Vector3(0, 1.66, 0), manto)
			_peca(_cil(0.0, 0.28, 0.6), Vector3(0, 1.95, 0.04), manto, Vector3(-8, 0, 0))
			_peca(_cil(0.025, 0.03, 1.75), Vector3(0.4, 0.88, -0.12), _m(Color("#5a3d22")))
			var orbe := _m(Color("#7ad0ff"), 0.0, 0.3, 4.0)
			_peca(_esfera(0.1), Vector3(0.4, 1.82, -0.12), orbe)
			var luz := OmniLight3D.new()
			luz.light_color = Color("#7ad0ff")
			luz.light_energy = 0.8
			luz.omni_range = 2.5
			luz.position = Vector3(0.4, 1.82, -0.12)
			_visual.add_child(luz)
		"clerigo":
			var veste := _m(Color("#e6dcc4"), 0.0, 0.85)
			_humanoide(Color("#c98f66"), veste, Color("#5a4a3a"), 1.0, false)
			_peca(_cil(0.24, 0.42, 1.05), Vector3(0, 0.53, 0), veste)
			_peca(_caixa(0.3, 0.9, 0.05), Vector3(0, 0.75, -0.25), _m(Color("#c9a227"), 0.5, 0.4))
			var ouro := _m(Color("#ffd86a"), 0.6, 0.3, 2.5)
			var halo := TorusMesh.new()
			halo.inner_radius = 0.17
			halo.outer_radius = 0.21
			_peca(halo, Vector3(0, 1.86, 0.05), ouro, Vector3(-15, 0, 0))
			_peca(_cil(0.025, 0.025, 0.6), Vector3(0.4, 0.75, -0.2), _m(Color("#4a3522")), Vector3(70, 0, 0))
			_peca(_esfera(0.1), Vector3(0.4, 0.85, -0.48), _m(Color("#a8adb3"), 0.8, 0.3))
			_peca(_cil(0.22, 0.22, 0.04), Vector3(-0.42, 0.98, -0.1), _m(Color("#c9a227"), 0.7, 0.3), Vector3(90, 0, 10))
		"goblin":
			var trapo := _m(Color("#5a4128"), 0.0, 0.95)
			_humanoide(Color("#6f9a3e"), trapo, Color("#3a2f22"), 0.85)
			var pele := _m(Color("#6f9a3e"), 0.0, 0.7)
			_peca(_caixa(0.04, 0.1, 0.26), Vector3(-0.2, 1.6, 0.0), pele, Vector3(0, 55, 20))
			_peca(_caixa(0.04, 0.1, 0.26), Vector3(0.2, 1.6, 0.0), pele, Vector3(0, -55, -20))
			_peca(_cil(0.0, 0.035, 0.12), Vector3(0, 1.53, -0.2), pele, Vector3(-90, 0, 0))
			_olhos(Color("#ffd23a"))
			_arco(-0.36)
		"orc":
			var couro := _m(Color("#3a2f28"), 0.0, 0.9)
			_humanoide(Color("#6b7a55"), couro, Color("#2a2520"), 1.25)
			var aco := _m(Color("#6d7076"), 0.7, 0.45)
			_peca(_esfera(0.17), Vector3(-0.42, 1.32, 0), aco)
			var dente := _m(Color("#e8e0c8"))
			_peca(_cil(0.0, 0.025, 0.1), Vector3(-0.06, 1.48, -0.15), dente)
			_peca(_cil(0.0, 0.025, 0.1), Vector3(0.06, 1.48, -0.15), dente)
			_olhos(Color("#ff4a2a"))
			_peca(_cil(0.03, 0.03, 1.1), Vector3(0.48, 0.85, -0.25), _m(Color("#4a3522")), Vector3(60, 0, 0))
			_peca(_caixa(0.05, 0.38, 0.32), Vector3(0.48, 1.12, -0.7), aco, Vector3(60, 0, 0))
		"capitao":
			var aco := _m(Color("#5d6168"), 0.75, 0.35)
			_humanoide(Color("#b5532c"), aco, Color("#2a2420"), 1.1)
			_peca(_caixa(0.55, 1.05, 0.04), Vector3(0, 0.95, 0.27), _m(Color("#7a1a14"), 0.0, 0.9), Vector3(6, 0, 0))
			_peca(_esfera(0.2), Vector3(0, 1.6, 0), aco)
			_peca(_caixa(0.06, 0.16, 0.4), Vector3(0, 1.85, 0.03), _m(Color("#1a1a1a")))
			_peca(_esfera(0.16), Vector3(-0.38, 1.34, 0), aco)
			_peca(_esfera(0.16), Vector3(0.38, 1.34, 0), aco)
			_olhos(Color("#ffb03a"))
			_espada(0.44, 1.0, Color("#b8bec6"))
		_:
			_humanoide(Color("#c0a080"), _m(dados["cor"]), Color("#333333"))


# ------------------------------------------------------------------ montagem

func configurar(k: String, d: Dictionary, eh_heroi: bool) -> void:
	chave = k
	dados = d
	heroi = eh_heroi
	nome = String(d["nome"])
	pv_max = int(d["pv"])
	pv = pv_max
	ca = int(d["ca"])
	mov = float(d["mov"])
	pa_max = int(d.get("pa", 3))
	mod_des = int(d.get("des", 0))
	chefe = bool(d.get("chefe", false))
	_esc = 1.2 if chefe else (0.82 if chave == "goblin" else 1.0)

	_visual = Node3D.new()
	_visual.scale = Vector3.ONE * _esc
	add_child(_visual)
	_modelo = Modelos.carregar(chave)
	if _modelo != null:
		_visual.add_child(_modelo)
		_ap = _modelo.get_meta("ap", null)
		_meshes = _modelo.get_meta("meshes", [])
		if chave == "capitao":
			_peca(_caixa(0.6, 1.2, 0.04), Vector3(0, 1.0, 0.3), _m(Color("#7a1a14"), 0.0, 0.9), Vector3(6, 0, 0))
			_peca(_caixa(0.07, 0.18, 0.42), Vector3(0, 2.0, 0.03), _m(Color("#b0302a")))
		anim("parado")
	else:
		_montar_visual()

	_anel = MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 0.44 * maxf(_esc, 1.0)
	tor.outer_radius = 0.52 * maxf(_esc, 1.0)
	tor.rings = 48
	_anel.mesh = tor
	_anel.scale = Vector3(1, 0.15, 1)
	_anel.position = Vector3(0, 0.03, 0)
	_mat_anel = StandardMaterial3D.new()
	_mat_anel.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_anel.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_anel.material_override = _mat_anel
	add_child(_anel)

	_barra = Node3D.new()
	_barra.position = Vector3(0, 2.15 * _esc, 0)
	add_child(_barra)
	var fundo := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.92, 0.1)
	fundo.mesh = q
	fundo.material_override = _mat_ui(Color(0, 0, 0, 0.7))
	_barra.add_child(fundo)
	_barra_fg = MeshInstance3D.new()
	var q2 := QuadMesh.new()
	q2.size = Vector2(0.86, 0.06)
	_barra_fg.mesh = q2
	_barra_fg.material_override = _mat_ui(Color("#5fd35f") if heroi else Color("#e5533d"))
	_barra_fg.position = Vector3(0, 0, 0.002)
	_barra.add_child(_barra_fg)
	if heroi:
		for i in 6:
			var p := MeshInstance3D.new()
			var qq := QuadMesh.new()
			qq.size = Vector2(0.08, 0.08)
			p.mesh = qq
			p.rotation = Vector3(0, 0, PI / 4.0)
			p.position = Vector3(-0.4 + i * 0.13, 0.13, 0.002)
			p.material_override = _mat_ui(COR_PA)
			_barra.add_child(p)
			_pips.append(p)

	_rotulo = Label3D.new()
	_rotulo.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_rotulo.no_depth_test = true
	_rotulo.render_priority = 11
	_rotulo.font_size = 28
	_rotulo.outline_size = 8
	_rotulo.pixel_size = 0.006
	_rotulo.position = Vector3(0, 2.15 * _esc + (0.32 if heroi else 0.2), 0)
	add_child(_rotulo)
	atualizar()


func _process(_d: float) -> void:
	if _barra == null or not _barra.visible:
		return
	var c := get_viewport().get_camera_3d()
	if c != null:
		_barra.global_transform = Transform3D(c.global_transform.basis, _barra.global_position)


func nome_curto() -> String:
	return nome.get_slice(",", 0)


func set_sel(b: bool) -> void:
	selecionado = b
	atualizar()


func olhar(p: Vector3) -> void:
	var alvo := Vector3(p.x, global_position.y, p.z)
	if alvo.distance_to(global_position) > 0.05:
		look_at(alvo, Vector3.UP)


## Pequeno avanço para a frente: o golpe corpo a corpo.
func golpe() -> void:
	anim("atacar")
	var tw := create_tween()
	tw.tween_property(_visual, "position:z", -0.45, 0.08)
	tw.tween_property(_visual, "position:z", 0.0, 0.18)


## Brilho vermelho rápido ao levar dano.
func piscar() -> void:
	if _modelo != null:
		var ov := StandardMaterial3D.new()
		ov.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		ov.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		ov.albedo_color = Color(1.0, 0.2, 0.1, 0.65)
		for m in _meshes:
			(m as MeshInstance3D).material_overlay = ov
		var tw2 := create_tween()
		tw2.tween_property(ov, "albedo_color:a", 0.0, 0.35)
		tw2.tween_callback(_tirar_overlay)
		return
	if _mat == null:
		return
	_mat.emission_enabled = true
	_mat.emission = Color(1.0, 0.3, 0.2)
	_mat.emission_energy_multiplier = 2.5
	var tw := create_tween()
	tw.tween_property(_mat, "emission_energy_multiplier", 0.0, 0.35)


func _tirar_overlay() -> void:
	for m in _meshes:
		if is_instance_valid(m):
			(m as MeshInstance3D).material_overlay = null


## Animação do modelo: parado, andar, correr, atacar ou defender.
func anim(tipo: String) -> void:
	if _ap == null or not _ap.has_animation(tipo):
		return
	if tipo == "atacar":
		_ap.speed_scale = 1.5
		_ap.play("atacar", 0.1)
		if not _ap.animation_finished.is_connected(_fim_anim):
			_ap.animation_finished.connect(_fim_anim)
	else:
		_ap.speed_scale = 1.0
		if _ap.current_animation != tipo or not _ap.is_playing():
			_ap.play(tipo, 0.2)


func _fim_anim(_n: StringName) -> void:
	if not morto and not caido:
		anim("parado")


func anim_morte() -> void:
	if _ap != null:
		_ap.pause()
	_anel.visible = false
	_barra.visible = false
	_rotulo.visible = false
	var tw := create_tween()
	tw.tween_property(_visual, "rotation:x", deg_to_rad(-88), 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(_visual, "position:y", 0.12, 0.45)
	tw.tween_interval(0.8)
	tw.tween_property(_visual, "position:y", -1.5, 1.0)
	tw.tween_callback(func(): visible = false)


func atualizar() -> void:
	if morto:
		_anel.visible = false
		_barra.visible = false
		_rotulo.visible = false
		return
	_anel.visible = true
	_barra.visible = true
	_rotulo.visible = true
	var r := clampf(float(pv) / float(maxi(1, pv_max)), 0.0, 1.0)
	_barra_fg.scale = Vector3(maxf(r, 0.001), 1, 1)
	_barra_fg.position.x = -0.43 * (1.0 - r)
	for i in _pips.size():
		var p: MeshInstance3D = _pips[i]
		p.visible = i < mini(6, maxi(pa_max, pa)) and not caido
		(p.material_override as StandardMaterial3D).albedo_color = COR_PA if i < pa else Color(1, 1, 1, 0.2)

	var t := nome_curto()
	var cor_txt := Color(1, 1, 1, 0.85)
	if heroi and caido:
		t = "%s  CAÍDO (estável)" % nome_curto() if estavel else "%s  CAÍDO  %d/3" % [nome_curto(), salv_falha]
		cor_txt = Color("#ff8877")
	elif caido:
		t = "CAÍDO - EXECUTE!"
		cor_txt = Color("#ffaa33")
	elif prontidao:
		t = "%s  PRONTIDÃO %d" % [nome_curto(), pront_cargas]
		cor_txt = Color("#ffcc66")
	_rotulo.text = t
	_rotulo.modulate = cor_txt

	if selecionado:
		_mat_anel.albedo_color = Color(1.0, 0.82, 0.25, 0.95)
	elif heroi:
		_mat_anel.albedo_color = Color(0.3, 0.7, 1.0, 0.6)
	else:
		_mat_anel.albedo_color = Color(1.0, 0.25, 0.2, 0.6)

	if caido and heroi:
		_visual.rotation = Vector3(deg_to_rad(-85), 0, 0)
		_visual.position.y = 0.25
		_visual.scale = Vector3.ONE * _esc
		if _mat != null:
			_mat.albedo_color = _cor_mat.darkened(0.35)
		if _ap != null:
			_ap.pause()
	elif caido:
		_visual.rotation = Vector3(deg_to_rad(12), 0, 0)
		_visual.position.y = -0.25
		_visual.scale = Vector3(_esc, _esc * 0.85, _esc)
		if _mat != null:
			_mat.albedo_color = _cor_mat.darkened(0.35)
		if _ap != null:
			_ap.pause()
	else:
		_visual.rotation = Vector3.ZERO
		_visual.position.y = 0.0
		_visual.scale = Vector3.ONE * _esc
		if _mat != null:
			_mat.albedo_color = _cor_mat
		if _ap != null and not _ap.is_playing():
			anim("parado")
