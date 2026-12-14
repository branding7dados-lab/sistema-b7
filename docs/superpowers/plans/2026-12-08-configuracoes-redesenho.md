# Configurações — redesenho (proposta B) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Reorganizar e redesenhar a tela de Configurações do B7: menos seções, grupos que fecham, destaques no topo de cada seção, "Mais opções" e conteúdo com largura máxima.

**Architecture:** Tudo continua em `B7.Dashboard` (a função que monta `#/config` em `js/dashboard.js`, ~linhas 2100-2720). As seções juntadas viram uma entrada de `SECOES` cujo conteúdo concatena os blocos antigos; ids antigos passam por um mapa de apelidos. Destaques e "Mais opções" são movidos no DOM logo depois do `innerHTML` e antes de ligar os eventos. Estilo em `styles/espectro/config.css`.

**Tech Stack:** HTML/CSS/JS puro (sem build), Playwright nos testes (`testes/`).

**Spec:** `docs/superpowers/specs/2026-12-08-configuracoes-redesenho-design.md`. Protótipo aprovado: https://claude.ai/artifact/NjwXR77U3DHbt18zhgUo1h

## Global Constraints
- Nada de SQL, permissão ou regra de quem vê o quê muda: cada bloco antigo continua com a mesma condição de visibilidade (ex.: `ehAdm`, `pode('usuarios')`, `!ehParc`).
- Nenhum ajuste some nem fica inacessível para quem tinha acesso.
- Links antigos `#/config?s=<id antigo>` e o `cfg_aba` guardado abrem a seção nova certa.
- Grupos e rótulos: `Sua conta`, `Equipe`, `Sistema`, `Super admin` (Super admin começa fechado).
- Conteúdo da seção com `max-width: 720px`.
- Nada de segurança (senha, 2 etapas, sessões, permissões, manutenção) dentro de "Mais opções".
- Versão `5.26.0`: `VERSAO` em `js/auth.js` igual ao `CACHE` do `sw.js` (`b7-v5.26.0`), com entrada em `js/novidades.js`. (A etapa 3 das agências usa 5.25.0 em outra branch; quem for ao ar depois ajusta.)
- Visual segue o Espectro atual do B7 (classes `cfg-*`), não o CSS do protótipo.
- Texto ao usuário em português simples.

## Review Focus
1. Link antigo (`#/config?s=seguranca`, `s=funcoes`, `s=agenda-equipe`, `s=super-aprovacoes`, `s=super-seguranca`, `s=abertura`, `s=aparelho`) ou `cfg_aba` antigo guardado → abre a seção nova, nunca a primeira seção por engano. Teste na Tarefa 1.
2. Parceira (`B7.Auth.ehParceira()`) → vê exatamente os mesmos ajustes de antes, só reagrupados. Teste na Tarefa 1 (contagem de linhas `.cfg-l` por papel antes/depois).
3. Seção juntada com duas áreas desenhadas por outro módulo (Pessoas + Funções; Painel + Pedidos; Limites + Segurança) → só uma área montada por vez (os ids internos não podem repetir); troca por um seletor dentro da seção. Teste na Tarefa 1.
4. Busca com o grupo Super admin fechado → os resultados aparecem mesmo assim e "Nenhum ajuste com esse nome." continua funcionando. Teste na Tarefa 2.
5. Celular (≤ 700px): lista → seção → "Configurações" (voltar) continua funcionando, e os destaques e "Mais opções" não estouram a largura. Teste na Tarefa 2.

---

### Task 1: Estrutura nova — grupos, seções juntadas, apelidos e grupos que fecham

**Files:**
- Modify: `js/dashboard.js` (`SUPER_AREAS` ~2102, `SECOES`/`BLOCOS` ~2347-2380, `carregarHospede`/`irSecao`/`mostrarSecao` ~2425-2453, leitura de `?s=` ~2370)
- Modify: `js/auth.js:381` (lista de prefs que sobrevivem: incluir `b7_pref_cfg_grupos`)
- Create: `testes/configuracoes.test.mjs` (mesmo estilo de mock de `testes/agencias-tela.test.mjs`), ligado em `testes/package.json` antes de `fumaca.mjs`

