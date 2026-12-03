# Agências parceiras — regras para migrações novas

As migrações `zzz396` a `zzz401` separam os dados da B7 dos dados de cada agência parceira:
**a B7 nunca vê dado de parceira e a parceira nunca vê dado da B7.** Para a B7, o portal e `anon`
nada mudou. Essa separação só se mantém se toda migração nova seguir as três regras abaixo. A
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
| `zzz403_encerrar_sessoes.sql` | `auth_encerrar_sessoes(uuid[])`: apaga `auth.sessions` e `auth.refresh_tokens` das pessoas dadas (só `service_role`; usada pelo `b7-auth`, que antes chamava `signOut` com o id e não derrubava nada) |

---

## Regra 1 — toda tabela nova em `public` tem RLS e a `agencia_camada`

A `agencia_camada` é **restritiva**: só estreita o que as políticas normais da tabela já liberam.
Crie as políticas normais da tabela como sempre e acrescente a camada no mesmo arquivo.

Tabela com coluna de cliente (`client_id` uuid — ou `cliente_id`, troque o nome nos quatro lugares):

```sql
alter table public.minha_tabela enable row level security;
drop policy if exists agencia_camada on public.minha_tabela;
create policy agencia_camada on public.minha_tabela as restrictive for all to public
  using ((select public.agencia_livre()) or client_id in (select public.clientes_da_minha_agencia())
         or ((select not public.sou_parceira()) and (client_id is null or public.cliente_orfao(client_id))))
  with check ((select public.agencia_livre()) or client_id in (select public.clientes_da_minha_agencia())
         or ((select not public.sou_parceira()) and (client_id is null or public.cliente_orfao(client_id))));
```

Tabela sem coluna de cliente:

```sql
alter table public.minha_tabela enable row level security;
drop policy if exists agencia_camada on public.minha_tabela;
create policy agencia_camada on public.minha_tabela as restrictive for all to public
  using ((select not public.sou_parceira()))
  with check ((select not public.sou_parceira()));
```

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

---

## Ensaio no banco real (antes do merge)

**Actions → ensaio-agencias → Run workflow** (o workflow precisa estar na `main` para aparecer). Manda
`zzz396..zzz401` numa transação só, que termina em `raise exception 'ENSAIO: <json>'`: tudo é desfeito
e nada fica no banco. Limites: `statement_timeout` 90 s, `lock_timeout` 5 s, curl 150 s; usa o mesmo
grupo de concorrência do `sql` (nunca roda junto com uma aplicação). O log mostra contagens, nomes
(`nome(args)`), o resultado da verificação e `tempos` (ms por arquivo e da verificação). Teste local:
`bash testes/sql/agencias.sh`.

Se o ensaio mostrar funções puladas (`nomes_quebradas`) ou sem guarda, decida antes do merge: corrigir
a função ou pô-la em `agencias_funcoes_sem_guarda` numa `zzz402` que vai no mesmo merge — senão a
verificação fica vermelha e o site/funções não publicam.

---

## Runbook

**Merge fora de pico.** A `zzz396`/`zzz397` pegam lock exclusivo em ~155 tabelas (por poucos
segundos; `lock_timeout` 5 s — se não conseguir o lock, a migração falha e volta inteira).

**O job `sql` falhou no meio.** Cada `zzz` é uma transação: o que passou está registrado em
`public.b7_migracoes`, o que falhou voltou inteiro e as seguintes não rodaram. Veja a 1ª linha do erro
no log, corrija a causa e aplique as que faltam **uma por vez, em ordem**: Actions → **sql** → Run
workflow → `supabase/sql/zzz39N_….sql`. O passo de verificação fica vermelho até a `zzz401` existir
(é o esperado). Com a `zzz401` aplicada e a verificação verde, rode de novo os workflows **Site** e
**funções** (Actions → Run workflow), que não publicaram.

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

**Da zzz402 em diante, sem `begin`/`commit` próprios; o aplicador envolve e verifica na mesma
transação.** O `aplicar-sql.sh` manda `begin; <arquivo>; <agencias_exigir_isolamento() se a função
existir>; commit;` numa consulta só — a existência é conferida depois do arquivo, então a própria `zzz402`
(que cria a função) já é verificada. Se a verificação falhar,
a migração inteira volta — nada vaza e nada fica registrado em `b7_migracoes`. É recusado antes de
rodar (`::error::`) o arquivo com `begin;`, `commit;`, `rollback;` ou `start transaction;` sozinho na
linha (com `;`, sem diferenciar maiúsculas), ou com `; commit;`/`; rollback;` na mesma linha. O `begin`
de função plpgsql (sem `;`) e o `end;` do corpo da função são normais e passam. A `zzz401` e anteriores continuam como eram.

**Rodar de novo a `zzz397` ou a `zzz401` à mão desfaz o que a `zzz402` mudou nelas** (a `agencia_camada` de
`sistema_config` com as chaves liberadas e a contagem da parceira em `agencias_verificar()`): rode a `zzz402` de novo logo depois.
