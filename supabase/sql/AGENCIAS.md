# Agências parceiras — regras para migrações novas

As migrações `zzz396` a `zzz401` separam os dados da B7 dos dados de cada agência parceira:
**a B7 nunca vê dado de parceira e a parceira nunca vê dado da B7.** Para a B7, o portal e `anon`
nada mudou. Essa separação só se mantém se toda migração nova seguir as quatro regras abaixo. A
verificação automática (`public.agencias_verificar()`, no fim do workflow `sql`) barra o deploy
quando uma delas é quebrada.

| Migração | O que faz |
|---|---|
| `zzz396_agencias_base.sql` | tabela `agencias` (a B7 é `…0b7`), `agencia_id` em `perfis` e `clientes`, ajudantes (`minha_agencia`, `sou_parceira`, `exige_nao_parceira`…) |
| `zzz397_agencias_camada.sql` | política RESTRITIVA `agencia_camada` em toda tabela de `public` |
| `zzz398_agencias_views.sql` | filtro de agência por fora das views que rodam com os direitos do dono |
| `zzz399_agencias_rpcs.sql` | linha de guarda nas funções `security definer` que `authenticated` executa |
| `zzz400_agencias_storage.sql` | `agencia_camada` em `storage.objects` |
| `zzz401_agencias_verificacao.sql` | `agencias_verificar()` e a lista `agencias_funcoes_sem_guarda` |
| `zzz402_agencias_etapa2.sql` | `agencias_exigir_isolamento()`, cadastro (`agencias_listar`, `agencia_salvar`, `minha_agencia_info`), módulos por agência (`_<nome>_base` + embrulho em `modulos_efetivos`/`modulos_niveis`/`tem_acesso_modulo`/`nivel_modulo`), chaves liberadas de `sistema_config`, guarda fora das RPCs de inicialização sem dado de cliente, perfil novo só em agência ativa |
| `zzz409_agencias_dono.sql` | papel `agencias_dono` (sem `bypassrls`): toda função `security definer` de `public` do postgres passa a ser dele (fora das exceções em `agencias_funcoes_dono_postgres`), e a `agencia_camada` passa a valer dentro delas — sem sessão (cron, anon, service_role) só a B7 (menos as exceções sem sessão: login da `b7-auth` e o cron que expira acesso cedido, `acesso_expirar_vencidos`); privilégios do postgres por laço, permissiva `agencias_dono_tudo`, `clientes_b7()`, `WHEN` B7 no gatilho `clientes_site_avatar`, verificação do dono e do marcador Seção 0: tabela/função criada direto no banco depois da etapa 1 (fora do repositório) ganha a camada da `zzz397` (sem RLS: RLS + `agencia_legado`) e a guarda da `zzz399`; nada novo, nada muda. |
| `zzz403_encerrar_sessoes.sql` | `auth_encerrar_sessoes(uuid[])`: apaga `auth.sessions` e `auth.refresh_tokens` das pessoas dadas (só `service_role`; usada pelo `b7-auth`, que antes chamava `signOut` com o id e não derrubava nada) |
| `zzz410_agencias_clientes.sql` | dono do cliente (gatilho `clientes_agencia_dono`: com sessão, `agencia_id` = a minha agência; `agencia_id` sem padrão), `clientes_nome_unico` por `(agencia_id, lower(btrim(nome)))`, mapa `agencias_tabelas_modulo` + `agencia_libera_tabela()` (camada por módulo), construtor único da camada (`agencias_camada_expr`/`agencias_camada_aplicar`), `_clientes_separar_interno` do postgres com guarda, auditoria de exclusão só da B7, logos de cliente da parceira no storage |
| `zzz411_agencias_rpcs_clientes.sql` | RPCs do cadastro (`cliente_cadastro`, `cliente_cadastro_salvar`) e da Equipe do portal (`cliente_pessoas`, `cliente_definir_papel`) liberadas para a parceira com a guarda nova `exige_cliente_da_minha_agencia(uuid)` (marcador `/* agencias:cliente */`; o salvar ainda recusa pacote, Núcleo 7 e equipe de outra agência; a auditoria do papel só para a B7), `cliente_cadastro_pessoas()` sem guarda e filtrada por agência, `_cliente_avisar_b7` avisa os `eh_admin` da agência do cliente (do postgres: a `b7-auth` chama sem sessão) |

