extends Node3D
## Táticas do Reino: RPG tático por turnos no estilo Gears Tactics, com armas, magias e regras de D&D 5e.
## Cada herói tem 3 PA por turno (mover, atacar, magia, habilidade). Movimento livre, sem quadrados.
## Cobertura baixa = +2 CA, alta = +5 CA. Alvo exposto = vantagem. Prontidão = vigiar um cone e atacar quem entrar.
## Inimigo caído pode levar o Golpe de Misericórdia: +1 PA para cada aliado. Fendas Sombrias geram monstros até serem seladas.

const Unidade = preload("res://unidade.gd")
const D = preload("res://dados.gd")
const R = preload("res://regras.gd")

const LARG := 24.0
const PROF := 16.0
const CEL := 0.5
const ALC_CORPO := 1.9
const CONE_GRAUS := 35.0
const ALC_MAGIA := 18.0
const RAIO_BOLA := 3.0
const CD_MAGIA := 13

var astar := AStarGrid2D.new()
var obstaculos: Array = []   # {"rect": Rect2, "alta": bool}
var herois: Array = []
var inimigos: Array = []
var fendas: Array = []       # {"pos", "selada", "mat", "luz", "rot", "tipo"}
var sel: Unidade = null
var fase := "jogador"
var modo := ""
var ocupado := false
var rodada := 0
var acabou := false
var hover_ponto := Vector3.ZERO

var piv: Node3D
var cam: Camera3D
var zoom := 14.0
var im: ImmediateMesh
var mat_linha: StandardMaterial3D
var mat_cone: StandardMaterial3D
var vigias: Dictionary = {}

var lbl_topo: Label
var log_txt: RichTextLabel
var caixa_cartas: HBoxContainer
var caixa_acoes: HBoxContainer
var caixa_dica: PanelContainer
var lbl_dica: Label
var painel_fim: PanelContainer
var lbl_fim: Label


func _ready() -> void:
	randomize()
	_montar_cena()
	_montar_mapa()
	_montar_hud()
	_criar_unidades()
	registrar("[b]Missão:[/b] sele as duas [color=#c58cff]Fendas Sombrias[/color] e derrote o [b]Capitão Hobgoblin[/b].")
	registrar("Clique no chão para mover e no inimigo para atacar. Atrás de muros baixos você tem meia cobertura (+2 CA); atrás de pilares, +5. Alvo sem cobertura: ataque com vantagem.")
	registrar("Inimigo [color=orange]caído[/color]: chegue ao lado e clique nele para o Golpe de Misericórdia (+1 PA para cada aliado).")
	_iniciar_turno_jogador()


# ------------------------------------------------------------------ cena, mapa e câmera

func _montar_cena() -> void:
	var amb := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#1b1a24")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#8a90a8")
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	amb.environment = env
	add_child(amb)

	var sol := DirectionalLight3D.new()
	sol.rotation_degrees = Vector3(-55, -35, 0)
	sol.light_energy = 1.1
	sol.light_color = Color("#ffe7c4")
	sol.shadow_enabled = true
	add_child(sol)

	piv = Node3D.new()
	piv.position = Vector3(6, 0, PROF / 2.0)
	add_child(piv)
	cam = Camera3D.new()
	cam.fov = 50
	piv.add_child(cam)
	_aplicar_zoom()

	var chao := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(LARG + 10, PROF + 10)
	chao.mesh = pm
	chao.position = Vector3(LARG / 2.0, -0.01, PROF / 2.0)
	var mc := StandardMaterial3D.new()
	mc.albedo_color = Color("#2c3324")
	mc.roughness = 1.0
	chao.material_override = mc
	add_child(chao)

	var arena := MeshInstance3D.new()
	var pa_mesh := PlaneMesh.new()
	pa_mesh.size = Vector2(LARG, PROF)
	arena.mesh = pa_mesh
	arena.position = Vector3(LARG / 2.0, 0, PROF / 2.0)
	var ma := StandardMaterial3D.new()
	ma.albedo_color = Color("#4a5636")
	ma.roughness = 1.0
	arena.material_override = ma
	add_child(arena)

	mat_linha = StandardMaterial3D.new()
	mat_linha.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat_linha.vertex_color_use_as_albedo = true
	mat_linha.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_linha.no_depth_test = true
	mat_linha.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat_cone = mat_linha.duplicate() as StandardMaterial3D
	mat_cone.no_depth_test = false

	im = ImmediateMesh.new()
	var desenho := MeshInstance3D.new()
	desenho.mesh = im
	add_child(desenho)


func _aplicar_zoom() -> void:
	cam.position = Vector3(0, zoom, zoom * 0.8)
	cam.look_at(piv.global_position, Vector3.UP)


func _montar_mapa() -> void:
	var mat_baixa := StandardMaterial3D.new()
	mat_baixa.albedo_color = Color("#86806f")
	mat_baixa.roughness = 0.95
	var mat_alta := StandardMaterial3D.new()
	mat_alta.albedo_color = Color("#5a5662")
	mat_alta.roughness = 0.9
	for m in D.MAPA:
		var alta: bool = m[4]
		var cx: float = m[0]
		var cz: float = m[1]
		var sx: float = m[2]
		var sz: float = m[3]
		obstaculos.append({"rect": Rect2(cx - sx / 2.0, cz - sz / 2.0, sx, sz), "alta": alta})
		var mi := MeshInstance3D.new()
		var bx := BoxMesh.new()
		var h := 2.6 if alta else 1.0
		bx.size = Vector3(sx, h, sz)
		mi.mesh = bx
		mi.position = Vector3(cx, h / 2.0, cz)
		mi.material_override = mat_alta if alta else mat_baixa
		add_child(mi)

	astar.region = Rect2i(0, 0, int(LARG / CEL), int(PROF / CEL))
	astar.cell_size = Vector2(CEL, CEL)
	astar.offset = Vector2(CEL / 2.0, CEL / 2.0)
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	astar.update()
	for x in range(astar.region.size.x):
		for y in range(astar.region.size.y):
			var c := Vector2((x + 0.5) * CEL, (y + 0.5) * CEL)
			for o in obstaculos:
				var r: Rect2 = o["rect"]
				if r.grow(0.3).has_point(c):
					astar.set_point_solid(Vector2i(x, y), true)
					break

	_criar_fenda(Vector3(21.5, 0, 3.0), 0)
	_criar_fenda(Vector3(21.5, 0, 13.0), 1)


func _criar_fenda(p: Vector3, tipo: int) -> void:
	var no := Node3D.new()
	no.position = p
	add_child(no)
	var anel := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.45
	tm.outer_radius = 0.85
	anel.mesh = tm
	anel.position.y = 0.05
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#2a0f3a")
	mat.emission_enabled = true
	mat.emission = Color("#9b3cff")
	mat.emission_energy_multiplier = 2.5
	anel.material_override = mat
	no.add_child(anel)
	var centro := MeshInstance3D.new()
	var cil := CylinderMesh.new()
	cil.top_radius = 0.5
	cil.bottom_radius = 0.5
	cil.height = 0.02
	centro.mesh = cil
	centro.position.y = 0.03
	var mc := StandardMaterial3D.new()
	mc.albedo_color = Color.BLACK
	mc.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	centro.material_override = mc
	no.add_child(centro)
	var luz := OmniLight3D.new()
	luz.light_color = Color("#a050ff")
	luz.light_energy = 2.0
	luz.omni_range = 4.0
	luz.position.y = 0.8
	no.add_child(luz)
	var rot := Label3D.new()
	rot.text = "Fenda Sombria"
	rot.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	rot.font_size = 36
	rot.outline_size = 10
	rot.pixel_size = 0.006
	rot.modulate = Color("#d9a8ff")
	rot.position.y = 1.4
	no.add_child(rot)
	fendas.append({"pos": p, "selada": false, "mat": mat, "luz": luz, "rot": rot, "tipo": tipo})
	var c0 := _celula(p)
	for dx in range(-2, 3):
		for dy in range(-2, 3):
			var c := c0 + Vector2i(dx, dy)
			if astar.is_in_boundsv(c) and _centro(c).distance_to(p) < 0.8:
				astar.set_point_solid(c, true)


