#!/usr/bin/env bash
# Testa .github/publicar/varredura-agencias.sql num Postgres 16 local: esboço do banco real + uma função que lê clientes
# + um cron falso (stub cron.job). Confere os 4 campos, a função de teste, o cron e que nenhum corpo vaza.
set -euo pipefail
cd "$(dirname "$0")/../.."
BIN=/usr/lib/postgresql/16/bin; DIR=$(mktemp -d); PORTA=55442
if [ "$(id -u)" = 0 ]; then chown postgres "$DIR"; SU="su postgres -s /bin/bash -c"; else SU="bash -c"; fi
trap '$SU "$BIN/pg_ctl -D $DIR/d -m immediate stop" >/dev/null 2>&1 || true; rm -rf "$DIR"' EXIT
$SU "$BIN/initdb -D $DIR/d -A trust -U postgres >/dev/null"
$SU "$BIN/pg_ctl -D $DIR/d -o '-p $PORTA -k $DIR -c listen_addresses=' -l $DIR/log -w start >/dev/null"
P() { PGOPTIONS=--client-min-messages=warning psql -h "$DIR" -p $PORTA -U postgres -d postgres -v ON_ERROR_STOP=1 -q "$@"; }
P -f testes/sql/esbocos-agencias.sql >/dev/null
SQL=.github/publicar/varredura-agencias.sql
[ -f "$SQL" ] || { echo "FALHOU: $SQL não existe"; exit 1; }
V() { P -tA -f "$SQL"; }
P -c "create function public.zz_varre_le() returns int language sql security definer as \$\$ select count(*)::int from public.clientes \$\$;
      create function public.zz_varre_guardada() returns int language sql as \$\$ /* agencias */ select count(*)::int from public.clientes \$\$;
      create function public.zz_varre_alheia() returns int language sql as \$\$ select 1 \$\$;
      create procedure public.zz_varre_proc() language sql as \$\$ select count(*) from public.clientes \$\$;
      create function public.zz_varre_trg() returns trigger language plpgsql as \$\$ begin return new; end \$\$;
      create trigger zz_varre_gatilho before update on public.clientes for each row execute function public.zz_varre_trg()"
# sem pg_cron: cron = []
saida=$(V)
python3 - "$saida" <<'PY'
import json, sys
d = json.loads(sys.argv[1])
assert set(d) == {'funcoes', 'cron', 'gatilhos', 'donos'}, d.keys()
assert d['cron'] == [], d['cron']
f = {x['nome']: x for x in d['funcoes']}
assert 'clientes' in f['zz_varre_le']['tabelas'] and f['zz_varre_le']['definer'] and not f['zz_varre_le']['guardada']
assert f['zz_varre_guardada']['guardada']
assert 'zz_varre_alheia' not in f and 'zz_varre_proc' in f
assert {'tabela': 'clientes', 'gatilho': 'zz_varre_gatilho', 'funcao': 'zz_varre_trg'} in d['gatilhos'], d['gatilhos']
assert any(o['funcao'] == 'zz_varre_le()' and o['dono'] == 'postgres' and o['bypassrls'] for o in d['donos']), d['donos']
PY
if printf '%s' "$saida" | grep -qi 'select'; then echo "FALHOU: saída (sem cron) contém trecho de corpo"; exit 1; fi
echo "passou: sem cron, campos, função de teste, gatilhos, donos"
# com cron falso
P -c "create schema cron; create table cron.job (jobid serial, jobname text, command text);
      insert into cron.job (jobname, command) values ('job_teste', 'select public.zz_varre_le(); select zz_varre_guardada()'), ('job_alheio', 'select now()'),
      ('a&b', 'select zz_varre_alheia(), zz_varre_le(); call zz_varre_proc(); do \$\$ begin perform \"zz_varre_guardada\"(); end \$\$')"
saida=$(V)
python3 - "$saida" <<'PY'
import json, sys
d = json.loads(sys.argv[1])
c = {x['job']: x['funcoes'] for x in d['cron']}
assert c == {'job_teste': ['zz_varre_guardada', 'zz_varre_le'], 'job_alheio': [], 'a&b': ['zz_varre_alheia', 'zz_varre_guardada', 'zz_varre_le', 'zz_varre_proc']}, c
PY
echo "passou: cron extraído (só nomes)"
# nenhum trecho de corpo na saída
if printf '%s' "$saida" | grep -qi 'select'; then echo "FALHOU: saída contém trecho de corpo"; exit 1; fi
echo "OK: varredura"
