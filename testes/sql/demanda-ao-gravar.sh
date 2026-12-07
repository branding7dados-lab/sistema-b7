#!/usr/bin/env bash
# Testa a zzz406, a zzz407 e a zzz408 (marcar item como gravado gera a demanda de edição) num Postgres 16 local, com esboços
# do que já existe no banco (video_criar_demanda, video_gerar_demandas_de_itens, _video_proximo_codigo_gravacao).
set -euo pipefail
cd "$(dirname "$0")/../.."
BIN=/usr/lib/postgresql/16/bin; DIR=$(mktemp -d); PORTA=55443
if [ "$(id -u)" = 0 ]; then chown postgres "$DIR"; SU="su postgres -s /bin/bash -c"; else SU="bash -c"; fi
trap '$SU "$BIN/pg_ctl -D $DIR/d -m immediate stop" >/dev/null 2>&1 || true; rm -rf "$DIR"' EXIT
$SU "$BIN/initdb -D $DIR/d -A trust -U postgres >/dev/null"
$SU "$BIN/pg_ctl -D $DIR/d -o '-p $PORTA -k $DIR -c listen_addresses=' -l $DIR/log -w start >/dev/null"
P() { PGOPTIONS=--client-min-messages=warning psql -h "$DIR" -p $PORTA -U postgres -d postgres -v ON_ERROR_STOP=1 -q "$@"; }
P <<'SQL'
create role anon; create role authenticated;
create table public.gravacoes (id uuid primary key, client_id uuid, data_gravacao date, deleted_at timestamptz, videomaker_id uuid);
create function public.eh_videomaker_elegivel(p uuid) returns boolean language sql as $$ select p is not null $$;
create table public.roteiros (id uuid primary key, titulo text);
create table public.gravacao_itens (id uuid primary key, gravacao_id uuid, tipo text, roteiro_id uuid, titulo text, url text,
  observacao text, conteudo_id uuid, gravado boolean default false, removido_em timestamptz);
create table public.demandas_edicao (id uuid primary key default gen_random_uuid(), client_id uuid, gravacao_id uuid, titulo text, codigo text,
  roteiro_id uuid, gravacao_item_id uuid, videomaker_id uuid, editing_status text default 'pendente', deleted_at timestamptz, updated_at timestamptz);
create table public.demandas_edicao_roteiros (demanda_id uuid, roteiro_id uuid);
create table public.trava (falhar boolean);  insert into public.trava values (false);
create function public._video_proximo_codigo_gravacao(g uuid) returns text language sql as $$ select 'GR-' || (select count(*) + 1 from public.demandas_edicao) $$;
create function public.video_criar_demanda(p_client_id uuid, p_titulo text, p_codigo text default '', p_competencia_ano int default null,
  p_competencia_mes int default null, p_gravacao_id uuid default null, p_videomaker_id uuid default null, p_pacote text default '',
  p_prazo date default null, p_observacoes text default '', p_prioridade text default 'normal', p_roteiro_id uuid default null,
  p_roteiro_ids uuid[] default null) returns uuid language plpgsql as $$
declare n uuid; begin
  if (select falhar from public.trava) then raise exception 'Só a equipe cria demandas de edição.' using errcode = '42501'; end if;
  insert into public.demandas_edicao (client_id, gravacao_id, titulo, codigo, roteiro_id, videomaker_id) values (p_client_id, p_gravacao_id, p_titulo, p_codigo, p_roteiro_id, p_videomaker_id) returning id into n;
  if p_roteiro_id is not null then insert into public.demandas_edicao_roteiros values (n, p_roteiro_id); end if;
  return n; end $$;
create function public.video_gerar_demandas_de_itens(p_gravacao_id uuid, p_item_ids uuid[], p_videomaker_id uuid default null, p_prazo date default null)
  returns table(item_id uuid, demanda_id uuid, codigo text, ja_existia boolean) language plpgsql as $$
declare iid uuid; ex uuid; n uuid; it public.gravacao_itens%rowtype; begin
  foreach iid in array p_item_ids loop
    select * into it from public.gravacao_itens where id = iid and tipo <> 'roteiro'; if not found then continue; end if;
    select d.id into ex from public.demandas_edicao d where d.gravacao_item_id = iid and d.deleted_at is null and d.editing_status <> 'descartado' limit 1;
    if ex is not null then item_id := iid; demanda_id := ex; ja_existia := true; return next; continue; end if;
    insert into public.demandas_edicao (client_id, gravacao_id, titulo, gravacao_item_id, videomaker_id) select g.client_id, g.id, coalesce(it.titulo, 'Trend'), iid, p_videomaker_id
      from public.gravacoes g where g.id = p_gravacao_id returning id into n;
    item_id := iid; demanda_id := n; ja_existia := false; return next;
  end loop; end $$;
