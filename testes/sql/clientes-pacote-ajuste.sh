#!/usr/bin/env bash
# Testa a zzz405 (update em clientes sem EXECUTE em _pacote_valido) num Postgres 16 local.
set -euo pipefail
cd "$(dirname "$0")/../.."
BIN=/usr/lib/postgresql/16/bin; DIR=$(mktemp -d); PORTA=55442
if [ "$(id -u)" = 0 ]; then chown postgres "$DIR"; SU="su postgres -s /bin/bash -c"; else SU="bash -c"; fi
trap '$SU "$BIN/pg_ctl -D $DIR/d -m immediate stop" >/dev/null 2>&1 || true; rm -rf "$DIR"' EXIT
$SU "$BIN/initdb -D $DIR/d -A trust -U postgres >/dev/null"
$SU "$BIN/pg_ctl -D $DIR/d -o '-p $PORTA -k $DIR -c listen_addresses=' -l $DIR/log -w start >/dev/null"
P() { PGOPTIONS=--client-min-messages=warning psql -h "$DIR" -p $PORTA -U postgres -d postgres -v ON_ERROR_STOP=1 -q "$@"; }
P <<'SQL'
create role anon; create role authenticated;
create table public.clientes (id uuid primary key, nome text, servico text default 'ativo', pacote_id uuid, pacote_ajuste jsonb);
grant select, update on public.clientes to authenticated;
-- como no ar: _pacote_valido sem EXECUTE para quem está logado
create function public._pacote_valido(itens jsonb) returns boolean language sql immutable as $$
  select jsonb_typeof(itens) = 'array' and jsonb_array_length(itens) between 1 and 12 $$;
revoke execute on function public._pacote_valido(jsonb) from public;
-- a versão da zzz389 (o IF de uma linha só)
create function public._clientes_pacote_ajuste() returns trigger language plpgsql set search_path to 'public' as $$
begin
  if new.pacote_ajuste is not null and new.pacote_ajuste is distinct from old.pacote_ajuste and not public._pacote_valido(new.pacote_ajuste) then
    raise exception 'O ajuste do pacote está inválido: use de 1 a 120 conteúdos no mês.';
  end if;
  return new;
end $$;
create trigger clientes_pacote_ajuste before update on public.clientes for each row execute function public._clientes_pacote_ajuste();
insert into public.clientes (id, nome, pacote_id) values ('00000000-0000-0000-0000-00000000000a', 'A', '00000000-0000-0000-0000-0000000000f1');
SQL
# antes da zzz405: o app (authenticated) não consegue desativar
if P -c "set role authenticated; update public.clientes set servico = 'pausado' where id = '00000000-0000-0000-0000-00000000000a';" 2>/dev/null; then
  echo "FALHOU: o cenário de antes deveria reproduzir o 42501"; exit 1; fi
P -f supabase/sql/zzz405_clientes_pacote_ajuste.sql
P -f supabase/sql/zzz405_clientes_pacote_ajuste.sql   # idempotente
P <<'SQL'
do $$ begin
  -- 1) como o app: desativar e reativar passam
  set local role authenticated;
  update public.clientes set servico = 'pausado' where id = '00000000-0000-0000-0000-00000000000a';
  update public.clientes set servico = 'ativo', nome = 'A2' where id = '00000000-0000-0000-0000-00000000000a';
  reset role;
  if (select servico from public.clientes) <> 'ativo' then raise exception 'FALHOU: não gravou'; end if;
  -- 2) como o dono (o caminho da RPC): ajuste inválido continua recusado, válido passa
  begin update public.clientes set pacote_ajuste = '{}'::jsonb; raise exception 'FALHOU: aceitou ajuste inválido';
  exception when raise_exception then if sqlerrm not like 'O ajuste do pacote está inválido%' then raise; end if; end;
  update public.clientes set pacote_ajuste = '[{"tipo":"Reel","qtd":4}]'::jsonb;
  -- 3) trocar o pacote descarta o ajuste antigo; tirar o pacote zera o ajuste
  update public.clientes set pacote_id = '00000000-0000-0000-0000-0000000000f2';
  if (select pacote_ajuste from public.clientes) is not null then raise exception 'FALHOU: não descartou o ajuste'; end if;
end $$;
SQL
echo "OK: zzz405 passou (aplicada 2×): o app desativa/edita sem EXECUTE em _pacote_valido; a validação do ajuste continua"
