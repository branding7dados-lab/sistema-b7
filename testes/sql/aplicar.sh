#!/usr/bin/env bash
# Testa .github/publicar/aplicar-sql.sh (o que aplica as migrações novas no merge) num Postgres 16 local.
# Confere: aplica em ordem, registra em b7_migracoes, não aplica de novo, para no primeiro erro.
# Uso: bash testes/sql/aplicar.sh   (não entra no npm test)
set -euo pipefail
cd "$(dirname "$0")/../.."
BIN=/usr/lib/postgresql/16/bin; DIR=$(mktemp -d); PORTA=55433
if [ "$(id -u)" = 0 ]; then chown postgres "$DIR"; SU="su postgres -s /bin/bash -c"; else SU="bash -c"; fi
trap '$SU "$BIN/pg_ctl -D $DIR/d -m immediate stop" >/dev/null 2>&1 || true; rm -rf "$DIR"' EXIT
$SU "$BIN/initdb -D $DIR/d -A trust -U postgres >/dev/null"
$SU "$BIN/pg_ctl -D $DIR/d -o '-p $PORTA -k $DIR -c listen_addresses=' -l $DIR/log -w start >/dev/null"
export B7_SQL_LOCAL="host=$DIR port=$PORTA user=postgres dbname=postgres"
P() { PGOPTIONS=--client-min-messages=warning psql "$B7_SQL_LOCAL" -tAq -v ON_ERROR_STOP=1 -c "$1"; }
P "create role anon; create role authenticated;"
T=$(mktemp -d); mkdir -p "$T/supabase/sql"
cp supabase/sql/zzz384_registro_migracoes.sql "$T/supabase/sql/"
echo "create table if not exists t1 (n int); insert into t1 values (1);" > "$T/supabase/sql/zzz901_teste_um.sql"
echo "insert into t1 values (2);" > "$T/supabase/sql/zzz902_teste_dois.sql"
echo "isto não é sql;" > "$T/supabase/sql/zzz903_teste_quebrado.sql"
echo "insert into t1 values (4);" > "$T/supabase/sql/zzz904_teste_depois.sql"
A="$PWD/.github/publicar/aplicar-sql.sh"
falha() { echo "✗ $1"; exit 1; }
(cd "$T" && bash "$A" supabase/sql/zzz902_teste_dois.sql supabase/sql/zzz384_registro_migracoes.sql supabase/sql/zzz901_teste_um.sql)
[ "$(P "select string_agg(n::text, ',' order by n) from t1")" = "1,2" ] || falha "aplica em ordem de número"
[ "$(P 'select count(*) from b7_migracoes')" = "4" ] || falha "registra as aplicadas (zzz383 + 3)"
(cd "$T" && bash "$A" supabase/sql/zzz901_teste_um.sql supabase/sql/zzz902_teste_dois.sql) >/dev/null
[ "$(P 'select count(*) from t1')" = "2" ] || falha "não aplica de novo o que já foi"
if (cd "$T" && bash "$A" supabase/sql/zzz903_teste_quebrado.sql supabase/sql/zzz904_teste_depois.sql) >/dev/null 2>&1; then falha "erro na migração faz o passo falhar"; fi
[ "$(P 'select count(*) from t1 where n = 4')" = "0" ] || falha "para no primeiro erro"
[ "$(P "select count(*) from b7_migracoes where arquivo = 'zzz903_teste_quebrado.sql'")" = "0" ] || falha "a quebrada não fica registrada"
if (cd "$T" && bash "$A" "supabase/sql/zzz9_x';drop table t1;--.sql") >/dev/null 2>&1; then falha "nome fora do padrão é recusado"; fi
[ "$(P 'select count(*) from t1')" = "2" ] || falha "nome estranho não roda nada"
# --verificar: passa com "ok", falha com "erro" e quando a função não existe
if (cd "$T" && bash "$A" --verificar) >/dev/null 2>&1; then falha "verificar sem a função falha"; fi
P "create function public.agencias_verificar() returns jsonb language sql as \$\$ select '{\"ok\": true, \"tabelas\": 1}'::jsonb \$\$"
(cd "$T" && bash "$A" --verificar) >/dev/null || falha "verificar com ok passa"
# a verificação roda em REPEATABLE READ (o antes/depois dela vê um retrato só do banco)
P "create or replace function public.agencias_verificar() returns jsonb language sql as \$\$ select case when current_setting('transaction_isolation') = 'repeatable read' then '{\"ok\": true, \"tabelas\": 1}' else '{\"erro\": [\"isolamento\"], \"tabelas\": 1}' end::jsonb \$\$"
(cd "$T" && bash "$A" --verificar) >/dev/null || falha "verificar roda em repeatable read"
P "create or replace function public.agencias_verificar() returns jsonb language sql as \$\$ select '{\"erro\": [\"vazou\"], \"tabelas\": 1}'::jsonb \$\$"
if (cd "$T" && bash "$A" --verificar) >/dev/null 2>&1; then falha "verificar com erro falha"; fi
P "create or replace function public.agencias_verificar() returns jsonb language sql as \$\$ select '{\"ok\": false, \"tabelas\": 1}'::jsonb \$\$"
if (cd "$T" && bash "$A" --verificar) >/dev/null 2>&1; then falha "verificar com ok false falha"; fi
# pela API (curl falso no PATH): resposta em lista de linhas; falha da API mostra só o código e a 1ª linha
mkdir -p "$T/bin"
cat > "$T/bin/curl" <<'CURL'
#!/usr/bin/env bash
while [ $# -gt 0 ]; do [ "$1" = "-o" ] && { shift; printf '%s' "$FALSO_CORPO" > "$1"; }; shift; done
printf '%s' "$FALSO_CODIGO"
CURL
chmod +x "$T/bin/curl"
api() { (cd "$T" && env -u B7_SQL_LOCAL PATH="$T/bin:$PATH" PROJETO=x SUPABASE_ACCESS_TOKEN=x FALSO_CODIGO="$1" FALSO_CORPO="$2" bash "$A" --verificar 2>&1); }
api 201 '[{"verificacao": {"ok": true, "tabelas": 1}}]' >/dev/null || falha "API: verificar com ok passa"
if api 201 '[{"verificacao": {"ok": true, "erro": ["x"]}}]' >/dev/null; then falha "API: verificar com erro falha"; fi
if api 201 '[{"verificacao": {"ok": false}}]' >/dev/null; then falha "API: verificar com ok false falha"; fi
if api 201 'isto não é json' >/dev/null; then falha "API: resposta sem json falha"; fi
if s=$(api 400 '{"message": "ERROR: linha um\nlinha dois com corpo"}'); then falha "API: HTTP 400 falha"; fi
printf '%s' "$s" | grep -q 'HTTP 400' || falha "API: mostra o código HTTP"
printf '%s' "$s" | grep -q 'ERROR: linha um' || falha "API: mostra a 1ª linha da mensagem"
if printf '%s' "$s" | grep -q 'linha dois'; then falha "API: não mostra além da 1ª linha"; fi
# conexão direta (SUPABASE_DB_URL, sem B7_SQL_LOCAL): aplica, e no erro mostra só a 1ª linha, sem CONTEXT nem corpo
direto() { (cd "$T" && env -u B7_SQL_LOCAL SUPABASE_DB_URL="$B7_SQL_LOCAL" PATH="$T/bin:$PATH" PROJETO=x SUPABASE_ACCESS_TOKEN=x FALSO_CODIGO=500 FALSO_CORPO='{}' bash "$A" "$@" 2>&1); }
echo "create table direta_930 (n int);" > "$T/supabase/sql/zzz930_teste_direta.sql"
direto supabase/sql/zzz930_teste_direta.sql >/dev/null || falha "direta: aplica sem passar pela API"
[ "$(P "select count(*) from b7_migracoes where arquivo = 'zzz930_teste_direta.sql'")" = "1" ] || falha "direta: registra"
P "create function public.f_corpo_931() returns void language plpgsql as \$\$ begin perform 1/0; /* SEGREDO_DO_CORPO */ end; \$\$"
echo "select public.f_corpo_931();" > "$T/supabase/sql/zzz931_teste_direta_erro.sql"
if s=$(direto supabase/sql/zzz931_teste_direta_erro.sql); then falha "direta: erro falha"; fi
printf '%s' "$s" | grep -q 'division by zero' || falha "direta: mostra a 1ª linha do erro"
if printf '%s' "$s" | grep -q 'SEGREDO_DO_CORPO\|CONTEXT\|HTTP 500'; then falha "direta: não mostra corpo/CONTEXT nem cai na API"; fi
# --- zzz402 em diante: o aplicador envolve em begin/commit e confere agencias_exigir_isolamento() na MESMA transação ---
# Stand-in mínimo da função de exigência: a real chega na Tarefa 2 (etapa 2); aqui ela só levanta erro se existir a tabela "vazou".
P "create function public.agencias_exigir_isolamento() returns void language plpgsql as \$\$ begin if to_regclass('public.vazou') is not null then raise exception 'vazou: tabela sem camada'; end if; end; \$\$"
echo "create table vazou (client_id uuid); grant select on vazou to anon;" > "$T/supabase/sql/zzz922_teste_vaza.sql"
if (cd "$T" && bash "$A" supabase/sql/zzz922_teste_vaza.sql) >/dev/null 2>&1; then falha "migração que vaza é recusada"; fi
[ "$(P "select to_regclass('public.vazou') is null")" = "t" ] || falha "a tabela que vazou não existe depois (rollback)"
[ "$(P "select count(*) from b7_migracoes where arquivo = 'zzz922_teste_vaza.sql'")" = "0" ] || falha "a que vazou não fica registrada"
echo "create table limpa_923 (n int);" > "$T/supabase/sql/zzz923_teste_limpa.sql"
(cd "$T" && bash "$A" supabase/sql/zzz923_teste_limpa.sql) >/dev/null || falha "migração limpa é aplicada"
[ "$(P "select count(*) from b7_migracoes where arquivo = 'zzz923_teste_limpa.sql'")" = "1" ] || falha "a limpa fica registrada"
[ "$(P "select to_regclass('public.limpa_923') is not null")" = "t" ] || falha "a limpa criou a tabela"
printf 'create table efeito_924 (n int);\n  COMMIT;\n' > "$T/supabase/sql/zzz924_teste_commit.sql"
if s=$(cd "$T" && bash "$A" supabase/sql/zzz924_teste_commit.sql 2>&1); then falha "arquivo com COMMIT; é recusado"; fi
printf '%s' "$s" | grep -q '::error::' || falha "recusa com ::error::"
[ "$(P "select to_regclass('public.efeito_924') is null")" = "t" ] || falha "arquivo com COMMIT; recusado sem rodar"
printf 'select 1; commit;\n' > "$T/supabase/sql/zzz925_teste_commit_na_linha.sql"
if (cd "$T" && bash "$A" supabase/sql/zzz925_teste_commit_na_linha.sql) >/dev/null 2>&1; then falha "; commit; na mesma linha é recusado"; fi
printf 'create function public.f926() returns int language plpgsql as $$\nbegin\n  return 1;\nend;\n$$;\n' > "$T/supabase/sql/zzz926_teste_plpgsql.sql"
(cd "$T" && bash "$A" supabase/sql/zzz926_teste_plpgsql.sql) >/dev/null || falha "begin de plpgsql sem ; é aplicado"
[ "$(P "select count(*) from b7_migracoes where arquivo = 'zzz926_teste_plpgsql.sql'")" = "1" ] || falha "plpgsql registrada"
# a migração que CRIA a função de exigência (como a zzz402) também é conferida por ela, na mesma transação
P "drop function public.agencias_exigir_isolamento()"
printf 'create function public.agencias_exigir_isolamento() returns void language plpgsql as $$ begin if to_regclass($q$public.vazou$q$) is not null then raise exception $q$vazou$q$; end if; end; $$;\ncreate table vazou (n int);\n' > "$T/supabase/sql/zzz927_teste_cria_exigencia.sql"
if (cd "$T" && bash "$A" supabase/sql/zzz927_teste_cria_exigencia.sql) >/dev/null 2>&1; then falha "a que cria a exigência e vaza é recusada"; fi
[ "$(P "select to_regprocedure('public.agencias_exigir_isolamento()') is null and to_regclass('public.vazou') is null")" = "t" ] || falha "a que cria a exigência e vaza volta inteira"
# sem a função (antes da zzz402), a migração limpa aplica normalmente
echo "create table limpa_928 (n int);" > "$T/supabase/sql/zzz928_teste_sem_exigencia.sql"
(cd "$T" && bash "$A" supabase/sql/zzz928_teste_sem_exigencia.sql) >/dev/null || falha "sem a função de exigência, a limpa aplica"
[ "$(P "select to_regclass('public.limpa_928') is not null")" = "t" ] || falha "sem a função, a limpa criou a tabela"
# zzz402 em diante: a transação do arquivo (e a exigência do isolamento) é REPEATABLE READ
echo "create table iso_929 as select current_setting('transaction_isolation') as nivel;" > "$T/supabase/sql/zzz929_teste_isolamento.sql"
(cd "$T" && bash "$A" supabase/sql/zzz929_teste_isolamento.sql) >/dev/null || falha "migração do nível de isolamento aplica"
[ "$(P "select nivel from iso_929")" = "repeatable read" ] || falha "zzz402 em diante roda em repeatable read"
# zzz401 e anteriores: nada muda (begin/commit próprios continuam valendo)
printf 'begin;\ncreate table antiga_350 (n int);\ncommit;\n' > "$T/supabase/sql/zzz350_teste_antiga.sql"
(cd "$T" && bash "$A" supabase/sql/zzz350_teste_antiga.sql) >/dev/null || falha "zzz350 com begin/commit próprios ainda aplica"
[ "$(P "select count(*) from b7_migracoes where arquivo = 'zzz350_teste_antiga.sql'")" = "1" ] || falha "zzz350 registrada"
echo "✓ aplicar-sql: ordem, registro, sem repetir, para no erro, nome inválido recusado, verificação"
