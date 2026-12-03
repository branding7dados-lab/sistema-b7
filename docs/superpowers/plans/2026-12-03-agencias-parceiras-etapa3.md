# Agências parceiras — Etapa 3 (liberar Clientes, com o portal dos clientes da parceira): plano de implementação

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:**
- A parceira com o módulo `clientes` cadastra, edita, desativa e exclui os próprios clientes e cria os acessos de portal deles.
- Os clientes dela entram no portal e usam a parte de Clientes: início, troca de empresa, perfil e Equipe.
- **A B7 continua sem ver nada dela, inclusive pelo código que roda como dono:** RPCs `security definer`, rotinas agendadas, edge functions com `service_role` e o site público.

**Architecture:**
- **Antes de liberar, cegar a B7** (tarefas 1 e 2). Até hoje não existe cliente real de parceira, porque o insert é recusado. A partir desta etapa vai existir. Cerca de 60 funções da B7 que rodam como dono, o site público, o Otto e a IA listam `clientes` sem filtrar agência.
  - Uma varredura só leitura do banco real lista esses pontos, só pelo nome.
  - A tarefa 2 filtra cada um para a B7.
  - Uma fase nova da verificação procura um marcador da parceira na saída das funções chamadas como B7.
- **Dono do cliente e módulos:**
  - um gatilho põe o cliente novo na agência de quem cria;
  - o nome único passa a valer por agência;
  - a camada restritiva passa a exigir, para a parceira, que a tabela esteja num **mapa tabela → módulo revisado** e que o módulo esteja liberado para a agência (spec §5.3). Tabela fora do mapa fica fechada.
- **RPCs liberadas com filtro:** uma guarda nova, `exige_cliente_da_minha_agencia(uuid)`, aceita pela verificação, para as RPCs do cadastro e da Equipe do portal.
- **Front:** esconde para a parceira tudo o que não é do módulo Clientes. Versão 5.25.0.

**Tech Stack:** Postgres (Supabase), SQL/PLpgSQL, Deno edge functions, JS puro, Playwright com mock, Postgres 16 local (`testes/sql/agencias.sh`).

**Spec:** `docs/superpowers/specs/2026-12-01-agencias-parceiras-design.md`, seções 5.1 a 5.6 e decisão 1 da seção 6. Etapas 1 e 2 em produção: `supabase/sql/zzz396`–`zzz403` e `supabase/sql/AGENCIAS.md`.

## Global Constraints

- B7 = `00000000-0000-0000-0000-0000000000b7`.
- **A B7 nunca vê dados de parceira**, em nenhum caminho: telas, RPCs, rotinas agendadas, edge functions, site público, Otto/IA e notificações.
- A parceira não vê nada da B7, nem por mensagem de erro. Por exemplo, o nome único de cliente não pode revelar nomes da B7.
- Toda migração nova segue `supabase/sql/AGENCIAS.md` e **não tem `begin;`/`commit;` próprios**. O aplicador envolve cada uma e roda `agencias_exigir_isolamento()` no fim.
- Função alterada é corrigida **a partir da definição que está no ar**: `pg_get_functiondef` mais uma substituição conferida (contagem exata de ocorrências), como na zzz389, zzz391 e zzz402. Nunca reescrever o corpo de memória.
- Logs e saídas de workflow mostram só nomes e contagens. Nunca corpos de função nem valores de `sistema_config`.
- Mensagem de recusa: `Recurso não liberado para a sua agência.`, com 42501 no SQL e 403 na edge.
- Publicação:
  - VERSAO 5.25.0 em `js/auth.js` = CACHE `b7-v5.25.0` em `sw.js`;
  - novidade da B7 com `so_b7: true`, e outra para todos sobre o que a parceira ganhou (só a rota `clientes`);
  - PR com o SQL explicado em português;
  - ensaio no banco real antes;
  - merge só com o "pode aplicar" do Yury.

## Review Focus

