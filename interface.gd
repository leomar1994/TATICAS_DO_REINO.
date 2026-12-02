extends CanvasLayer
## Interface tática: esquadrão (esquerda), herói selecionado e barra de ações (embaixo), alvo (direita),
## objetivos (canto), faixa de turno (centro), registro das rolagens e tela de fim.

const COR_ACENTO := Color("#d8432b")
const COR_PAINEL := Color(0.05, 0.05, 0.07, 0.86)
const COR_TEXTO := Color("#ece6da")
const COR_SUAVE := Color("#9a958c")
const COR_PA := Color("#f2c14e")
const COR_VIDA := Color("#5fd35f")
const COR_VIDA_INI := Color("#e5533d")

var jogo = null   # main.gd

var _rodada: Label
var _fase: Label
var _objetivos: Label
var _esquadrao: VBoxContainer
var _painel_sel: PanelContainer
var _sel_nome: Label
var _sel_classe: Label
var _sel_vida: ProgressBar
var _sel_vida_txt: Label
var _sel_pa: HBoxContainer
var _sel_info: Label
var _acoes: HBoxContainer
var _btn_fim: Button
var _alvo: PanelContainer
var _alvo_nome: Label
var _alvo_vida: ProgressBar
var _alvo_info: Label
var _alvo_chance: Label
var _alvo_mods: Label
var _log: RichTextLabel
var _dica: PanelContainer
var _dica_txt: Label
var _faixa: PanelContainer
var _faixa_txt: Label
var _flash: ColorRect
var _fim: PanelContainer
var _fim_txt: Label
var _tw_faixa: Tween


# ------------------------------------------------------------------ peças de interface

func _estilo(cor: Color, borda: Color = Color(1, 1, 1, 0.07), esquerda: int = 0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = cor
	sb.border_color = borda
	sb.set_border_width_all(1)
	if esquerda > 0:
		sb.border_width_left = esquerda
	sb.set_corner_radius_all(2)
	sb.set_content_margin_all(10)
	return sb


func _texto(t: String, tam: int, cor: Color = COR_TEXTO) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", tam)
	l.add_theme_color_override("font_color", cor)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("outline_size", 3)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _barra(cor: Color, larg: float, alt: float) -> ProgressBar:
	var b := ProgressBar.new()
	b.show_percentage = false
	b.custom_minimum_size = Vector2(larg, alt)
	var fundo := StyleBoxFlat.new()
	fundo.bg_color = Color(1, 1, 1, 0.08)
	var cheio := StyleBoxFlat.new()
	cheio.bg_color = cor
	b.add_theme_stylebox_override("background", fundo)
	b.add_theme_stylebox_override("fill", cheio)
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return b


func _pips(caixa: HBoxContainer, total: int, cheios: int, tam: float) -> void:
	for c in caixa.get_children():
		c.queue_free()
	for i in total:
		var r := ColorRect.new()
		r.custom_minimum_size = Vector2(tam, tam)
		r.color = COR_PA if i < cheios else Color(1, 1, 1, 0.14)
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		caixa.add_child(r)


func _ancorar(c: Control, al: float, at: float, ar: float, ab: float, ol: float, ot: float, orr: float, ob: float) -> void:
	c.anchor_left = al
	c.anchor_top = at
	c.anchor_right = ar
	c.anchor_bottom = ab
	c.offset_left = ol
	c.offset_top = ot
	c.offset_right = orr
	c.offset_bottom = ob


func _painel(borda: Color = Color(1, 1, 1, 0.07), esquerda: int = 0) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _estilo(COR_PAINEL, borda, esquerda))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(p)
	return p


