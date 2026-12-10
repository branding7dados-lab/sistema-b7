#!/usr/bin/env bash
# Monta (na saída padrão) o ENSAIO das migrações de agências parceiras: zzz396..zzz407 numa transação só,
# sem os begin;/commit; delas (a zzz402 em diante já vem sem), terminando num raise exception 'ENSAIO: <json>' — a transação inteira aborta e
# NADA fica no banco. O json traz só contagens e NOMES (nome(args)) do resumo da zzz399 (zzz399.resultado),
# mais "verificacao": o resultado de public.agencias_verificar() (zzz401) com tudo aplicado (só nomes e contagens),
# mais "tempos": milissegundos de cada arquivo (e da verificação), medidos com clock_timestamp() entre um e outro,
# mais "clientes_b7": quantos clientes a B7 tem, contando os excluídos (só o número),
# mais "diag_auth" (diagnóstico, depois da verificação): quem roda, dono/USAGE do esquema auth para o agencias_dono, EXECUTE
# em auth.uid(), funções do agencias_dono que citam auth. e gatilhos de clientes (só nomes), políticas com agencias_dono e
# auth.uid (só a contagem) e uma tentativa desfeita de grant usage on schema auth (ok ou SQLSTATE + 1ª linha) com a
# reconferência logo depois dela (dono_auth_usage_depois: sem grant option o grant só avisa e não concede).
# E "usa_auth": as exceções 'usa auth.*' (n e nomes) separadas em so_uid (só auth.uid()), outros_auth e via_invoker.
# E "reescritas" (as que a zzz404 trocou auth.uid() por public.agencias_uid(): n, nomes e por_dono = contagem por dono),
# "reescrita_pulada_dinamica" (auth.uid() em literal ou perto de execute/format: n e nomes) e "excecoes_por_motivo" (nomes).
# E "cadeia_aviso_guardadas": funções da cadeia do aviso de papel (e gatilhos de notificacoes/eventos_dominio) que ainda
# têm a guarda exige_nao_parceira (só nomes).
# E "isolamento": public.agencias_verificar() logo depois de CADA uma das zzz404..zzz407 (na mesma transação, num
# subbloco desfeito), por arquivo: ok, ms, marcador_puladas (funções do marcador que deram erro na chamada: só nomes)
# e, se vermelha, n e os itens de erro (≤200 caracteres, sequências de mais de
# 6 dígitos viram #). O tempo dessas verificações não entra em "tempos". E "bissecao_zzz406" (veja bissecao() abaixo).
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
# verificação de isolamento depois de um arquivo: ensaio.isolamento = {"zzz404": {"ok": ..., "ms": ...}, ...}; o subbloco
# desfaz o que a verificação fizer e ensaio.t é reposto, para não somar no tempo do arquivo seguinte
isolamento() {
  cat <<SQL
do \$\$
declare v jsonb; m text; t0 timestamptz := clock_timestamp(); e jsonb;
begin
  begin
    v := public.agencias_verificar();
  exception when others then
    get stacked diagnostics m = message_text;
    v := jsonb_build_object('erro', jsonb_build_array('exceção ' || sqlstate || ': ' || split_part(m, chr(10), 1)));
  end;
  e := case when v ? 'erro' or not coalesce((v ->> 'ok')::boolean, false)
            then jsonb_build_object('ok', false, 'n', jsonb_array_length(coalesce(v -> 'erro', '[]')),
                   'itens', (select coalesce(jsonb_agg(regexp_replace(left(x, 200), '[0-9]{7,}', '#', 'g')), '[]')
                               from jsonb_array_elements_text(coalesce(v -> 'erro', '[]')) x))
            else jsonb_build_object('ok', true) end
       || jsonb_build_object('marcador_puladas', coalesce(v -> 'dono' -> 'marcador_puladas_nomes', '[]'))
       || jsonb_build_object('ms', round(extract(epoch from clock_timestamp() - t0) * 1000));
  perform set_config('ensaio.isolamento', (coalesce(nullif(current_setting('ensaio.isolamento', true), ''), '{}')::jsonb
    || jsonb_build_object('$1', e))::text, true);
  perform set_config('ensaio.t', clock_timestamp()::text, true);
end \$\$;
SQL
}
# bisseção da zzz406 (diagnóstico): se a verificação logo depois da zzz405 ficou vermelha, roda a verificação de novo
# depois de cada seção ("-- ===== N) ...") da zzz406, aplicadas em ordem (o estado final é o mesmo da zzz406 inteira):
# ensaio.bissecao = {"1": {"ok": ..., "erros": [nomes das funções/sondas, sem detalhe]}, ...}. Com a zzz405 verde, não roda
# nada. O tempo dela não entra em "tempos".
bissecao() {
  cat <<SQL
do \$\$
declare v jsonb; m text; t0 timestamptz := clock_timestamp();
begin
  if coalesce((coalesce(nullif(current_setting('ensaio.isolamento', true), ''), '{}')::jsonb -> 'zzz405' ->> 'ok')::boolean, true) then
    return;
  end if;
  begin
    v := public.agencias_verificar();
  exception when others then
    get stacked diagnostics m = message_text;
    v := jsonb_build_object('erro', jsonb_build_array('exceção ' || sqlstate));
  end;
  perform set_config('ensaio.bissecao', (coalesce(nullif(current_setting('ensaio.bissecao', true), ''), '{}')::jsonb
    || jsonb_build_object('$1', jsonb_build_object('ok', not (v ? 'erro') and coalesce((v ->> 'ok')::boolean, false),
         'erros', (select coalesce(jsonb_agg(split_part(x, ' (', 1)), '[]') from jsonb_array_elements_text(coalesce(v -> 'erro', '[]')) x))))::text, true);
  perform set_config('ensaio.t', (current_setting('ensaio.t')::timestamptz + (clock_timestamp() - t0))::text, true);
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
  if [ "${arquivos[$i]}" = zzz406_agencias_rpcs_clientes.sql ]; then
    # por seção, com a bisseção depois de cada uma (menos a última: a verificação por arquivo vem logo abaixo)
    secao=""
    while IFS= read -r linha; do
      if [[ "$linha" =~ ^--\ =====\ ([0-9]+[a-z]?)\) ]]; then
        [ -n "$secao" ] && bissecao "$secao"
        secao="${BASH_REMATCH[1]}"
      fi
      printf '%s\n' "$linha"
    done < <(grep -vx -e 'begin;' -e 'commit;' "$f")
  else
    grep -vx -e 'begin;' -e 'commit;' "$f"
  fi
  marco "${arquivos[$i]%%_*}"
  case "${arquivos[$i]}" in zzz40[4-7]_*) isolamento "${arquivos[$i]%%_*}" ;; esac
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
  -- diagnóstico do esquema auth para o agencias_dono (só nomes, contagens e booleanos; depois da verificação)
  iso jsonb := coalesce(nullif(current_setting('ensaio.isolamento', true), ''), '{}')::jsonb;
  bis jsonb := coalesce(nullif(current_setting('ensaio.bissecao', true), ''), '{}')::jsonb;
  dg jsonb; g text; m text; dd boolean;