1. **Cliente da parceira aparecendo para a B7** por código que roda como dono: Gestão, Operações, relatório, retrospectiva, Panorama, widgets, alertas, o site público (`site_clientes`, `site_numeros`), o Otto, a IA e as notificações para admins. Esperado: nada. Testado na tarefa 2, pelo marcador, e na tarefa 5.
2. **Equipe B7 perdendo um cliente ou um número** porque o filtro novo pegou errado: por exemplo `agencia_id = minha_agencia()` numa rotina agendada sem sessão, que devolveria vazio. Esperado: as telas da B7 idênticas. Testado na tarefa 2, com a contagem da B7 igual antes e depois.
3. **Parceira lendo ou escrevendo tabela de outro módulo** dos próprios clientes (`gravacoes`, `roteiros`, `conteudos`, `linhas_editoriais`, `aprovacoes`, ...) só com `clientes`. Esperado: 0 linhas ou 42501. Testado na tarefa 3.
4. **Nome de cliente já usado na B7** cadastrado pela parceira. Esperado: aceita. E o mesmo nome repetido dentro da própria agência: recusado com a mensagem de hoje. Testado na tarefa 3.
5. **Usuário de portal da parceira** vendo outro cliente da mesma agência, ou da B7, já que a camada é livre para o portal. Esperado: só a própria empresa. Testado na tarefa 5.

---

### Task 1: Varredura só leitura do código que roda como dono

**Files:**
- Create: `.github/publicar/varredura-agencias.sql`
- Modify: `.github/workflows/inventario.yml` (passo opcional, ativado pela entrada `varredura: true` do `workflow_dispatch`, que roda o SQL novo e guarda `varredura.json` no mesmo artifact)
- Create: `docs/agencias/varredura.json` (gerado e commitado, só nomes)
- Create: `docs/agencias/varredura-edge.md`
- Test: `testes/sql/varredura.sh`

**Interfaces:**
- Produces: `docs/agencias/varredura.json` com estes campos:
  - `funcoes`: `[{nome, args, definer, guardada, tabelas: [..]}]`. Funções de `public` cujo `prosrc` cita `clientes` ou uma tabela com `client_id`/`cliente_id`. `guardada` = tem o marcador `/* agencias */`.
  - `cron`: `[{job, funcoes: [..]}]`. Os nomes de função extraídos de `cron.job.command` com regex, nunca o comando inteiro.
  - `gatilhos`: `[{tabela, gatilho, funcao}]`, das tabelas com cliente.
  - `donos`: `[{funcao, dono, bypassrls}]`.
  - `edge`: as chamadas `.from('clientes')` e de tabelas com cliente em `supabase/functions/**` sem filtro de agência, com arquivo:linha. Gerado por script local em `varredura-edge.md`.
  - É a lista de trabalho da tarefa 2.

- [ ] **Step 1:** `testes/sql/varredura.sh` roda `varredura-agencias.sql` no Postgres local com o esboço (`testes/sql/esbocos-agencias.sql` mais uma função de teste que lê `clientes` e um cron falso). Confere:
  - o JSON tem os 4 campos;
  - a função de teste aparece com `tabelas` contendo `clientes`;
  - a saída inteira não contém nenhum trecho de corpo (procurar a string `select` dentro dos valores dá 0).
- [ ] **Step 2:** rodar e ver falhar, porque o arquivo não existe.
- [ ] **Step 3:** escrever `varredura-agencias.sql`, uma consulta que devolve uma linha e uma coluna `varredura` (json), no mesmo molde de `.github/publicar/inventario.sql`. Se `cron` não existir, devolve `[]`.
- [ ] **Step 4:** o teste passa.
- [ ] **Step 5:** o controlador (não o implementador) dispara `inventario.yml` com `ref=claude/gallant-tesla-ltuptf` e `varredura=true`, baixa o artifact e commita `docs/agencias/varredura.json`. É só leitura, como o inventário da etapa 1, e roda só com o OK do Yury, pedido junto com a aprovação deste plano.
- [ ] **Step 6:** commit.

### Task 2: B7 cega para parceira no código que roda como dono