func _estilo_botao(b: Button, borda: Color, esquerda: int = 0) -> void:
	var normal := _estilo(COR_PAINEL, borda, esquerda)
	var sobre := _estilo(Color(0.12, 0.11, 0.13, 0.92), COR_ACENTO, esquerda)
	var apertado := _estilo(Color(0.2, 0.08, 0.06, 0.95), COR_ACENTO, esquerda)
	var off := _estilo(Color(0.04, 0.04, 0.05, 0.7), Color(1, 1, 1, 0.03), esquerda)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", sobre)
	b.add_theme_stylebox_override("pressed", apertado)
	b.add_theme_stylebox_override("disabled", off)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.focus_mode = Control.FOCUS_NONE


# ------------------------------------------------------------------ montagem

func montar(j) -> void:
	jogo = j

	var topo := _painel()
	_ancorar(topo, 0.5, 0, 0.5, 0, -170, 10, 170, 72)
	var vt := VBoxContainer.new()
	vt.add_theme_constant_override("separation", 0)
	vt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	topo.add_child(vt)
	_rodada = _texto("RODADA 1", 13, COR_SUAVE)
	_rodada.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vt.add_child(_rodada)
	_fase = _texto("SUA VEZ", 24)
	_fase.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vt.add_child(_fase)

	var po := _painel(COR_ACENTO, 3)
	_ancorar(po, 1, 0, 1, 0, -360, 10, -10, 112)
	var vo := VBoxContainer.new()
	vo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	po.add_child(vo)
	vo.add_child(_texto("OBJETIVOS", 12, COR_ACENTO))
	_objetivos = _texto("", 15)
	vo.add_child(_objetivos)

	_esquadrao = VBoxContainer.new()
	_esquadrao.add_theme_constant_override("separation", 6)
	_esquadrao.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_esquadrao)
	_ancorar(_esquadrao, 0, 0, 0, 0, 10, 10, 300, 300)

	_painel_sel = _painel(COR_ACENTO, 4)
	_ancorar(_painel_sel, 0, 1, 0, 1, 10, -150, 360, -12)
	var vs := VBoxContainer.new()
	vs.add_theme_constant_override("separation", 4)
	vs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_painel_sel.add_child(vs)
	_sel_classe = _texto("", 12, COR_SUAVE)
	vs.add_child(_sel_classe)
	_sel_nome = _texto("", 26)
	vs.add_child(_sel_nome)
	var hv := HBoxContainer.new()
	hv.add_theme_constant_override("separation", 10)
	hv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vs.add_child(hv)
	_sel_vida = _barra(COR_VIDA, 210, 12)
	hv.add_child(_sel_vida)
	_sel_vida_txt = _texto("", 14)
	hv.add_child(_sel_vida_txt)
	var hp := HBoxContainer.new()
	hp.add_theme_constant_override("separation", 8)
	hp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vs.add_child(hp)
	hp.add_child(_texto("PA", 13, COR_PA))
	_sel_pa = HBoxContainer.new()
	_sel_pa.add_theme_constant_override("separation", 5)
	_sel_pa.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_sel_pa.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp.add_child(_sel_pa)
	_sel_info = _texto("", 12, COR_SUAVE)
	vs.add_child(_sel_info)

	_acoes = HBoxContainer.new()
	_acoes.alignment = BoxContainer.ALIGNMENT_CENTER
	_acoes.add_theme_constant_override("separation", 8)
	_acoes.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_acoes)
	_ancorar(_acoes, 0.5, 1, 0.5, 1, -360, -112, 360, -14)

	_btn_fim = Button.new()
	_btn_fim.text = "ENCERRAR TURNO"
	_btn_fim.add_theme_font_size_override("font_size", 18)
	_estilo_botao(_btn_fim, COR_ACENTO, 4)
	add_child(_btn_fim)
	_ancorar(_btn_fim, 1, 1, 1, 1, -260, -72, -10, -14)
	_btn_fim.pressed.connect(func(): jogo._encerrar_turno())

	var pl := PanelContainer.new()
	pl.add_theme_stylebox_override("panel", _estilo(Color(0.04, 0.04, 0.05, 0.62)))
	pl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(pl)
	_ancorar(pl, 1, 1, 1, 1, -380, -200, -10, -84)
	_log = RichTextLabel.new()
	_log.bbcode_enabled = true
	_log.scroll_following = true
	_log.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_log.add_theme_font_size_override("normal_font_size", 11)
	_log.add_theme_font_size_override("bold_font_size", 11)
	pl.add_child(_log)

	_alvo = _painel(COR_ACENTO, 4)
	_alvo.visible = false
	_ancorar(_alvo, 1, 0, 1, 0, -360, 124, -10, 360)
	var va := VBoxContainer.new()
	va.add_theme_constant_override("separation", 4)
	va.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_alvo.add_child(va)
	va.add_child(_texto("ALVO", 12, COR_ACENTO))
	_alvo_nome = _texto("", 22)
	va.add_child(_alvo_nome)
	_alvo_vida = _barra(COR_VIDA_INI, 320, 10)
	va.add_child(_alvo_vida)
	_alvo_info = _texto("", 13, COR_SUAVE)
	va.add_child(_alvo_info)
	_alvo_chance = _texto("", 48)
	va.add_child(_alvo_chance)
	_alvo_mods = _texto("", 13)
	_alvo_mods.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_alvo_mods.custom_minimum_size = Vector2(320, 0)
	va.add_child(_alvo_mods)

	_dica = PanelContainer.new()
	_dica.add_theme_stylebox_override("panel", _estilo(Color(0.03, 0.03, 0.04, 0.9), COR_ACENTO, 3))
	_dica.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dica.visible = false
	add_child(_dica)
	_dica_txt = _texto("", 14)
	_dica.add_child(_dica_txt)

	var ajuda := _texto("WASD câmera  ·  Q/E girar  ·  roda zoom  ·  1-4 habilidades  ·  Tab próximo  ·  Esc cancelar", 12, Color(1, 1, 1, 0.5))
	add_child(ajuda)
	_ancorar(ajuda, 0.5, 1, 0.5, 1, -360, -12, 360, 6)
	ajuda.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	_faixa = PanelContainer.new()
	var sf := StyleBoxFlat.new()
	sf.bg_color = Color(0.02, 0.02, 0.03, 0.88)
	sf.border_color = COR_ACENTO
	sf.border_width_top = 2
	sf.border_width_bottom = 2
	sf.set_content_margin_all(12)
	_faixa.add_theme_stylebox_override("panel", sf)
	_faixa.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_faixa.modulate = Color(1, 1, 1, 0)
	add_child(_faixa)
	_ancorar(_faixa, 0, 0.5, 1, 0.5, 0, -150, 0, -80)
	_faixa_txt = _texto("", 34)
	_faixa_txt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_faixa.add_child(_faixa_txt)

	_flash = ColorRect.new()
	_flash.color = Color(0, 0, 0, 0)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_flash)
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)

	_fim = _painel(COR_ACENTO, 0)
	_fim.mouse_filter = Control.MOUSE_FILTER_STOP
	_fim.visible = false
	_ancorar(_fim, 0.5, 0.5, 0.5, 0.5, -260, -110, 260, 110)
	var vf := VBoxContainer.new()
	vf.alignment = BoxContainer.ALIGNMENT_CENTER
	vf.add_theme_constant_override("separation", 14)
	_fim.add_child(vf)
	_fim_txt = _texto("", 24)
	_fim_txt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vf.add_child(_fim_txt)
	var bn := Button.new()
	bn.text = "JOGAR DE NOVO"
	bn.add_theme_font_size_override("font_size", 18)
	_estilo_botao(bn, COR_ACENTO, 0)
	bn.custom_minimum_size = Vector2(220, 44)
	bn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	bn.pressed.connect(func(): get_tree().reload_current_scene())
	vf.add_child(bn)


