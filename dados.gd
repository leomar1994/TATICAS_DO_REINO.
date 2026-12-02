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

## Mapa da missão: vila medieval em ruínas (kit Medieval Village da Quaternius, CC0).
## Cada peça: [tipo, x, z, rot]. rot 0 = ao longo de X, 90 = ao longo de Z.
## Cobertura alta (parede, chaminé): +5 na CA e bloqueia a visão. Baixa (o resto): +2 na CA.
## Janela: parede com janela, cobertura baixa e dá para atirar por ela.
const TAM_PECA := {
	"parede": [2.0, 0.4, true], "janela": [2.0, 0.4, false], "ruina": [2.0, 0.4, false],
	"caixa": [1.05, 1.05, false], "carroca": [1.95, 4.0, false], "cerca": [2.06, 0.2, false],
	"chamine": [1.0, 1.0, true],
}
const PECAS := [
	["ruina", 7.0, 2.0, 0], ["janela", 7.0, 6.0, 0], ["parede", 9.0, 6.0, 0], ["parede", 6.0, 3.0, 90],
	["ruina", 10.0, 3.0, 90], ["parede", 10.0, 5.0, 90], ["parede", 16.0, 2.0, 0], ["parede", 14.0, 6.0, 0],
	["janela", 16.0, 6.0, 0], ["parede", 13.0, 5.0, 90], ["parede", 17.0, 3.0, 90], ["ruina", 17.0, 5.0, 90],
	["parede", 7.0, 12.0, 0], ["janela", 9.0, 12.0, 0], ["ruina", 9.0, 16.0, 0], ["parede", 6.0, 15.0, 90],
	["parede", 10.0, 13.0, 90], ["ruina", 10.0, 15.0, 90], ["janela", 14.0, 12.0, 0], ["parede", 16.0, 12.0, 0],
	["parede", 14.0, 16.0, 0], ["parede", 13.0, 13.0, 90], ["ruina", 17.0, 13.0, 90], ["parede", 17.0, 15.0, 90],
	["chamine", 20.5, 4.0, 0], ["chamine", 20.5, 14.0, 0], ["chamine", 11.5, 4.0, 0], ["chamine", 11.5, 14.0, 0],
	["carroca", 12.0, 9.0, 90], ["caixa", 4.2, 8.2, 0], ["caixa", 4.2, 9.8, 0], ["caixa", 8.0, 10.6, 0],
	["cerca", 8.0, 7.6, 0], ["caixa", 16.0, 7.6, 0], ["caixa", 17.1, 7.6, 0], ["ruina", 16.5, 10.6, 0],
	["cerca", 19.6, 9.0, 90], ["caixa", 22.0, 10.8, 0], ["cerca", 22.0, 7.2, 0], ["caixa", 11.5, 1.0, 0],
	["cerca", 18.0, 1.0, 0], ["caixa", 11.5, 17.0, 0], ["cerca", 18.0, 17.0, 0], ["cerca", 3.0, 3.5, 0],
	["cerca", 3.0, 14.5, 0],
]
## Pisos de pedra: a rua do meio e o chão de dentro das casas (centros de ladrilhos de 2 m).
const RUA_Z := [8.0, 10.0]
const CASAS := [[6.0, 2.0], [13.0, 2.0], [6.0, 12.0], [13.0, 12.0]]
const FENDAS := [[23.5, 3.0], [23.5, 15.0]]
const POS_HEROIS := [[1.5, 8.0], [1.5, 10.0], [2.5, 6.5], [2.5, 11.5]]
const POS_INIMIGOS := [["goblin", 19.0, 6.6], ["goblin", 19.0, 11.4], ["orc", 21.5, 9.0], ["goblin", 15.0, 5.0], ["capitao", 24.0, 9.0]]
