#!/usr/bin/env bash
# Migração já na main é IMUTÁVEL: o aplicador (aplicar-sql.sh) roda cada zzz uma vez só e nunca de novo depois de
# registrada em public.b7_migracoes — mudar o texto depois não muda o banco real, só o ensaio e os testes, que passam a
# provar um banco que não existe (17/12/2026: a zzz401 mudada no #302 quebrou a aplicação real da zzz410).
# Falha se o PR muda, apaga ou renomeia um supabase/sql/zzz*.sql que já existe na base. Exceção (arquivo que está na
# main mas AINDA NÃO foi aplicado no banco real — confira em b7_migracoes): um commit do PR com a linha
#   Zzz-Editado: <nome do arquivo>
# Uso: zzz-imutaveis.sh <base>   (ex.: origin/main)
set -euo pipefail
base="${1:?base}"
mapfile -t mudados < <(git diff --diff-filter=MDR --name-only "$base"...HEAD -- 'supabase/sql/zzz*.sql')
msgs=$(git log "$base"..HEAD --format=%B)
ruins=()
for f in "${mudados[@]}"; do
  [ -n "$f" ] || continue
  if printf '%s\n' "$msgs" | grep -Eq "^Zzz-Editado: $(basename "$f" | sed 's/\./\\./g')([[:space:]]|$)"; then
    echo "liberado (Zzz-Editado): $f"
  else
    ruins+=("$f")
  fi
done
if [ ${#ruins[@]} -gt 0 ]; then
  for f in "${ruins[@]}"; do echo "::error file=$f::migração que já está na base foi mudada — crie uma zzz nova (ou, se ela ainda não foi aplicada no banco real, declare no commit: Zzz-Editado: $(basename "$f"))"; done
  exit 1
fi
echo "✓ nenhuma migração existente mudada sem declaração"