**Files:**
- Create: `supabase/sql/zzz404_agencias_b7_cega.sql`
- Modify: as edge functions listadas em `varredura-edge.md`. Pelo levantamento: `supabase/functions/_shared/assistente.ts`, `_shared/otto-demandas.ts`, `_shared/otto-extras.ts`, `_shared/ia/voz.ts`.
- Modify: `supabase/sql/zzz401_agencias_verificacao.sql` **não**. A fase nova entra por substituição conferida dentro da zzz404, como a zzz402 fez.
- Test: `testes/sql/agencias-etapa3-b7cega.test.sql`, `testes/b7-edge-agencia.test.mjs`

**Interfaces:**
- Consumes: `varredura.json` (tarefa 1), `clientes_da_minha_agencia()` (zzz397).
- Produces:
  - `public.clientes_b7()`: `setof uuid`, stable, security definer, os ids de `clientes` com `agencia_id = B7`, e não executável por `authenticated`. Para rotinas sem sessão.
  - Regra de filtro por tipo de função:
    - **função chamada com sessão** (RPC guardada, porque só B7 passa): o acesso a `clientes`/client_id ganha `in (select public.clientes_da_minha_agencia())`;
    - **rotina agendada, gatilho e site** (sem sessão): ganha `in (select public.clientes_b7())`;
    - **`site_clientes`, `site_numeros`**: só B7;
    - **`clientes_site_avatar`**: só quando `new.agencia_id = B7`;
    - **`_cliente_avisar_b7` e `_conferir_permissoes_diario`**: avisam só admins da agência do cliente. A B7 nunca recebe aviso de cliente de parceira.
  - Edge: toda leitura de `clientes` com `service_role` nesses arquivos ganha `.eq('agencia_id', AGENCIA_B7)`. As tabelas com cliente são filtradas pelos ids de clientes B7 já lidos.
  - Fase 3 de `agencias_verificar()`:
    - cria em `cli_p` o nome-marcador `zzverif-<uuid curto>` e uma linha em cada tabela com cliente que a varredura listou;
    - finge ser o admin B7 e chama cada função da lista `agencias_funcoes_marcador` (nova, só do dono: nome, args e chamada de exemplo com valores padrão, como o mês corrente);
    - exige que `resultado::text` não contenha o marcador nem o uuid de `cli_p`;
    - para as rotinas agendadas que escrevem notificações, roda a rotina e exige 0 notificações para perfis B7 que citem o marcador.

- [ ] **Step 1:** teste SQL. Com uma parceira e um cliente dela (com marcador) e um cliente B7:
  - a. `gestao_contratado` (ou a primeira da lista) como admin B7 não devolve o marcador;
  - b. a mesma função devolve o cliente B7;
  - c. `site_clientes()` sem sessão não devolve o marcador;
  - d. atualizar o logo do cliente da parceira não muda `site_itens`;
  - e. `_cliente_avisar_b7` para o cliente da parceira não cria notificação para nenhum perfil B7;
  - f. `agencias_verificar()` acusa erro se uma função da lista devolver o marcador (testar com uma função falsa que vaza).
- [ ] **Step 2:** o teste falha.
- [ ] **Step 3:** escrever a zzz404. Um bloco `do` percorre a lista fixa de funções (vinda de `varredura.json`), aplica a substituição conferida no corpo do ar e falha se a contagem não bater. Depois cria `clientes_b7()` e `agencias_funcoes_marcador` com os exemplos, e estende `agencias_verificar`. Toda função da lista entra em `agencias_funcoes_marcador`, ou num comentário no arquivo com o motivo de ficar de fora (por exemplo, devolve só contagens agregadas sem cliente).
- [ ] **Step 4:** teste de edge `testes/b7-edge-agencia.test.mjs`, só no fonte: cada `.from('clientes')` nos arquivos da lista é seguido de `.eq('agencia_id'` no mesmo encadeamento.
- [ ] **Step 5:** `bash testes/sql/agencias.sh` passa, incluindo o teste novo. A contagem B7 das funções alteradas é igual antes e depois, num cliente B7 de teste.
- [ ] **Step 6:** commit.