---

## Regra 1 — toda tabela nova em `public` tem RLS e a `agencia_camada`

A `agencia_camada` é **restritiva**: só estreita o que as políticas normais da tabela já liberam.
Crie as políticas normais da tabela como sempre e acrescente a camada no mesmo arquivo.

Tabela com coluna de cliente (`client_id` uuid — ou `cliente_id`): **não escreva a expressão à mão.** Desde a
`zzz410` ela sai de um construtor só, `public.agencias_camada_expr(tabela)` (os ramos do `agencias_dono` da `zzz409` mais
o termo do módulo), e `public.agencias_camada_aplicar(tabela)` grava a `agencia_camada` e a `agencias_dono_tudo`:

```sql
alter table public.minha_tabela enable row level security;
-- (políticas normais da tabela aqui)
select public.agencias_camada_aplicar('public.minha_tabela');
-- e, se a parceira deve usá-la, o módulo dela (sem esta linha a tabela fica FECHADA para a parceira):
insert into public.agencias_tabelas_modulo (tabela, modulo) values ('minha_tabela', 'clientes')
on conflict (tabela) do update set modulo = excluded.modulo;
```

**Regra nova (zzz410): tabela com cliente entra no mapa `agencias_tabelas_modulo` ou fica fechada para a parceira.**
A expressão gravada é a da `zzz409` com `and (select public.agencia_libera_tabela('<tabela>'))` no fim;
`agencia_libera_tabela(t)` = não sou parceira, ou sou portal/sem sessão (`agencia_livre()`: portal e `anon` continuam
livres na camada), ou `t` está no mapa num módulo que a minha agência tem (`agencia_tem_modulo`). Nada muda para a B7.
`clientes` ganha o mesmo termo; `perfis` não. Em `notificacoes`, a parceira vê também as dela sem cliente
(`client_id` nulo e `destinatario_id = auth.uid()`). `sistema_config` tem camada própria (zzz402): o aplicador a recusa.
As **views de dono** com cliente (e `status_itens_portal`) ganham por fora mais uma camada, marcador
`'/* agencias modulo */'`, com `(select public.agencia_libera_tabela('<view>'))`: view fora do mapa = fechada para a
parceira (portal e sem sessão livres). `create or replace view` perde as três camadas: rode o bloco da `zzz398`, a 7b da
`zzz409` e a seção 10 da `zzz410` de novo (a verificação acusa a view sem o termo).
Os gatilhos de `clientes` decidem "quem grava" por `public.agencia_de_quem_grava()`: nula sem sessão, sem perfil ou
quando o papel da requisição passa por cima do RLS (postgres, service_role) — aí vale o recebido (padrão B7).
No mapa também ficam views que a tela de um módulo lê (`clientes_resumo` → `clientes`): hoje é invoker e segue a
camada das tabelas; a linha garante o mesmo resultado se ela virar view de dono.
O mapa e o construtor são só do postgres: o `agencias_dono` não tem grant neles (o mapa mantém a `agencias_dono_tudo`
porque a verificação a exige em toda tabela com RLS; `agencias_dono_negados()` o trata como tabela de controle).

Tabela sem coluna de cliente:

```sql
alter table public.minha_tabela enable row level security;
drop policy if exists agencia_camada on public.minha_tabela;
create policy agencia_camada on public.minha_tabela as restrictive for all to public
  using ((select not public.sou_parceira()))
  with check ((select not public.sou_parceira()));
drop policy if exists agencias_dono_tudo on public.minha_tabela;
create policy agencias_dono_tudo on public.minha_tabela as permissive for all to agencias_dono using (true) with check (true);
```

A `agencias_dono_tudo` é obrigatória em toda tabela com RLS (a verificação acusa `(sem agencias_dono_tudo)`): sem ela
as funções do `agencias_dono` deixam de enxergar a tabela. Os grants vêm sozinhos (default privileges do postgres em
`public`).

Os `(select …)` não são enfeite: viram *initplan* e rodam uma vez por consulta, não uma por linha.
Exceções (sem camada de propósito): `agencias`, `b7_migracoes` e `agencias_funcoes_sem_guarda`.

---

