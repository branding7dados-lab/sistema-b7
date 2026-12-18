#!/usr/bin/env bash
# Testa a zzz413 (cliente desativado não gera atraso) num Postgres 16 local e descartável. A zzz413 remenda a definição
# que está no ar (trocas conferidas), não copia o repo:
#   1) no ar = repo (de antes da zzz413), pelo aplicador: aplica; o corpo fica igual ao da zzz413 do #306 (fora
#      comentários/espaços); desativado sai, reativado volta, entregue conta (cliente-inativo.test.sql); 2ª vez: nada muda;
#   2) no ar com mudanças de fora do repo (guarda da zzz399, agencias_uid() da zzz409, texto/comentário/coluna, dono que
#      não é superusuário, set e grants): aplica, mantém cada mudança e o teste passa;
#   3) no ar sem uma âncora / sem uma função: aborta com "zzz413: <função> âncora <n> (<rótulo>) achada <k> vezes" (ou
#      "não existe") — sem corpo na mensagem — e nada muda.
set -euo pipefail
cd "$(dirname "$0")/../.."
BIN=/usr/lib/postgresql/16/bin; DIR=$(mktemp -d); PORTA=55442
if [ "$(id -u)" = 0 ]; then chown postgres "$DIR"; SU="su postgres -s /bin/bash -c"; else SU="bash -c"; fi
trap '$SU "$BIN/pg_ctl -D $DIR/d -m immediate stop" >/dev/null 2>&1 || true; rm -rf "$DIR"' EXIT
$SU "$BIN/initdb -D $DIR/d -A trust -U postgres >/dev/null"
$SU "$BIN/pg_ctl -D $DIR/d -o '-p $PORTA -k $DIR -c listen_addresses=' -l $DIR/log -w start >/dev/null"
Z=supabase/sql/zzz413_cliente_inativo_sem_atraso.sql
node testes/sql/cliente-inativo-corpos.mjs > "$DIR/corpos.sql"
P() { local db=$1; shift; PGOPTIONS=--client-min-messages=warning psql -h "$DIR" -p $PORTA -U postgres -d "$db" -v ON_ERROR_STOP=1 -q "$@"; }
APLICAR() { B7_SQL_LOCAL="host=$DIR port=$PORTA user=postgres dbname=$1 options='-c client_min_messages=warning'" bash .github/publicar/aplicar-sql.sh "$Z"; }
montar() {   # banco $1 com o esboço e as 10 funções do repo de antes da zzz413
  P postgres -c "create database $1"
  P "$1" -f testes/sql/esbocos-gestao.sql
  P "$1" -f testes/sql/esbocos-cliente-inativo.sql
  P "$1" -f "$DIR/corpos.sql"
  # o aplicador registra aqui (e pula o que já está registrado)
  P "$1" -c 'create table public.b7_migracoes (arquivo text primary key, versao text, aplicada_em timestamptz default now())'
}
FUNCS="('prazos_em_risco','meu_dia','gestao_prazos','gestao_colaboradores','relatorio_mes','widget_hoje','_notif_resumo_diario','agencia_semana_dados','_producao_alertas_lembretes','_design_alertas_parados')"
# retrato das 10: assinatura, md5 do corpo, dono, definer, config e grants
retrato() { P "$1" -tAc "select string_agg(p.oid::regprocedure::text || ' ' || md5(p.prosrc) || ' ' || pg_get_userbyid(p.proowner) || ' '
  || p.prosecdef || ' ' || coalesce(p.proconfig::text, '') || ' ' || coalesce(p.proacl::text, ''), E'\n' order by p.oid::regprocedure::text)
  from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname in $FUNCS"; }