### Task 3: Dono do cliente, nome por agência e camada por módulo

**Files:**
- Create: `supabase/sql/zzz405_agencias_clientes.sql`
- Modify: `supabase/sql/AGENCIAS.md` (regra nova: tabela com cliente entra no mapa ou fica fechada para parceira)
- Test: `testes/sql/agencias-etapa3-clientes.test.sql`; regenerar `testes/sql/esbocos-agencias.sql` só se o gerador precisar (nunca à mão)

**Interfaces:**
- Produces:
  - **Gatilho `clientes_agencia_dono`**, BEFORE INSERT em `clientes`, security definer. Com `auth.uid()` presente, `new.agencia_id := minha_agencia()`. Se veio outra agência explícita, levanta 42501. Sem sessão (postgres, service_role), mantém o valor recebido (padrão B7).
  - **Índice:** `clientes_nome_unico` passa a ser `(agencia_id, lower(btrim(nome)))`. Primeiro cria o novo, depois derruba o velho. O nome continua o mesmo, porque a tela traduz o 23505 por ele.
  - **`public.agencias_tabelas_modulo(tabela text primary key, modulo text not null)`**: só do dono, com RLS e sem grants. Conteúdo desta etapa, módulo `clientes`:
    - `clientes`, `clientes_interno`, `cliente_marca`, `cliente_responsaveis`, `cliente_inteligencia`, `produtos`, `provas`, `perfil_clientes`, `servico_historico`, `atividades`, `notificacoes`.
  - **`public.agencia_libera_tabela(p_tabela text)`**: boolean, stable, security definer. É `not sou_parceira() or exists (mapa onde tabela = p_tabela and agencia_tem_modulo(modulo))`.
  - **`agencia_camada`** das tabelas com cliente passa a ser a expressão da zzz397 `and (select public.agencia_libera_tabela('<tabela>'))`. Portal e anon continuam livres. A expressão de `clientes` ganha o mesmo termo.
  - **`notificacoes`:** a parceira passa a ver as notificações com `client_id` nulo quando são dela (`perfil_id = auth.uid()`, ou a coluna real de destinatário que o inventário mostrar).
  - **Storage `client-logos`:** a restritiva da zzz400 passa a aceitar, para parceira com `clientes` liberado, objetos de `client-logos` cuja primeira pasta (texto) está em `clientes_da_minha_agencia()::text`. `novos/` continua fechado.

- [ ] **Step 1:** teste SQL. Parceira P com `modulos = '{clientes}'`, admin `pa`, coordenador `pc`. Cliente B7 `cb` chamado "Padaria Sol".
  - a. `pa` insere `clientes(nome='Padaria Sol')` sem `agencia_id`: ok, e a linha tem `agencia_id = P`;
  - b. `pa` insere de novo "padaria sol ": 23505;
  - c. `pa` insere com `agencia_id = B7`: 42501;
  - d. `pa` lê `produtos` do próprio cliente: 1 linha. Lê `gravacoes`, `roteiros`, `conteudos`, `linhas_editoriais`, `aprovacoes`, `ideias`, `trends` do próprio cliente: 0 linhas, e o insert dá 42501;
  - e. com `modulos = '{}'`, `pa` lê `clientes`: 0;
  - f. upload em `client-logos/<id do cliente dela>/x.png`: ok. Em `client-logos/<cb>/x.png` e em `novos/x.png`: recusado;
  - g. usuário B7: lê `clientes` e não vê o cliente de P;
  - h. B7 insere "Padaria Sol 2": cai na B7.
- [ ] **Step 2:** o teste falha.
- [ ] **Step 3:** escrever a zzz405 (sem begin/commit). A redefinição da camada roda o mesmo laço da zzz397, só nas tabelas com cliente e em `clientes`.
- [ ] **Step 4:** `bash testes/sql/agencias.sh` passa.
- [ ] **Step 5:** commit.