## Regra 2 — função `security definer` executável por `authenticated` mantém a guarda

Toda função de `public` que é `security definer`, que `authenticated` pode executar (lembrando que,
sem `revoke`, **PUBLIC executa por padrão**), que não é de gatilho, não é ajudante de agência/papel
(`sou_*`, `meu_papel`, `minha_agencia`…) e não é chamada por nenhuma política nem pela view
`minha_sessao`, precisa ter a linha de guarda. Ao fazer `create or replace` de uma delas, **parta da
definição que está no ar** (que já tem a linha) e mantenha a linha exatamente como abaixo — a
verificação procura o texto exato.

plpgsql — uma declaração a mais, numa linha própria, logo antes do `BEGIN` de topo (depois do
`DECLARE` existente, se houver):

```sql
create or replace function public.minha_rpc(p uuid) returns int
language plpgsql security definer set search_path = public as $$
declare
  n int;
declare _guarda_parceira boolean := public.exige_nao_parceira() is null; /* agencias */
begin
  ...
end $$;
```

sql com corpo em texto — a **primeira linha** do corpo, colada no `$$` (sem linha em branco antes):

```sql
create or replace function public.minha_rpc(p uuid) returns int
language sql security definer as $$select public.exige_nao_parceira(); /* agencias */
select ...
$$;
```

sql com corpo padrão (`BEGIN ATOMIC`) — a primeira instrução:

```sql
create or replace function public.minha_rpc(p int) returns int
language sql security definer
begin atomic
  select public.exige_nao_parceira() as "/* agencias */";
  select p + 1;
end;
```

(as linhas exatas que a `zzz399` grava são
`declare _guarda_parceira boolean := public.exige_nao_parceira() is null; /* agencias */`,
`select public.exige_nao_parceira(); /* agencias */` e
` SELECT public.exige_nao_parceira() AS "/* agencias */";`.)

RPC que a parceira **pode** chamar, mas só para clientes da agência dela (zzz411): no lugar da guarda acima, plpgsql,
a primeira instrução do `BEGIN` de topo, com o parâmetro uuid do cliente, e sem nenhum `exception when` no corpo (um
bloco que engolisse a recusa):

```sql
begin
  perform public.exige_cliente_da_minha_agencia(p_cliente); /* agencias:cliente */
  ...
```

(42501 se o cliente não é da agência de quem chama, se a agência não tem o módulo `clientes` ou, no portal, se o cliente
não é da agência do perfil. A B7 nos clientes dela passa como antes.)

Função que **não pode** ter a guarda (ex.: quebrada e sem uso, ou de linguagem que não é sql/plpgsql)
entra, com motivo, na lista — só pelo dono (postgres), numa migração:

```sql
insert into public.agencias_funcoes_sem_guarda (assinatura, motivo)
values ('public.minha_rpc(uuid)', 'quebrada desde 2025; ninguém chama')
on conflict (assinatura) do nothing;
```

A verificação então a mostra em `sem_guarda_aceitas` em vez de dar erro.

---

## Regra 3 — view nova em `public`: `security_invoker = on` (ou o embrulho da zzz398)

View sem `security_invoker` roda com os direitos do dono e **ignora o RLS** (inclusive a
`agencia_camada`). O caminho simples é:

```sql
create or replace view public.minha_view with (security_invoker = on) as
select ...;
```

Se ela precisar rodar como dono, copie para a migração nova o bloco `do $$ … $$` da `zzz398`: ele
só mexe em view de dono que ainda não tem o marcador `'/* agencias */'` e a embrulha com o filtro de
agência. Atenção: `create or replace view` de uma view já embrulhada **perde o embrulho** — rode o
bloco de novo depois.

---

## Regra 4 — função `security definer` nova em `public` é do `agencias_dono`

Desde a `zzz409`, toda função `security definer` de `public` é do papel `agencias_dono` (sem `bypassrls`), e não do
postgres: assim a `agencia_camada` vale dentro dela e a B7 não enxerga a parceira (nem a parceira a B7) pelo código que
roda como dono. Função nova (`create function`, ou `drop` + `create`) nasce do postgres — no mesmo arquivo:

```sql
alter function public.minha_rpc(uuid) owner to agencias_dono;
```

