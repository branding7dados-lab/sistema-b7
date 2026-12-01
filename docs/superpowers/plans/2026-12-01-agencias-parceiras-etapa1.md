# Agências parceiras — Etapa 1 (base de segurança): plano de implementação

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** criar no banco a noção de "agência" e uma camada de segurança que deixa qualquer usuário de agência parceira **sem acesso a nada**, enquanto a B7, que é a única agência por enquanto, continua vendo e fazendo exatamente o que vê e faz hoje. Uma verificação automática barra a publicação se algo vazar.

**Architecture:**
- A tabela `agencias` e as colunas `perfis.agencia_id` / `clientes.agencia_id` recebem um valor padrão: a B7, com id fixo.
- As políticas atuais não são tocadas. Por cima delas entram políticas `as restrictive`, criadas por um laço sobre o catálogo do banco real, porque o schema não está todo versionado.
- O mesmo vale para views (filtro no corpo), RPCs `security definer` (guarda injetada no começo da função), Storage e edge functions.
- A verificação é uma função do banco, chamada pelo workflow `sql` depois de cada migração.

**Tech Stack:** Postgres 15/16 (Supabase), SQL/PLpgSQL, GitHub Actions, Deno edge functions, Node para os testes (`node --experimental-strip-types`), Postgres 16 local em `/usr/lib/postgresql/16/bin` para os testes de SQL.

**Spec:** `docs/superpowers/specs/2026-12-01-agencias-parceiras-design.md`. Esta etapa é a seção 5.7, item 1. As seções 5.2 a 5.4 e 5.6 são as regras.

## Global Constraints

- Id fixo da B7 em `agencias`: `00000000-0000-0000-0000-0000000000b7`. Nome: `'B7'`.
- Mensagem de recusa para parceira (SQL e edge): `Recurso não liberado para a sua agência.`, com SQLSTATE `42501` e HTTP 403, `categoria: 'agencia'`.
- **A B7 nunca vê dados de parceira e a parceira nunca vê dados da B7.** Não existe exceção para administrador nem para superadministrador.
- Portal (papel `cliente`) e visitantes (`anon`) continuam exatamente como hoje.
- Migrações: `supabase/sql/zzzNNN_*.sql`, aplicadas sozinhas no merge, e precisam poder rodar mais de uma vez. Esta etapa usa **zzz396 a zzz401**.
- Mudança de acesso a dados: o PR traz o SQL explicado em português, e o merge só acontece depois do "pode aplicar" do Yury naquele PR.
- Não mudar `js/` nesta etapa. Sem bump de VERSAO e sem novidade.
- Nunca imprimir em log, nem commitar, corpo de função ou valor de `sistema_config` vindo da produção. O inventário guarda só metadados.

## Review Focus

1. **Usuário B7 vendo menos que hoje** depois da camada, por exemplo linhas com `client_id` nulo ou cliente sem agência. Esperado: as mesmas linhas de antes. Testado nas tarefas 3 e 7.
2. **Cliente do portal** (papel `cliente`) perdendo acesso ao que já via. Esperado: igual a hoje. Testado nas tarefas 3 e 4.
3. **Páginas públicas e chamadas `anon`** (aprovação por link, site) quebrando por causa da guarda nas RPCs. Esperado: a guarda deixa `anon` passar. Testado na tarefa 5.
4. **Funções usadas dentro de políticas** recebendo a guarda e derrubando a própria RLS da parceira com erro em vez de zero linhas. Esperado: essas funções ficam de fora da injeção. Testado na tarefa 5.
5. **Lentidão nas listas grandes** (Produção com centenas de cartões) por causa da política restritiva chamada por linha. Esperado: no máximo 1,5× o tempo de hoje. Testado na tarefa 3.

---

### Task 1: Inventário do banco real (somente leitura)

**Files:**
- Create: `.github/workflows/inventario.yml` (só `workflow_dispatch`; usa `SUPABASE_ACCESS_TOKEN` e `PROJETO: rartcafydsaocdzshqcx`, como o `sql.yml`)
- Create: `.github/publicar/inventario.sql`
- Create: `testes/sql/esboco-agencias.mjs`
- Create, gerado: `docs/agencias/inventario.json` e `testes/sql/esbocos-agencias.sql`
- Test: `testes/sql/esboco-agencias.sh`

