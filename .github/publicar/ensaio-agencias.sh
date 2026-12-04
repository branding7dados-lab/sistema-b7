#!/usr/bin/env bash
# Monta (na saída padrão) o ENSAIO das migrações de agências parceiras: zzz396..zzz407 numa transação só,
# sem os begin;/commit; delas (a zzz402 em diante já vem sem), terminando num raise exception 'ENSAIO: <json>' — a transação inteira aborta e
# NADA fica no banco. O json traz só contagens e NOMES (nome(args)) do resumo da zzz399 (zzz399.resultado),
# mais "verificacao": o resultado de public.agencias_verificar() (zzz401) com tudo aplicado (só nomes e contagens),
# mais "tempos": milissegundos de cada arquivo (e da verificação), medidos com clock_timestamp() entre um e outro,
# mais "clientes_b7": quantos clientes a B7 tem, contando os excluídos (só o número).
# Limites: statement_timeout 90s (cada instrução) e lock_timeout 5s, ambos só nesta transação, que é REPEATABLE READ
# (como no aplicador).
# Uso: bash .github/publicar/ensaio-agencias.sh > ensaio.sql   (o ensaio-agencias.yml manda isso como UMA consulta)
# Teste local: testes/sql/agencias.sh (roda o ensaio no esboço e confere que nada mudou).
set -euo pipefail
cd "$(dirname "$0")/../.."
# begin;/commit; esperados em cada arquivo (linha exata); qualquer outra contagem para tudo
arquivos=(zzz396_agencias_base.sql zzz397_agencias_camada.sql zzz398_agencias_views.sql zzz399_agencias_rpcs.sql zzz400_agencias_storage.sql zzz401_agencias_verificacao.sql zzz402_agencias_etapa2.sql zzz403_encerrar_sessoes.sql zzz404_agencias_dono.sql zzz405_agencias_clientes.sql zzz406_agencias_rpcs_clientes.sql zzz407_agencias_verificacao_etapa3.sql)
esperados=(1 1 1 1 1 1 0 0 0 0 0 0)
echo "begin;"
echo "set transaction isolation level repeatable read;"   # como o aplicador: um retrato só do banco
echo "set local statement_timeout = '90s';"
echo "set local lock_timeout = '5s';"
# marca de tempo: ensaio.t = instante do último marco; ensaio.tempos = {"arquivo": ms, ...} (GUCs locais à transação)
marco() {
  cat <<SQL
do \$\$ begin
  perform set_config('ensaio.tempos', (coalesce(nullif(current_setting('ensaio.tempos', true), ''), '{}')::jsonb
    || jsonb_build_object('$1', round(extract(epoch from clock_timestamp() - current_setting('ensaio.t')::timestamptz) * 1000)))::text, true);
  perform set_config('ensaio.t', clock_timestamp()::text, true);
end \$\$;
SQL
}
echo "do \$\$ begin perform set_config('ensaio.t', clock_timestamp()::text, true); end \$\$;"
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
  marco "${arquivos[$i]%%_*}"
done
cat <<'SQL'
-- ===== fim: aborta tudo e devolve o resumo =====
do $$
declare
  r text := coalesce(current_setting('zzz399.resultado', true), '{"erro":"sem resultado da zzz399"}');
  v text := public.agencias_verificar()::text;
  -- quantos clientes a B7 tem, contando os excluídos (só o número): tamanho do .in(idsB7) das funções
  nb7 bigint := (select count(*) from public.clientes where agencia_id = '00000000-0000-0000-0000-0000000000b7');
  t jsonb := coalesce(nullif(current_setting('ensaio.tempos', true), ''), '{}')::jsonb
             || jsonb_build_object('verificar', round(extract(epoch from clock_timestamp() - current_setting('ensaio.t')::timestamptz) * 1000));
begin
  raise exception 'ENSAIO: %', left(r, length(r) - 1) || ', "clientes_b7" : ' || nb7 || ', "verificacao" : ' || v || ', "tempos" : ' || t::text || '}';
end $$;
SQL
