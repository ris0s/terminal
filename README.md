

# Network Terminal — Referência de Comandos

Este documento detalha o uso do terminal dentro do jogo.  
*This document details the use of the terminal inside the game.*

---

## Rede de Circuitos (com fios)

| Comando | Descrição |
| :--- | :--- |
| `help` | Exibe a lista de comandos (funciona mesmo sem energia). |
| `ls` | Lista todos os sinais presentes nos fios vermelho e verde conectados ao terminal. |
| `get <name>` | Lê o valor atual de um sinal específico na rede de circuitos (`0` se não existir). |
| `set <name> <value>` | Emite um sinal (`item`, `virtual` ou `fluid`) com um valor numérico na rede. |
| `clear` | Limpa o log da tela e apaga todos os sinais emitidos (funciona mesmo sem energia). |

---
<img width="759" height="326" alt="geral_terminal" src="https://github.com/user-attachments/assets/ba39df71-1aa3-4560-b958-c54f84ce0443" />

---

## Comandos Locais (mesma superfície)

| Comando | Descrição |
| :--- | :--- |
| `scan [radius] [type]` | Procura entidades no raio informado (padrão `15`) e atualiza a aba de IDs à esquerda. |
| `status [radius]` | Exibe resumo de máquinas `ON`/`OFF` e gargalos (insumo/combustível, saída cheia, receita, energia). |
| `ping <id>` | Desenha linha, círculo e rótulo magenta até o ID (até `60` tiles) por 3 segundos. |
| `mark` | Marca entidades compatíveis em um raio de `15` tiles por 15 segundos (verde `ON`, vermelho `OFF`). |
| `mark radius <radius>` | Marca entidades por raio personalizado (`raio` também aceito) por 15 segundos. |
| `mark <target> [radius]` | Marca alvos específicos (`id`, `id1,id2`, `@group` ou `all`, raio padrão `40`) por 15 segundos. |
| `unmark` | Remove todos os marcadores visuais desenhados pelo mod. |
| `group <name> <id1,id2,...>` | Salva uma lista de IDs em um grupo `@name`. |
| `ungroup <name>` | Remove um grupo salvo. |
| `groups` | Lista todos os grupos salvos e seus IDs. |
| `export` | Exporta todos os grupos salvos em uma string `NTGRP\|...`. |
| `import <NTGRP\|...>` | Importa grupos a partir de uma string gerada por `export`. |
| `copy <src> <target> [radius]` | Copia o estado `ON`/`OFF` (e a receita em `assembling-machine`) de `src` para `target`. |
| `recipe <target> <recipe> [radius]` | Altera a receita de uma ou mais `assembling-machine` no raio informado (padrão `20`). |
| `on <target> [radius]` | Liga as entidades alvo no raio informado (padrão `20`). |
| `off <target> [radius]` | Desliga as entidades alvo no raio informado (padrão `20`). |
| `inv <id>` | Inspeciona o inventário de uma entidade em até `20` tiles (baú, entrada, saída e combustível). |

---
<img width="760" height="325" alt="teste_comando" src="https://github.com/user-attachments/assets/fdf6310d-c96b-4397-b710-e773bea33b0a" />
---
## Também é possível controlar computadores remotamente (entre terminais)

| Comando | Descrição |
| :--- | :--- |
| `nodes` | Lista todos os terminais em todas as superfícies/planetas, com energia e canal conectado. |
| `link <channel>` | Conecta o terminal a um canal global. |
| `unlink` | Desconecta o terminal do canal atual. |
| `channels` | Lista canais ativos com quantidade de terminais e sinais. |
| `msg <channel\|id> <message>` | Envia mensagem para um terminal específico ou para todos de um canal. |
| `tx <channel> <signal> <value>` | Publica ou atualiza um sinal em um canal interplanetário. |
| `rx <channel> [signal]` | Lê todos os sinais de um canal ou apenas o valor de um sinal específico. |
| `sync <channel> <signal>` | Espelha localmente o valor de um sinal de um canal interplanetário. |
| `ssh <terminal_id> <command>` | Executa um comando remotamente em outro terminal com energia (sem SSH aninhado). |

<img width="537" height="459" alt="Screenshot_1" src="https://github.com/user-attachments/assets/69da53c8-3b33-4a77-88d7-f1e576093513" />