**Interfaces:**
- Produces:
  - `docs/agencias/inventario.json` com estas chaves:

    | Chave | Conteúdo |
    |---|---|
    | `tabelas` | `[{nome, rls, colunas:[{nome,tipo,nulo,padrao}], tem_client_id}]` |
    | `politicas` | `[{tabela, nome, permissiva, comando, papeis, usa_funcoes:[...]}]` |
    | `views` | `[{nome, invoker, colunas:[...], definicao}]` |
    | `funcoes` | `[{nome, args, retorno, linguagem, definer, volatilidade, exec_authenticated, exec_anon, em_politica}]` |
    | `storage_politicas` | `[{nome, comando, bucket_hint}]` |

    Não entram corpos de função nem dados.
  - `testes/sql/esbocos-agencias.sql` é um Postgres local montado a partir do inventário:
    - stubs de `auth.uid()`, que lê `teste.uid`, e de `storage.objects`;
    - todas as tabelas com as colunas e o RLS;
    - cada política permissiva trocada por `using (true)` para os papéis originais;
    - as views reais;
    - as funções que aparecem em políticas, copiadas de `supabase/sql/` quando existirem lá, ou stub `select true`.

- [ ] **Step 1: Escrever `inventario.sql`.** Um `select json_build_object(...)` sobre `pg_class`, `pg_attribute`, `pg_policies`, `pg_views` + `pg_class.reloptions` (security_invoker), `pg_proc` + `has_function_privilege('authenticated', oid, 'execute')` / `('anon', ...)`, e `pg_policies where schemaname='storage'`. `em_politica` é verdadeiro quando o nome da função aparece em algum `qual`/`with_check` de `pg_policies`.
- [ ] **Step 2: Escrever `esboco-agencias.mjs`.** `node testes/sql/esboco-agencias.mjs docs/agencias/inventario.json > testes/sql/esbocos-agencias.sql`, com saída determinística (ordenada por nome).
- [ ] **Step 3: Escrever `esboco-agencias.sh`** no molde de `testes/sql/modulos.sh`, porta `55440`. Ele carrega `esbocos-agencias.sql` e confere a contagem de tabelas e views igual à do JSON. Rodar com um `inventario.json` de mão, com 3 tabelas, 1 view e 2 funções. Esperado: `OK: esboço carregado`.
- [ ] **Step 4: Abrir o PR só com o workflow e os scripts.** Explicar ao Yury que o workflow é só leitura. Após o "pode aplicar", merge.
- [ ] **Step 5: Disparar o inventário:** `gh api -X POST repos/branding7dados-lab/sistema-b7/actions/workflows/inventario.yml/dispatches -f ref=main`. Baixar o artifact (`gh api .../actions/runs/<id>/artifacts`), que tem retenção de 1 dia.
- [ ] **Step 6: Conferir o JSON antes de commitar.**
  - `grep -iE "eyJ|sk_|secret|senha|token" docs/agencias/inventario.json`. Esperado: nada além de nomes de coluna.
  - Se aparecer valor sensível dentro de alguma `definicao` de view, tirar a `definicao` dessa view do JSON.
- [ ] **Step 7: Gerar o esboço e rodar `bash testes/sql/esboco-agencias.sh`.** Esperado: `OK`.
- [ ] **Step 8: Commit** `docs/agencias/inventario.json` e `testes/sql/esbocos-agencias.sql`.

### Task 2: Base: `agencias`, colunas e helpers (zzz396)

**Files:**
- Create: `supabase/sql/zzz396_agencias_base.sql`
- Test: `testes/sql/agencias.sh` (roda o esboço e as zzz396 a zzz401 na ordem, cada uma 2×, e depois cada `*.test.sql`)
- Test: `testes/sql/agencias-base.test.sql`