begin
  dg := jsonb_build_object(
    'current_user', current_user, 'session_user', session_user,
    'auth_dono', (select pg_get_userbyid(n.nspowner) from pg_namespace n where n.nspname = 'auth'),
    'eu_auth_usage_grant_option', case when to_regnamespace('auth') is not null then has_schema_privilege('auth', 'USAGE WITH GRANT OPTION') end,
    'dono_auth_usage', case when to_regnamespace('auth') is not null and to_regrole('agencias_dono') is not null
                            then has_schema_privilege('agencias_dono', 'auth', 'USAGE') end,
    'dono_exec_auth_uid', case when to_regprocedure('auth.uid()') is not null and to_regrole('agencias_dono') is not null
                               then has_function_privilege('agencias_dono', 'auth.uid()', 'EXECUTE') end,
    'eu_membro_supabase_auth_admin', case when to_regrole('supabase_auth_admin') is not null
                                          then pg_has_role(current_user, 'supabase_auth_admin', 'MEMBER') end,
    'funcoes_dono_auth', (select jsonb_build_object('n', count(*), 'nomes', coalesce(jsonb_agg(p.oid::regprocedure::text order by p.oid::regprocedure::text), '[]'))
                            from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proowner = to_regrole('agencias_dono')
                             and position('auth.' in p.prosrc) > 0),
    'gatilhos_clientes', (select coalesce(jsonb_agg(jsonb_build_object('gatilho', tg.tgname, 'funcao', tg.tgfoid::regprocedure::text,
                                                                      'dono', pg_get_userbyid(fp.proowner)) order by tg.tgname), '[]')
                            from pg_trigger tg join pg_proc fp on fp.oid = tg.tgfoid
                           where tg.tgrelid = 'public.clientes'::regclass and not tg.tgisinternal),
    -- exceções 'usa auth.*' (só nomes): só_uid = o corpo cita auth.uid() e nenhum outro auth.* (a troca conferida por
    -- public.agencias_uid() as deixaria do agencias_dono); outros_auth = cita outro auth.*; via_invoker = não cita auth.,
    -- chama uma invoker que cita
    'usa_auth', (select jsonb_build_object(
                   'n', count(*),
                   'so_uid', jsonb_build_object('n', count(*) filter (where x.cita and not x.outros),
                                                'nomes', coalesce(jsonb_agg(x.f order by x.f) filter (where x.cita and not x.outros), '[]')),
                   'outros_auth', jsonb_build_object('n', count(*) filter (where x.outros),
                                                     'nomes', coalesce(jsonb_agg(x.f order by x.f) filter (where x.outros), '[]')),
                   'via_invoker', jsonb_build_object('n', count(*) filter (where not x.cita),
                                                     'nomes', coalesce(jsonb_agg(x.f order by x.f) filter (where not x.cita), '[]')))
                   from (select e.funcao::text as f,
                                c.b ~* '(^|[^[:alnum:]_$])"?auth"?[[:space:]]*\.' as cita,
                                regexp_replace(c.b, '(^|[^[:alnum:]_$."])"?auth"?[[:space:]]*\.[[:space:]]*"?uid"?[[:space:]]*\([[:space:]]*\)', '\1', 'gi')
                                  ~* '(^|[^[:alnum:]_$])"?auth"?[[:space:]]*\.' as outros
                           from public.agencias_funcoes_dono_postgres e join pg_proc p on p.oid = e.funcao,
                                lateral (select case when p.prosqlbody is null then p.prosrc else pg_get_functiondef(p.oid) end as b) c
                          where e.motivo = 'usa auth.*') x),
    -- security definer que leem o usuário por public.agencias_uid() (as trocadas pela zzz404/zzz406 e as escritas assim):
    -- n e nomes; e as exceções restantes por motivo (nomes)
    'reescritas', (select jsonb_build_object('n', count(*), 'nomes', coalesce(jsonb_agg(p.oid::regprocedure::text order by p.oid::regprocedure::text), '[]'),
                                             'por_dono', (select coalesce(jsonb_object_agg(d.dono, d.n), '{}')
                                                            from (select pg_get_userbyid(q.proowner) as dono, count(*) as n
                                                                    from pg_proc q where q.oid = any (array_agg(p.oid)) group by 1) d))
                     from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prosecdef
                      and p.oid <> coalesce(to_regprocedure('public.agencias_uid()'), 0)
                      and position('public.agencias_uid()' in p.prosrc) > 0),
    'reescrita_pulada_dinamica', (select jsonb_build_object('n', count(*), 'nomes', coalesce(jsonb_agg(e.funcao::text order by e.funcao::text), '[]'))
                                    from public.agencias_funcoes_dono_postgres e
                                   where e.motivo = 'usa auth.* (auth.uid() em texto ou perto de execute/format)'),
    'excecoes_por_motivo', (select coalesce(jsonb_object_agg(x.motivo, x.nomes), '{}')
                              from (select e.motivo, jsonb_agg(e.funcao::text order by e.funcao::text) as nomes
                                      from public.agencias_funcoes_dono_postgres e join pg_proc p on p.oid = e.funcao
                                     group by e.motivo) x),
    -- cadeia do aviso (cliente_definir_papel, _cliente_avisar_b7, os gatilhos de notificacoes e eventos_dominio e quem
    -- eles chamam por nome): as que ainda têm a guarda da zzz399 (só nomes)
    'cadeia_aviso_guardadas', (with recursive cad(oid) as (
                                 select p.oid from pg_proc p
                                  where p.oid in (coalesce(to_regprocedure('public.cliente_definir_papel(uuid, uuid, text)'), 0),
                                                  coalesce(to_regprocedure('public._cliente_avisar_b7(uuid, text, text)'), 0))
                                     or p.oid in (select tg.tgfoid from pg_trigger tg where not tg.tgisinternal
                                                     and tg.tgrelid in (coalesce(to_regclass('public.notificacoes'), 0),
                                                                        coalesce(to_regclass('public.eventos_dominio'), 0)))
                                 union
                                 select q.oid from cad c join pg_proc p on p.oid = c.oid
                                   join pg_proc q on q.pronamespace = 'public'::regnamespace
                                  where p.prosrc ~* ('(^|[^[:alnum:]_$])"?' || q.proname || '"?[[:space:]]*\('))
                               select coalesce(jsonb_agg(distinct p.oid::regprocedure::text), '[]') from cad c join pg_proc p on p.oid = c.oid
                                where position('exige_nao_parceira()' in p.prosrc) > 0),
    'politicas_dono_uid', (select count(*) from pg_policies pp
                            where position('agencias_dono' in coalesce(pp.qual, '') || coalesce(pp.with_check, '')) > 0
                              and position('auth.uid' in coalesce(pp.qual, '') || coalesce(pp.with_check, '')) > 0));
  -- tentativa (sempre desfeita) de grant usage on schema auth to agencias_dono
  -- sem grant option o PG só AVISA ("no privileges were granted"): dono_auth_usage_depois diz se o grant valeu de fato
  begin
    grant usage on schema auth to agencias_dono;
    g := 'ok';
    dd := case when to_regnamespace('auth') is not null and to_regrole('agencias_dono') is not null
               then has_schema_privilege('agencias_dono', 'auth', 'USAGE') end;
    raise sqlstate 'P0B7D';
  exception when sqlstate 'P0B7D' then null;
    when others then
      get stacked diagnostics m = message_text;
      g := sqlstate || ': ' || left(split_part(m, chr(10), 1), 160);
      dd := case when to_regnamespace('auth') is not null and to_regrole('agencias_dono') is not null
                 then has_schema_privilege('agencias_dono', 'auth', 'USAGE') end;
  end;
  dg := dg || jsonb_build_object('grant_auth_usage', g, 'dono_auth_usage_depois', dd);
  raise exception 'ENSAIO: %', left(r, length(r) - 1) || ', "diag_auth" : ' || dg::text || ', "bissecao_zzz406" : ' || bis::text || ', "isolamento" : ' || iso::text || ', "clientes_b7" : ' || nb7 || ', "verificacao" : ' || v || ', "tempos" : ' || t::text || '}';
end $$;
SQL