(`create or replace` de uma que já existe mantém o dono.) A exceção — continuar do postgres — é só com motivo, numa
migração, quando a função precisa enxergar todas as agências ou é chamada por política (fecho):

```sql
insert into public.agencias_funcoes_dono_postgres (funcao, motivo)
values ('public.minha_rpc(uuid)', 'fecho das políticas')
on conflict (funcao) do nothing;
```

Função `security definer` do postgres fora dessa lista (e fora de `agencias_funcoes_sem_guarda`) é **erro** na
verificação, e a migração volta. Função do fecho das políticas que for do `agencias_dono` também é erro.

Como fica dentro de uma função do `agencias_dono` (o `current_user` que a política enxerga é o dono da função):
admin/equipe da B7 = só a B7; parceira = só a agência dela; portal = só os clientes da agência do perfil dele;
**sem sessão** (rotina agendada, `anon`, `service_role` sem usuário) = só clientes da B7 (e linhas sem cliente).
`perfis` sem sessão = só a equipe da B7 (`agencia_id` = B7); com sessão, a própria agência. Fora das funções do `agencias_dono` (portal/anon lendo a tabela
direto) nada muda. As views de dono (zzz398) com cliente ganham por fora uma segunda camada (marcador
`'/* agencias dono */'`) que aplica o mesmo corte dentro do `agencias_dono`; `create or replace view` perde as duas —
rode o bloco da `zzz398` e depois o da `zzz409` (seção 7b) de novo (a verificação acusa a view sem a camada do dono).

Ficam também do postgres (motivo "cita relação fora de public com RLS ativo") as funções que citam — direto ou por uma
função de `public` que chamam, inclusive invoker — uma tabela com RLS fora de `public` (menos `storage.objects`):
dentro do `agencias_dono` elas perderiam linhas em silêncio (`cron.job` filtra por `current_user`, `storage.buckets`…).
O mesmo fecho de chamadas vale para "privilégio que o postgres não repassa".

Gatilho do `agencias_dono` que grava em tabela fechada para a parceira faz o insert/update **dela** falhar (42501) em
vez de vazar (ver `testes/sql/agencias-etapa3-dono.test.sql`). Os de `clientes` foram tratados na `zzz410`:
`_clientes_separar_interno` (BEFORE INSERT/UPDATE, grava `clientes_interno` do `new.id` antes de a linha existir) voltou
para o postgres com o motivo "gatilho que grava só a linha do próprio cliente" e uma guarda (com sessão, `new.id` que já
é cliente de outra agência = 42501; sem ela, `insert ... on conflict do nothing` com o id de um cliente da B7 reescreveria
o `clientes_interno` dela); `zz_auditar_cliente` (grava na `auditoria` da B7) ganhou `WHEN (old.agencia_id = B7)` —
exclusão de cliente de parceira não é auditada (a auditoria é da B7). Gatilho novo que grava em outra tabela: ou a
linha é de um cliente da mesma agência (passa na camada), ou `WHEN` B7, ou exceção com motivo e guarda.

O que o postgres não pode repassar ao `agencias_dono` sai em `public.agencias_dono_negados()` (só nomes); função que
cita um desses objetos fica do postgres ("privilégio que o postgres não repassa").

**O `agencias_dono` não tem USAGE no esquema `auth`** (no banco real o `auth` é do `supabase_admin` e o postgres não tem
grant option: o `grant` só avisaria "no privileges were granted"). Corpo de função que rode como `agencias_dono` — dele,
ou invoker que ele chama, inclusive gatilho — e cite `auth.uid()` falha com 42501 "permission denied for schema auth"
(para todo mundo, a B7 inclusive). Por isso:
- código novo do `agencias_dono` lê o usuário por **`public.agencias_uid()`** (do postgres, `security definer`,
  `search_path = ''`, só o `agencias_dono` executa; devolve o mesmo que `auth.uid()`);
- `security definer` existente (dono postgres ou `agencias_dono`) cujo único `auth.*` é `auth.uid()`: a `zzz409` troca
  o token por `(select public.agencias_uid())` (substituição conferida: a definição só muda nesses tokens) e ela vira do
  `agencias_dono` como as outras. Se `auth.uid()` aparece dentro de literal (`'...'`) ou depois de `execute`/`format`
  no mesmo comando (SQL dinâmico; comentários não contam), não troca: fica do postgres com motivo
  **`usa auth.* (auth.uid() em texto ou perto de execute/format)`** (o ensaio lista em `reescrita_pulada_dinamica`);