# ------------------------------------------------------------------ atualização

func registrar(t: String) -> void:
	if _log != null:
		_log.append_text(t + "\n")


func atualizar() -> void:
	if jogo == null or _rodada == null:
		return
	var vez: bool = jogo.fase == "jogador"
	_rodada.text = "RODADA %d" % jogo.rodada
	_fase.text = "SUA VEZ" if vez else "TURNO INIMIGO"
	_fase.add_theme_color_override("font_color", COR_TEXTO if vez else COR_ACENTO)

	var abertas: int = jogo.fendas.filter(func(f): return not f["selada"]).size()
	var total: int = jogo.fendas.size()
	var chefe_vivo := false
	for e in jogo.inimigos:
		if e.chefe and not e.morto:
			chefe_vivo = true
	var restam: int = jogo._inimigos_vivos().size()
	_objetivos.text = "%s  Selar as Fendas Sombrias  (%d/%d)\n%s  Derrotar o Capitão Hobgoblin\n»  Inimigos em campo: %d" % ["[OK]" if abertas == 0 else "»", total - abertas, total, "[OK]" if not chefe_vivo else "»", restam]

	for c in _esquadrao.get_children():
		c.queue_free()
	for h in jogo.herois:
		_esquadrao.add_child(_carta_heroi(h, vez and h == jogo.sel))

	var s = jogo.sel
	_painel_sel.visible = vez and s != null and not s.morto
	if _painel_sel.visible:
		_sel_classe.text = String(s.nome.get_slice(",", 1)).strip_edges().to_upper()
		_sel_nome.text = s.nome_curto().to_upper()
		_sel_vida.max_value = s.pv_max
		_sel_vida.value = s.pv
		_sel_vida_txt.text = "%d/%d PV" % [s.pv, s.pv_max]
		_pips(_sel_pa, maxi(s.pa_max, s.pa), s.pa, 14)
		var arm: Array = s.dados["armas"]
		_sel_info.text = "CA %d   ·   %s %s   ·   %s %s" % [s.ca, arm[0]["nome"], arm[0]["dano"], arm[1]["nome"], arm[1]["dano"]]

	for c in _acoes.get_children():
		c.queue_free()
	if vez and not jogo.acabou:
		for a in jogo._lista_acoes():
			_acoes.add_child(_carta_acao(a))
	_btn_fim.disabled = not vez or jogo.acabou


