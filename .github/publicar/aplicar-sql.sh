#!/usr/bin/env bash
# Aplica migrações do B7 (supabase/sql/zzzNNN_*.sql) no banco, em ordem de número, uma vez só cada:
#   • confere em public.b7_migracoes se já rodou (se a tabela ainda não existe, nada rodou por aqui);
#   • aplica pela conexão direta (SUPABASE_DB_URL) se houver; senão pela API de gestão do Supabase (SUPABASE_ACCESS_TOKEN + PROJETO);
#   • registra; no primeiro erro, para e falha (as seguintes não rodam).
# Uso: aplicar-sql.sh arquivo1.sql arquivo2.sql …   (o sql.yml passa os arquivos NOVOS do merge)
#      aplicar-sql.sh --verificar   roda public.agencias_verificar() (zzz401, em repeatable read) e falha se o json não tiver "ok": true
#                                   ou tiver "erro" (lido com python3; a resposta só traz nomes de objetos e contagens)
# Falha da API: imprime só o código HTTP e a 1ª linha da mensagem (até 200 caracteres), nunca a resposta crua.
# Teste local: B7_SQL_LOCAL="<conexão psql>" (testes/sql/aplicar.sh)
set -euo pipefail
tmps=(); trap 'rm -f "${tmps[@]}"' EXIT
VERSAO="${GITHUB_SHA:-local}"

consulta() {   # $1 = arquivo com o SQL; imprime a resposta
  if [ -n "${B7_SQL_LOCAL:-}" ]; then
    PGOPTIONS=--client-min-messages=warning psql "$B7_SQL_LOCAL" -tAq -v ON_ERROR_STOP=1 -f "$1"
    return
  fi
  # 10/12/2026: conexão direta (segredo SUPABASE_DB_URL, session pooler) quando existe — sem o corte de ~2 min do
  # gateway da API (HTTP 524). Erro: só a 1ª linha (até 200 caracteres), em modo terse (sem CONTEXT nem corpo de função).
  if [ -n "${SUPABASE_DB_URL:-}" ]; then
    local err; err=$(mktemp); tmps+=("$err")
    if PGCONNECT_TIMEOUT=15 PGOPTIONS=--client-min-messages=warning psql "$SUPABASE_DB_URL" -X -tAq -v ON_ERROR_STOP=1 -v VERBOSITY=terse -f "$1" 2>"$err"; then
      return 0
    fi
    echo "conexão direta: falhou" >&2
    # o session pooler ignora PGOPTIONS: os NOTICE das migrações vêm antes do erro — mostra a 1ª linha com ERROR/FATAL/PANIC
    # (ou a 1ª, se não houver) e a última; números longos mascarados
    { grep -m1 -E '(ERROR|FATAL|PANIC):' "$err" || head -n 1 "$err"; tail -n 1 "$err"; } | awk '!v[$0]++' \
      | sed -E 's#^psql:[^:]*:[0-9]+: ##; s#[0-9]{7,}#\##g' | cut -c1-300 >&2
    return 1
  fi
  local corpo resp codigo
  corpo=$(mktemp); resp=$(mktemp); tmps+=("$corpo" "$resp")
  python3 -c "import json,sys; print(json.dumps({'query': open(sys.argv[1]).read()}))" "$1" > "$corpo"
  codigo=$(curl -sS -o "$resp" -w '%{http_code}' -X POST "https://api.supabase.com/v1/projects/$PROJETO/database/query" \
    -H "Authorization: Bearer $SUPABASE_ACCESS_TOKEN" -H "Content-Type: application/json" --data @"$corpo")
  case "$codigo" in
    2*) cat "$resp" ;;
    *)  # falha da API: só o código e a 1ª linha da mensagem (até 200 caracteres) — nunca a resposta crua
        echo "HTTP $codigo" >&2
        python3 - "$resp" >&2 <<'PY' || true
import json, sys
try:
    d = json.load(open(sys.argv[1], encoding='utf-8'))
    m = d.get('message', '') if isinstance(d, dict) else ''
except Exception:
    m = ''
print((str(m).splitlines() or [''])[0][:200])
PY
        return 1 ;;
  esac
}
sql() { local f; f=$(mktemp); tmps+=("$f"); printf '%s' "$1" > "$f"; consulta "$f"; }