**Interfaces:**
- Produces:
  - `BLOCOS = [['conta','Sua conta'],['equipe','Equipe'],['sistema','Sistema'],['super','Super admin']]`
  - `CFG_APELIDO = { seguranca:'conta', abertura:'aparencia', aparelho:'apps', funcoes:'pessoas', 'agenda-equipe':'equipe', 'super-aprovacoes':'super-painel', 'super-seguranca':'super-limites' }`, aplicado ao `?s=`, ao `cfg_aba` lido e dentro de `irSecao`.
  - Seções e grupos (id → rótulo → grupo):
    - conta: `conta` Perfil e segurança (Perfil + Senha e segurança), `notificacoes`, `preferencias`, `aparencia` Aparência e sons (+ Abertura e sons), `teleprompter`, `apps` Apps e aparelho (+ Este aparelho)
    - equipe: `pessoas` Pessoas e acessos (+ Funções e permissões), `equipe` Equipe (+ Ausências e aniversários), `pacotes`, `sis-equipe`
    - sistema: `saude`, `agencias`
    - super: `super-painel` Painel e pedidos (+ Pedidos para aprovar), `super-limites` Limites e segurança (+ Segurança), `super-uso`, `super-avaliacoes`, `super-supremo` (este só para quem já via)
  - Seção juntada aparece se qualquer parte tiver conteúdo; a descrição mostra as partes.
  - Seção com duas áreas hospedadas: seletor `.cfg-seg` com as duas abas dentro do painel; `carregarHospede(id, parte)` monta só a área escolhida (as outras esvaziam, como hoje). `irAba` do `B7.Super` com `aprovacoes`/`seguranca` abre a seção nova já na aba certa.
  - Grupo que fecha: botão no rótulo `.cfg-nav-g`, estado em `B7.pref` chave `cfg_grupos` (objeto `{grupo: aberto}`), padrão aberto exceto `super`; o grupo da seção atual abre sozinho.

- [ ] **Step 1:** testes em `testes/configuracoes.test.mjs`, como admin pleno super admin:
  - a. a lista tem os 4 grupos com os rótulos acima e, dentro, as seções na ordem acima;
  - b. cada id de `CFG_APELIDO` em `#/config?s=<id>` abre a seção nova (painel visível = valor do mapa); `cfg_aba='funcoes'` guardado abre `pessoas`;
  - c. Super admin começa fechado; clicar abre; recarregar mantém aberto;
  - d. em `pessoas`, o seletor troca entre Pessoas e Funções e nunca há dois `.cfg-hospede[data-montado]` ao mesmo tempo;
  - e. contagem de `.cfg-l` total para admin B7, para equipe comum e para parceira é igual à da versão de `main` (capture os números rodando o teste contra `main` antes de mudar e fixe no teste).
- [ ] **Step 2:** rodar `cd testes && CHROMIUM=/opt/pw-browsers/chromium PLAYWRIGHT_BROWSERS_PATH=/opt/pw-browsers node configuracoes.test.mjs` — falha.
- [ ] **Step 3:** implementar.
- [ ] **Step 4:** o mesmo comando passa; `node sintaxe.mjs` passa.
- [ ] **Step 5:** commit.

### Task 2: Visual — destaques, "Mais opções", largura máxima e topo

**Files:**
- Modify: `js/dashboard.js` (logo depois de `painel().innerHTML = …` e antes de `ligar()`)
- Modify: `styles/espectro/config.css`
- Test: `testes/configuracoes.test.mjs`

