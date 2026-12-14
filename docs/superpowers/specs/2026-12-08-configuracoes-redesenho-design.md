# Configurações — redesenho (proposta B)

## Por quê
Yury não gosta da tela de Configurações, nem da organização (umas 25 seções numa lista só, difícil de achar) nem do visual (linhas esticadas até a borda, tudo com o mesmo peso, topo cortado). Aprovou o protótipo B ("top"): https://claude.ai/artifact/NjwXR77U3DHbt18zhgUo1h

## Objetivos
- Menos seções: de ~25 para ~15, juntando as que se sobrepõem.
- Grupos que abrem e fecham (Sua conta, Equipe, Sistema, Super admin; Super admin começa fechado). A escolha de cada pessoa fica guardada no aparelho.
- Busca sempre visível no alto da lista, achando também o que está dentro das seções.
- Conteúdo com largura máxima (~720px): o botão fica perto do texto.
- Cada seção abre com os 1 a 3 ajustes mais usados em cartões grandes; o resto em cartões normais; o raro em "Mais opções".
- Corrigir o topo cortado (menu e conteúdo).
- Celular: lista primeiro, seção com "voltar" (como hoje).

## Fora do escopo
- Mudar o que cada ajuste faz, permissões ou banco. Nada de SQL.
- Mudar o menu principal do B7 (coluna da esquerda).

## Anti-objetivos
- Um ajuste sumir ou ficar inacessível para quem tinha acesso.
- Links antigos quebrarem: `#/configuracoes?s=<id antigo>` precisa abrir a seção nova certa (inclusive `s=super`, novidades e ajuda que citam "Configurações → X").
- Parceira ver seção que hoje não vê (as regras de quem vê o quê continuam as mesmas, seção por seção).

## Abordagens consideradas
- A — página inicial com cartões: troca de seção custa um clique a mais; recusada.
- **B — duas colunas enxutas: escolhida** (protótipo aprovado).
- C — só busca: ruim para explorar e não arruma a bagunça; recusada.

## Seções novas (as juntadas)
| Nova | Junta |
|---|---|
| Perfil e segurança | Perfil + Senha e segurança |
| Aparência e sons | Aparência + Abertura e sons |
| Apps e aparelho | Apps e TV + Este aparelho |
| Pessoas e acessos | Pessoas e acessos + Funções e permissões |
| Equipe | Equipe + Ausências e aniversários |
| Super admin: Painel e pedidos | Painel do super admin + Pedidos para aprovar |
| Super admin: Limites e segurança | Limites dos administradores + Segurança |
As demais continuam como estão, só mudando de grupo (Sistema: Saúde e manutenção, Agências parceiras).

## Decisões minhas (para conferir)
- Quais ajustes vão para os cartões do topo de cada seção: escolho pelo uso óbvio (ex.: Equipe → Recado fixo e Comunicado) e listo no plano para revisão.
- O que vai para "Mais opções": só itens raros ou técnicos; nada de segurança fica escondido ali.
- Versão nova com entrada nas novidades explicando onde cada coisa foi parar.
- Arquivos: `js/dashboard.js` (montagem da tela) e o CSS das configurações; ajuda e novidades que citam caminhos antigos são atualizadas.

## Para o construtor
Detalhes de espaçamento, ícones e animação seguem o visual atual do B7 (Espectro), não o protótipo.
