#!/usr/bin/env bash
# Antes de publicar o site: se este merge mexeu em supabase/functions/, espera o workflow "funcoes" do mesmo commit
# terminar (ele mesmo espera o banco antes). Se ele falhou, não publica (a tela nova depende da função nova).
# Sem mudança em supabase/functions/: publica direto, como antes.
# Precisa de: checkout com fetch-depth: 0, GH_TOKEN, permissão actions: read. Uso: esperar-funcoes.sh <before> <sha>
set -euo pipefail
ANTES="${1:-}"; SHA="${2:-$GITHUB_SHA}"
if [ -z "$ANTES" ] || [ "$ANTES" = "0000000000000000000000000000000000000000" ] || ! git cat-file -e "$ANTES^{commit}" 2>/dev/null; then ANTES="$SHA~1"; fi
mudadas=$(git diff --name-only "$ANTES" "$SHA" -- 'supabase/functions/' || true)
if [ -z "$mudadas" ]; then echo "Sem mudança nas funções — publica direto."; exit 0; fi
echo "Funções mudadas neste merge:"; echo "$mudadas"
for i in $(seq 1 180); do   # até 30 min (o funcoes espera o banco por até 15 min e depois publica)
  linha=$(gh run list --repo "$GITHUB_REPOSITORY" --workflow funcoes.yml --commit "$SHA" --event push --limit 1 --json status,conclusion --jq '.[0] | "\(.status) \(.conclusion)"' 2>/dev/null || true)
  case "$linha" in
    "completed success") echo "✓ funções publicadas — publicando o site"; exit 0;;
    completed*) echo "::error::a publicação das funções falhou ($linha) — o site não foi publicado. Veja Actions → funcoes."; exit 1;;
  esac
  echo "esperando as funções… (${linha:-ainda não começou})"; sleep 10
done
echo "::error::o workflow funcoes não terminou em 30 min — o site não foi publicado"; exit 1