### Task 4: RPCs do cadastro e da Equipe do portal liberadas com filtro

**Files:**
- Create: `supabase/sql/zzz406_agencias_rpcs_clientes.sql`
- Modify: `supabase/functions/b7-auth/index.ts` (só o `avisarB7`: segue a regra nova de `_cliente_avisar_b7`, e o "Empresa não encontrada" passa a sair depois do teste de agência, com a mesma resposta 403)
- Test: `testes/sql/agencias-etapa3-rpcs.test.sql`, `testes/b7-auth-agencia.test.mjs`

**Interfaces:**
- Consumes: `cliente_da_minha_agencia(uuid)` (zzz396).
- Produces:
  - **`public.exige_cliente_da_minha_agencia(p uuid)`**: void, security definer. Levanta 42501 com a mensagem padrão se `not cliente_da_minha_agencia(p)` ou se `not agencia_libera_tabela('clientes')`. Linha de guarda nova reconhecida pela verificação: `perform public.exige_cliente_da_minha_agencia(<param>); /* agencias:cliente */`. A zzz406 estende a checagem estrutural de `agencias_verificar` para aceitar esse marcador no lugar do `/* agencias */`.
  - **Liberadas** (troca a guarda velha pela nova, no corpo do ar):
    - `cliente_cadastro(uuid)`;
    - `cliente_cadastro_salvar(uuid, jsonb)`. Para a parceira, ainda recusa com 42501 as chaves `pacote_id`, `n7_cliente_id` e `logo_n7`, e `responsaveis`/`equipe` com perfil de outra agência;
    - `cliente_pessoas(uuid)` e `cliente_definir_papel(...)`, a Equipe do portal (argumentos reais pelo inventário).
  - **`cliente_cadastro_pessoas()`**: continua sem argumento. Entra em `agencias_funcoes_sem_guarda` com o motivo "filtra por agência", e o corpo passa a filtrar `p.agencia_id = minha_agencia()`.
  - **`_cliente_avisar_b7`**: avisa os `eh_admin` da agência do cliente.
  - Continuam guardadas, decisão desta etapa: pacotes, gravação fixa, projetos avulsos, pedidos, satisfação, resumo por e-mail, suporte, push e Núcleo 7.

- [ ] **Step 1:** teste SQL. Como `pa`:
  - a. `cliente_cadastro(<cliente dela>)`: ok. `cliente_cadastro(<cb>)`: 42501;
  - b. `cliente_cadastro_salvar(<dela>, '{"pacote_id":...}')`: 42501. Com `responsaveis` de um perfil B7: 42501. Com campos simples: ok;
  - c. `cliente_cadastro_pessoas()` não lista perfis B7;
  - d. portal da parceira (papel `cliente`, ligado ao cliente dela): `cliente_pessoas(<dela>)` ok, `cliente_pessoas(<cb>)` 42501;
  - e. `agencias_verificar()` aceita as funções com `/* agencias:cliente */` e acusa uma função falsa sem guarda nenhuma.
- [ ] **Step 2:** o teste falha.
- [ ] **Step 3:** zzz406. Em `b7-auth`, o teste de fonte em `b7-auth-agencia.test.mjs` confere que o "Empresa não encontrada" vem depois do teste de agência.
- [ ] **Step 4:** os testes passam.
- [ ] **Step 5:** commit.

### Task 5: Verificação da etapa 3 (módulo restrito, escrita e portal)

**Files:**
- Create: `supabase/sql/zzz407_agencias_verificacao_etapa3.sql` (estende `agencias_verificar()` por substituição conferida)
- Test: `testes/sql/agencias-verificacao-etapa3.test.sql`; `.github/publicar/ensaio-agencias.sh` passa a incluir zzz404 a zzz407