func _criar_unidades() -> void:
	var pos_h := [Vector3(1.5, 0, 6.25), Vector3(1.5, 0, 9.75), Vector3(2.25, 0, 4.25), Vector3(2.25, 0, 11.75)]
	var i := 0
	for k in ["guerreiro", "ladino", "mago", "clerigo"]:
		_nova_unidade(k, D.HEROIS[k], true, pos_h[i])
		i += 1
	var ini := [
		["goblin", Vector3(18.25, 0, 4.75)], ["goblin", Vector3(18.25, 0, 11.25)], ["orc", Vector3(17.75, 0, 9.25)],
		["goblin", Vector3(20.75, 0, 6.75)], ["capitao", Vector3(22.75, 0, 8.25)],
	]
	for e in ini:
		_nova_unidade(e[0], D.INIMIGOS[e[0]], false, e[1])


func _nova_unidade(k: String, d: Dictionary, eh_heroi: bool, p: Vector3) -> Unidade:
	var u: Unidade = Unidade.new()
	add_child(u)
	u.position = _ajustar_livre(p)
	u.configurar(k, d, eh_heroi)
	u.olhar(u.position + (Vector3.RIGHT if eh_heroi else Vector3.LEFT))
	if eh_heroi:
		herois.append(u)
	else:
		inimigos.append(u)
	return u


func _process(delta: float) -> void:
	var v := Vector2.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		v.y -= 1
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		v.y += 1
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		v.x -= 1
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		v.x += 1
	if v != Vector2.ZERO:
		var b := piv.global_transform.basis
		var frente := -b.z
		frente.y = 0
		var dir := b.x * v.x + frente.normalized() * (-v.y)
		piv.position += dir * 12.0 * delta
		piv.position.x = clampf(piv.position.x, -2.0, LARG + 2.0)
		piv.position.z = clampf(piv.position.z, -2.0, PROF + 2.0)
	if Input.is_key_pressed(KEY_Q):
		piv.rotate_y(1.6 * delta)
	if Input.is_key_pressed(KEY_E):
		piv.rotate_y(-1.6 * delta)


func _focar(p: Vector3) -> void:
	var tw := create_tween()
	tw.tween_property(piv, "position", Vector3(p.x, 0, p.z), 0.35)


# ------------------------------------------------------------------ grade, caminhos, cobertura e visão

func _celula(p: Vector3) -> Vector2i:
	return Vector2i(clampi(int(floor(p.x / CEL)), 0, astar.region.size.x - 1), clampi(int(floor(p.z / CEL)), 0, astar.region.size.y - 1))


func _centro(c: Vector2i) -> Vector3:
	return Vector3((c.x + 0.5) * CEL, 0, (c.y + 0.5) * CEL)


func _dxz(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z))


func _vivos() -> Array:
	return (herois + inimigos).filter(func(u): return not u.morto)


func _herois_de_pe() -> Array:
	return herois.filter(func(u): return not u.morto and not u.caido)


func _inimigos_vivos() -> Array:
	return inimigos.filter(func(u): return not u.morto)


func _livre(c: Vector2i, ignorar: Unidade = null) -> bool:
	if not astar.is_in_boundsv(c) or astar.is_point_solid(c):
		return false
	var p := _centro(c)
	for u in _vivos():
		if u != ignorar and _dxz(u.position, p) < 0.8:
			return false
	return true


func _ajustar_livre(p: Vector3, ignorar: Unidade = null) -> Vector3:
	var c0 := _celula(p)
	for raio in range(0, 10):
		for dx in range(-raio, raio + 1):
			for dy in range(-raio, raio + 1):
				if maxi(absi(dx), absi(dy)) != raio:
					continue
				var c := c0 + Vector2i(dx, dy)
				if _livre(c, ignorar):
					return _centro(c)
	return _centro(c0)


## Caminho pela grade fina (0,5 m), desviando de obstáculos e das outras unidades.
func _caminho(u: Unidade, destino: Vector3) -> PackedVector3Array:
	var bloqueadas: Array[Vector2i] = []
	for o in _vivos():
		if o == u:
			continue
		var c := _celula(o.position)
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				var cc := c + Vector2i(dx, dy)
				if astar.is_in_boundsv(cc) and not astar.is_point_solid(cc) and _centro(cc).distance_to(o.position) < 0.75:
					astar.set_point_solid(cc, true)
					bloqueadas.append(cc)
	var ini := _celula(u.position)
	var fim := _celula(destino)
	var ini_solida := astar.is_point_solid(ini)
	if ini_solida:
		astar.set_point_solid(ini, false)
	var pts := PackedVector3Array()
	if not astar.is_point_solid(fim) and ini != fim:
		for v in astar.get_point_path(ini, fim):
			pts.append(Vector3(v.x, 0, v.y))
	if ini_solida:
		astar.set_point_solid(ini, true)
	for cc in bloqueadas:
		astar.set_point_solid(cc, false)
	if pts.size() > 0:
		pts[0] = u.position
	return pts


func _comp(pts: PackedVector3Array) -> float:
	var t := 0.0
	for i in range(1, pts.size()):
		t += pts[i - 1].distance_to(pts[i])
	return t


