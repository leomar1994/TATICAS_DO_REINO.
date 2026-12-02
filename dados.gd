extends RefCounted
## Fichas no estilo D&D 5e (personagens de nível 3), adaptadas ao combate tático por pontos de ação.
## armas: bonus = bônus de ataque; dano = dados; alc = alcance em metros; dist = arma de distância.
## mov = metros andados por 1 PA. des = modificador de Destreza (testes de resistência).

const HEROIS := {
	"guerreiro": {
		"nome": "Bran, Guerreiro", "cor": Color("#b03a2e"), "pv": 28, "ca": 18, "mov": 6.0, "des": 1, "pa": 3,
		"armas": [
			{"nome": "Espada longa", "bonus": 5, "dano": "1d8+3", "alc": 1.9, "dist": false, "proj": Color("#c9cdd3")},
			{"nome": "Azagaia", "bonus": 5, "dano": "1d6+3", "alc": 9.0, "dist": true, "proj": Color("#8a6a40")},
		],
		"hab": [
			{"id": "surto", "nome": "Surto de Ação", "pa": 0, "txt": "Ganha +2 PA neste turno. Recarga: 3 turnos."},
		],
	},
	"ladino": {
		"nome": "Lyra, Ladina", "cor": Color("#2f6b45"), "pv": 21, "ca": 15, "mov": 7.5, "des": 3, "pa": 3,
		"armas": [
			{"nome": "Rapieira", "bonus": 5, "dano": "1d8+3", "alc": 1.9, "dist": false, "proj": Color("#c9cdd3")},
			{"nome": "Arco curto", "bonus": 5, "dano": "1d6+3", "alc": 18.0, "dist": true, "proj": Color("#8a6a40")},
		],
		"hab": [
			{"id": "mirar", "nome": "Tiro Mirado", "pa": 1, "txt": "O próximo ataque tem vantagem (e libera o Ataque Furtivo). Recarga: 2 turnos."},
		],
	},
	"mago": {
		"nome": "Aldric, Mago", "cor": Color("#4b3a8c"), "pv": 16, "ca": 12, "mov": 6.0, "des": 2, "pa": 3,
		"armas": [
			{"nome": "Bastão", "bonus": 2, "dano": "1d6", "alc": 1.9, "dist": false, "proj": Color("#8a6a40")},
			{"nome": "Raio de Fogo", "bonus": 5, "dano": "1d10", "alc": 18.0, "dist": true, "proj": Color("#ff7a1a")},
		],
		"hab": [
			{"id": "bola_fogo", "nome": "Bola de Fogo", "pa": 2, "txt": "Explosão de 3 m de raio a até 18 m: 3d6 de fogo, resistência de Destreza CD 13 reduz à metade. Atinge aliados também! Sela Fendas Sombrias. Recarga: 3 turnos."},
		],
	},
	"clerigo": {
		"nome": "Seren, Clériga", "cor": Color("#c9a227"), "pv": 24, "ca": 18, "mov": 6.0, "des": 0, "pa": 3,
		"armas": [
			{"nome": "Maça", "bonus": 4, "dano": "1d6+2", "alc": 1.9, "dist": false, "proj": Color("#c9cdd3")},
			{"nome": "Besta leve", "bonus": 2, "dano": "1d8", "alc": 18.0, "dist": true, "proj": Color("#8a6a40")},
		],
		"hab": [
			{"id": "palavra", "nome": "Palavra Curativa", "pa": 1, "txt": "Cura 1d4+3 de um aliado a até 18 m. Reergue um aliado caído. Recarga: 2 turnos."},
			{"id": "chama", "nome": "Chama Sagrada", "pa": 1, "txt": "Truque: o alvo faz resistência de Destreza CD 13 ou sofre 1d8 radiante. Ignora cobertura."},
		],
	},
}

const INIMIGOS := {
	"goblin": {
		"nome": "Goblin arqueiro", "cor": Color("#5f8f3a"), "pv": 7, "ca": 15, "mov": 7.5, "des": 2, "pa": 2, "ia": "atirador",
		"armas": [
			{"nome": "Cimitarra", "bonus": 4, "dano": "1d6+2", "alc": 1.9, "dist": false, "proj": Color("#c9cdd3")},
			{"nome": "Arco curto", "bonus": 4, "dano": "1d6+2", "alc": 18.0, "dist": true, "proj": Color("#8a6a40")},
		],
	},
	"orc": {
		"nome": "Orc", "cor": Color("#5d6b4e"), "pv": 15, "ca": 13, "mov": 7.5, "des": 1, "pa": 2, "ia": "brutamontes",
		"armas": [
			{"nome": "Machado grande", "bonus": 5, "dano": "1d12+3", "alc": 1.9, "dist": false, "proj": Color("#c9cdd3")},
			{"nome": "Azagaia", "bonus": 5, "dano": "1d6+3", "alc": 9.0, "dist": true, "proj": Color("#8a6a40")},
		],
	},
	"capitao": {
		"nome": "Capitão Hobgoblin", "cor": Color("#8c3a1e"), "pv": 34, "ca": 17, "mov": 6.0, "des": 1, "pa": 3, "ia": "brutamontes", "chefe": true,
		"armas": [
			{"nome": "Espada longa", "bonus": 5, "dano": "1d10+3", "alc": 2.2, "dist": false, "proj": Color("#c9cdd3")},
			{"nome": "Azagaia", "bonus": 5, "dano": "1d6+3", "alc": 9.0, "dist": true, "proj": Color("#8a6a40")},
		],
	},
}

## Recarga (em turnos) de cada habilidade depois de usada.
const RECARGA := {"surto": 3, "mirar": 2, "bola_fogo": 3, "palavra": 2, "chama": 0}

## Mapa da missão: [centro x, centro z, largura x, profundidade z, alta]
## Baixa (1 m): meia cobertura, +2 na CA. Alta (2,6 m): cobertura de três quartos, +5 na CA, e bloqueia a visão.
const MAPA := [
	[5.0, 3.0, 3.0, 0.6, false], [5.0, 13.0, 3.0, 0.6, false], [8.0, 8.0, 0.6, 3.0, false],
	[11.0, 5.0, 3.0, 0.6, false], [11.0, 11.0, 3.0, 0.6, false], [14.0, 8.0, 0.6, 2.5, false],
	[17.0, 3.0, 0.6, 2.5, false], [17.0, 13.0, 0.6, 2.5, false], [16.0, 8.0, 2.5, 0.6, false],
	[20.0, 8.0, 0.6, 2.0, false], [3.0, 8.0, 0.6, 2.0, false], [13.0, 1.5, 2.0, 0.6, false],
	[13.0, 14.5, 2.0, 0.6, false],
	[7.0, 5.5, 1.2, 1.2, true], [7.0, 10.5, 1.2, 1.2, true], [12.0, 8.0, 1.4, 1.4, true],
	[15.0, 4.5, 1.2, 1.2, true], [15.0, 11.5, 1.2, 1.2, true], [19.0, 6.0, 1.2, 1.2, true],
	[19.0, 10.0, 1.2, 1.2, true], [10.0, 2.0, 1.5, 1.0, true], [10.0, 14.0, 1.5, 1.0, true],
]
