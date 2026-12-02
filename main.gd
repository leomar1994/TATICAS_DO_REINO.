extends Node3D
## Táticas do Reino: RPG tático por turnos no estilo Gears Tactics, com armas, magias e regras de D&D 5e.
## Cada herói tem 3 PA por turno (mover, atacar, magia, habilidade). Movimento livre, sem quadrados.
## Cobertura baixa = +2 CA, alta = +5 CA. Alvo exposto = vantagem. Prontidão = vigiar um cone e atacar quem entrar.
## Inimigo caído pode levar o Golpe de Misericórdia: +1 PA para cada aliado. Fendas Sombrias geram monstros até serem seladas.

const Unidade = preload("res://unidade.gd")
const D = preload("res://dados.gd")
const R = preload("res://regras.gd")
const Interface = preload("res://interface.gd")

const LARG := 26.0
const PROF := 18.0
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
var zoom := 15.0
var im: ImmediateMesh
var mat_linha: StandardMaterial3D
var mat_cone: StandardMaterial3D
var vigias: Dictionary = {}

var hud: Interface
var lbl_chance: Label3D
var escudos: Array = []      # marcadores de cobertura no destino do movimento
var tochas: Array = []       # luzes dos braseiros (tremulam)
var tempo := 0.0
var rng := RandomNumberGenerator.new()


func _ready() -> void:
	randomize()
	rng.seed = 7
	get_viewport().msaa_3d = Viewport.MSAA_DISABLED       # MSAA + modelos animados quebrava a imagem em placas AMD
	get_viewport().screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	hud = Interface.new()
	add_child(hud)
	hud.montar(self)
	_montar_cena()
	_montar_mapa()
	_criar_unidades()
	registrar("[b]Missão:[/b] sele as duas [color=#c58cff]Fendas Sombrias[/color] e derrote o [b]Capitão Hobgoblin[/b].")
	registrar("Clique no chão para mover e no inimigo para atacar. Atrás de muros baixos você tem meia cobertura (+2 CA); atrás de pilares, +5. Alvo sem cobertura: ataque com vantagem.")
	registrar("Inimigo [color=orange]caído[/color]: chegue ao lado e clique nele para o Golpe de Misericórdia (+1 PA para cada aliado).")
	_iniciar_turno_jogador()


# ------------------------------------------------------------------ cena, mapa e câmera

func _montar_cena() -> void:
	var amb := WorldEnvironment.new()
	var env := Environment.new()
	var ceu := Sky.new()
	var mat_ceu := ProceduralSkyMaterial.new()
	mat_ceu.sky_top_color = Color("#15171f")
	mat_ceu.sky_horizon_color = Color("#5a3e33")
	mat_ceu.ground_horizon_color = Color("#3a2c24")
	mat_ceu.ground_bottom_color = Color("#0e0c0b")
	ceu.sky_material = mat_ceu
	env.background_mode = Environment.BG_SKY
	env.sky = ceu
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.05
	env.ssao_enabled = true
	env.ssao_radius = 1.2
	env.ssao_intensity = 2.2
	env.glow_enabled = true
	env.glow_intensity = 0.8
	env.glow_bloom = 0.08
	env.fog_enabled = true
	env.fog_light_color = Color("#3d3029")
	env.fog_density = 0.014
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.12
	env.adjustment_saturation = 0.8
	amb.environment = env
	add_child(amb)

	var sol := DirectionalLight3D.new()
	sol.rotation_degrees = Vector3(-38, -58, 0)
	sol.light_energy = 1.35
	sol.light_color = Color("#ffb27a")
	sol.shadow_enabled = true
	sol.directional_shadow_max_distance = 60.0
	add_child(sol)
	var preenche := DirectionalLight3D.new()
	preenche.rotation_degrees = Vector3(-60, 125, 0)
	preenche.light_energy = 0.35
	preenche.light_color = Color("#6f8fbf")
	add_child(preenche)

	piv = Node3D.new()
	piv.position = Vector3(6, 0, PROF / 2.0)
	add_child(piv)
	cam = Camera3D.new()
	cam.fov = 45
	piv.add_child(cam)
	_aplicar_zoom()

	var chao := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(LARG + 40, PROF + 40)
	chao.mesh = pm
	chao.position = Vector3(LARG / 2.0, -0.02, PROF / 2.0)
	chao.material_override = _mat_ruido(Color("#1d1a15"), Color("#3a3326"), 0.12, 0.03)
	add_child(chao)
	var arena := MeshInstance3D.new()
	var pa_mesh := PlaneMesh.new()
	pa_mesh.size = Vector2(LARG, PROF)
	arena.mesh = pa_mesh
	arena.position = Vector3(LARG / 2.0, 0, PROF / 2.0)
	arena.material_override = _mat_ruido(Color("#2e2a20"), Color("#59523e"), 0.18, 0.045)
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
	desenho.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(desenho)

	lbl_chance = Label3D.new()
	lbl_chance.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl_chance.no_depth_test = true
	lbl_chance.render_priority = 12
	lbl_chance.font_size = 90
	lbl_chance.outline_size = 18
	lbl_chance.pixel_size = 0.006
	lbl_chance.visible = false
	add_child(lbl_chance)

	var mat_escudo := StandardMaterial3D.new()
	mat_escudo.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat_escudo.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_escudo.albedo_color = Color(0.35, 0.7, 1.0, 0.55)
	mat_escudo.cull_mode = BaseMaterial3D.CULL_DISABLED
	for i in 6:
		var e := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(0.55, 1.0, 0.05)
		e.mesh = b
		e.material_override = mat_escudo
		e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		e.visible = false
		add_child(e)
		escudos.append(e)

	_decorar()