func _cortar(pts: PackedVector3Array, max_d: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	if pts.is_empty():
		return out
	out.append(pts[0])
	var t := 0.0
	for i in range(1, pts.size()):
		var d := pts[i - 1].distance_to(pts[i])
		if t + d > max_d + 0.01:
			break
		t += d
		out.append(pts[i])
	return out


func _segmento_cruza(a: Vector2, b: Vector2, r: Rect2) -> bool:
	if r.has_point(a) or r.has_point(b):
		return true
	var p := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	for i in 4:
		if Geometry2D.segment_intersects_segment(a, b, p[i], p[(i + 1) % 4]) != null:
			return true
	return false


## Cobertura do alvo contra o atacante: obstáculo colado no alvo (até 1 m) e entre os dois.
func _cobertura(atacante: Vector3, alvo: Vector3) -> int:
	var a2 := Vector2(atacante.x, atacante.z)
	var b2 := Vector2(alvo.x, alvo.z)
	var melhor := 0
	for o in obstaculos:
		var r: Rect2 = o["rect"]
		if not r.grow(1.0).has_point(b2):
			continue
		if _segmento_cruza(a2, b2, r.grow(0.05)):
			melhor = maxi(melhor, 5 if o["alta"] else 2)
	return melhor


## Linha de visão: só obstáculos altos bloqueiam, e quem está colado num pilar pode se inclinar para atirar.
func _visao(a: Vector3, b: Vector3) -> bool:
	var a2 := Vector2(a.x, a.z)
	var b2 := Vector2(b.x, b.z)
	for o in obstaculos:
		if not o["alta"]:
			continue
		var r: Rect2 = o["rect"]
		if r.grow(1.0).has_point(a2) or r.grow(1.0).has_point(b2):
			continue
		if _segmento_cruza(a2, b2, r):
			return false
	return true


# ------------------------------------------------------------------ ataques

func _arma_corpo(u: Unidade) -> Dictionary:
	for a in u.dados["armas"]:
		if not a["dist"]:
			return a
	return {}


func _arma_dist(u: Unidade) -> Dictionary:
	for a in u.dados["armas"]:
		if a["dist"]:
			return a
	return {}


func _inimigo_colado(at: Unidade) -> bool:
	var lado: Array = inimigos if at.heroi else herois
	for o in lado:
		if not o.morto and not o.caido and _dxz(o.position, at.position) <= ALC_CORPO:
			return true
	return false


func _escolher_arma(at: Unidade, alvo: Unidade) -> Dictionary:
	var d := _dxz(at.position, alvo.position)
	var m := _arma_corpo(at)
	if not m.is_empty() and d <= float(m["alc"]):
		return m
	var r := _arma_dist(at)
	if not r.is_empty() and d <= float(r["alc"]) and _visao(at.position, alvo.position):
		return r
	return {}


func _previsao(at: Unidade, alvo: Unidade, arma: Dictionary) -> Dictionary:
	var cob := _cobertura(at.position, alvo.position)
	var motivos := PackedStringArray()
	var tem_v := false
	var tem_d := false
	if cob == 0:
		tem_v = true
		motivos.append("exposto: vantagem")
	else:
		motivos.append("cobertura +%d na CA" % cob)
	if at.vant_prox:
		tem_v = true
		motivos.append("mirado: vantagem")
	if arma["dist"] and _inimigo_colado(at):
		tem_d = true
		motivos.append("inimigo colado: desvantagem")
	var vant := (1 if tem_v else 0) - (1 if tem_d else 0)
	var bonus := int(arma["bonus"])
	return {"cob": cob, "vant": vant, "ca": alvo.ca + cob, "bonus": bonus, "chance": R.chance(bonus, alvo.ca + cob, vant), "motivos": motivos}


func _atacar(at: Unidade, alvo: Unidade, arma: Dictionary, reacao: bool = false) -> void:
	at.olhar(alvo.position)
	var prev := _previsao(at, alvo, arma)
	var r := R.ataque(int(prev["bonus"]), int(prev["ca"]), int(prev["vant"]))
	at.vant_prox = false
	if arma["dist"]:
		_projetil(at.position, alvo.position, arma["proj"], 0.1, 0.22)
	else:
		at.golpe()
	var cab := "%s%s -> %s (%s): %s" % ["[Prontidão] " if reacao else "", at.nome_curto(), alvo.nome_curto(), arma["nome"], r["txt"]]
	if not r["acertou"]:
		registrar(cab + " — [color=gray]errou[/color]")
		_flutuar(alvo.position, "Errou", Color.LIGHT_GRAY)
		return
	var dano := R.rolar(String(arma["dano"]), bool(r["critico"]))
	var total: int = dano["total"]
	var extra := ""
	if at.chave == "ladino" and int(prev["vant"]) > 0 and not at.furtivo_usado:
		var f := R.rolar("2d6", bool(r["critico"]))
		total += int(f["total"])
		at.furtivo_usado = true
		extra = " + Ataque Furtivo %s" % f["txt"]
	registrar(cab + " — [color=#ffcc55]%sacertou![/color] Dano %s%s = [b]%d[/b]" % ["CRÍTICO, " if r["critico"] else "", dano["txt"], extra, total])
	_ferir(alvo, total)


func _ferir(u: Unidade, n: int) -> void:
	if u.morto or n <= 0:
		return
	_flutuar(u.position, "-%d" % n, Color("#ff5a4a"))
	if u.heroi:
		if u.caido:
			u.salv_falha += 1
			u.estavel = false
			registrar("%s sofre dano caído: uma falha contra a morte." % u.nome_curto())
			if u.salv_falha >= 3:
				_matar(u)
			u.atualizar()
			_atualizar_hud()
			return
		var massivo := n - u.pv >= u.pv_max
		u.pv -= n
		if u.pv <= 0:
			u.pv = 0
			if massivo:
				_matar(u)
				return
			u.caido = true
			u.salv_ok = 0
			u.salv_falha = 0
			u.estavel = false
			u.prontidao = false
			u.pront_cargas = 0
			u.pa = 0
			_atualizar_vigia(u)
			registrar("[color=#ff7766]%s caiu! Um aliado ao lado pode reerguê-lo (1 PA), ou use Palavra Curativa.[/color]" % u.nome_curto())
	else:
		if u.caido:
			_matar(u)
			return
		u.pv -= n
		if u.pv <= 0:
			u.pv = 0
			if not u.chefe and n < u.pv_max and randf() < 0.55:
				u.caido = true
				u.caido_rodadas = 1
				registrar("[color=orange]%s caiu de joelhos! Chegue ao lado e dê o Golpe de Misericórdia: +1 PA para cada aliado.[/color]" % u.nome_curto())
			else:
				_matar(u)
				return
	u.atualizar()
	_atualizar_hud()


func _matar(u: Unidade) -> void:
	u.morto = true
	u.caido = false
	u.prontidao = false
	_atualizar_vigia(u)
	u.atualizar()
	if u.heroi:
		registrar("[color=#ff5544][b]%s morreu.[/b][/color]" % u.nome_curto())
	elif u.chefe:
		registrar("[color=#ffcc55][b]O %s foi derrotado![/b][/color]" % u.nome)
	else:
		registrar("%s foi derrotado." % u.nome_curto())
	_atualizar_hud()
	_checar_fim()


# ------------------------------------------------------------------ ações dos heróis

func _executar(h: Unidade, e: Unidade) -> void:
	h.pa -= 1
	h.olhar(e.position)
	h.golpe()
	registrar("[color=#ffcc55]%s executa %s com um Golpe de Misericórdia! +1 PA para cada aliado.[/color]" % [h.nome_curto(), e.nome_curto()])
	_matar(e)
	for o in herois:
		if o != h and not o.morto and not o.caido:
			o.pa += 1
			_flutuar(o.position, "+1 PA", Color("#ffdd55"))
	await get_tree().create_timer(0.3).timeout


func _reerguer(h: Unidade, a: Unidade) -> void:
	h.pa -= 1
	h.olhar(a.position)
	a.caido = false
	a.estavel = false
	a.salv_ok = 0
	a.salv_falha = 0
	a.pv = maxi(1, int(a.pv_max / 4.0))
	a.pa = 0
	a.atualizar()
	_flutuar(a.position, "De pé!", Color("#77ff99"))
	registrar("%s reergue %s (%d PV). Ele volta a agir no próximo turno." % [h.nome_curto(), a.nome_curto(), a.pv])


func _selar(f: Dictionary, quem: String) -> void:
	f["selada"] = true
	(f["mat"] as StandardMaterial3D).emission = Color("#3a3a3a")
	(f["luz"] as OmniLight3D).visible = false
	(f["rot"] as Label3D).text = "Fenda selada"
	(f["rot"] as Label3D).modulate = Color("#999999")
	_flutuar(f["pos"], "Selada!", Color("#c58cff"))
	registrar("[color=#c58cff]%s sela uma Fenda Sombria![/color]" % quem)
	_atualizar_hud()
	_checar_fim()


func _usar_hab(id: String) -> void:
	if ocupado or acabou or fase != "jogador" or sel == null or sel.caido or sel.morto:
		return
	match id:
		"surto":
			sel.pa += 2
			sel.recarga[id] = D.RECARGA[id]
			registrar("%s usa Surto de Ação: +2 PA." % sel.nome_curto())
			_flutuar(sel.position, "+2 PA", Color("#ffdd55"))
		"mirar":
			sel.pa -= 1
			sel.vant_prox = true
			sel.recarga[id] = D.RECARGA[id]
			registrar("%s mira com calma: o próximo ataque tem vantagem." % sel.nome_curto())
		"bola_fogo":
			modo = id
			registrar("Escolha o ponto da explosão (botão direito ou Esc cancela).")
		"palavra":
			modo = id
			registrar("Clique num aliado a até 18 m para curar.")
		"chama":
			modo = id
			registrar("Clique num inimigo a até 18 m.")
	_atualizar_hud()
	_redesenhar()


func _bola_de_fogo(h: Unidade, p: Vector3) -> void:
	if _dxz(h.position, p) > ALC_MAGIA or not _visao(h.position, p):
		registrar("Fora de alcance ou sem linha de visão.")
		return
	modo = ""
	h.pa -= 2
	h.recarga["bola_fogo"] = D.RECARGA["bola_fogo"]
	h.olhar(p)
	_projetil(h.position, p, Color("#ff7a1a"), 0.25, 0.45)
	await get_tree().create_timer(0.45).timeout
	_explosao(p)
	var dano := R.rolar("3d6")
	registrar("[color=#ff9a3a]%s conjura Bola de Fogo! %s de fogo (resistência de Destreza CD %d reduz à metade).[/color]" % [h.nome_curto(), dano["txt"], CD_MAGIA])
	for u in _vivos():
		if _dxz(u.position, p) <= RAIO_BOLA:
			var s := R.resistencia(u.mod_des, CD_MAGIA)
			var n: int = int(dano["total"]) if not s["ok"] else int(int(dano["total"]) / 2.0)
			registrar("   %s: %s, %s, %d de dano" % [u.nome_curto(), s["txt"], "resistiu" if s["ok"] else "falhou", n])
			if u.caido and not u.heroi:
				_matar(u)
			else:
				_ferir(u, n)
	for f in fendas:
		if not f["selada"] and _dxz(f["pos"], p) <= RAIO_BOLA:
			_selar(f, "A Bola de Fogo")
	await get_tree().create_timer(0.4).timeout


func _palavra(h: Unidade, a: Unidade) -> void:
	if _dxz(h.position, a.position) > ALC_MAGIA:
		registrar("Longe demais (até 18 m).")
		return
	modo = ""
	h.pa -= 1
	h.recarga["palavra"] = D.RECARGA["palavra"]
	var c := R.rolar("1d4+3")
	var era_caido := a.caido
	a.caido = false
	a.estavel = false
	a.salv_ok = 0
	a.salv_falha = 0
	a.pv = mini(a.pv_max, a.pv + int(c["total"]))
	if era_caido:
		a.pa = 0
	a.atualizar()
	_projetil(h.position, a.position, Color("#ffe27a"), 0.12, 0.3)
	_flutuar(a.position, "+%d PV" % int(c["total"]), Color("#77ff99"))
	registrar("%s usa Palavra Curativa em %s: %s = %d PV.%s" % [h.nome_curto(), a.nome_curto(), c["txt"], int(c["total"]), " Ele se levanta!" if era_caido else ""])
	await get_tree().create_timer(0.3).timeout


func _chama(h: Unidade, e: Unidade) -> void:
	if _dxz(h.position, e.position) > ALC_MAGIA or not _visao(h.position, e.position):
		registrar("Fora de alcance ou sem linha de visão.")
		return
	modo = ""
	h.pa -= 1
	h.olhar(e.position)
	_projetil(e.position + Vector3(0, 5, 0), e.position, Color("#fff2a8"), 0.18, 0.3)
	await get_tree().create_timer(0.3).timeout
	var s := R.resistencia(e.mod_des, CD_MAGIA)
	if s["ok"]:
		registrar("%s -> %s (Chama Sagrada): %s — resistiu." % [h.nome_curto(), e.nome_curto(), s["txt"]])
		_flutuar(e.position, "Resistiu", Color.LIGHT_GRAY)
	else:
		var d := R.rolar("1d8")
		registrar("%s -> %s (Chama Sagrada): %s — falhou. Dano %s = [b]%d[/b] radiante" % [h.nome_curto(), e.nome_curto(), s["txt"], d["txt"], int(d["total"])])
		_ferir(e, int(d["total"]))


func _definir_prontidao(h: Unidade, p: Vector3) -> void:
	var dir := p - h.position
	dir.y = 0
	if dir.length() < 0.2:
		return
	modo = ""
	h.prontidao = true
	h.pront_dir = dir.normalized()
	h.pront_cargas = h.pa
	h.pa = 0
	h.olhar(p)
	h.atualizar()
	_atualizar_vigia(h)
	registrar("%s fica de Prontidão com %d ataque(s) guardado(s)." % [h.nome_curto(), h.pront_cargas])


func _atualizar_vigia(h: Unidade) -> void:
	if vigias.has(h):
		(vigias[h] as Node).queue_free()
		vigias.erase(h)
	if h.prontidao and h.pront_cargas > 0 and not h.morto and not h.caido:
		var arma := _arma_dist(h)
		var mi := MeshInstance3D.new()
		mi.mesh = _mesh_cone(h.position + Vector3(0, 0.05, 0), h.pront_dir, float(arma["alc"]), Color(1.0, 0.55, 0.1, 0.16))
		mi.material_override = mat_cone
		add_child(mi)
		vigias[h] = mi


func _mesh_cone(origem: Vector3, dir: Vector3, alc: float, cor: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var a0 := atan2(dir.x, dir.z)
	var n := 20
	var abertura := deg_to_rad(CONE_GRAUS)
	for i in n:
		var a1 := a0 - abertura + abertura * 2.0 * float(i) / n
		var a2 := a0 - abertura + abertura * 2.0 * float(i + 1) / n
		st.set_color(cor)
		st.add_vertex(origem)
		st.set_color(cor)
		st.add_vertex(origem + Vector3(sin(a1), 0, cos(a1)) * alc)
		st.set_color(cor)
		st.add_vertex(origem + Vector3(sin(a2), 0, cos(a2)) * alc)
	return st.commit()


## Prontidão: enquanto um inimigo anda, cada herói vigiando ataca uma vez se ele estiver no cone.
func _checar_vigias(e: Unidade, ja: Dictionary) -> void:
	for h in herois:
		if e.morto or e.caido:
			return
		if h.morto or h.caido or not h.prontidao or h.pront_cargas <= 0 or ja.has(h):
			continue
		var arma := _arma_dist(h)
		var v: Vector3 = e.position - h.position
		v.y = 0
		if v.length() < 0.1 or v.length() > float(arma["alc"]):
			continue
		if rad_to_deg(v.normalized().angle_to(h.pront_dir)) > CONE_GRAUS:
			continue
		if not _visao(h.position, e.position):
			continue
		ja[h] = true
		h.pront_cargas -= 1
		if h.pront_cargas <= 0:
			h.prontidao = false
		_atacar(h, e, arma, true)
		h.atualizar()
		_atualizar_vigia(h)
		await get_tree().create_timer(0.35).timeout


func _mover(u: Unidade, pts: PackedVector3Array) -> void:
	var ja := {}
	for i in range(1, pts.size()):
		if u.morto or u.caido:
			break
		var alvo := pts[i]
		u.olhar(alvo)
		var tw := create_tween()
		tw.tween_property(u, "position", alvo, maxf(0.02, u.position.distance_to(alvo) / 5.5))
		await tw.finished
		if not u.heroi and i % 2 == 0:
			await _checar_vigias(u, ja)
	if not u.heroi and not u.morto and not u.caido:
		await _checar_vigias(u, ja)


# ------------------------------------------------------------------ efeitos visuais

func _projetil(de: Vector3, para: Vector3, cor: Color, raio: float, tempo: float) -> void:
	var m := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = raio
	s.height = raio * 2.0
	m.mesh = s
	var mat := StandardMaterial3D.new()
	mat.albedo_color = cor
	mat.emission_enabled = true
	mat.emission = cor
	mat.emission_energy_multiplier = 3.0
	m.material_override = mat
	add_child(m)
	m.position = de + Vector3(0, 1.0, 0)
	var tw := create_tween()
	tw.tween_property(m, "position", para + Vector3(0, 1.0, 0), tempo)
	tw.tween_callback(m.queue_free)


func _explosao(p: Vector3) -> void:
	var ex := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 1.0
	s.height = 2.0
	ex.mesh = s
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.45, 0.1, 0.8)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = Color("#ff6a00")
	mat.emission_energy_multiplier = 4.0
	ex.material_override = mat
	add_child(ex)
	ex.position = p + Vector3(0, 0.5, 0)
	ex.scale = Vector3.ONE * 0.2
	var luz := OmniLight3D.new()
	luz.light_color = Color("#ff8a2a")
	luz.light_energy = 6.0
	luz.omni_range = 7.0
	ex.add_child(luz)
	var tw := create_tween()
	tw.tween_property(ex, "scale", Vector3.ONE * RAIO_BOLA, 0.3)
	tw.parallel().tween_property(mat, "albedo_color:a", 0.0, 0.5)
	tw.parallel().tween_property(luz, "light_energy", 0.0, 0.5)
	tw.tween_callback(ex.queue_free)


func _flutuar(p: Vector3, txt: String, cor: Color) -> void:
	var l := Label3D.new()
	l.text = txt
	l.modulate = cor
	l.font_size = 56
	l.outline_size = 12
	l.pixel_size = 0.006
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	add_child(l)
	l.position = p + Vector3(0, 2.4, 0)
	var tw := create_tween()
	tw.tween_property(l, "position", l.position + Vector3(0, 1.0, 0), 1.1)
	tw.parallel().tween_property(l, "modulate:a", 0.0, 1.1)
	tw.tween_callback(l.queue_free)


# ------------------------------------------------------------------ entrada do jogador

func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton:
		var mb := ev as InputEventMouseButton
		if not mb.pressed:
			return
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom = clampf(zoom - 1.0, 6.0, 26.0)
			_aplicar_zoom()
			return
		if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom = clampf(zoom + 1.0, 6.0, 26.0)
			_aplicar_zoom()
			return
		if fase != "jogador" or ocupado or acabou:
			return
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			_cancelar()
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			var p = _ponto_chao(mb.position)
			if p != null:
				_clique(p)
	elif ev is InputEventMouseMotion:
		var mm := ev as InputEventMouseMotion
		caixa_dica.position = mm.position + Vector2(18, 18)
		var p = _ponto_chao(mm.position)
		if p != null:
			hover_ponto = p
			_redesenhar()
	elif ev is InputEventKey:
		var k := ev as InputEventKey
		if not k.pressed or k.echo:
			return
		if k.keycode == KEY_ESCAPE:
			_cancelar()
		elif k.keycode == KEY_TAB:
			_proximo_heroi()


func _ponto_chao(pos: Vector2) -> Variant:
	var o := cam.project_ray_origin(pos)
	var d := cam.project_ray_normal(pos)
	return Plane(Vector3.UP, 0.0).intersects_ray(o, d)


func _unidade_em(p: Vector3) -> Unidade:
	var melhor: Unidade = null
	var md := 0.75
	for u in _vivos():
		var d := _dxz(u.position, p)
		if d < md * (1.35 if u.chefe else 1.0):
			md = d
			melhor = u
	return melhor


func _fenda_em(p: Vector3) -> Dictionary:
	for f in fendas:
		if _dxz(f["pos"], p) <= 1.0:
			return f
	return {}


func _cancelar() -> void:
	modo = ""
	_atualizar_hud()
	_redesenhar()


func _clique(p: Vector3) -> void:
	var u := _unidade_em(p)
	if sel == null or sel.morto or sel.caido:
		if u != null and u.heroi:
			_selecionar(u)
		return
	ocupado = true
	_limpar_desenho()
	await _acao(p, u)
	ocupado = false
	if acabou:
		return
	_atualizar_hud()
	if sel != null and sel.pa <= 0 and modo == "":
		_proximo_heroi(true)
	_redesenhar()


func _acao(p: Vector3, u: Unidade) -> void:
	match modo:
		"bola_fogo":
			await _bola_de_fogo(sel, p)
			return
		"prontidao":
			_definir_prontidao(sel, p)
			return
		"palavra":
			if u != null and u.heroi:
				await _palavra(sel, u)
			return
		"chama":
			if u != null and not u.heroi and not u.caido:
				await _chama(sel, u)
			return
	if u != null:
		if u.heroi:
			if u.caido and u != sel:
				if _dxz(sel.position, u.position) <= ALC_CORPO + 0.2 and sel.pa >= 1:
					_reerguer(sel, u)
				else:
					registrar("Chegue ao lado de %s para reerguê-lo (1 PA)." % u.nome_curto())
			else:
				_selecionar(u)
			return
		if u.caido:
			if _dxz(sel.position, u.position) <= ALC_CORPO + 0.2 and sel.pa >= 1:
				await _executar(sel, u)
			else:
				registrar("Chegue ao lado de %s para o Golpe de Misericórdia (1 PA)." % u.nome_curto())
			return
		if sel.pa < 1:
			registrar("%s não tem PA." % sel.nome_curto())
			return
		var arma := _escolher_arma(sel, u)
		if arma.is_empty():
			registrar("Fora de alcance ou sem linha de visão.")
			return
		sel.pa -= 1
		_atacar(sel, u, arma)
		await get_tree().create_timer(0.3).timeout
		return
	var f := _fenda_em(p)
	if not f.is_empty():
		if f["selada"]:
			return
		if _dxz(sel.position, f["pos"]) <= 2.2 and sel.pa >= 2:
			sel.pa -= 2
			sel.olhar(f["pos"])
			sel.golpe()
			_selar(f, sel.nome_curto())
		else:
			registrar("Para selar uma Fenda Sombria, fique ao lado dela e gaste 2 PA (ou acerte uma Bola de Fogo nela).")
		return
	var pts := _caminho(sel, p)
	if pts.size() < 2:
		registrar("Não dá para chegar aí.")
		return
	var custo := int(ceil(_comp(pts) / sel.mov))
	if custo > sel.pa:
		registrar("Longe demais: precisa de %d PA." % custo)
		return
	sel.pa -= custo
	_atualizar_hud()
	await _mover(sel, pts)


func _selecionar(u: Unidade) -> void:
	if fase != "jogador" or acabou:
		return
	sel = u
	modo = ""
	for h in herois:
		h.set_sel(h == u)
	_focar(u.position)
	_atualizar_hud()
	_redesenhar()


func _proximo_heroi(so_com_pa: bool = false) -> void:
	if fase != "jogador" or ocupado or acabou:
		return
	var lista := _herois_de_pe()
	if lista.is_empty():
		return
	var i := lista.find(sel)
	for k in range(1, lista.size() + 1):
		var h: Unidade = lista[(i + k) % lista.size()]
		if h.pa > 0 or not so_com_pa:
			_selecionar(h)
			return


# ------------------------------------------------------------------ desenho das prévias

func _limpar_desenho() -> void:
	im.clear_surfaces()
	if caixa_dica != null:
		caixa_dica.visible = false


func _circulo(linhas: Array, c: Vector3, r: float, cor: Color) -> void:
	var n := 56
	for i in n:
		var a1 := TAU * float(i) / n
		var a2 := TAU * float(i + 1) / n
		linhas.append([c + Vector3(cos(a1), 0, sin(a1)) * r, c + Vector3(cos(a2), 0, sin(a2)) * r, cor])


func _cone_linhas(linhas: Array, o: Vector3, dir: Vector3, alc: float, cor: Color) -> void:
	var a0 := atan2(dir.x, dir.z)
	var ab := deg_to_rad(CONE_GRAUS)
	var n := 16
	var ant := o + Vector3(sin(a0 - ab), 0, cos(a0 - ab)) * alc
	linhas.append([o, ant, cor])
	for i in range(1, n + 1):
		var a := a0 - ab + ab * 2.0 * float(i) / n
		var pt := o + Vector3(sin(a), 0, cos(a)) * alc
		linhas.append([ant, pt, cor])
		ant = pt
	linhas.append([o, ant, cor])


func _cobertura_txt(p: Vector3) -> String:
	var pior := 99
	for e in _inimigos_vivos():
		if e.caido or not _visao(e.position, p):
			continue
		pior = mini(pior, _cobertura(e.position, p))
	if pior == 99:
		return "\nFora da vista dos inimigos"
	if pior >= 5:
		return "\nCobertura alta (+5 CA) contra quem te vê"
	if pior >= 2:
		return "\nMeia cobertura (+2 CA) contra quem te vê"
	return "\n[!] Exposto: inimigos atacam com vantagem"


func _redesenhar() -> void:
	_limpar_desenho()
	if fase != "jogador" or sel == null or sel.morto or sel.caido or ocupado or acabou:
		return
	var linhas: Array = []
	if sel.pa > 0:
		_circulo(linhas, sel.position, sel.mov, Color(0.3, 0.8, 1.0, 0.45))
		if sel.pa >= 2:
			_circulo(linhas, sel.position, sel.mov * sel.pa, Color(1.0, 0.8, 0.2, 0.3))
	var u := _unidade_em(hover_ponto)
	var txt := ""
	match modo:
		"bola_fogo":
			var ok := _dxz(sel.position, hover_ponto) <= ALC_MAGIA and _visao(sel.position, hover_ponto)
			_circulo(linhas, hover_ponto, RAIO_BOLA, Color(1, 0.4, 0.1, 0.95) if ok else Color(0.6, 0.6, 0.6, 0.6))
			txt = "Bola de Fogo: 3d6 de fogo em todos no círculo\n(aliados também!) - resistência Des CD 13" if ok else "Fora de alcance ou sem linha de visão"
		"prontidao":
			var arma := _arma_dist(sel)
			var dir := hover_ponto - sel.position
			dir.y = 0
			if dir.length() > 0.2:
				_cone_linhas(linhas, sel.position, dir.normalized(), float(arma["alc"]), Color(1, 0.6, 0.1, 0.9))
			txt = "Prontidão: clique para escolher a direção\nAtaca quem entrar no cone (%d ataques)" % sel.pa
		"palavra":
			txt = "Palavra Curativa: clique num aliado (até 18 m)\nCura 1d4+3 e reergue quem caiu"
		"chama":
			if u != null and not u.heroi and not u.caido:
				txt = "Chama Sagrada em %s\nResistência Des CD 13 ou 1d8 radiante (ignora cobertura)" % u.nome_curto()
			else:
				txt = "Chama Sagrada: clique num inimigo (até 18 m)"
		_:
			if u != null and not u.heroi:
				if u.caido:
					var perto := _dxz(sel.position, u.position) <= ALC_CORPO + 0.2
					txt = "Golpe de Misericórdia (1 PA)\n+1 PA para cada aliado" + ("" if perto else "\nChegue ao lado dele primeiro")
				else:
					var arma := _escolher_arma(sel, u)
					if arma.is_empty():
						txt = "%s (CA %d)\nFora de alcance ou sem linha de visão" % [u.nome, u.ca]
					else:
						var prev := _previsao(sel, u, arma)
						txt = "%s (CA %d, %d/%d PV)\n%s: %d%% de acerto, dano %s\n%s" % [u.nome, u.ca, u.pv, u.pv_max, arma["nome"], roundi(float(prev["chance"]) * 100.0), arma["dano"], ", ".join(prev["motivos"])]
						linhas.append([sel.position + Vector3(0, 1, 0), u.position + Vector3(0, 1, 0), Color(1, 0.3, 0.3, 0.9)])
			elif u != null and u.heroi and u.caido and u != sel:
				txt = "Reerguer %s (1 PA)%s" % [u.nome_curto(), "" if _dxz(sel.position, u.position) <= ALC_CORPO + 0.2 else "\nChegue ao lado primeiro"]
			elif u == null:
				var f := _fenda_em(hover_ponto)
				if not f.is_empty():
					txt = "Fenda selada" if f["selada"] else "Fenda Sombria: fique ao lado e gaste 2 PA para selar\n(ou acerte uma Bola de Fogo nela)"
				elif sel.pa > 0:
					var pts := _caminho(sel, hover_ponto)
					if pts.size() >= 2:
						var dist := _comp(pts)
						var custo := int(ceil(dist / sel.mov))
						var cor := Color(0.3, 0.9, 1.0, 0.95) if custo <= sel.pa else Color(1, 0.3, 0.3, 0.8)
						for i in range(1, pts.size()):
							linhas.append([pts[i - 1], pts[i], cor])
						txt = "Mover: %d PA (%.1f m)%s" % [custo, dist, _cobertura_txt(pts[pts.size() - 1])]
	if not linhas.is_empty():
		im.surface_begin(Mesh.PRIMITIVE_LINES, mat_linha)
		for l in linhas:
			var a: Vector3 = l[0]
			var b: Vector3 = l[1]
			var c: Color = l[2]
			im.surface_set_color(c)
			im.surface_add_vertex(a + Vector3(0, 0.06, 0))
			im.surface_set_color(c)
			im.surface_add_vertex(b + Vector3(0, 0.06, 0))
		im.surface_end()
	if txt != "":
		lbl_dica.text = txt
		caixa_dica.visible = true


# ------------------------------------------------------------------ turnos

func _iniciar_turno_jogador() -> void:
	rodada += 1
	fase = "jogador"
	registrar("[b]--- Rodada %d: sua vez ---[/b]" % rodada)
	for h in herois:
		if h.morto:
			continue
		for k in h.recarga.keys():
			h.recarga[k] = maxi(0, int(h.recarga[k]) - 1)
		h.prontidao = false
		h.pront_cargas = 0
		_atualizar_vigia(h)
		h.furtivo_usado = false
		h.vant_prox = false
		if h.caido and not h.estavel:
			_teste_morte(h)
		h.pa = 0 if (h.caido or h.morto) else h.pa_max
		h.atualizar()
	if _checar_fim():
		return
	var de_pe := _herois_de_pe()
	if not de_pe.is_empty():
		_selecionar(de_pe[0])
	_atualizar_hud()


func _teste_morte(h: Unidade) -> void:
	var d := randi_range(1, 20)
	if d == 20:
		h.caido = false
		h.pv = 1
		registrar("%s — teste contra a morte: d20(20)! Levanta-se com 1 PV." % h.nome_curto())
		return
	if d == 1:
		h.salv_falha += 2
	elif d >= 10:
		h.salv_ok += 1
	else:
		h.salv_falha += 1
	registrar("%s — teste contra a morte: d20(%d). Sucessos %d, falhas %d." % [h.nome_curto(), d, h.salv_ok, h.salv_falha])
	if h.salv_falha >= 3:
		_matar(h)
	elif h.salv_ok >= 3:
		h.estavel = true
		registrar("%s está estável (inconsciente, mas fora de perigo)." % h.nome_curto())


func _encerrar_turno() -> void:
	if fase != "jogador" or ocupado or acabou:
		return
	modo = ""
	fase = "inimigo"
	_limpar_desenho()
	for h in herois:
		h.set_sel(false)
	_atualizar_hud()
	await _turno_inimigo()
	if acabou:
		return
	if rodada % 2 == 0:
		_invocar_das_fendas()
	_iniciar_turno_jogador()


func _turno_inimigo() -> void:
	registrar("[b]--- Turno dos inimigos ---[/b]")
	for e in inimigos.duplicate():
		if acabou:
			return
		if e.morto:
			continue
		if e.caido:
			e.caido_rodadas -= 1
			if e.caido_rodadas < 0:
				e.caido = false
				e.pv = maxi(1, int(e.pv_max / 3.0))
				e.atualizar()
				registrar("[color=orange]%s se levanta com %d PV![/color]" % [e.nome_curto(), e.pv])
			continue
		e.pa = e.pa_max
		_focar(e.position)
		await get_tree().create_timer(0.3).timeout
		var guarda := 0
		while e.pa > 0 and not e.morto and not e.caido and not acabou and guarda < 6:
			guarda += 1
			if _herois_de_pe().is_empty():
				break
			var fez: bool = await _agir_inimigo(e)
			if not fez:
				break
			_atualizar_hud()
			if _checar_fim():
				return
			await get_tree().create_timer(0.3).timeout


func _invocar_das_fendas() -> void:
	var vivos := _inimigos_vivos().size()
	for f in fendas:
		if f["selada"] or vivos >= 9:
			continue
		var tipo := "goblin" if (rodada / 2 + int(f["tipo"])) % 2 == 0 else "orc"
		var u := _nova_unidade(tipo, D.INIMIGOS[tipo], false, f["pos"] + Vector3(-1.3, 0, 0))
		u.pa = 0
		_flutuar(u.position, "Surgiu!", Color("#c58cff"))
		registrar("[color=#c58cff]Da Fenda Sombria sai um %s![/color]" % u.nome)
		vivos += 1


func _heroi_mais_proximo(p: Vector3) -> Unidade:
	var melhor: Unidade = null
	var md := INF
	for h in _herois_de_pe():
		var d := _dxz(h.position, p)
		if d < md:
			md = d
			melhor = h
	return melhor


func _melhor_tiro(e: Unidade, de: Vector3) -> Dictionary:
	var melhor := {}
	var m := _arma_corpo(e)
	var r := _arma_dist(e)
	for h in _herois_de_pe():
		var d := _dxz(de, h.position)
		var arma := {}
		if not m.is_empty() and d <= float(m["alc"]):
			arma = m
		elif not r.is_empty() and d <= float(r["alc"]) and _visao(de, h.position):
			arma = r
		if arma.is_empty():
			continue
		var cob := _cobertura(de, h.position)
		var ch := R.chance(int(arma["bonus"]), h.ca + cob, 1 if cob == 0 else 0)
		if melhor.is_empty() or ch > float(melhor["chance"]):
			melhor = {"alvo": h, "arma": arma, "chance": ch}
	return melhor


func _no_cone_de_vigia(p: Vector3) -> bool:
	for h in herois:
		if h.morto or h.caido or not h.prontidao or h.pront_cargas <= 0:
			continue
		var v: Vector3 = p - h.position
		v.y = 0
		var arma := _arma_dist(h)
		if v.length() > 0.1 and v.length() <= float(arma["alc"]) and rad_to_deg(v.normalized().angle_to(h.pront_dir)) <= CONE_GRAUS:
			return true
	return false


func _pontuar(e: Unidade, p: Vector3) -> float:
	var s := 0.0
	var tiro := _melhor_tiro(e, p)
	if not tiro.is_empty():
		s += 60.0 * float(tiro["chance"])
	for h in _herois_de_pe():
		if _visao(h.position, p):
			s += 3.0 * _cobertura(h.position, p)
		else:
			s += 8.0
		if _dxz(p, h.position) < 3.0:
			s -= 10.0
	if _no_cone_de_vigia(p):
		s -= 20.0
	return s


func _melhor_posicao(e: Unidade) -> Vector3:
	var melhor_p := e.position
	var melhor_s := _pontuar(e, e.position)
	for i in 36:
		var ang := randf() * TAU
		var raio := randf_range(1.5, e.mov)
		var cand := e.position + Vector3(cos(ang), 0, sin(ang)) * raio
		cand.x = clampf(cand.x, 0.3, LARG - 0.3)
		cand.z = clampf(cand.z, 0.3, PROF - 0.3)
		var c := _celula(cand)
		if not _livre(c, e):
			continue
		cand = _centro(c)
		var pts := _caminho(e, cand)
		if pts.size() < 2 or _comp(pts) > e.mov:
			continue
		var s := _pontuar(e, cand)
		if s > melhor_s:
			melhor_s = s
			melhor_p = cand
	return melhor_p


func _caminho_ate_alvo(e: Unidade, alvo: Unidade) -> PackedVector3Array:
	var cands: Array = []
	for raio in [1.0, 1.5]:
		for k in 8:
			var a := TAU * k / 8.0
			cands.append(alvo.position + Vector3(cos(a), 0, sin(a)) * raio)
	cands.sort_custom(func(x, y): return _dxz(x, e.position) < _dxz(y, e.position))
	for c in cands:
		var cel := _celula(c)
		if not _livre(cel, e):
			continue
		var pts := _caminho(e, _centro(cel))
		if pts.size() >= 2:
			return pts
	# sem lugar livre ao lado: chega o mais perto possível
	var pts2 := _caminho(e, _ajustar_livre(alvo.position, e))
	return pts2


func _agir_inimigo(e: Unidade) -> bool:
	var ia := String(e.dados["ia"])
	var tiro := _melhor_tiro(e, e.position)
	if ia == "brutamontes":
		var colado: Unidade = null
		for h in _herois_de_pe():
			if _dxz(h.position, e.position) <= float(_arma_corpo(e)["alc"]) and (colado == null or h.pv < colado.pv):
				colado = h
		if colado != null:
			e.pa -= 1
			_atacar(e, colado, _arma_corpo(e))
			return true
		var alvo := _heroi_mais_proximo(e.position)
		if alvo == null:
			return false
		var pts := _cortar(_caminho_ate_alvo(e, alvo), e.mov)
		if pts.size() >= 2 and _comp(pts) > 0.4:
			e.pa -= 1
			await _mover(e, pts)
			return true
		if not tiro.is_empty():
			e.pa -= 1
			_atacar(e, tiro["alvo"], tiro["arma"])
			return true
		return false
	# atirador: atira se a chance for boa; senão procura cobertura com linha de tiro
	if not tiro.is_empty() and (float(tiro["chance"]) >= 0.5 or e.pa == 1):
		e.pa -= 1
		_atacar(e, tiro["alvo"], tiro["arma"])
		return true
	var dest := _melhor_posicao(e)
	if _dxz(dest, e.position) > 0.3:
		var pts := _caminho(e, dest)
		if pts.size() >= 2:
			e.pa -= 1
			await _mover(e, pts)
			return true
	if not tiro.is_empty():
		e.pa -= 1
		_atacar(e, tiro["alvo"], tiro["arma"])
		return true
	# ninguém à vista: avança na direção do herói mais próximo
	var alvo2 := _heroi_mais_proximo(e.position)
	if alvo2 != null:
		var pts2 := _cortar(_caminho_ate_alvo(e, alvo2), e.mov)
		if pts2.size() >= 2:
			e.pa -= 1
			await _mover(e, pts2)
			return true
	return false


func _checar_fim() -> bool:
	if acabou:
		return true
	var abertas := fendas.filter(func(f): return not f["selada"]).size()
	if abertas == 0 and _inimigos_vivos().is_empty():
		_fim(true)
		return true
	if _herois_de_pe().is_empty():
		_fim(false)
		return true
	return false


func _fim(vitoria: bool) -> void:
	acabou = true
	_limpar_desenho()
	if vitoria:
		lbl_fim.text = "VITÓRIA!\nAs Fendas Sombrias foram seladas e o Capitão caiu.\nRodadas: %d" % rodada
	else:
		lbl_fim.text = "DERROTA\nTodo o grupo foi abatido."
	painel_fim.visible = true
	registrar("[b]%s[/b]" % ("Vitória!" if vitoria else "Derrota."))


# ------------------------------------------------------------------ HUD

func registrar(t: String) -> void:
	if log_txt != null:
		log_txt.append_text(t + "\n")


func _fundo(alfa: float = 0.6) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.04, 0.08, alfa)
	sb.border_color = Color("#c9a24a")
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(8)
	return sb