- **migração de remendo depois da `zzz409`**: quem ancora no texto do corpo de uma função (replace conferido) tem de
  ancorar em `(select public.agencias_uid())`, não em `auth.uid()` — a definição no ar já foi trocada e a âncora
  antiga não acha nada. Código novo escreve `public.agencias_uid()` direto;
- **`zzz409` de novo depois da `zzz411`** (convergente, pela leitura do código — não há teste dessa ordem): não sobra
  `auth.uid()` para trocar; as exceções são recalculadas — as liberadas da `zzz411` (`agencias_funcoes_sem_guarda`)
  ficam do postgres como `liberada sem guarda`, e as que leem por `agencias_uid()` seguem do `agencias_dono`;
- a que cita outro `auth.*` (ou chama uma invoker que cita — invoker não é trocada: roda como quem chama, que tem USAGE
  em `auth` e não executa `agencias_uid`) fica do postgres, motivo **`usa auth.*`** — roda sem a camada; o isolamento
  dela vem da guarda (`exige_nao_parceira`) e do marcador da verificação. O ensaio lista as duas (`diag_auth`);
- políticas continuam com `(select auth.uid())`: a expressão guarda o OID da função e não busca o nome no esquema;
- a verificação acusa função do `agencias_dono` (ou invoker que ela chama) que cite `auth.` ou esquema sem USAGE dele, e
  uma sonda lê `clientes` e uma tabela com cliente como `agencias_dono`, sem e com sessão (erro = vermelho). Os testes
  locais desfazem o grant em `auth` (`testes/sql/esbocos-auth.sql`) para reproduzir o banco real.

---

**Mudanças de acesso da etapa 3 para a parceira (explicar antes do merge):**
- `zz_trava_exclusao_cliente` (gatilho de `clientes`, `_clientes_trava_exclusao` → `limite_admin`): ganha
  `WHEN (old.agencia_id = B7)` (`zzz410`, seção 8). Cliente da B7: exatamente como antes (a trava do super admin sobre
  os admins da B7 continua). Cliente da parceira: não passa por essa trava — antes a guarda de `limite_admin` dava 42501
  e a parceira não conseguia excluir o próprio cliente. Ela continua só alcançando os clientes dela (`agencia_camada`), e
  a tela dela já não consulta `limite_admin`.
- `exigir_nivel(text, integer)`, `_posso_gerir_cliente(uuid)` e `meu_papel_cliente(uuid)`: sem a guarda
  `exige_nao_parceira` e em `agencias_funcoes_sem_guarda` (`zzz410`, seção 11b — era a 2c da `zzz411`; a verificação
  da `zzz410` já passa por `exigir_nivel` ao excluir o cliente da parceira). As três só olham QUEM CHAMA (o nível dele no
  módulo — por agência desde a `zzz402` —, se é admin/dono do cliente, o papel dele no cliente) e devolvem void/booleano/
  papel. Sem isso, o gatilho `zz_trava_nivel` recusava a parceira ao gravar o próprio cliente e a Equipe do portal da
  parceira (RPC liberada) dava 42501. As 80 RPCs que chamam `exigir_nivel` continuam com a guarda delas: a parceira não
  passa a chamar nenhuma.
- `em_silencio(uuid, timestamptz)` e `silencio_de(uuid)` (o gatilho `notif_silencio` consulta o silêncio do
  DESTINATÁRIO quando o portal da parceira avisa a B7): sem a guarda e **sem EXECUTE para public/anon/authenticated**
  (`zzz411`, 2d) — eram internas (a tela não as chama; a `migration_horario_silencio` já as fechava) e ninguém de fora,
  nem a parceira, passa a consultar o silêncio da equipe da B7. Para a B7 nada muda (gatilho, rotina e funções do servidor
  as chamam como dono). `_silencio_valido(jsonb)` (só valida o json recebido), se tiver a guarda, perde-a e vai para
  `agencias_funcoes_sem_guarda`. Invoker que as chame faria a migração voltar.