**Interfaces:**
- Produces:
  - `public.agencias(id uuid pk, nome text not null, ativa boolean not null default true, modulos text[] not null default '{}', recursos jsonb not null default '{}', criada_em timestamptz not null default now())`. A linha da B7 é inserida com `on conflict do nothing` e tem `modulos` = todos os ids de `B7.Perm.MODULOS`.
  - `perfis.agencia_id` e `clientes.agencia_id`: `uuid not null default '…b7' references agencias(id)`, com índice em cada um.
  - Funções, todas `stable security definer set search_path = public`, com execute para `authenticated` e `anon`:

    | Função | Retorna |
    |---|---|
    | `public.minha_agencia() returns uuid` | `perfis.agencia_id` do `auth.uid()` ativo; nulo para `anon` |
    | `public.sou_parceira() returns boolean` | `coalesce(minha_agencia() <> '…b7', false)` |
    | `public.agencia_tem_modulo(p text) returns boolean` | `not sou_parceira() or p = any(modulos da agência)` |
    | `public.cliente_da_minha_agencia(p uuid) returns boolean` | regra abaixo |

  - Regra de `cliente_da_minha_agencia(p)`:
    - `anon` ou papel `cliente` → `true` (o portal segue limitado pelas políticas de hoje);
    - `p` nulo → `not sou_parceira()`;
    - senão → `exists(select 1 from clientes c where c.id = p and c.agencia_id = minha_agencia())`.
  - `public.exige_nao_parceira() returns void`, `volatile security definer`: se `sou_parceira()`, faz `raise exception 'Recurso não liberado para a sua agência.' using errcode = '42501'`.
  - RLS em `agencias`: `select` só da própria linha (`id = minha_agencia()`). Escrita só por RPC, que fica para a etapa 2.
  - `public.sou_admin_pleno()` passa a ser `... and not public.sou_parceira()`. Recriar a partir da definição atual, como na zzz394, para não perder o que a zzz387 colocou. O administrador de uma parceira nunca mexe nas configurações do sistema inteiro.

- [ ] **Step 1: Escrever `agencias-base.test.sql`** no molde de `modulos.test.sql`, com `pg_temp.sou(uuid)`, papéis em `perfis` e uma agência `P1` de teste. Asserções:
  - um perfil já existente ganha a B7;
  - um cliente novo sem `agencia_id` ganha a B7;
  - `sou_parceira()` é falso para o admin da B7 e verdadeiro para o admin de `P1`;
  - `cliente_da_minha_agencia(cliente_b7)` é verdadeiro para a B7 e falso para `P1`;
  - `cliente_da_minha_agencia(null)` é verdadeiro para a B7 e falso para `P1`;
  - para um usuário papel `cliente` dá verdadeiro em qualquer caso;
  - `select exige_nao_parceira()` recusa `P1` com 42501 e passa para a B7;
  - `sou_admin_pleno()` é verdadeiro para o admin da B7 e falso para o admin de `P1`;
  - `P1` vê só a própria linha em `agencias`.
- [ ] **Step 2:** `bash testes/sql/agencias.sh`. Esperado: FAIL, porque `agencias` não existe.
- [ ] **Step 3:** Escrever a zzz396. Preencher as linhas existentes antes do `set not null`. Tudo com `if not exists` / `on conflict`.
- [ ] **Step 4:** `bash testes/sql/agencias.sh`. Esperado: PASS e `OK`.
- [ ] **Step 5: Commit.**

### Task 3: Camada restritiva nas tabelas (zzz397)

**Files:**
- Create: `supabase/sql/zzz397_agencias_camada.sql`
- Test: `testes/sql/agencias-camada.test.sql`

**Interfaces:**
- Consumes: `cliente_da_minha_agencia(uuid)` e `sou_parceira()` (tarefa 2).
- Produces: em cada tabela de `public`, exceto `agencias` e `b7_migracoes`, uma política `agencia_camada` `as restrictive for all to public`, criada por um bloco `do $$` que percorre `pg_class`:
  - tabela com coluna `client_id`: `using (cliente_da_minha_agencia(client_id)) with check (cliente_da_minha_agencia(client_id))`;
  - `clientes`: `using (cliente_da_minha_agencia(id))`;
  - `perfis`: `using (agencia_id = minha_agencia() or minha_agencia() is null)`. Cada um vê só os perfis da própria agência, e a B7 não vê os das parceiras. `minha_agencia()` nulo só acontece sem sessão, e aí valem as políticas de hoje;
  - demais tabelas: `using (not sou_parceira()) with check (not sou_parceira())`.
  - Tabela que hoje está **sem RLS**: ativar o RLS e criar uma permissiva `agencia_legado using (true) with check (true)`, para manter o comportamento de hoje, mais a restritiva. A lista vai num `raise notice`, para o log.
  - Os helpers são chamados dentro de `(select ...)` só quando o argumento não depende da linha. Nos outros casos ficam `stable` como estão.