func _ancorar(c: Control, al: float, at: float, ar: float, ab: float, ol: float, ot: float, orr: float, ob: float) -> void:
	c.anchor_left = al
	c.anchor_top = at
	c.anchor_right = ar
	c.anchor_bottom = ab
	c.offset_left = ol
	c.offset_top = ot
	c.offset_right = orr
	c.offset_bottom = ob


func _montar_hud() -> void:
	var cl := CanvasLayer.new()
	add_child(cl)

	var topo := PanelContainer.new()
	topo.add_theme_stylebox_override("panel", _fundo())
	topo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cl.add_child(topo)
	_ancorar(topo, 0.5, 0, 0.5, 0, -330, 8, 330, 48)
	lbl_topo = Label.new()
	lbl_topo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_topo.add_theme_font_size_override("font_size", 17)
	topo.add_child(lbl_topo)

	var plog := PanelContainer.new()
	plog.add_theme_stylebox_override("panel", _fundo(0.55))
	plog.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cl.add_child(plog)
	_ancorar(plog, 1, 0, 1, 0, -470, 8, -8, 380)
	log_txt = RichTextLabel.new()
	log_txt.bbcode_enabled = true
	log_txt.scroll_following = true
	log_txt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	log_txt.add_theme_font_size_override("normal_font_size", 13)
	log_txt.add_theme_font_size_override("bold_font_size", 13)
	plog.add_child(log_txt)

	caixa_cartas = HBoxContainer.new()
	caixa_cartas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caixa_cartas.add_theme_constant_override("separation", 8)
	cl.add_child(caixa_cartas)
	_ancorar(caixa_cartas, 0, 1, 0, 1, 10, -112, 900, -10)

	caixa_acoes = HBoxContainer.new()
	caixa_acoes.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caixa_acoes.add_theme_constant_override("separation", 6)
	cl.add_child(caixa_acoes)
	_ancorar(caixa_acoes, 0, 1, 1, 1, 10, -164, -10, -120)

	var ajuda := Label.new()
	ajuda.text = "WASD: câmera  ·  Q/E: girar  ·  Roda: zoom  ·  Tab: próximo herói  ·  Botão direito/Esc: cancelar"
	ajuda.add_theme_font_size_override("font_size", 12)
	ajuda.modulate = Color(1, 1, 1, 0.7)
	ajuda.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cl.add_child(ajuda)
	_ancorar(ajuda, 1, 1, 1, 1, -620, -28, -10, -8)
	ajuda.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	caixa_dica = PanelContainer.new()
	caixa_dica.add_theme_stylebox_override("panel", _fundo(0.85))
	caixa_dica.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caixa_dica.visible = false
	cl.add_child(caixa_dica)
	lbl_dica = Label.new()
	lbl_dica.add_theme_font_size_override("font_size", 14)
	caixa_dica.add_child(lbl_dica)

	painel_fim = PanelContainer.new()
	painel_fim.add_theme_stylebox_override("panel", _fundo(0.92))
	painel_fim.visible = false
	cl.add_child(painel_fim)
	_ancorar(painel_fim, 0.5, 0.5, 0.5, 0.5, -240, -100, 240, 100)
	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	painel_fim.add_child(vb)
	lbl_fim = Label.new()
	lbl_fim.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_fim.add_theme_font_size_override("font_size", 22)
	vb.add_child(lbl_fim)
	var bn := Button.new()
	bn.text = "Jogar de novo"
	bn.pressed.connect(func(): get_tree().reload_current_scene())
	vb.add_child(bn)


