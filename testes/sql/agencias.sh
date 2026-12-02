#!/usr/bin/env bash
# Testa as migrações de agências parceiras (zzz396 a zzz401) num Postgres 16 local (e o ensaio de produção
# e o destrava de emergência).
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
# ensaio de produção (.github/publicar/ensaio-agencias.sh), como UMA consulta sobre o esboço ainda sem as zzz:
# tem de abortar devolvendo o resumo (nomes) e não deixar nada (nem agencias, nem guarda na função de amostra)
P -c 'create function public.zz_ensaio() returns int language plpgsql security definer as $$begin return 1; end$$'
saida=$(P -c "$(bash .github/publicar/ensaio-agencias.sh)" 2>&1 || true)
if ! printf '%s' "$saida" | grep -q 'ENSAIO: {"protegidas" : 1, ' \
   || ! printf '%s' "$saida" | grep -q '"nomes_protegidas" : \["zz_ensaio()"\]' \
   || ! printf '%s' "$saida" | grep -q '"verificacao" : {"ok": true, ' \
   || ! printf '%s' "$saida" | grep -Eq '"tempos" : \{"zzz396": [0-9]+, "zzz397": [0-9]+, "zzz398": [0-9]+, "zzz399": [0-9]+, "zzz400": [0-9]+, "zzz401": [0-9]+, "verificar": [0-9]+\}\}'; then
  printf '%s\n' "$saida" | head -5; echo "FALHOU: ensaio sem o resumo esperado"; exit 1
fi
[ "$(P -tAc "select to_regclass('public.agencias') is null
              and to_regprocedure('public.exige_nao_parceira()') is null
              and to_regprocedure('public.agencias_verificar()') is null
              and position('agencias' in pg_get_functiondef('public.zz_ensaio()'::regprocedure)) = 0")" = t ] \
  || { echo "FALHOU: o ensaio deixou mudanças"; exit 1; }
P -c 'drop function public.zz_ensaio()'
echo "ensaio: abortou com o resumo e não mudou nada"
for f in supabase/sql/zzz39[6-9]_*.sql supabase/sql/zzz40[01]_*.sql; do
  [ -f "$f" ] || continue
  P -f "$f" >/dev/null; P -f "$f" >/dev/null   # idempotente
  echo "aplicada 2×: $f"
done
for t in testes/sql/agencias-*.test.sql; do
  [ -f "$t" ] || continue
  [ "$t" = testes/sql/agencias-emergencia.test.sql ] && continue   # roda abaixo, num banco novo
  P -f "$t"; echo "passou: $t"
done
# destrava de emergência (supabase/sql/agencias-emergencia.sql): num banco NOVO só com o esboço (precisa do "antes")
P -c 'create database emergencia' >/dev/null
E() { PGOPTIONS=--client-min-messages=warning psql -h "$DIR" -p $PORTA -U postgres -d emergencia -v ON_ERROR_STOP=1 -q "$@"; }
E -f testes/sql/esbocos-agencias.sql >/dev/null
E -f testes/sql/esbocos-agencias-reais.sql >/dev/null
E -f testes/sql/agencias-emergencia.test.sql; echo "passou: testes/sql/agencias-emergencia.test.sql"
echo "OK: agências"