- [ ] **Step 1: Escrever `agencias-camada.test.sql`** sobre o esboço real. Dados: cliente B7 `CB`, cliente `CP` da `P1`, uma linha com cada um em 3 tabelas reais com `client_id` (`conteudos`, `roteiros`, `linhas_editoriais`), uma linha com `client_id` nulo, admin B7 `AB`, admin `P1` `AP` e usuário portal `UC` ligado a `CB`. Asserções:
  - `AP` vê 0 linhas em **todas** as tabelas do inventário, exceto `perfis`, onde vê só a si mesmo, e as linhas de `CP`;
  - `AB` vê exatamente as linhas que via antes da migração, conferidas por contagem salva antes, e não vê as de `CP` nem o perfil de `AP`;
  - `UC` vê o mesmo que antes;
  - `AP` não consegue `insert` em `conteudos` com `client_id = CB` (recusa por RLS);
  - **Review Focus 5:** 5.000 linhas em `conteudos` para `CB`; `select count(*)` como `AB` com e sem a política (`alter policy` desligando dentro de uma transação desfeita) fica em ≤ 1,5×.
- [ ] **Step 2:** Rodar. Esperado: FAIL nas asserções do `AP`.
- [ ] **Step 3:** Escrever a zzz397. Usar `drop policy if exists agencia_camada` antes de cada `create`, para ser idempotente.
- [ ] **Step 4:** Rodar. Esperado: PASS.
- [ ] **Step 5: Commit.**

### Task 4: Views (zzz398)

**Files:**
- Create: `supabase/sql/zzz398_agencias_views.sql`
- Test: `testes/sql/agencias-views.test.sql`

**Interfaces:**
- Produces, para cada view de `public`:
  - **sem `security_invoker`:** `create or replace view <v> as select * from (<pg_get_viewdef>) x where <filtro>`. O filtro é `public.cliente_da_minha_agencia(x.client_id)` se a view expõe `client_id`, `public.cliente_da_minha_agencia(x.id)` se for `clientes_resumo`, e `not public.sou_parceira()` nos outros casos. As `reloptions` e os grants atuais são mantidos;
  - **com `security_invoker`:** nada muda, porque a camada das tabelas já vale para ela;
  - **idempotência:** antes de embrulhar, procurar o marcador `/* agencias */` na definição; se já estiver lá, pular.

- [ ] **Step 1: Escrever o teste.** Para cada view do inventário:
  - como `AP`: 0 linhas;
  - como `AB`: mesma contagem de antes e sem linhas de `CP`;
  - como `UC`: as views `portal_*` e `conteudos_portal` iguais a antes;
  - as colunas da view continuam as mesmas (`information_schema.columns` antes = depois).
- [ ] **Step 2:** Rodar. Esperado: FAIL.
- [ ] **Step 3:** Escrever a zzz398.
- [ ] **Step 4:** Rodar. Esperado: PASS.
- [ ] **Step 5: Commit.**

### Task 5: Guarda nas RPCs `security definer` (zzz399)

**Files:**
- Create: `supabase/sql/zzz399_agencias_rpcs.sql`
- Test: `testes/sql/agencias-rpcs.test.sql`

**Interfaces:**
- Consumes: `exige_nao_parceira()` (tarefa 2).
- Produces: em toda função de `public` que atende **todas** estas condições — `prosecdef`, `exec_authenticated`, `prorettype <> trigger`, não usada em política (`em_politica` = falso) e fora da lista de helpers da tarefa 2 (`minha_agencia`, `sou_parceira`, `agencia_tem_modulo`, `cliente_da_minha_agencia`, `exige_nao_parceira`, `meu_papel`, `sou_*`, `posso_ver_cliente`) — a primeira instrução passa a ser a guarda:
  - `plpgsql`: logo depois do primeiro `begin` do corpo vem `perform public.exige_nao_parceira(); /* agencias */`;
  - `sql`: o corpo ganha `select public.exige_nao_parceira(); /* agencias */` como primeira instrução.
  - A troca é feita com `pg_get_functiondef` + `regexp_replace` + `execute`, como na zzz394. Depois confere que o marcador entrou; se não entrou, `raise exception 'zzz399: não consegui proteger <nome>'`.
  - Funções que já têm o marcador são puladas.
  - As funções protegidas são listadas em `raise notice`.