func _carta_heroi(h, ativo: bool) -> Control:
	var b := Button.new()
	b.custom_minimum_size = Vector2(288, 64)
	_estilo_botao(b, COR_ACENTO if ativo else Color(1, 1, 1, 0.06), 4 if ativo else 0)
	var hb := HBoxContainer.new()
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_theme_constant_override("separation", 10)
	b.add_child(hb)
	hb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 9)
	var retrato := ColorRect.new()
	retrato.custom_minimum_size = Vector2(44, 44)
	var cor_h: Color = h.dados["cor"]
	retrato.color = cor_h.darkened(0.15)
	retrato.mouse_filter = Control.MOUSE_FILTER_IGNORE
	retrato.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(retrato)
	var ini := _texto(String(h.nome).left(1), 24)
	ini.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ini.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	retrato.add_child(ini)
	ini.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var vb := VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_theme_constant_override("separation", 3)
	vb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(vb)
	var linha := HBoxContainer.new()
	linha.mouse_filter = Control.MOUSE_FILTER_IGNORE
	linha.add_theme_constant_override("separation", 8)
	vb.add_child(linha)
	linha.add_child(_texto(h.nome_curto().to_upper(), 15))
	var est := ""
	if h.morto:
		est = "MORTO"
	elif h.caido:
		est = "CAÍDO"
	elif h.prontidao:
		est = "PRONTIDÃO"
	if est != "":
		linha.add_child(_texto(est, 11, COR_ACENTO if est != "PRONTIDÃO" else COR_PA))
	var r := float(h.pv) / float(maxi(1, h.pv_max))
	var vida := _barra(COR_VIDA if r > 0.35 else COR_VIDA_INI, 180, 8)
	vida.max_value = h.pv_max
	vida.value = h.pv
	vb.add_child(vida)
	var pips := HBoxContainer.new()
	pips.add_theme_constant_override("separation", 4)
	pips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(pips)
	_pips(pips, maxi(h.pa_max, h.pa), h.pa, 9)
	b.disabled = h.morto
	if h.morto or h.caido:
		b.modulate = Color(0.75, 0.6, 0.6)
	b.pressed.connect(func(): jogo._selecionar(h))
	return b