if [ "${1:-}" = "--verificar" ]; then
  # REPEATABLE READ: os antes/depois da verificação comparam um retrato só do banco (sem escrita alheia no meio)
  if ! r=$(sql "begin isolation level repeatable read; select public.agencias_verificar() as verificacao; commit;"); then
    echo "::error::não consegui rodar a verificação de isolamento das agências"; exit 1
  fi
  echo "$r"
  # json: {"ok": true, …} (psql local) ou [{"verificacao": {…}}] (API); passa só com ok == true e sem "erro"
  if ! printf '%s' "$r" | python3 -c '
import json, sys
try:
    d = json.loads(sys.stdin.read())
except Exception:
    sys.exit(1)
if isinstance(d, list):
    d = d[0] if d else {}
if isinstance(d, dict) and "verificacao" in d:
    d = d["verificacao"]
if isinstance(d, str):
    d = json.loads(d)
sys.exit(0 if isinstance(d, dict) and d.get("ok") is True and "erro" not in d else 1)
'; then
    echo "::error::verificação de isolamento das agências falhou — veja a lista acima"; exit 1
  fi
  echo "✓ isolamento das agências conferido"; exit 0
fi

# só nomes no padrão (o nome entra numa consulta), em ordem de número
lista=()
for a in "$@"; do
  if ! printf '%s' "$a" | grep -Eq '^supabase/sql/zzz[0-9]{3,4}_[a-z0-9_]+\.sql$'; then echo "::error::arquivo fora do padrão: $a"; exit 1; fi
  [ -f "$a" ] || { echo "::error::arquivo não existe: $a"; exit 1; }
  lista+=("$a")
done
[ ${#lista[@]} -eq 0 ] && { echo "Nenhuma migração nova."; exit 0; }
mapfile -t lista < <(printf '%s\n' "${lista[@]}" | sort -t_ -k1,1V -u)

for a in "${lista[@]}"; do
  nome=$(basename "$a")
  tem=$(sql "select (to_regclass('public.b7_migracoes') is not null)::int as t;" || echo ERRO)
  if printf '%s' "$tem" | grep -q ERRO; then echo "::error::não consegui falar com o banco"; exit 1; fi
  ja=0
  if printf '%s' "$tem" | grep -Eq '(^|[^0-9])1([^0-9]|$)'; then ja=$(sql "select count(*) as n from public.b7_migracoes where arquivo = '$nome';" || echo ERRO); fi
  if printf '%s' "$ja" | grep -Eq '(^|[^0-9])1([^0-9]|$)'; then echo "↷ $nome já aplicada — pulando"; continue; fi
  if printf '%s' "$ja" | grep -q ERRO; then echo "::error::não consegui conferir $nome no banco"; exit 1; fi
  num=$((10#$(printf '%s' "$nome" | sed -E 's/^zzz([0-9]+)_.*/\1/')))
  alvo="$a"
  if [ "$num" -ge 402 ]; then
    # zzz402 em diante: o aplicador embrulha em begin/commit e confere o isolamento das agências na MESMA transação
    # (se a verificação falhar, tudo volta). Por isso o arquivo não pode ter begin/commit/rollback próprios.
    # A transação é REPEATABLE READ: a verificação compara antes/depois num retrato só do banco.
    if grep -Eiq '^[[:space:]]*(begin|start[[:space:]]+transaction|commit|rollback)([[:space:]]+(work|transaction))?[[:space:]]*;[[:space:]]*(--.*)?$' "$a" \
      || grep -Eiq ';[[:space:]]*(commit|rollback)([[:space:]]+(work|transaction))?[[:space:]]*;' "$a"; then
      echo "::error::$nome tem begin/commit/rollback próprio — da zzz402 em diante o aplicador envolve a transação; tire essas linhas"; exit 1
    fi
    alvo=$(mktemp); tmps+=("$alvo")
    # a existência da função é decidida DEPOIS do arquivo, na mesma transação: a migração que a cria (zzz402) também é conferida
    { printf 'begin isolation level repeatable read;\n'; cat "$a"; printf '\n;\n'
      printf 'do $$ begin if to_regprocedure($f$public.agencias_exigir_isolamento()$f$) is not null then perform public.agencias_exigir_isolamento(); end if; end $$;\n'
      printf 'commit;\n'; } > "$alvo"
  fi
  echo "▶ aplicando $nome"
  if ! consulta "$alvo"; then echo "::error::$nome falhou — as migrações seguintes não foram aplicadas"; exit 1; fi
  sql "insert into public.b7_migracoes (arquivo, versao) values ('$nome', '${VERSAO:0:40}') on conflict (arquivo) do nothing;" >/dev/null
  echo "✓ $nome"
done