- [ ] **Step 1: Escrever o teste.** Criar no esboço 6 funções de amostra:
  1. `plpgsql` que devolve `setof conteudos`;
  2. `sql` que devolve json;
  3. `plpgsql returns void` com `declare`;
  4. uma usada em política (`em_politica`);
  5. uma `returns trigger`;
  6. uma sem grant para `authenticated`.

  Asserções:
  - as funções 1, 2 e 3 recusam `AP` com 42501 e funcionam igual para `AB` e para `anon` (**Review Focus 3**);
  - as funções 4, 5 e 6 ficam sem marcador (**Review Focus 4**);
  - aplicar duas vezes não duplica a guarda (`regexp_count(def, 'agencias') = 1`).
- [ ] **Step 2:** Rodar. Esperado: FAIL.
- [ ] **Step 3:** Escrever a zzz399.
- [ ] **Step 4:** Rodar. Esperado: PASS.
- [ ] **Step 5: Commit.**

### Task 6: Storage (zzz400)

**Files:**
- Create: `supabase/sql/zzz400_agencias_storage.sql`
- Test: `testes/sql/agencias-storage.test.sql`

**Interfaces:**
- Produces: `create policy agencia_camada on storage.objects as restrictive for all to authenticated using (not public.sou_parceira()) with check (not public.sou_parceira())`, com `drop if exists` antes.

- [ ] **Step 1: Teste.** Com o stub de `storage.objects` do esboço, uma permissiva `using (true)` e um objeto no bucket `logos`:
  - `AP` vê 0 e não insere;
  - `AB` vê 1 e insere.
- [ ] **Step 2:** Rodar. Esperado: FAIL.
- [ ] **Step 3:** Escrever a zzz400.
- [ ] **Step 4:** Rodar. Esperado: PASS.
- [ ] **Step 5: Commit.**

### Task 7: Verificação de vazamento (zzz401) + passo no workflow `sql`

**Files:**
- Create: `supabase/sql/zzz401_agencias_verificacao.sql`
- Modify: `.github/workflows/sql.yml`: novo passo "Verificar isolamento das agências" depois de "Aplicar migrações". Roda `select public.agencias_verificar();` pelo mesmo `consulta()` do `aplicar-sql.sh` e falha o job se a resposta tiver `"erro"`.
- Test: `testes/sql/agencias-verificacao.test.sql`

**Interfaces:**
- Produces: `public.agencias_verificar() returns jsonb`, `volatile security definer`, sem grant para `authenticated` nem `anon`. O workflow chama como `postgres`.
  - Tudo acontece dentro de um bloco `begin … exception when sqlstate 'P0B7F' then … end`, e o fim do bloco faz `raise sqlstate 'P0B7F'`, então tudo o que foi criado é desfeito sempre.
  - O bloco cria, só ali dentro, a agência `P_VERIF`, um perfil admin dela (com uuid fixo `…0000000000ff`, sem `auth.users`; se a FK de `perfis` exigir `auth.users`, insere também em `auth.users` ali dentro) e um cliente dela.
  - Depois faz `set local role authenticated` + `set_config('request.jwt.claims', '{"sub":"…ff","role":"authenticated"}', true)` e, para cada tabela e view de `public`, `select count(*)` com o nome entre aspas por `quote_ident`. Erro de permissão conta como zero.
  - Também confere: toda tabela de `public` tem a política `agencia_camada`; toda view sem invoker tem o marcador; toda função alvo da tarefa 5 tem o marcador.
  - Devolve `{"ok": true}` ou `{"erro": [...lista de objetos vazando ou sem proteção...]}`.

- [ ] **Step 1: Teste.**
  - Com tudo aplicado, `agencias_verificar()` devolve `ok`.
  - Criar uma tabela nova `vazou(client_id uuid)` sem a política, com `grant select to authenticated`, e uma linha de `CB`. A função devolve `erro` contendo `vazou`.
  - Depois de chamar a função, `select count(*) from agencias where nome = 'P_VERIF'` dá 0 (nada sobrou).
  - **Review Focus 1:** a função também compara, para cada tabela com `client_id`, a contagem como `AB` com a contagem como `postgres` filtrada por `agencia_id` B7, e as duas têm que ser iguais.
