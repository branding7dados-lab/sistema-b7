#!/usr/bin/env bash
# Testa as migrações de agências parceiras (zzz396 a zzz401) num Postgres 16 local.
# Esboço do banco real + definições reais dos ajudantes de papel, cada zzz aplicada 2× (idempotência),
# depois cada testes/sql/agencias-*.test.sql. Tarefas novas só acrescentam arquivos.
set -euo pipefail
cd "$(dirname "$0")/../.."
BIN=/usr/lib/postgresql/16/bin; DIR=$(mktemp -d); PORTA=55441
if [ "$(id -u)" = 0 ]; then chown postgres "$DIR"; SU="su postgres -s /bin/bash -c"; else SU="bash -c"; fi
trap '$SU "$BIN/pg_ctl -D $DIR/d -m immediate stop" >/dev/null 2>&1 || true; rm -rf "$DIR"' EXIT
$SU "$BIN/initdb -D $DIR/d -A trust -U postgres >/dev/null"
$SU "$BIN/pg_ctl -D $DIR/d -o '-p $PORTA -k $DIR -c listen_addresses=' -l $DIR/log -w start >/dev/null"
P() { PGOPTIONS=--client-min-messages=warning psql -h "$DIR" -p $PORTA -U postgres -d postgres -v ON_ERROR_STOP=1 -q "$@"; }
P -f testes/sql/esbocos-agencias.sql >/dev/null
P -f testes/sql/esbocos-agencias-reais.sql >/dev/null
for f in supabase/sql/zzz39[6-9]_*.sql supabase/sql/zzz40[01]_*.sql; do
  [ -f "$f" ] || continue
  P -f "$f" >/dev/null; P -f "$f" >/dev/null   # idempotente
  echo "aplicada 2×: $f"
done
for t in testes/sql/agencias-*.test.sql; do
  [ -f "$t" ] || continue
  P -f "$t"; echo "passou: $t"
done
echo "OK: agências"
