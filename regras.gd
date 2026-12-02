extends RefCounted
## Regras de D&D 5e usadas no combate: dados, jogada de ataque, vantagem, crítico e teste de resistência.


## Rola uma expressão como "1d8+3" ou "3d6". No crítico, os dados são rolados em dobro.
static func rolar(expr: String, critico: bool = false) -> Dictionary:
	var re := RegEx.new()
	re.compile("^(\\d+)d(\\d+)([+-]\\d+)?$")
	var m := re.search(expr.replace(" ", ""))
	if m == null:
		return {"total": expr.to_int(), "txt": expr}
	var n := m.get_string(1).to_int() * (2 if critico else 1)
	var lados := m.get_string(2).to_int()
	var mod := m.get_string(3).trim_prefix("+").to_int()
	var soma := 0
	var lista := PackedStringArray()
	for i in n:
		var r := randi_range(1, lados)
		soma += r
		lista.append(str(r))
	var total := maxi(0, soma + mod)
	var txt := "%s[%s]" % [expr, ",".join(lista)]
	return {"total": total, "txt": txt}


## Chance de acerto: d20 + bônus >= CA. 20 natural sempre acerta, 1 natural sempre erra.
## vant: 1 = vantagem (rola 2d20, fica o maior), -1 = desvantagem (fica o menor), 0 = normal.
static func chance(bonus: int, ca: int, vant: int) -> float:
	var precisa := clampi(ca - bonus, 2, 20)
	var p := clampf(float(21 - precisa) / 20.0, 0.05, 0.95)
	if vant > 0:
		p = 1.0 - (1.0 - p) * (1.0 - p)
	elif vant < 0:
		p = p * p
	return p


static func ataque(bonus: int, ca: int, vant: int) -> Dictionary:
	var a := randi_range(1, 20)
	var b := randi_range(1, 20)
	var d20 := a
	var rolagem := str(a)
	if vant > 0:
		d20 = maxi(a, b)
		rolagem = "%d,%d vant." % [a, b]
	elif vant < 0:
		d20 = mini(a, b)
		rolagem = "%d,%d desv." % [a, b]
	var acertou := d20 == 20 or (d20 != 1 and d20 + bonus >= ca)
	var txt := "d20(%s)+%d = %d contra CA %d" % [rolagem, bonus, d20 + bonus, ca]
	return {"acertou": acertou, "critico": d20 == 20, "txt": txt}


## Teste de resistência: d20 + modificador >= CD.
static func resistencia(mod: int, cd: int) -> Dictionary:
	var d := randi_range(1, 20)
	var ok := d + mod >= cd
	return {"ok": ok, "txt": "d20(%d)%+d = %d contra CD %d" % [d, mod, d + mod, cd]}
