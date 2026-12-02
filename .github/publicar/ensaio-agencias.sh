#!/usr/bin/env bash
# Monta (na saída padrão) o ENSAIO das migrações de agências parceiras: zzz396..zzz401 numa transação só,
# sem os begin;/commit; delas, terminando num raise exception 'ENSAIO: <json>' — a transação inteira aborta e
# NADA fica no banco. O json traz só contagens e NOMES (nome(args)) do resumo da zzz399 (zzz399.resultado),
# mais "verificacao": o resultado de public.agencias_verificar() (zzz401) com tudo aplicado (só nomes e contagens).
# Uso: bash .github/publicar/ensaio-agencias.sh > ensaio.sql   (o ensaio-agencias.yml manda isso como UMA consulta)
# Teste local: testes/sql/agencias.sh (roda o ensaio no esboço e confere que nada mudou).
set -euo pipefail
cd "$(dirname "$0")/../.."
# begin;/commit; esperados em cada arquivo (linha exata); qualquer outra contagem para tudo
arquivos=(zzz396_agencias_base.sql zzz397_agencias_camada.sql zzz398_agencias_views.sql zzz399_agencias_rpcs.sql zzz400_agencias_storage.sql zzz401_agencias_verificacao.sql)
esperados=(0 1 1 1 1 1)
echo "begin;"
echo "set local lock_timeout = '5s';"
for i in "${!arquivos[@]}"; do
  f="supabase/sql/${arquivos[$i]}"
  [ -f "$f" ] || { echo "ensaio: falta $f" >&2; exit 1; }
  b=$(grep -cx 'begin;' "$f" || true); c=$(grep -cx 'commit;' "$f" || true)
  if [ "$b" != "${esperados[$i]}" ] || [ "$c" != "${esperados[$i]}" ]; then
    echo "ensaio: $f tem $b begin; e $c commit; (esperava ${esperados[$i]})" >&2; exit 1
  fi
  if grep -qix -e 'rollback;' -e 'abort;' -e 'commit work;' -e 'end transaction;' "$f"; then echo "ensaio: $f tem fim de transação inesperado" >&2; exit 1; fi
  echo "-- ===== ${arquivos[$i]} ====="
  grep -vx -e 'begin;' -e 'commit;' "$f"
done
cat <<'SQL'
-- ===== fim: aborta tudo e devolve o resumo =====
do $$
declare r text := coalesce(current_setting('zzz399.resultado', true), '{"erro":"sem resultado da zzz399"}');
begin
  raise exception 'ENSAIO: %', left(r, length(r) - 1) || ', "verificacao" : ' || public.agencias_verificar()::text || '}';
end $$;
SQL