**Interfaces:**
- Consumes: ids de seção da Tarefa 1.
- Produces:
  - `CFG_DESTAQUE = { <secao>: [seletor, ...] }`: até 3 linhas `.cfg-l` por seção, achadas pelo atributo que já têm (ex.: `equipe: ['[data-recado]', …comunicado]`), movidas para um `<div class="cfg-destaque">` no topo do `.cfg-painel-corpo`, em cartões (`.cfg-dest`). Escolha as linhas pelo uso óbvio de cada seção e liste a tabela final no relatório.
  - `CFG_MAIS = { <secao>: [título de grupo, ...] }`: grupos `.cfg-g` (pelo texto de `.cfg-g-t`) movidos para `<details class="cfg-mais"><summary>Mais opções</summary>…</details>` no fim da seção. Só itens raros/técnicos; nunca segurança.
  - Mover no DOM antes de ligar eventos, para os handlers continuarem valendo. Linha que não existir para aquela pessoa é simplesmente ignorada.
  - CSS: `.cfg-painel` com `max-width:720px`; linhas `.cfg-l` sem empurrar o botão para a borda da tela; `.cfg-destaque` em grade `repeat(auto-fit,minmax(14em,1fr))`; `.cfg-mais summary` discreto; cabeçalho do painel e da lista sem corte no topo (o título "Configurações" e o primeiro cartão inteiros ao abrir, inclusive rolados).
  - Busca: com termo, `.cfg-mais` abre sozinho onde houver resultado, destaques entram na busca como qualquer linha, e grupo fechado da lista abre enquanto há termo.

- [ ] **Step 1:** testes:
  - a. em `equipe`, `.cfg-destaque` contém Recado fixo e Enviar comunicado, e clicar em "Escrever" abre o mesmo modal de antes;
  - b. nenhuma linha com texto de senha, 2 etapas, sessões, permissões ou manutenção está dentro de `.cfg-mais`;
  - c. largura do `.cfg-painel` ≤ 720px numa janela de 1600px; distância entre o fim do texto e o botão de uma linha < 400px;
  - d. busca "backup" com Super admin fechado mostra o resultado; busca "zzzz" mostra "Nenhum ajuste com esse nome.";
  - e. em 390px: lista → abrir `equipe` → voltar funciona; `document.documentElement.scrollWidth <= 390`;
  - f. o topo do painel (`.cfg-painel-cab`) tem `getBoundingClientRect().top >= 0` ao abrir.
- [ ] **Step 2:** os testes novos falham.
- [ ] **Step 3:** implementar.
- [ ] **Step 4:** passam; `node sintaxe.mjs` passa.
- [ ] **Step 5:** commit.

### Task 3: Textos, versão e suíte completa

**Files:**
- Modify: `js/ajuda-admin.js` (caminhos "Configurações → Administração → …" para os grupos/seções novos), `js/ajuda*.js` e `js/novidades.js` só onde citam caminho que mudou (entradas antigas de novidades ficam como estão: são história)
- Modify: `js/auth.js` (`VERSAO = '5.26.0'`), `sw.js` (`CACHE` `b7-v5.26.0`), `js/novidades.js` (entrada 5.26.0)
- Test: `testes/ajuda-ia.mjs --conferir` (já roda no `npm test`)

- [ ] **Step 1:** novidade 5.26.0, curta: Configurações com menos seções e grupos que fecham; onde cada seção juntada foi parar (a tabela de seções juntadas do spec, em uma linha cada); busca acha também o que está dentro.
- [ ] **Step 2:** atualizar caminhos da ajuda; `node ajuda-ia.mjs --conferir` passa.
- [ ] **Step 3:** `cd testes && CHROMIUM=/opt/pw-browsers/chromium PLAYWRIGHT_BROWSERS_PATH=/opt/pw-browsers npm test` passa ("Todas as telas abriram sem erro").
- [ ] **Step 4:** commit.

---

## Depois das tarefas
1. Revisão geral da branch.
2. PR com prints antes/depois (1600px e 390px) e roteiro: abrir cada seção juntada; link antigo de Pessoas; parceira; celular.
3. Merge só com o OK do Yury.
