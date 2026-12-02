extends Node3D
## Uma unidade no campo de batalha (herói ou inimigo): ficha de D&D, estado do turno e visual simples.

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
var _mat: StandardMaterial3D
var _anel: MeshInstance3D
var _mat_anel: StandardMaterial3D
var _rotulo: Label3D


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
	_esc = 1.35 if chefe else 1.0
	var cor: Color = d["cor"]

	_visual = Node3D.new()
	_visual.scale = Vector3.ONE * _esc
	add_child(_visual)

	_mat = StandardMaterial3D.new()
	_mat.albedo_color = cor
	_mat.roughness = 0.7
	var corpo := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.28
	cap.height = 1.25
	corpo.mesh = cap
	corpo.position = Vector3(0, 0.625, 0)
	corpo.material_override = _mat
	_visual.add_child(corpo)

	var cabeca := MeshInstance3D.new()
	var esf := SphereMesh.new()
	esf.radius = 0.2
	esf.height = 0.4
	cabeca.mesh = esf
	cabeca.position = Vector3(0, 1.42, 0)
	var mat_pele := StandardMaterial3D.new()
	mat_pele.albedo_color = Color("#e0b899") if eh_heroi else cor.lightened(0.25)
	cabeca.material_override = mat_pele
	_visual.add_child(cabeca)

	# arma: uma barra na mão direita apontando para a frente (-Z)
	var arma := MeshInstance3D.new()
	var bx := BoxMesh.new()
	bx.size = Vector3(0.06, 0.06, 0.8)
	arma.mesh = bx
	arma.position = Vector3(0.36, 0.8, -0.3)
	var mat_arma := StandardMaterial3D.new()
	mat_arma.albedo_color = Color("#c9cdd3")
	mat_arma.metallic = 0.8
	mat_arma.roughness = 0.3
	arma.material_override = mat_arma
	_visual.add_child(arma)

	_anel = MeshInstance3D.new()
	var cil := CylinderMesh.new()
	cil.top_radius = 0.5 * _esc
	cil.bottom_radius = 0.5 * _esc
	cil.height = 0.03
	_anel.mesh = cil
	_anel.position = Vector3(0, 0.02, 0)
	_mat_anel = StandardMaterial3D.new()
	_mat_anel.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_anel.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_anel.material_override = _mat_anel
	add_child(_anel)

	_rotulo = Label3D.new()
	_rotulo.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_rotulo.no_depth_test = true
	_rotulo.font_size = 40
	_rotulo.outline_size = 10
	_rotulo.pixel_size = 0.006
	_rotulo.position = Vector3(0, 2.0 * _esc, 0)
	add_child(_rotulo)
	atualizar()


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
	var tw := create_tween()
	tw.tween_property(_visual, "position:z", -0.4, 0.08)
	tw.tween_property(_visual, "position:z", 0.0, 0.15)


func atualizar() -> void:
	if morto:
		visible = false
		return
	visible = true
	var t := "%s\n%d/%d PV" % [nome_curto(), pv, pv_max]
	var cor_txt := Color.WHITE
	if heroi and caido:
		if estavel:
			t = "%s\nCAÍDO (estável)" % nome_curto()
		else:
			t = "%s\nCAÍDO  salvou %d  falhou %d" % [nome_curto(), salv_ok, salv_falha]
		cor_txt = Color("#ff8877")
	elif caido:
		t = "%s\nCAÍDO - execute!" % nome_curto()
		cor_txt = Color("#ffaa33")
	elif prontidao:
		t += "\nPRONTIDÃO (%d)" % pront_cargas
		cor_txt = Color("#ffcc66")
	_rotulo.text = t
	_rotulo.modulate = cor_txt

	if selecionado:
		_mat_anel.albedo_color = Color(1.0, 0.9, 0.2, 0.95)
	elif heroi:
		_mat_anel.albedo_color = Color(0.2, 0.85, 1.0, 0.55)
	else:
		_mat_anel.albedo_color = Color(1.0, 0.25, 0.2, 0.55)

	var cor: Color = dados["cor"]
	if caido and heroi:
		_visual.rotation = Vector3(deg_to_rad(-85), 0, 0)
		_visual.position.y = 0.3
		_visual.scale = Vector3.ONE * _esc
		_mat.albedo_color = cor.darkened(0.35)
	elif caido:
		_visual.rotation = Vector3.ZERO
		_visual.position.y = 0.0
		_visual.scale = Vector3(_esc, _esc * 0.6, _esc)
		_mat.albedo_color = cor.darkened(0.35)
	else:
		_visual.rotation = Vector3.ZERO
		_visual.position.y = 0.0
		_visual.scale = Vector3.ONE * _esc
		_mat.albedo_color = cor
