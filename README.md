# Táticas do Reino

RPG tático por turnos no estilo **Gears Tactics**, com armas, magias e regras de **D&D 5e**. Feito em Godot 4 (GDScript), sem arquivos externos: tudo é montado por código.

## Como abrir
1. Abra o Godot 4.7, clique em **Importar** e escolha o `project.godot` desta pasta.
2. Aperte **F5** para jogar.

## Missão 1: As Fendas Sombrias
Sele as duas Fendas Sombrias e derrote o Capitão Hobgoblin com 4 heróis de nível 3:
- **Bran, Guerreiro**: espada longa e azagaia; **Surto de Ação** dá +2 PA.
- **Lyra, Ladina**: rapieira e arco curto; **Ataque Furtivo** (+2d6) quando ataca com vantagem; **Tiro Mirado** dá vantagem no próximo ataque.
- **Aldric, Mago**: Raio de Fogo (truque); **Bola de Fogo** (2 PA, área de 3 m, atinge aliados também, sela fendas).
- **Seren, Clériga**: maça e besta; **Palavra Curativa** (cura e reergue) e **Chama Sagrada** (ignora cobertura).

## Regras (Gears Tactics + D&D)
| Mecânica | Como funciona |
|---|---|
| Pontos de ação | 3 PA por herói. Mover (até o deslocamento por PA), atacar, magia ou habilidade custam PA. Movimento livre, sem quadrados. |
| Ataque | d20 + bônus contra a CA. 20 natural é crítico (dados de dano em dobro), 1 natural sempre erra. |
| Cobertura | Colado em muro baixo: +2 na CA. Colado em pilar: +5. Alvo sem cobertura: atacante tem vantagem. |
| Desvantagem | Atacar à distância com um inimigo colado em você. |
| Prontidão | Guarda os PA restantes e vigia um cone: ataca cada inimigo que se mover dentro dele (um ataque por PA). |
| Golpe de Misericórdia | Inimigo zerado pode cair de joelhos. Chegue ao lado e clique nele (1 PA): ele morre e cada aliado ganha +1 PA. Se ninguém o executar, ele se levanta depois. |
| Herói caído | Faz testes contra a morte no início do turno (3 falhas = morte). Um aliado ao lado reergue com 1 PA. |
| Fendas Sombrias | A cada 2 rodadas geram um goblin ou orc. Fique ao lado e gaste 2 PA para selar, ou acerte uma Bola de Fogo nelas. |

## Controles
Clique no chão: mover · clique no inimigo: atacar · WASD: câmera · Q/E: girar · roda do mouse: zoom · Tab: próximo herói · botão direito ou Esc: cancelar.

## Arquivos
- `main.gd`: mapa, câmera, turnos, ações, IA dos inimigos e interface.
- `unidade.gd`: cada herói ou inimigo (ficha, estado e visual).
- `regras.gd`: dados, ataque, vantagem e testes de resistência.
- `dados.gd`: fichas dos heróis e monstros e o mapa da missão.