# corpo sem comentários de linha e com espaços normalizados (para comparar com a zzz413 do #306)
normal() { P "$1" -tAc "select string_agg(p.oid::regprocedure::text || ' ' || md5(btrim(regexp_replace(regexp_replace(p.prosrc, '--[^\n]*', '', 'g'), '\s+', ' ', 'g'))), E'\n' order by 1)
  from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname in $FUNCS"; }

# ===== 1) no ar = repo =====
montar um
APLICAR um >/dev/null
[ "$(P um -tAc "select count(*) from public.b7_migracoes where arquivo = 'zzz413_cliente_inativo_sem_atraso.sql'")" = 1 ] || { echo "FALHOU: não registrou"; exit 1; }
[ "$(P um -tAc "select count(*) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname in $FUNCS and position('_cliente_ativo(' in p.prosrc) > 0")" = 10 ] \
  || { echo "FALHOU: nem todas as 10 ganharam o filtro"; exit 1; }
# mesmo corpo da zzz413 do #306 (cópia do repo + filtro), fora comentários e espaços: as trocas reproduzem aquela edição
# (md5 abaixo = normal() depois da zzz413 de 28f47d4 sobre este mesmo esboço)
esperado='_design_alertas_parados() dabc272629106f10590033a354eaf412
_notif_resumo_diario() e5c7a8b76fd30c3e6ce18b10d6694138
_producao_alertas_lembretes() d36b0d2ee9b6bafcbb2af82b47b61eed
agencia_semana_dados() 638c9578fd76d5ca5252d019ca6b8dba
gestao_colaboradores(date,date) 5155b0e822deec8c4fc19b14dbf339b3
gestao_prazos(integer) eae48735d26f97bdff41d3f66c39e98e
meu_dia() caf095c307fdfaff513b073cf7f55ea9
prazos_em_risco() 07215d850fff28605e962d55b4847baf
relatorio_mes(integer,integer) be446139aa766defe37141e24895ec5f
widget_hoje(text) f577ad192029e8a76ecb0b3a1ee86801'
[ "$(normal um)" = "$esperado" ] || { echo "FALHOU: corpo diferente da zzz413 do #306"; normal um; exit 1; }
antes=$(retrato um)
P um -1 -f "$Z" >/dev/null   # 2ª vez (direto, sem o registro): nada muda
[ "$(retrato um)" = "$antes" ] || { echo "FALHOU: a 2ª rodada mudou alguma função"; exit 1; }
P um -f testes/sql/cliente-inativo.test.sql
echo "1) no ar = repo: aplicada (2×, a 2ª sem mudança), mesmo corpo da zzz413 do #306, teste passou"

# ===== 2) no ar com mudanças de fora do repo =====
montar dois
P dois -f testes/sql/cliente-inativo-no-ar.sql >/dev/null
APLICAR dois >/dev/null
P dois <<'SQL'
do $$
declare f text; s text;
begin
  for f, s in select p.oid::regprocedure::text, p.prosrc from pg_proc p where p.pronamespace = 'public'::regnamespace
     and p.proname in ('prazos_em_risco','meu_dia','gestao_prazos','gestao_colaboradores','relatorio_mes','widget_hoje',
                       '_notif_resumo_diario','agencia_semana_dados','_producao_alertas_lembretes','_design_alertas_parados') loop
    assert position('_cliente_ativo(' in s) > 0, f || ': sem o filtro';
  end loop;
  s := (select prosrc from pg_proc where oid = 'public.meu_dia()'::regprocedure);
  assert left(s, 51) = E'select public.exige_nao_parceira(); /* agencias */\n', 'meu_dia: guarda da zzz399 mantida no começo';
  assert position('auth.uid()' in s) = 0 and position('public.agencias_uid()' in s) > 0, 'meu_dia: agencias_uid() mantido';
  assert pg_get_userbyid((select proowner from pg_proc where oid = 'public.meu_dia()'::regprocedure)) = 'zz_dono', 'meu_dia: dono mantido';
  assert (select prosecdef from pg_proc where oid = 'public.meu_dia()'::regprocedure), 'meu_dia: security definer mantido';
  assert (select proconfig from pg_proc where oid = 'public.meu_dia()'::regprocedure) @> array['search_path=public', 'statement_timeout=7s'],
    'meu_dia: set search_path/statement_timeout mantidos';
  assert has_function_privilege('authenticated', 'public.meu_dia()', 'execute'), 'meu_dia: grant mantido';
  assert has_function_privilege('zz_dono', 'public._cliente_ativo(uuid)', 'execute'), 'zz_dono ganhou execute em _cliente_ativo';
  assert pg_get_userbyid((select proowner from pg_proc where oid = 'public._cliente_ativo(uuid)'::regprocedure)) = 'agencias_dono'
     and pg_get_userbyid((select proowner from pg_proc where oid = 'public._evento_cliente_inativo()'::regprocedure)) = 'agencias_dono',
    'as 2 novas são do agencias_dono (regra 4 do AGENCIAS.md)';
  assert not has_function_privilege('authenticated', 'public._cliente_ativo(uuid)', 'execute'), '_cliente_ativo fechada para authenticated';
  foreach f in array array['public.gestao_prazos(integer)', 'public.widget_hoje(text)'] loop
    assert position(E'\ndeclare _guarda_parceira boolean := public.exige_nao_parceira() is null; /* agencias */\nbegin\n'
                    in (select prosrc from pg_proc where oid = f::regprocedure)) > 0, f || ': guarda da zzz399 mantida';
  end loop;
  assert position('''ninguém pegou ainda'' /* ajuste no banco */' in (select prosrc from pg_proc where oid = 'public.prazos_em_risco()'::regprocedure)) > 0,
    'prazos_em_risco: mudança de fora mantida';
  assert position('''extra_no_banco'', true' in (select prosrc from pg_proc where oid = 'public.relatorio_mes(integer,integer)'::regprocedure)) > 0,
    'relatorio_mes: coluna de fora mantida';
end $$;
SQL
antes=$(retrato dois)
P dois -1 -f "$Z" >/dev/null
[ "$(retrato dois)" = "$antes" ] || { echo "FALHOU: 2ª rodada (cenário 2) mudou alguma função"; exit 1; }
P dois -f testes/sql/cliente-inativo.test.sql
echo "2) no ar com mudanças de fora: aplicada, mudanças, dono, set e grants mantidos, 2ª rodada sem mudança, teste passou"

# ===== 3) âncora faltando / função faltando: aborta, mensagem curta sem corpo, nada muda =====
falha() {   # $1 banco, $2 mensagem esperada (fixa)
  local antes saida; antes=$(retrato "$1")
  if saida=$(APLICAR "$1" 2>&1); then echo "FALHOU: aplicou sem a âncora ($1)"; exit 1; fi
  printf '%s' "$saida" | grep -qF "$2" || { printf '%s\n' "$saida" | grep -m1 ERROR | cut -c1-300; echo "FALHOU: sem a mensagem esperada ($1)"; exit 1; }
  # a mensagem não traz corpo de função
  ! printf '%s' "$saida" | grep -qE "d\.status|coalesce\(|select |from public\." || { echo "FALHOU: saída com trecho de corpo ($1)"; exit 1; }
  [ "$(retrato "$1")" = "$antes" ] || { echo "FALHOU: mudou função apesar do erro ($1)"; exit 1; }
  [ "$(P "$1" -tAc "select to_regprocedure('public._cliente_ativo(uuid)') is null and to_regprocedure('public._evento_cliente_inativo()') is null
     and not exists (select 1 from pg_trigger where tgname = 'eventos_cliente_inativo')
     and not exists (select 1 from public.b7_migracoes)")" = t ] || { echo "FALHOU: sobrou objeto da zzz413 ($1)"; exit 1; }
}
montar tres
P tres >/dev/null <<'SQL'
create or replace function pg_temp.zz_trocar(f regprocedure, antes text, depois text) returns void language plpgsql as $$
declare s text := (select prosrc from pg_proc where oid = f); d text := pg_get_functiondef(f);
begin execute replace(d, s, replace(s, antes, depois)); end $$;
select pg_temp.zz_trocar('public._design_alertas_parados()', 'd.status = ''aguardando_cliente''', 'd.status in (''aguardando_cliente'')');
SQL
falha tres 'zzz413: public._design_alertas_parados() âncora 2 (aguardando cliente) achada 0 vezes (esperava 1)'
# o ensaio (.github/publicar/ensaio-agencias.sh) no mesmo banco, com zzz396..zzz412 registradas (puladas, como no banco
# real): roda só a zzz413 e o 1º erro (psql terse, como o ensaio-agencias.yml) é a mensagem da âncora, sem corpo
for f in $(bash .github/publicar/ensaio-agencias.sh | sed -n 's/^select pg_temp.ensaio_registrada(.\(zzz[0-9]*_[a-z0-9_]*\.sql\).*/\1/p'); do
  [ "$f" = "$(basename "$Z")" ] || P tres -c "insert into public.b7_migracoes (arquivo, versao) values ('$f', 'producao')"
done
bash .github/publicar/ensaio-agencias.sh > "$DIR/ensaio.sql"
PGOPTIONS=--client-min-messages=warning psql -h "$DIR" -p $PORTA -U postgres -d tres -X -q -v ON_ERROR_STOP=1 -v VERBOSITY=terse \
  -f "$DIR/ensaio.sql" > /dev/null 2> "$DIR/ensaio.err" || true
grep -m1 -E '(ERROR|FATAL|PANIC):' "$DIR/ensaio.err" \
  | grep -qF 'ERROR:  zzz413: public._design_alertas_parados() âncora 2 (aguardando cliente) achada 0 vezes (esperava 1)' \
  || { grep -m1 ERROR "$DIR/ensaio.err" | cut -c1-300; echo "FALHOU: o ensaio não mostrou a âncora como 1º erro"; exit 1; }
grep -q 'ENSAIO-PASSO: zzz412_agencias_verificacao_etapa3.sql (registrada: pulada)' "$DIR/ensaio.err" \
  && grep -q 'ENSAIO-PASSO: zzz413_cliente_inativo_sem_atraso.sql [0-9:]*$' "$DIR/ensaio.err" \
  || { echo "FALHOU: o ensaio não pulou as registradas e rodou a zzz413"; exit 1; }
! grep -qE "d\.status|coalesce\(|from public\." "$DIR/ensaio.err" || { echo "FALHOU: saída do ensaio com trecho de corpo"; exit 1; }
echo "ensaio: pulou zzz396..zzz412 registradas e mostrou a âncora da zzz413 como 1º erro"
montar quatro
P quatro -c "do \$\$ declare s text := (select prosrc from pg_proc where oid = 'public.widget_hoje(text)'::regprocedure); begin
        execute replace(pg_get_functiondef('public.widget_hoje(text)'::regprocedure), s,
                        replace(s, 'and not coalesce(c.teste, false))', 'and not coalesce(c.teste, false)) and not coalesce(c.teste, false)')); end \$\$"
falha quatro 'zzz413: public.widget_hoje(text) âncora 1 (sem teste) achada 12 vezes (esperava 8)'
montar cinco
P cinco -c 'drop function public.agencia_semana_dados()'
falha cinco 'zzz413: public.agencia_semana_dados() não existe em produção'
echo "3) âncora a mais/a menos e função faltando: abortou com a mensagem curta e nada mudou"
echo "OK: zzz413 passou"