- `_cliente_avisar_b7`: o 6º argumento de `_acesso_notificar` (a chave de `eventos_dominio`, NOT NULL) passa de null a um
  uuid novo por aviso — antes todo aviso de mudança de papel dava 23502 (também na B7).

## O que `agencias_verificar()` confere

Chamada como postgres pelo passo "Verificar isolamento das agências" do workflow `sql` (e no fim do
ensaio). Devolve `{"ok": true, …}` ou `{"erro": [nomes], …}` — só nomes de objetos e contagens.

1. **Estrutura:** toda tabela de `public` com RLS e `agencia_camada` restritiva; `storage.objects`
   com `agencia_camada`; toda view de dono com o marcador (`minha_sessao` só-de-quem-chama fica de
   fora); toda função alvo com a guarda — sem guarda é **erro**, salvo se listada em
   `agencias_funcoes_sem_guarda` (`sem_guarda_aceitas`).
2. **Leitura de verdade**, num bloco sempre desfeito: cria a agência `P_VERIF`, um admin e um cliente
   dela, conta cada tabela/view/matview de `public` e `storage.objects` como esse admin e exige que
   ele veja só o que a `P_VERIF` criou. Depois cria um admin da B7 e exige que ele não veja nenhum
   cliente/perfil de parceira. `paridade_b7` é só informativa.
3. **Dono (zzz409):** estrutura (security definer do postgres fora das exceções; fecho do `agencias_dono`; tabela
   com RLS sem `agencias_dono_tudo`); **marcador**: o cliente da `P_VERIF` se chama `zzverif-<8 hex>` e ganha uma
   linha em cada tabela com cliente que aceite só o `client_id`; cada função de `agencias_funcoes_marcador` (sem
   argumento ou só data/mês) é chamada como o admin da B7 e não pode devolver o marcador nem o uuid do cliente (erro
   na chamada = "pulada"); e uma passada como `agencias_dono` **sem sessão**: toda relação lê sem erro e nenhuma linha
   de cliente de parceira aparece. Saída `dono: {trocadas, excecoes, negados, marcador_chamadas, marcador_puladas, …}`.
4. **zzz410:** view de dono com cliente sem `'/* agencias modulo */'` é erro; no bloco desfeito, o admin da `P_VERIF`
   exclui um cliente novo dela (`parceira_exclui_cliente`: booleano, e `parceira_exclui_cliente_sqlstate` só com o
   SQLSTATE se falhar) — falso é erro (prova os gatilhos de exclusão que só existem no banco real); se a P_VERIF não
   pôde ser criada, a prova não roda e também é erro.

---

## Ensaio no banco real (antes do merge)

**Actions → ensaio-agencias → Run workflow** (o workflow precisa estar na `main` para aparecer). Manda
`zzz396..zzz412` numa transação só (REPEATABLE READ, como o aplicador), que termina em
`raise exception 'ENSAIO: <json>'`: tudo é desfeito e nada fica no banco. Limites: `statement_timeout` 90 s,
`lock_timeout` 5 s, curl 330 s; usa o mesmo grupo de concorrência do `sql` (nunca roda junto com uma aplicação).
O log mostra contagens, nomes (`nome(args)`), o resultado da verificação, `isolamento` (a verificação logo
depois de cada uma das `zzz409..zzz412`, por arquivo: ok/ms ou n e itens de erro — uns 30 s cada no banco real),
`tempos` (ms por arquivo e da verificação), `dono.marcador_lentas` (as 10 funções do marcador mais lentas, em ms: custo do RLS dentro das
definer), `dono.dinamicas` (nomes das funções do `agencias_dono` com `execute` ou que citam `cron.`/`net.`/`vault.`:
triagem — confira se cada uma ainda funciona sem ignorar o RLS) e `clientes_b7` (clientes da B7, contando os
excluídos: o tamanho do `.in(idsB7)` das funções). Depois, um segundo passo roda a verificação de hoje pelo
aplicador (`aplicar-sql.sh --verificar`, em repeatable read), do jeito que o `sql` roda. Teste local:
`bash testes/sql/agencias.sh`.

