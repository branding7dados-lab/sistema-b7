#!/usr/bin/env bash
# Aplica migrações do B7 (supabase/sql/zzzNNN_*.sql) no banco, em ordem de número, uma vez só cada:
#   • confere em public.b7_migracoes se já rodou (se a tabela ainda não existe, nada rodou por aqui);
#   • aplica pela API de gestão do Supabase (SUPABASE_ACCESS_TOKEN + PROJETO);
#   • registra; no primeiro erro, para e falha (as seguintes não rodam).
# Uso: aplicar-sql.sh arquivo1.sql arquivo2.sql …   (o sql.yml passa os arquivos NOVOS do merge)
#      aplicar-sql.sh --verificar   roda public.agencias_verificar() (zzz401) e falha se o json não tiver "ok": true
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
  if ! r=$(sql "select public.agencias_verificar() as verificacao;"); then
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
    if grep -Eiq '^[[:space:]]*(begin|start[[:space:]]+transaction|commit|rollback)([[:space:]]+(work|transaction))?[[:space:]]*;[[:space:]]*(--.*)?$' "$a" \
      || grep -Eiq ';[[:space:]]*(commit|rollback)([[:space:]]+(work|transaction))?[[:space:]]*;' "$a"; then
      echo "::error::$nome tem begin/commit/rollback próprio — da zzz402 em diante o aplicador envolve a transação; tire essas linhas"; exit 1
    fi
    ex=$(sql "select (to_regprocedure('public.agencias_exigir_isolamento()') is not null)::int as t;" || echo ERRO)
    if printf '%s' "$ex" | grep -q ERRO; then echo "::error::não consegui falar com o banco"; exit 1; fi
    alvo=$(mktemp); tmps+=("$alvo")
    { printf 'begin;\n'; cat "$a"; printf '\n;\n'
      if printf '%s' "$ex" | grep -Eq '(^|[^0-9])1([^0-9]|$)'; then printf 'select public.agencias_exigir_isolamento();\n'; fi
      printf 'commit;\n'; } > "$alvo"
  fi
  echo "▶ aplicando $nome"
  if ! consulta "$alvo"; then echo "::error::$nome falhou — as migrações seguintes não foram aplicadas"; exit 1; fi
  sql "insert into public.b7_migracoes (arquivo, versao) values ('$nome', '${VERSAO:0:40}') on conflict (arquivo) do nothing;" >/dev/null
  echo "✓ $nome"
done