func _botao(txt: String, cb: Callable, dica: String = "") -> Button:
	var b := Button.new()
	b.text = txt
	b.tooltip_text = dica
	b.pressed.connect(cb)
	caixa_acoes.add_child(b)
	return b


func _atualizar_hud() -> void:
	if lbl_topo == null:
		return
	var abertas := fendas.filter(func(f): return not f["selada"]).size()
	lbl_topo.text = "Rodada %d  ·  %s  ·  Fendas abertas: %d  ·  Inimigos: %d" % [rodada, "SUA VEZ" if fase == "jogador" else "Turno inimigo", abertas, _inimigos_vivos().size()]

	for c in caixa_cartas.get_children():
		c.queue_free()
	for h in herois:
		var b := Button.new()
		b.custom_minimum_size = Vector2(210, 96)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var est := ""
		if h.morto:
			est = "MORTO"
		elif h.caido:
			est = "CAÍDO"
		elif h.prontidao:
			est = "Prontidão"
		b.text = "%s\nPV %d/%d   CA %d\nPA %d   %s" % [h.nome, h.pv, h.pv_max, h.ca, h.pa, est]
		if h == sel and fase == "jogador":
			b.modulate = Color(1.0, 0.95, 0.55)
		elif h.morto or h.caido:
			b.modulate = Color(0.75, 0.5, 0.5)
		b.disabled = h.morto
		b.pressed.connect(_selecionar.bind(h))
		caixa_cartas.add_child(b)
	_atualizar_acoes()