- [ ] **Step 2:** Rodar. Esperado: FAIL.
- [ ] **Step 3:** Escrever a zzz401 e o passo no `sql.yml`.
- [ ] **Step 4:** Rodar `bash testes/sql/agencias.sh` (todas as tarefas 2 a 7). Esperado: PASS.
- [ ] **Step 5:** Rodar `bash testes/sql/aplicar.sh`, para garantir que o aplicador continua íntegro. Esperado: PASS.
- [ ] **Step 6: Commit.**

### Task 8: Edge functions recusam parceira

**Files:**
- Create: `supabase/functions/_shared/agencia.ts`
- Modify (logo depois de carregar o perfil, ou de `auth.getUser` onde não há perfil): `supabase/functions/b7-ia/index.ts` (~linha 119), `b7-arte`, `b7-push`, `google-agenda` (~136), `n7-clientes` (~88), `oportunidades-sync` (rota chamada por usuário), `wa-evolution` (~38).
- **Não mudam nesta etapa:** `b7-auth`, que muda na etapa 2, e os webhooks e crons `wa-entrada`, `n7-sync`, `site-api` e `site-capa`, que não recebem sessão de usuário.
- Test: `testes/agencia-funcoes.test.mjs` (rodado com `--experimental-strip-types`; adicionar ao `npm test` em `testes/package.json`)

**Interfaces:**
- Produces:
  - `export const AGENCIA_B7 = '00000000-0000-0000-0000-0000000000b7'`;
  - `export async function agenciaDe(sb: SupabaseClient, userId: string): Promise<string | null>`, que lê `perfis.agencia_id`;
  - `export function recusaParceira(agenciaId: string | null): Response | null`, que devolve `null` para a B7 e `json({ ok: false, categoria: 'agencia', erro: 'Recurso não liberado para a sua agência.' }, 403)` com os headers CORS de `_shared/cors.ts` para qualquer outra.

- [ ] **Step 1: Teste.**
  - `recusaParceira(AGENCIA_B7) === null`;
  - `recusaParceira('outra')` devolve status 403, corpo com `categoria: 'agencia'` e o header `Access-Control-Allow-Origin` presente;
  - `recusaParceira(null) === null` (perfil antigo sem coluna ainda; o banco garante `not null` depois da zzz396);
  - `agenciaDe` com um `sb` falso devolve o valor lido.
- [ ] **Step 2:** `node --experimental-strip-types --no-warnings testes/agencia-funcoes.test.mjs`. Esperado: FAIL.
- [ ] **Step 3:** Escrever `agencia.ts` e acrescentar nas 7 funções: `const r = recusaParceira(await agenciaDe(sb, user.id)); if (r) return r;`.
- [ ] **Step 4:** Rodar o teste e `cd testes && npm test`. Esperado: PASS.
- [ ] **Step 5: Commit.**

### Task 9: Publicar com aprovação

- [ ] **Step 1:** `bash testes/sql/agencias.sh && bash testes/sql/aplicar.sh && cd testes && npm test`. Esperado: tudo PASS.
- [ ] **Step 2: Abrir o PR** "Agências parceiras — etapa 1: base de segurança". A descrição explica em português o que cada migração (zzz396 a zzz401) faz e diz:
  - que, para a B7, nada muda;
  - que nenhuma parceira existe ainda;
  - como desfazer: `drop policy agencia_camada` em cada tabela; recriar views e funções a partir do `pg_get_*def` guardado em `raise notice` no log.
- [ ] **Step 3:** Pedir o "pode aplicar" ao Yury e **esperar**.
- [ ] **Step 4:** Merge. Acompanhar o job `sql`. Esperado:
  - `✓ zzz396 … zzz401`;
  - "Verificar isolamento" com `{"ok": true}`;
  - o `site` publica.
- [ ] **Step 5:** Conferência de fumaça com o Yury: entrar como usuário B7 e abrir Clientes, Linha editorial, Roteiros, Produção, Edição de vídeo e o portal de um cliente. Tudo igual a antes.