insert into public.gravacoes values ('00000000-0000-0000-0000-0000000000a1', '00000000-0000-0000-0000-00000000000c', '2026-12-07', null);
insert into public.roteiros values ('00000000-0000-0000-0000-0000000000f1', 'Implante sem dor') on conflict do nothing;
SQL
P -f supabase/sql/zzz406_demanda_ao_gravar.sql
P -f supabase/sql/zzz406_demanda_ao_gravar.sql   # idempotente
# zzz407: o que a zzz406 já gerou sem editor recebe o videomaker da gravação
P <<'SQL2'
insert into public.gravacao_itens (id, gravacao_id, tipo, titulo) values ('00000000-0000-0000-0000-0000000000c9', '00000000-0000-0000-0000-0000000000a1', 'referencia', 'Antiga');
update public.gravacao_itens set gravado = true where id = '00000000-0000-0000-0000-0000000000c9';
update public.gravacoes set videomaker_id = '00000000-0000-0000-0000-0000000000e1';
SQL2
P -f supabase/sql/zzz407_demanda_ao_gravar_videomaker.sql
P -f supabase/sql/zzz407_demanda_ao_gravar_videomaker.sql   # idempotente
P -c "do \$\$ begin if (select videomaker_id from public.demandas_edicao where gravacao_item_id = '00000000-0000-0000-0000-0000000000c9') is distinct from '00000000-0000-0000-0000-0000000000e1' then raise exception 'FALHOU zzz407: a antiga não recebeu o videomaker'; end if; end \$\$;"
# zzz408: volta a nascer sem editor; a que a zzz407 atribuiu (intocada) volta a ficar sem editor
P -f supabase/sql/zzz408_demanda_ao_gravar_sem_editor.sql
P -f supabase/sql/zzz408_demanda_ao_gravar_sem_editor.sql   # idempotente
P -c "do \$\$ begin if (select videomaker_id from public.demandas_edicao where gravacao_item_id = '00000000-0000-0000-0000-0000000000c9') is not null then raise exception 'FALHOU zzz408: a antiga continuou com editor'; end if; end \$\$;"

P <<'SQL'
insert into public.gravacao_itens (id, gravacao_id, tipo, roteiro_id, titulo, url) values
  ('00000000-0000-0000-0000-0000000000b1', '00000000-0000-0000-0000-0000000000a1', 'roteiro', '00000000-0000-0000-0000-0000000000f1', null, null),
  ('00000000-0000-0000-0000-0000000000b2', '00000000-0000-0000-0000-0000000000a1', 'referencia', null, 'Seu sorriso está pronto para 2027?', 'https://instagram.com/x'),
  ('00000000-0000-0000-0000-0000000000b3', '00000000-0000-0000-0000-0000000000a1', 'referencia', null, 'Antes x Depois', null);
do $$ declare n int; begin
  -- 1) roteiro marcado → 1 demanda, com o título do roteiro, ligada ao item e SEM editor (zzz408: a coordenação define depois)
  update public.gravacao_itens set gravado = true where id = '00000000-0000-0000-0000-0000000000b1';
  if (select count(*) from public.demandas_edicao where roteiro_id is not null and titulo = 'Implante sem dor' and criada_ao_gravar and deleted_at is null
        and videomaker_id is null) <> 1 then raise exception 'FALHOU 1: roteiro'; end if;
  -- 2) trend marcada → 1 demanda
  update public.gravacao_itens set gravado = true where id = '00000000-0000-0000-0000-0000000000b2';
  if (select count(*) from public.demandas_edicao where gravacao_item_id = '00000000-0000-0000-0000-0000000000b2' and criada_ao_gravar and deleted_at is null) <> 1 then raise exception 'FALHOU 2: trend'; end if;
  -- 3) desmarcou a trend com a demanda intocada → a demanda sai; marcou de novo → volta uma só
  update public.gravacao_itens set gravado = false where id = '00000000-0000-0000-0000-0000000000b2';
  if exists (select 1 from public.demandas_edicao where gravacao_item_id = '00000000-0000-0000-0000-0000000000b2' and deleted_at is null) then raise exception 'FALHOU 3a: não retirou'; end if;
  update public.gravacao_itens set gravado = true where id = '00000000-0000-0000-0000-0000000000b2';
  if (select count(*) from public.demandas_edicao where gravacao_item_id = '00000000-0000-0000-0000-0000000000b2' and deleted_at is null) <> 1 then raise exception 'FALHOU 3b'; end if;
  -- 4) roteiro: desmarcar e marcar de novo não duplica; com editor atribuído, desmarcar NÃO retira
  update public.demandas_edicao set videomaker_id = gen_random_uuid() where roteiro_id is not null;
  update public.gravacao_itens set gravado = false where id = '00000000-0000-0000-0000-0000000000b1';
  update public.gravacao_itens set gravado = true where id = '00000000-0000-0000-0000-0000000000b1';
  if (select count(*) from public.demandas_edicao where roteiro_id is not null and deleted_at is null) <> 1 then raise exception 'FALHOU 4'; end if;
  -- 5) quem marca não pode criar demanda: a marcação vale igual, sem demanda
  update public.trava set falhar = true;
  insert into public.roteiros values ('00000000-0000-0000-0000-0000000000f2', 'Canal');
  insert into public.gravacao_itens (id, gravacao_id, tipo, roteiro_id) values ('00000000-0000-0000-0000-0000000000b4', '00000000-0000-0000-0000-0000000000a1', 'roteiro', '00000000-0000-0000-0000-0000000000f2');
  update public.gravacao_itens set gravado = true where id = '00000000-0000-0000-0000-0000000000b4';
  if not (select gravado from public.gravacao_itens where id = '00000000-0000-0000-0000-0000000000b4') then raise exception 'FALHOU 5a: não marcou'; end if;
  if exists (select 1 from public.demandas_edicao where roteiro_id = '00000000-0000-0000-0000-0000000000f2') then raise exception 'FALHOU 5b'; end if;
end $$;
SQL
echo "OK: zzz406, zzz407 e zzz408 passaram (aplicadas 2×): a demanda nasce sem editor (a zzz407 desfeita),: roteiro e trend geram demanda ao marcar, desmarcar retira a intocada, sem duplicar, e a marcação nunca trava"