## Material com textura de ruído (terra, pedra) e relevo.
func _mat_ruido(c1: Color, c2: Color, escala: float, freq: float) -> StandardMaterial3D:
	var ruido := FastNoiseLite.new()
	ruido.frequency = freq * 2.0
	ruido.fractal_octaves = 5
	ruido.seed = rng.randi()
	var tam := 256
	var img := ruido.get_seamless_image(tam, tam)
	var cor := Image.create(tam, tam, false, Image.FORMAT_RGB8)
	for y in tam:
		for x in tam:
			cor.set_pixel(x, y, c1.lerp(c2, img.get_pixel(x, y).r))
	cor.generate_mipmaps()
	var nrm := Image.create(tam, tam, false, Image.FORMAT_RGBA8)
	nrm.copy_from(img)
	nrm.convert(Image.FORMAT_RGBA8)
	nrm.bump_map_to_normal_map(6.0)
	nrm.generate_mipmaps()
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(cor)
	m.normal_enabled = true
	m.normal_texture = ImageTexture.create_from_image(nrm)
	m.roughness = 0.95
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3(escala, escala, escala) * 2.0
	return m


func _bloco(tam: Vector3, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bx := BoxMesh.new()
	bx.size = tam
	mi.mesh = bx
	mi.position = pos
	mi.rotation_degrees = rot
	mi.material_override = mat
	add_child(mi)
	return mi


## Ruínas: muro baixo com topo quebrado ou pilar com base e capitel; entulho em volta.
func _visual_obstaculo(cx: float, cz: float, sx: float, sz: float, alta: bool, mat: Material) -> void:
	var longo_x := sx >= sz
	var comp := maxf(sx, sz)
	if alta and absf(sx - sz) < 0.35:
		_bloco(Vector3(sx, 0.25, sz), Vector3(cx, 0.125, cz), mat)
		var col := MeshInstance3D.new()
		var cil := CylinderMesh.new()
		cil.top_radius = minf(sx, sz) * 0.36
		cil.bottom_radius = minf(sx, sz) * 0.42
		cil.height = 2.1
		col.mesh = cil
		col.position = Vector3(cx, 1.3, cz)
		col.material_override = mat
		add_child(col)
		_bloco(Vector3(sx * 0.95, 0.22, sz * 0.95), Vector3(cx, 2.45, cz), mat, Vector3(rng.randf_range(-6, 6), rng.randf_range(0, 40), rng.randf_range(-6, 6)))
	else:
		var h := 2.2 if alta else 0.8
		_bloco(Vector3(sx, h, sz), Vector3(cx, h / 2.0, cz), mat)
		var n := 3 if comp > 1.6 else 2
		for i in n:
			var t := (float(i) + 0.5) / n - 0.5
			var pedaco := comp / n * rng.randf_range(0.75, 1.0)
			var alt := rng.randf_range(0.12, 0.42) * (1.6 if alta else 1.0)
			var tam := Vector3(pedaco, alt, minf(sx, sz) * 0.92) if longo_x else Vector3(minf(sx, sz) * 0.92, alt, pedaco)
			var pos := Vector3(cx + (t * comp if longo_x else 0.0), h + alt / 2.0 - 0.04, cz + (0.0 if longo_x else t * comp))
			_bloco(tam, pos, mat, Vector3(rng.randf_range(-5, 5), rng.randf_range(-4, 4), rng.randf_range(-7, 7)))
	for i in 3:
		var a := rng.randf() * TAU
		var d := Vector3(cos(a), 0, sin(a)) * (comp * 0.5 + rng.randf_range(0.2, 0.55))
		var s := rng.randf_range(0.12, 0.28)
		_bloco(Vector3(s, s * 0.7, s * 1.2), Vector3(cx, s * 0.3, cz) + d, mat, Vector3(rng.randf_range(0, 30), rng.randf_range(0, 360), rng.randf_range(0, 30)))


## Cenário em volta da arena: árvores mortas, pedras, braseiros e pedrinhas no chão.
func _decorar() -> void:
	var pedra := _mat_ruido(Color("#4a4640"), Color("#8a8476"), 0.6, 0.12)
	var tronco := StandardMaterial3D.new()
	tronco.albedo_color = Color("#2a221c")
	tronco.roughness = 1.0
	for i in 26:
		var lado := i % 4
		var p := Vector3.ZERO
		match lado:
			0:
				p = Vector3(rng.randf_range(-6, LARG + 6), 0, rng.randf_range(-6, -1.2))
			1:
				p = Vector3(rng.randf_range(-6, LARG + 6), 0, rng.randf_range(PROF + 1.2, PROF + 6))
			2:
				p = Vector3(rng.randf_range(-6, -1.2), 0, rng.randf_range(-2, PROF + 2))
			_:
				p = Vector3(rng.randf_range(LARG + 1.2, LARG + 6), 0, rng.randf_range(-2, PROF + 2))
		if i % 3 == 0:
			var s := rng.randf_range(0.4, 1.1)
			var r := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = s
			sm.height = s * 1.3
			r.mesh = sm
			r.position = p + Vector3(0, s * 0.3, 0)
			r.rotation_degrees = Vector3(rng.randf_range(-15, 15), rng.randf_range(0, 360), 0)
			r.material_override = pedra
			add_child(r)
		else:
			var h := rng.randf_range(2.5, 4.5)
			var t := MeshInstance3D.new()
			var c := CylinderMesh.new()
			c.top_radius = 0.06
			c.bottom_radius = 0.2
			c.height = h
			t.mesh = c
			t.position = p + Vector3(0, h / 2.0, 0)
			t.rotation_degrees = Vector3(rng.randf_range(-6, 6), 0, rng.randf_range(-6, 6))
			t.material_override = tronco
			add_child(t)
			for g in 3:
				var gm := MeshInstance3D.new()
				var gc := CylinderMesh.new()
				gc.top_radius = 0.02
				gc.bottom_radius = 0.06
				gc.height = rng.randf_range(0.8, 1.5)
				gm.mesh = gc
				gm.position = p + Vector3(0, h * rng.randf_range(0.5, 0.85), 0)
				gm.rotation_degrees = Vector3(rng.randf_range(35, 65), rng.randf_range(0, 360), 0)
				gm.material_override = tronco
				add_child(gm)
	for i in 60:
		var s := rng.randf_range(0.05, 0.14)
		_bloco(Vector3(s, s * 0.6, s), Vector3(rng.randf_range(0.3, LARG - 0.3), s * 0.25, rng.randf_range(0.3, PROF - 0.3)), pedra, Vector3(rng.randf_range(0, 40), rng.randf_range(0, 360), 0))
	for p in [Vector3(-0.9, 0, 3.0), Vector3(-0.9, 0, 13.0), Vector3(LARG + 0.9, 0, 5.0), Vector3(LARG + 0.9, 0, 11.0), Vector3(9.0, 0, -0.9), Vector3(15.0, 0, PROF + 0.9)]:
		_braseiro(p)


func _braseiro(p: Vector3) -> void:
	var ferro := StandardMaterial3D.new()
	ferro.albedo_color = Color("#2b2826")
	ferro.metallic = 0.7
	ferro.roughness = 0.5
	var haste := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = 0.05
	c.bottom_radius = 0.12
	c.height = 1.0
	haste.mesh = c
	haste.position = p + Vector3(0, 0.5, 0)
	haste.material_override = ferro
	add_child(haste)
	var bacia := MeshInstance3D.new()
	var b := CylinderMesh.new()
	b.top_radius = 0.32
	b.bottom_radius = 0.18
	b.height = 0.22
	bacia.mesh = b
	bacia.position = p + Vector3(0, 1.1, 0)
	bacia.material_override = ferro
	add_child(bacia)
	var fogo := MeshInstance3D.new()
	var f := SphereMesh.new()
	f.radius = 0.24
	f.height = 0.4
	fogo.mesh = f
	fogo.position = p + Vector3(0, 1.28, 0)
	var mf := StandardMaterial3D.new()
	mf.albedo_color = Color("#ff8a2a")
	mf.emission_enabled = true
	mf.emission = Color("#ff6a10")
	mf.emission_energy_multiplier = 5.0
	mf.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fogo.material_override = mf
	add_child(fogo)
	var luz := OmniLight3D.new()
	luz.light_color = Color("#ff9a4a")
	luz.light_energy = 1.6
	luz.omni_range = 7.5
	luz.shadow_enabled = false
	luz.position = p + Vector3(0, 1.6, 0)
	add_child(luz)
	tochas.append(luz)
	var pt := GPUParticles3D.new()
	pt.amount = 24
	pt.lifetime = 1.2
	pt.position = p + Vector3(0, 1.35, 0)
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3.UP
	pm.spread = 20.0
	pm.initial_velocity_min = 0.6
	pm.initial_velocity_max = 1.4
	pm.gravity = Vector3(0, 0.4, 0)
	pm.color = Color("#ffb35a")
	pt.process_material = pm
	pt.draw_pass_1 = _quad_particula(Color("#ffb35a"), 0.05)
	add_child(pt)


func _quad_particula(cor: Color, tam: float) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2(tam, tam)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = cor
	m.emission_enabled = true
	m.emission = cor
	m.emission_energy_multiplier = 3.0
	q.material = m
	return q


func _aplicar_zoom() -> void:
	cam.position = Vector3(0, zoom, zoom * 0.8)
	cam.look_at(piv.global_position, Vector3.UP)


const VILA := "res://modelos/vila/"
const MALHAS := {
	"parede": ["Wall_Plaster_Straight", "Wall_Plaster_WoodGrid", "Wall_UnevenBrick_Straight"],
	"janela": ["Wall_Plaster_Window_Thin_Round", "Wall_Plaster_Window_Wide_Flat", "Wall_UnevenBrick_Window_Wide_Round"],
	"ruina": ["Wall_UnevenBrick_Straight", "Wall_Plaster_Straight"],
	"caixa": ["Prop_Crate"], "carroca": ["Prop_Wagon"], "cerca": ["Prop_WoodenFence_Single"], "chamine": ["Prop_Chimney"],
}
## Deslocamento para centrar a malha no retângulo de colisão (no eixo z local da peça).
const DESLOC_Z := {"parede": 0.11, "janela": 0.11, "ruina": 0.11, "carroca": 1.14}
var _cenas_vila := {}


func _cena_vila(nome: String) -> PackedScene:
	if not _cenas_vila.has(nome):
		var cam_arq := VILA + nome + ".gltf"
		_cenas_vila[nome] = load(cam_arq) if ResourceLoader.exists(cam_arq) else null
	return _cenas_vila[nome]


## Coloca uma peça do kit; devolve false se o arquivo não existir (aí usa o bloco antigo).
func _peca_vila(tipo: String, x: float, z: float, rot: int) -> bool:
	var lista: Array = MALHAS[tipo]
	var cena := _cena_vila(lista[rng.randi() % lista.size()])
	if cena == null:
		return false
	var n: Node3D = cena.instantiate()
	add_child(n)
	var vira := rot + (180 if rng.randf() < 0.5 and tipo in ["parede", "janela", "ruina", "caixa", "chamine"] else 0)
	n.rotation_degrees = Vector3(0, -vira if tipo != "caixa" else rng.randf_range(-12, 12) - vira, 0)
	var dz: float = DESLOC_Z.get(tipo, 0.0)
	n.position = Vector3(x, 0, z) + n.basis * Vector3(0, 0, dz)
	if tipo == "ruina":
		n.scale = Vector3(1, rng.randf_range(0.3, 0.42), 1)
		for k in 3:
			var s := rng.randf_range(0.15, 0.35)
			var lado := n.basis * Vector3(rng.randf_range(-0.9, 0.9), 0, (-0.45 if rng.randf() < 0.5 else 0.45))
			_bloco(Vector3(s, s * 0.6, s * 1.2), Vector3(x, s * 0.25, z) + lado, _mat_entulho, Vector3(rng.randf_range(0, 30), rng.randf_range(0, 360), rng.randf_range(0, 30)))
	return true


func _piso(x: float, z: float) -> void:
	var cena := _cena_vila("Floor_UnevenBrick")
	if cena == null:
		return
	var n: Node3D = cena.instantiate()
	add_child(n)
	n.position = Vector3(x, 0.005, z)
	n.rotation_degrees = Vector3(0, 90 * (rng.randi() % 4), 0)


var _mat_entulho: Material = null


func _montar_mapa() -> void:
	var pedra := _mat_ruido(Color("#4d4a44"), Color("#9a9384"), 0.55, 0.1)
	var pedra_escura := _mat_ruido(Color("#36333a"), Color("#6e6870"), 0.55, 0.1)
	_mat_entulho = pedra
	for p in D.PECAS:
		var tipo: String = p[0]
		var x: float = p[1]
		var z: float = p[2]
		var rot: int = p[3]
		var t: Array = D.TAM_PECA[tipo]
		var sx: float = t[0]
		var sz: float = t[1]
		if rot == 90:
			var tmp := sx
			sx = sz
			sz = tmp
		var alta: bool = t[2]
		obstaculos.append({"rect": Rect2(x - sx / 2.0, z - sz / 2.0, sx, sz), "alta": alta})
		if not _peca_vila(tipo, x, z, rot):
			_visual_obstaculo(x, z, sx, sz, alta, pedra_escura if alta else pedra)
	# pisos de pedra: rua do meio (com falhas) e dentro das casas
	for gx in range(13):
		for gz in D.RUA_Z:
			if rng.randf() < 0.85:
				_piso(1.0 + gx * 2.0, gz)
	for c in D.CASAS:
		for a in 2:
			for b in 2:
				if rng.randf() < 0.8:
					_piso(c[0] + 1.0 + a * 2.0, c[1] + 1.0 + b * 2.0)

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

	var tf := 0
	for f in D.FENDAS:
		_criar_fenda(Vector3(f[0], 0, f[1]), tf)
		tf += 1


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
	var pt := GPUParticles3D.new()
	pt.amount = 48
	pt.lifetime = 1.8
	pt.position = Vector3(0, 0.1, 0)
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3.UP
	pm.emission_ring_radius = 0.75
	pm.emission_ring_inner_radius = 0.3
	pm.emission_ring_height = 0.05
	pm.direction = Vector3.UP
	pm.spread = 12.0
	pm.initial_velocity_min = 0.5
	pm.initial_velocity_max = 1.3
	pm.gravity = Vector3(0, 0.6, 0)
	pm.color = Color("#b56cff")
	pt.process_material = pm
	pt.draw_pass_1 = _quad_particula(Color("#c98bff"), 0.07)
	no.add_child(pt)
	fendas.append({"pos": p, "selada": false, "mat": mat, "luz": luz, "rot": rot, "tipo": tipo, "part": pt})
	var c0 := _celula(p)
	for dx in range(-2, 3):
		for dy in range(-2, 3):
			var c := c0 + Vector2i(dx, dy)
			if astar.is_in_boundsv(c) and _centro(c).distance_to(p) < 0.8:
				astar.set_point_solid(c, true)


func _criar_unidades() -> void:
	var pos_h: Array = []
	for p in D.POS_HEROIS:
		pos_h.append(Vector3(p[0], 0, p[1]))
	var i := 0
	for k in ["guerreiro", "ladino", "mago", "clerigo"]:
		_nova_unidade(k, D.HEROIS[k], true, pos_h[i])
		i += 1
	var ini: Array = []
	for e in D.POS_INIMIGOS:
		ini.append([e[0], Vector3(e[1], 0, e[2])])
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
	tempo += delta
	for i in tochas.size():
		var l: OmniLight3D = tochas[i]
		l.light_energy = 1.5 + sin(tempo * 11.0 + i * 1.7) * 0.18 + sin(tempo * 23.0 + i) * 0.1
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
		at.anim("atacar")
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
	u.piscar()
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
	u.anim_morte()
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
	var zoom_antes := zoom
	zoom = 7.0
	_aplicar_zoom()
	_focar(e.position)
	h.olhar(e.position)
	Engine.time_scale = 0.35
	hud.flash(Color(0.75, 0.08, 0.04, 0.45))
	h.golpe()
	await get_tree().create_timer(0.45, true, false, true).timeout
	Engine.time_scale = 1.0
	registrar("[color=#ffcc55]%s executa %s com um Golpe de Misericórdia! +1 PA para cada aliado.[/color]" % [h.nome_curto(), e.nome_curto()])
	_flutuar(e.position, "EXECUTADO", Color("#ff5a3a"))
	_matar(e)
	for o in herois:
		if o != h and not o.morto and not o.caido:
			o.pa += 1
			o.atualizar()
			_flutuar(o.position, "+1 PA", Color("#ffdd55"))
	await get_tree().create_timer(0.5).timeout
	zoom = zoom_antes
	_aplicar_zoom()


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
	(f["part"] as GPUParticles3D).emitting = false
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
	u.anim("correr")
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
	if not u.morto and not u.caido:
		u.anim("parado")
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
		hud.mover_dica(mm.position)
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
		elif k.keycode >= KEY_1 and k.keycode <= KEY_9 and fase == "jogador" and not ocupado and not acabou:
			var lista := _lista_acoes()
			var idx := int(k.keycode - KEY_1)
			if idx < lista.size() and bool(lista[idx]["ok"]) and String(lista[idx]["tecla"]) == str(idx + 1):
				var cb: Callable = lista[idx]["cb"]
				cb.call()


func _ponto_chao(pos: Vector2) -> Variant:
	var o := cam.project_ray_origin(pos)
	var d := cam.project_ray_normal(pos)
	var melhor_t := INF
	var achou = null
	for u in _vivos():
		var esc := 1.2 if u.chefe else 1.0
		for alt in [0.45, 1.0, 1.55]:
			var centro: Vector3 = u.position + Vector3(0, alt * esc, 0)
			var t := (centro - o).dot(d)
			if t <= 0.0:
				continue
			if (o + d * t).distance_to(centro) < 0.45 * esc and t < melhor_t:
				melhor_t = t
				achou = u.position
	if achou != null:
		return achou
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
	if hud != null:
		hud.dica("")
		hud.mostrar_alvo({})
	if lbl_chance != null:
		lbl_chance.visible = false
	for e in escudos:
		(e as Node3D).visible = false


func _tri_disco(tris: Array, c: Vector3, r0: float, r1: float, cor: Color) -> void:
	var n := 56
	for i in n:
		var a1 := TAU * float(i) / n
		var a2 := TAU * float(i + 1) / n
		var d1 := Vector3(cos(a1), 0, sin(a1))
		var d2 := Vector3(cos(a2), 0, sin(a2))
		if r0 <= 0.0:
			tris.append([c, c + d1 * r1, c + d2 * r1, cor])
		else:
			tris.append([c + d1 * r0, c + d1 * r1, c + d2 * r1, cor])
			tris.append([c + d1 * r0, c + d2 * r1, c + d2 * r0, cor])


func _tri_faixa(tris: Array, a: Vector3, b: Vector3, larg: float, cor: Color) -> void:
	var d := b - a
	d.y = 0
	if d.length() < 0.001:
		return
	var lado := Vector3(-d.z, 0, d.x).normalized() * larg * 0.5
	tris.append([a - lado, a + lado, b + lado, cor])
	tris.append([a - lado, b + lado, b - lado, cor])


func _cor_chance(c: float) -> Color:
	if c >= 0.65:
		return Color("#7ed957")
	if c >= 0.4:
		return Color("#f2c14e")
	return Color("#e5533d")


## Mostra escudos azuis no destino: um para cada obstáculo colado (meio escudo = cobertura baixa).
func _mostrar_escudos(p: Vector3) -> void:
	var p2 := Vector2(p.x, p.z)
	var k := 0
	for o in obstaculos:
		if k >= escudos.size():
			break
		var r: Rect2 = o["rect"]
		if not r.grow(1.0).has_point(p2):
			continue
		var q := Vector2(clampf(p2.x, r.position.x, r.end.x), clampf(p2.y, r.position.y, r.end.y))
		var d := q - p2
		if d.length() < 0.01:
			continue
		d = d.normalized()
		var e: MeshInstance3D = escudos[k]
		var alt := 1.0 if o["alta"] else 0.5
		e.scale = Vector3(1, alt, 1)
		e.position = Vector3(p.x + d.x * 0.45, alt * 0.5 + 0.02, p.z + d.y * 0.45)
		e.visible = true
		e.look_at(e.position + Vector3(d.x, 0, d.y), Vector3.UP)
		k += 1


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
	var tris: Array = []
	if sel.pa > 0:
		_tri_disco(tris, sel.position, 0.0, sel.mov, Color(0.25, 0.6, 1.0, 0.1))
		_circulo(linhas, sel.position, sel.mov, Color(0.35, 0.75, 1.0, 0.7))
		if sel.pa >= 2:
			_tri_disco(tris, sel.position, sel.mov, sel.mov * sel.pa, Color(1.0, 0.75, 0.2, 0.05))
			_circulo(linhas, sel.position, sel.mov * sel.pa, Color(1.0, 0.78, 0.25, 0.45))
	var u := _unidade_em(hover_ponto)
	var txt := ""
	var alvo := {}
	match modo:
		"bola_fogo":
			var ok := _dxz(sel.position, hover_ponto) <= ALC_MAGIA and _visao(sel.position, hover_ponto)
			var cor_b := Color(1, 0.4, 0.1, 0.95) if ok else Color(0.6, 0.6, 0.6, 0.6)
			_tri_disco(tris, hover_ponto, 0.0, RAIO_BOLA, Color(cor_b.r, cor_b.g, cor_b.b, 0.18))
			_circulo(linhas, hover_ponto, RAIO_BOLA, cor_b)
			txt = "BOLA DE FOGO\n3d6 de fogo em todos no círculo (aliados também!)\nResistência de Destreza CD 13 reduz à metade" if ok else "Fora de alcance ou sem linha de visão"
		"prontidao":
			var arma := _arma_dist(sel)
			var dir := hover_ponto - sel.position
			dir.y = 0
			if dir.length() > 0.2:
				_cone_linhas(linhas, sel.position, dir.normalized(), float(arma["alc"]), Color(1, 0.6, 0.1, 0.9))
			txt = "PRONTIDÃO\nClique para escolher a direção.\nAtaca quem se mover no cone (%d ataques)." % sel.pa
		"palavra":
			if u != null and u.heroi:
				txt = "PALAVRA CURATIVA em %s\nCura 1d4+3 e reergue quem caiu" % u.nome_curto()
			else:
				txt = "PALAVRA CURATIVA: clique num aliado (até 18 m)"
		"chama":
			if u != null and not u.heroi and not u.caido:
				var p_ok := clampf(float(21 - (CD_MAGIA - u.mod_des)) / 20.0, 0.0, 1.0)
				alvo = {"nome": u.nome, "pv": u.pv, "pv_max": u.pv_max, "ca": u.ca, "chance": 1.0 - p_ok, "cor": _cor_chance(1.0 - p_ok), "mods": "Chama Sagrada: 1d8 radiante se falhar na resistência de Destreza CD 13.\nIgnora cobertura."}
				_mostrar_chance(u, 1.0 - p_ok)
			else:
				txt = "CHAMA SAGRADA: clique num inimigo (até 18 m)"
		_:
			if u != null and not u.heroi:
				if u.caido:
					var perto := _dxz(sel.position, u.position) <= ALC_CORPO + 0.2
					txt = "GOLPE DE MISERICÓRDIA (1 PA)\n+1 PA para cada aliado" + ("" if perto else "\nChegue ao lado dele primeiro")
				else:
					var arma := _escolher_arma(sel, u)
					if arma.is_empty():
						alvo = {"nome": u.nome, "pv": u.pv, "pv_max": u.pv_max, "ca": u.ca, "chance": -1.0, "cor": Color.WHITE, "mods": "Fora de alcance ou sem linha de visão."}
					else:
						var prev := _previsao(sel, u, arma)
						var ch: float = prev["chance"]
						var mods := "%s  ·  dano %s\n%s" % [arma["nome"], arma["dano"], "\n".join(prev["motivos"])]
						if sel.chave == "ladino" and int(prev["vant"]) > 0 and not sel.furtivo_usado:
							mods += "\n+ Ataque Furtivo (2d6)"
						alvo = {"nome": u.nome, "pv": u.pv, "pv_max": u.pv_max, "ca": u.ca, "chance": ch, "cor": _cor_chance(ch), "mods": mods}
						_mostrar_chance(u, ch)
						linhas.append([sel.position + Vector3(0, 1.1, 0), u.position + Vector3(0, 1.1, 0), Color(1, 0.3, 0.25, 0.9)])
			elif u != null and u.heroi and u.caido and u != sel:
				txt = "REERGUER %s (1 PA)%s" % [u.nome_curto().to_upper(), "" if _dxz(sel.position, u.position) <= ALC_CORPO + 0.2 else "\nChegue ao lado primeiro"]
			elif u == null:
				var f := _fenda_em(hover_ponto)
				if not f.is_empty():
					txt = "Fenda selada" if f["selada"] else "FENDA SOMBRIA\nFique ao lado e gaste 2 PA para selar\n(ou acerte uma Bola de Fogo nela)"
				elif sel.pa > 0:
					var pts := _caminho(sel, hover_ponto)
					if pts.size() >= 2:
						var dist := _comp(pts)
						var custo := int(ceil(dist / sel.mov))
						var cor := Color(0.35, 0.8, 1.0, 0.9) if custo <= 1 else (Color(1.0, 0.8, 0.25, 0.9) if custo <= sel.pa else Color(1, 0.3, 0.3, 0.8))
						for i in range(1, pts.size()):
							_tri_faixa(tris, pts[i - 1], pts[i], 0.12, cor)
						var fim := pts[pts.size() - 1]
						_tri_disco(tris, fim, 0.32, 0.42, cor)
						if custo <= sel.pa:
							_mostrar_escudos(fim)
						txt = "MOVER  %d PA  (%.1f m)%s" % [custo, dist, _cobertura_txt(fim)]
	if not tris.is_empty():
		im.surface_begin(Mesh.PRIMITIVE_TRIANGLES, mat_cone)
		for t in tris:
			var c: Color = t[3]
			for k in 3:
				var v: Vector3 = t[k]
				im.surface_set_color(c)
				im.surface_add_vertex(v + Vector3(0, 0.035, 0))
		im.surface_end()
	if not linhas.is_empty():
		im.surface_begin(Mesh.PRIMITIVE_LINES, mat_linha)
		for l in linhas:
			var a: Vector3 = l[0]
			var b: Vector3 = l[1]
			var c2: Color = l[2]
			im.surface_set_color(c2)
			im.surface_add_vertex(a + Vector3(0, 0.05, 0))
			im.surface_set_color(c2)
			im.surface_add_vertex(b + Vector3(0, 0.05, 0))
		im.surface_end()
	hud.dica(txt)
	hud.mostrar_alvo(alvo)


func _mostrar_chance(u: Unidade, ch: float) -> void:
	lbl_chance.text = "%d%%" % roundi(ch * 100.0)
	lbl_chance.modulate = _cor_chance(ch)
	lbl_chance.position = u.position + Vector3(0, 2.9 * (1.2 if u.chefe else 1.0), 0)
	lbl_chance.visible = true


# ------------------------------------------------------------------ turnos

func _iniciar_turno_jogador() -> void:
	rodada += 1
	fase = "jogador"
	registrar("[b]--- Rodada %d: sua vez ---[/b]" % rodada)
	hud.faixa("RODADA %d  —  SUA VEZ" % rodada, Color("#ece6da"))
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
	hud.faixa("TURNO INIMIGO", Color("#e5533d"))
	await get_tree().create_timer(0.9).timeout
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
	Engine.time_scale = 1.0
	_limpar_desenho()
	if vitoria:
		hud.fim("VITÓRIA\nAs Fendas Sombrias foram seladas\ne o Capitão caiu em %d rodadas." % rodada)
	else:
		hud.fim("DERROTA\nTodo o grupo foi abatido.")
	registrar("[b]%s[/b]" % ("Vitória!" if vitoria else "Derrota."))
	_atualizar_hud()


# ------------------------------------------------------------------ HUD

func registrar(t: String) -> void:
	if hud != null:
		hud.registrar(t)


func _atualizar_hud() -> void:
	for h in herois:
		h.atualizar()
	if hud != null:
		hud.atualizar()


func _lista_acoes() -> Array:
	var l: Array = []
	if sel == null or sel.morto or sel.caido:
		return l
	var tecla := 1
	for hab in sel.dados["hab"]:
		var id := String(hab["id"])
		var rec := int(sel.recarga.get(id, 0))
		var custo := int(hab["pa"])
		l.append({"nome": hab["nome"], "custo": custo, "gratis": custo == 0, "tecla": str(tecla), "ok": rec == 0 and sel.pa >= custo and not ocupado, "ativo": modo == id, "rec": rec, "dica": hab["txt"], "cb": _usar_hab.bind(id)})
		tecla += 1
	if not _arma_dist(sel).is_empty():
		l.append({"nome": "Prontidão", "custo": sel.pa, "tecla": str(tecla), "ok": sel.pa > 0 and not ocupado, "ativo": modo == "prontidao", "rec": 0, "dica": "Guarda todos os PA e vigia um cone: ataca cada inimigo que se mover dentro dele, um ataque por PA. Dura até o seu próximo turno.", "cb": _btn_prontidao})
	if modo != "":
		l.append({"nome": "Cancelar", "custo": 0, "tecla": "Esc", "ok": true, "ativo": false, "rec": 0, "dica": "Cancela a ação escolhida.", "cb": _cancelar})
	l.append({"nome": "Próximo herói", "custo": 0, "tecla": "Tab", "ok": true, "ativo": false, "rec": 0, "dica": "Seleciona o próximo herói.", "cb": _proximo_heroi})
	return l


func _btn_prontidao() -> void:
	if ocupado or sel == null or sel.pa <= 0:
		return
	modo = "prontidao"
	registrar("Mova o mouse para mirar o cone e clique para confirmar.")
	_atualizar_hud()
	_redesenhar()