Desde 17/12/2026 o ensaio **pula as já registradas** em `public.b7_migracoes` (lido dentro da transação, como o
aplicador), e o log diz quais (`puladas`): o banco real tem o texto de quando cada uma foi aplicada, não o de hoje.
Precisa do psql (`\gset`/`\if`), então só roda pela conexão direta (`SUPABASE_DB_URL`). Antes disso ele reaplicava
`zzz396..` com o texto do repositório e ficou verde com uma `zzz401` que o banco real não tinha.

Se o ensaio mostrar funções puladas (`nomes_quebradas`) ou sem guarda, decida antes do merge: corrigir
a função ou pô-la em `agencias_funcoes_sem_guarda` numa `zzz402` que vai no mesmo merge — senão a
verificação fica vermelha e o site/funções não publicam.

---

## Runbook

**Merge fora de pico.** A `zzz396`/`zzz397` pegam lock exclusivo em ~155 tabelas (por poucos
segundos; `lock_timeout` 5 s — se não conseguir o lock, a migração falha e volta inteira).

**Etapa 3 (zzz409..zzz412): a B7 para durante cada passo.** A `zzz409` e a `zzz410` refazem políticas e trocam o
dono das funções: pegam ACCESS EXCLUSIVE em toda tabela com cliente (e nas funções), e esses locks ficam presos até o
fim da transação — que inclui `agencias_exigir_isolamento()`, ou seja, a `agencias_verificar()` inteira. Enquanto
isso, toda leitura/escrita dessas tabelas espera (a B7 e o portal "congelam"). Queda esperada por passo = `tempos.zzzNNN`
+ `tempos.verificar` do log do ensaio (a `zzz411`/`zzz412` também rodam a verificação no fim). Antes do merge:
- rode o ensaio e anote esses números; a verificação (`tempos.verificar`) precisa ficar **bem abaixo de 90 s**
  (o `statement_timeout` do ensaio; acima de ~30 s, pare e otimize antes — veja `dono.marcador_lentas`);
- faça o merge numa **janela calma combinada** (ex.: depois das 22 h, sem gravação/entrega em andamento, com o Yury
  avisado), nunca em horário de uso;
- se o lock não vier em 5 s (alguém segurando a tabela), o passo falha e volta inteiro — veja o item abaixo.

**O job `sql` falhou no meio.** Cada `zzz` é uma transação: o que passou está registrado em
`public.b7_migracoes`, o que falhou voltou inteiro e as seguintes não rodaram. Veja a 1ª linha do erro
no log, corrija a causa e aplique as que faltam **uma por vez, em ordem**: Actions → **sql** → Run
workflow → `supabase/sql/zzz39N_….sql`. O passo de verificação fica vermelho até a `zzz401` existir
(é o esperado). Com a `zzz401` aplicada e a verificação verde, rode de novo os workflows **Site** e
**funções** (Actions → Run workflow), que não publicaram.

**Um arquivo depois do primeiro falhou (ex.: a `zzz410` passou e a `zzz411` falhou).** As anteriores ficam (estão em
`b7_migracoes`), a que falhou e as seguintes não. Corrija a causa e reaplique **a que falhou e cada uma das seguintes,
uma por vez, em ordem**: Actions → **sql** → Run workflow → `supabase/sql/zzz40N_….sql` (o passo de verificação desse
run precisa ficar verde). Depois rode **os dois** de novo, nesta ordem: Actions → **funcoes** → Run workflow e, com ele
verde, Actions → **Site** → Run workflow — os dois pararam no merge (esperam o banco) e não publicaram.

**Deploy manual depois do merge: `b7-arte` e `oportunidades-sync`.** Essas duas Edge Functions mudaram na etapa 3
(leem só clientes da B7 / recusam parceira) mas **não saem pelo workflow `funcoes`** (não estão no `funcoes.yml`;
foram publicadas à mão até hoje). Depois do merge — com o `sql` e o `funcoes` verdes — publique as duas à mão, do
repositório já na `main` atualizada:
```
supabase functions deploy b7-arte --project-ref rartcafydsaocdzshqcx
supabase functions deploy oportunidades-sync --project-ref rartcafydsaocdzshqcx
```
Antes, confira no painel (Supabase → Edge Functions → a função → Details) se "Verify JWT" está desligado: se estiver,
acrescente `--no-verify-jwt` ao comando dela (publicar com a opção diferente da atual muda quem consegue chamá-la).
Até esse deploy, as duas continuam com o código antigo (que lê dados da B7 sem filtro de agência; sem parceira com
dado cadastrado, nada muda para a B7).

