#!/usr/bin/env bash
# Gera o esboço local a partir do inventário do banco real e confere que carrega num Postgres 16 local.
# Uso: bash testes/sql/esboco-agencias.sh [inventario.json] [saida.sql]
#   sem argumento usa testes/sql/inventario-exemplo.json (feito à mão); com o inventário real:
#   bash testes/sql/esboco-agencias.sh docs/agencias/inventario.json testes/sql/esbocos-agencias.sql
set -euo pipefail
cd "$(dirname "$0")/../.."
INV="${1:-testes/sql/inventario-exemplo.json}"
BIN=/usr/lib/postgresql/16/bin; DIR=$(mktemp -d); PORTA=55440
SAIDA="${2:-$DIR/esbocos-agencias.sql}"
if [ "$(id -u)" = 0 ]; then chown postgres "$DIR"; chmod 755 "$DIR"; SU="su postgres -s /bin/bash -c"; else SU="bash -c"; fi
trap '$SU "$BIN/pg_ctl -D $DIR/d -m immediate stop" >/dev/null 2>&1 || true; rm -rf "$DIR"' EXIT
[ -f "$INV" ] || { echo "FALHA: inventário não existe: $INV" >&2; exit 1; }
node testes/sql/esboco-agencias.mjs "$INV" > "$SAIDA"
ESPERA_TAB=$(node -e 'let d=JSON.parse(require("fs").readFileSync(process.argv[1],"utf8")); if(Array.isArray(d))d=d[0]; d=d.inventario||d; console.log(d.tabelas.length)' "$INV")
ESPERA_VIEW=$(node -e 'let d=JSON.parse(require("fs").readFileSync(process.argv[1],"utf8")); if(Array.isArray(d))d=d[0]; d=d.inventario||d; console.log(d.views.length)' "$INV")
$SU "$BIN/initdb -D $DIR/d -A trust -U postgres >/dev/null"
$SU "$BIN/pg_ctl -D $DIR/d -o '-p $PORTA -k $DIR -c listen_addresses=' -l $DIR/log -w start >/dev/null"
P() { PGOPTIONS=--client-min-messages=warning psql -h "$DIR" -p $PORTA -U postgres -d postgres -v ON_ERROR_STOP=1 -q "$@"; }
P -f "$SAIDA"
TAB=$(P -tA -c "select count(*) from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and c.relkind in ('r','p')")
VIEW=$(P -tA -c "select count(*) from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and c.relkind='v'")
echo "tabelas: $TAB/$ESPERA_TAB  views: $VIEW/$ESPERA_VIEW"
[ "$TAB" = "$ESPERA_TAB" ] || { echo "FALHA: tabelas carregadas ($TAB) diferem do inventário ($ESPERA_TAB)" >&2; exit 1; }
[ "$VIEW" -ge "$ESPERA_VIEW" ] || { echo "FALHA: só $VIEW de $ESPERA_VIEW views carregaram" >&2; exit 1; }
echo "OK: esboço carregado"