func _carta_acao(a: Dictionary) -> Control:
	var b := Button.new()
	b.custom_minimum_size = Vector2(124, 94)
	b.tooltip_text = String(a["dica"])
	_estilo_botao(b, COR_PA if a["ativo"] else Color(1, 1, 1, 0.08), 0)
	var vb := VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 4)
	b.add_child(vb)
	vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 6)
	var tecla := _texto("[%s]" % a["tecla"], 11, COR_SUAVE)
	tecla.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(tecla)
	var nome := _texto(String(a["nome"]).to_upper(), 13)
	nome.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nome.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(nome)
	var hp := HBoxContainer.new()
	hp.alignment = BoxContainer.ALIGNMENT_CENTER
	hp.add_theme_constant_override("separation", 4)
	hp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(hp)
	var custo := int(a["custo"])
	if bool(a.get("gratis", false)):
		hp.add_child(_texto("GRÁTIS", 10, COR_PA))
	elif custo > 0:
		_pips(hp, custo, custo, 8)
	if int(a["rec"]) > 0:
		var rc := _texto("RECARGA %d" % int(a["rec"]), 10, COR_ACENTO)
		rc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vb.add_child(rc)
	b.disabled = not bool(a["ok"])
	b.pressed.connect(a["cb"])
	return b


func mostrar_alvo(d: Dictionary) -> void:
	if _alvo == null:
		return
	if d.is_empty():
		_alvo.visible = false
		return
	_alvo.visible = true
	_alvo_nome.text = String(d["nome"]).to_upper()
	_alvo_vida.max_value = d["pv_max"]
	_alvo_vida.value = d["pv"]
	_alvo_info.text = "CA %d   ·   PV %d/%d" % [d["ca"], d["pv"], d["pv_max"]]
	var ch: float = d["chance"]
	if ch < 0.0:
		_alvo_chance.text = "--"
		_alvo_chance.add_theme_color_override("font_color", COR_SUAVE)
	else:
		_alvo_chance.text = "%d%%" % roundi(ch * 100.0)
		_alvo_chance.add_theme_color_override("font_color", d["cor"])
	_alvo_mods.text = String(d["mods"])


func dica(txt: String) -> void:
	if _dica == null:
		return
	_dica_txt.text = txt
	_dica.visible = txt != ""
	_dica.reset_size()


func mover_dica(pos: Vector2) -> void:
	if _dica != null:
		_dica.position = pos + Vector2(20, 20)


func faixa(txt: String, cor: Color) -> void:
	_faixa_txt.text = txt
	_faixa_txt.add_theme_color_override("font_color", cor)
	if _tw_faixa != null and _tw_faixa.is_valid():
		_tw_faixa.kill()
	_faixa.modulate = Color(1, 1, 1, 0)
	_tw_faixa = create_tween()
	_tw_faixa.tween_property(_faixa, "modulate:a", 1.0, 0.2)
	_tw_faixa.tween_interval(1.1)
	_tw_faixa.tween_property(_faixa, "modulate:a", 0.0, 0.45)


func flash(cor: Color) -> void:
	_flash.color = cor
	var tw := create_tween()
	tw.tween_property(_flash, "color:a", 0.0, 0.5)


func fim(txt: String) -> void:
	_fim_txt.text = txt
	_fim.visible = true
	_alvo.visible = false
	_dica.visible = false