**Destrava de emergência** — `supabase/sql/agencias-emergencia.sql` (não é migração; nunca roda
sozinho). Só se a camada estiver atrapalhando a B7 ou o portal (ex.: admin da B7 recebendo 42501 numa
RPC, tela vazia que antes tinha dados) e uma correção por migração não puder esperar, **e com o OK do
Yury**. Supabase → SQL Editor → New query → cole o arquivo inteiro → Run. Ele tira a `agencia_camada`
(tabelas e storage), as linhas de guarda das funções e o embrulho das views (view que não der para
desembrulhar fica embrulhada, o que é seguro para a B7); `agencia_legado` sai só onde é a única
política (e o RLS volta a ficar desligado, como antes). Não mexe em `agencias`, `agencia_id`, nos
ajudantes, em `sou_admin_pleno` nem na `agencias_verificar()`. Se houver agência parceira cadastrada,
ele para (a parceira passaria a ver dados da B7) — só com decisão explícita descomente a linha
`set local agencias.emergencia_com_parceiras = 'sim';`. Depois dele a verificação fica vermelha até
uma migração nova (número novo) repor a camada. Teste: `bash testes/sql/agencias.sh`.

---

## Regra para migrações novas (zzz402 em diante)

**Migração que já está na `main` é imutável.** O aplicador roda cada `zzz` uma vez e nunca de novo depois de
registrada em `b7_migracoes`; mudar o texto depois não muda o banco real, só os testes e o ensaio (que passam a provar
um banco que não existe). Correção vai numa `zzz` nova, ou numa seção no topo da próxima ainda não aplicada que
conserte a definição que está no ar (como a seção 0 da `zzz410` faz com o que o #302 mudou na `zzz401`). O job
`zzz-imutaveis` (testes.yml, em PR) falha quando o PR muda, apaga ou renomeia uma `zzz` que já existe na base; se ela
está na `main` mas comprovadamente ainda NÃO foi aplicada no banco real, declare num commit do PR a linha
`Zzz-Editado: <arquivo>`. O `testes/sql/agencias.sh` monta também um banco como o real (`testes/sql/zzz401-producao.sql`,
o texto da `zzz401` de antes do #302) e confere que as não registradas aplicam sobre ele.

**Da zzz402 em diante, sem `begin`/`commit` próprios; o aplicador envolve e verifica na mesma
transação.** O `aplicar-sql.sh` manda `begin; <arquivo>; <agencias_exigir_isolamento() se a função
existir>; commit;` numa consulta só — a existência é conferida depois do arquivo, então a própria `zzz402`
(que cria a função) já é verificada. Se a verificação falhar,
a migração inteira volta — nada vaza e nada fica registrado em `b7_migracoes`. É recusado antes de
rodar (`::error::`) o arquivo com `begin;`, `commit;`, `rollback;` ou `start transaction;` sozinho na
linha (com `;`, sem diferenciar maiúsculas), ou com `; commit;`/`; rollback;` na mesma linha. O `begin`
de função plpgsql (sem `;`) e o `end;` do corpo da função são normais e passam. A `zzz401` e anteriores continuam como eram.

**Rodar de novo a `zzz397`, a `zzz400` ou a `zzz409` à mão desfaz o termo do módulo da `zzz410`** na `agencia_camada`
(e a pasta de logos da parceira em `storage.objects`): rode a `zzz410` de novo logo depois (a ordem certa é sempre
`zzz402`, `zzz409`, `zzz410`).

**Rodar de novo a `zzz397`, a `zzz400` ou a `zzz401` à mão desfaz o que a `zzz409` mudou nelas** (os ramos do
`agencias_dono` na `agencia_camada`, a camada de `storage.objects` para o `agencias_dono` e as partes do dono em
`agencias_verificar()`): rode a `zzz402` e a `zzz409` de novo logo depois.

**Rodar de novo a `zzz397` ou a `zzz401` à mão desfaz o que a `zzz402` mudou nelas** (a `agencia_camada` de
`sistema_config` com as chaves liberadas e a contagem da parceira em `agencias_verificar()`): rode a `zzz402` de novo logo depois.
