#!/usr/bin/env bash
# Testa a zzz404 (excluir cliente com gravações que têm roteiros) num Postgres 16 local.
set -euo pipefail
cd "$(dirname "$0")/../.."
BIN=/usr/lib/postgresql/16/bin; DIR=$(mktemp -d); PORTA=55441
if [ "$(id -u)" = 0 ]; then chown postgres "$DIR"; SU="su postgres -s /bin/bash -c"; else SU="bash -c"; fi
trap '$SU "$BIN/pg_ctl -D $DIR/d -m immediate stop" >/dev/null 2>&1 || true; rm -rf "$DIR"' EXIT
$SU "$BIN/initdb -D $DIR/d -A trust -U postgres >/dev/null"
$SU "$BIN/pg_ctl -D $DIR/d -o '-p $PORTA -k $DIR -c listen_addresses=' -l $DIR/log -w start >/dev/null"
P() { PGOPTIONS=--client-min-messages=warning psql -h "$DIR" -p $PORTA -U postgres -d postgres -v ON_ERROR_STOP=1 -q "$@"; }
P <<'SQL'
create role anon; create role authenticated;
create table public.clientes (id uuid primary key, nome text);
create table public.gravacoes (id uuid primary key, client_id uuid not null references public.clientes(id) on delete cascade);
create table public.roteiros (id uuid primary key, recording_session_id uuid references public.gravacoes(id) on delete cascade, deleted_at timestamptz);
create table public.cenas (id uuid primary key, roteiro_id uuid references public.roteiros(id) on delete cascade);
create function public._gravacao_protege_roteiros() returns trigger language plpgsql as $$ begin return old; end $$;
create trigger gravacao_protege_roteiros before delete on public.gravacoes for each row execute function public._gravacao_protege_roteiros();
SQL
P -f supabase/sql/zzz404_excluir_cliente_cascata.sql
P -f supabase/sql/zzz404_excluir_cliente_cascata.sql   # idempotente
P <<'SQL'
insert into clientes values ('00000000-0000-0000-0000-00000000000a', 'A'), ('00000000-0000-0000-0000-00000000000b', 'B');
insert into gravacoes values ('00000000-0000-0000-0000-0000000000a1', '00000000-0000-0000-0000-00000000000a'),
  ('00000000-0000-0000-0000-0000000000a2', '00000000-0000-0000-0000-00000000000a'),
  ('00000000-0000-0000-0000-0000000000b1', '00000000-0000-0000-0000-00000000000b');
insert into roteiros values ('00000000-0000-0000-0000-000000000a11', '00000000-0000-0000-0000-0000000000a1', null),
  ('00000000-0000-0000-0000-000000000b11', '00000000-0000-0000-0000-0000000000b1', null);
insert into cenas values ('00000000-0000-0000-0000-00000000c011', '00000000-0000-0000-0000-000000000b11');
do $$ begin
  -- 1) gravação sozinha com roteiro: continua protegida
  begin delete from gravacoes where id = '00000000-0000-0000-0000-0000000000a1'; raise exception 'FALHOU: apagou gravação com roteiro';
  exception when sqlstate 'P0001' then if sqlerrm not like 'Esta gravação tem 1 roteiro%' then raise; end if; end;
  -- 2) gravação sozinha sem roteiro: apaga
  delete from gravacoes where id = '00000000-0000-0000-0000-0000000000a2';
  if exists (select 1 from gravacoes where id = '00000000-0000-0000-0000-0000000000a2') then raise exception 'FALHOU: gravação vazia não apagou'; end if;
  -- 3) excluir o cliente B: gravação, roteiro e cena vão junto
  delete from clientes where id = '00000000-0000-0000-0000-00000000000b';
  if exists (select 1 from gravacoes where client_id = '00000000-0000-0000-0000-00000000000b') or exists (select 1 from roteiros where id = '00000000-0000-0000-0000-000000000b11')
     or exists (select 1 from cenas) then raise exception 'FALHOU: cascata incompleta'; end if;
  -- 4) o cliente A e a gravação protegida dele ficaram
  if not exists (select 1 from gravacoes where id = '00000000-0000-0000-0000-0000000000a1') then raise exception 'FALHOU: mexeu no cliente A'; end if;
end $$;
SQL
echo "OK: zzz404 passou (aplicada 2×): gravação com roteiro protegida, cliente exclui em cascata"