func _atualizar_acoes() -> void:
	for c in caixa_acoes.get_children():
		c.queue_free()
	if fase != "jogador" or acabou:
		return
	if sel != null and not sel.morto and not sel.caido:
		for hab in sel.dados["hab"]:
			var id := String(hab["id"])
			var rec := int(sel.recarga.get(id, 0))
			var custo := int(hab["pa"])
			var txt := "%s (%d PA)" % [hab["nome"], custo]
			if rec > 0:
				txt += "  [recarga %d]" % rec
			var b := _botao(txt, _usar_hab.bind(id), String(hab["txt"]))
			b.disabled = rec > 0 or sel.pa < custo or (custo == 0 and sel.pa <= 0 and id != "surto")
		if not _arma_dist(sel).is_empty():
			var bp := _botao("Prontidão (guarda %d PA)" % sel.pa, _btn_prontidao, "Vigia um cone: ataca cada inimigo que se mover dentro dele, um ataque por PA guardado. Dura até o seu próximo turno.")
			bp.disabled = sel.pa <= 0
	if modo != "":
		_botao("Cancelar", _cancelar)
	_botao("Próximo herói (Tab)", _proximo_heroi)
	_botao("Encerrar turno", _encerrar_turno, "Os inimigos agem. As Fendas Sombrias geram monstros a cada 2 rodadas.")


func _btn_prontidao() -> void:
	if ocupado or sel == null or sel.pa <= 0:
		return
	modo = "prontidao"
	registrar("Mova o mouse para mirar o cone e clique para confirmar.")
	_atualizar_hud()
	_redesenhar()