**Interfaces:**
- Produces, como fases novas de `agencias_verificar()` (sempre desfeitas):
  - `P_VERIF` com `modulos = '{clientes}'`. Uma linha de `cli_p` em cada tabela do mapa. O admin da parceira vê exatamente essas linhas e 0 nas tabelas com cliente fora do mapa;
  - escrita como parceira:
    - insert em `clientes` sem agência cai em `P_VERIF`;
    - update/delete de cliente B7 afeta 0 linhas;
    - insert em `produtos` com `client_id` B7 dá 42501;
  - **portal da parceira** (papel `cliente`, `perfil_clientes(cli_p)`): em toda relação com cliente, `count(*) filter (where client <> cli_p) = 0`;
  - portal B7: nada de `cli_p`;
  - RPCs liberadas chamadas com `cb` dão 42501;
  - o JSON de saída ganha `etapa3: {tabelas_mapa, portal_relacoes, rpcs}`, só com contagens.

- [ ] **Step 1:** teste. Uma política permissiva falsa que vaza para o portal faz `agencias_verificar()` acusar erro.
- [ ] **Step 2:** o teste falha.
- [ ] **Step 3:** zzz407 e o ensaio atualizado.
- [ ] **Step 4:** `bash testes/sql/agencias.sh` e `bash testes/sql/aplicar.sh` passam.
- [ ] **Step 5:** commit.

### Task 6: Front da parceira com Clientes, versão 5.25.0

**Files:**
- Modify:
  - `js/permissoes.js`: `CONTEXTO_PARCEIRA` e `ROTAS_INTERNAS`. Para parceira, `cliente` exige `clientes`, `gravacao` exige `gravacoes`/`roteiros` e `projetos` exige `gravacoes`.
  - `js/dashboard.js`:
    - lista: sem "Puxar do Núcleo 7" e sem "Nova gravação" para parceira;
    - abas do cliente: só `geral` e `cadastro`;
    - na `geral`, só os blocos de Clientes.
  - `js/cadastro-cliente.js`: para parceira, sem bloco de pacote, sem gravação fixa e sem Núcleo 7.
  - `js/portal*.js` / `js/app.js`: para portal de parceira, sem Pedidos, Satisfação, Comunicação e Suporte.
  - `js/auth.js` (VERSAO), `sw.js` (CACHE), `js/novidades.js`.
- Test: `testes/agencias-tela.test.mjs` (mock de parceira com `clientes`) e um caso novo de portal de parceira

**Interfaces:**
- Consumes: `B7.Auth.ehParceira()`, `B7.Auth.agencia()` (etapa 2), RPCs da tarefa 4.
- Produces: com `ehParceira()` falso, nada muda (mesmo HTML para B7, conferido pelo teste).

- [ ] **Step 1:** testes Playwright.
  - a. Parceira com `clientes`:
    - menu com Clientes;
    - `#/clientes` sem "Puxar do Núcleo 7";
    - `#/cliente/<id>` com só as abas Geral e Cadastro;
    - cadastro sem bloco de pacote.
  - b. Parceira sem `clientes`: `#/cliente/<id>` redireciona para a casa.
  - c. Portal de parceira: sem Pedidos, Satisfação, Comunicação e Suporte; Equipe presente.
  - d. B7 admin: as mesmas abas e botões de antes.
- [ ] **Step 2:** os testes falham.
- [ ] **Step 3:** implementar. A versão vai a 5.25.0, com as novidades.
- [ ] **Step 4:** `cd testes && npm test` passa: "Todas as telas abriram sem erro".
- [ ] **Step 5:** commit.

---

## Depois das tarefas
1. Revisão geral da branch.
2. Ensaio no banco real (`ensaio-agencias.yml`, zzz396 a zzz407), com OK do Yury. Conferir:
   - a fase 3 sem marcador;
   - a `etapa3` limpa;
   - os tempos;
   - a `paridade_b7` igual.
3. PR com o SQL explicado e o roteiro de teste:
   - criar agência teste com `clientes`;
   - cadastrar cliente com nome de um cliente B7;
   - criar acesso de portal;
   - entrar no portal;
   - conferir na B7 (Gestão, Panorama, site) que nada aparece.
4. Merge só com o "pode aplicar".
