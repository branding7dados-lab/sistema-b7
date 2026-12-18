#!/usr/bin/env bash
# Testa as migrações de agências parceiras (zzz396 em diante) num Postgres 16 local (e o ensaio de produção
# e o destrava de emergência).
# Esboço do banco real + definições reais dos ajudantes de papel, cada zzz396..zzz401 aplicada 2× (idempotência),
# depois os testes da etapa 1 (agencias-*.test.sql); então a zzz402 em diante pelo aplicador de verdade
# (.github/publicar/aplicar-sql.sh: begin repeatable read + arquivo + agencias_exigir_isolamento() + commit), de novo embrulhada
# (idempotência), e os testes da etapa 2 e 3 (agencias-etapa2*.test.sql, agencias-etapa3*.test.sql).
set -euo pipefail
cd "$(dirname "$0")/../.."
BIN=/usr/lib/postgresql/16/bin; DIR=$(mktemp -d); PORTA=55441
if [ "$(id -u)" = 0 ]; then chown postgres "$DIR"; SU="su postgres -s /bin/bash -c"; else SU="bash -c"; fi
trap '$SU "$BIN/pg_ctl -D $DIR/d -m immediate stop" >/dev/null 2>&1 || true; rm -rf "$DIR"' EXIT
$SU "$BIN/initdb -D $DIR/d -A trust -U postgres >/dev/null"
$SU "$BIN/pg_ctl -D $DIR/d -o '-p $PORTA -k $DIR -c listen_addresses=' -l $DIR/log -w start >/dev/null"
# agencias.esboco_stubs=on: no esboço as RPCs liberadas e as funções das sondas da agencias_verificar() (zzz412) são stubs
# (sem security definer); só os testes ligam (nunca o banco real) — a verificação as conta como puladas, não como erro
ESBOCO='-c agencias.esboco_stubs=on'
P() { PGOPTIONS="--client-min-messages=warning $ESBOCO" psql -h "$DIR" -p $PORTA -U postgres -d postgres -v ON_ERROR_STOP=1 -q "$@"; }
P -f testes/sql/esbocos-agencias.sql >/dev/null
P -f testes/sql/esbocos-auth.sql >/dev/null   # auth.sessions/refresh_tokens (zzz403) e, como no banco real, agencias_dono sem USAGE em auth
P -f testes/sql/esbocos-agencias-reais.sql >/dev/null
P -f testes/sql/esbocos-agencias-portal.sql >/dev/null   # o portal só vê os clientes dele (permissivas do esboço são using (true))
# zzz413 remenda a definição no ar de 10 funções (âncoras): no lugar dos stubs do esboço, as do repo (invoker, como os stubs)
node testes/sql/cliente-inativo-corpos.mjs --invoker > "$DIR/corpos-zzz413.sql"
P -f "$DIR/corpos-zzz413.sql" >/dev/null
# ensaio de produção (.github/publicar/ensaio-agencias.sh) sobre o esboço ainda sem as zzz — por arquivo (-f): passou do
# limite de um argumento (-c, 128 KB); o workflow manda o arquivo inteiro como UMA consulta pela API:
# tem de abortar devolvendo o resumo (nomes) e não deixar nada (nem agencias, nem guarda na função de amostra)
# forma do banco real só para o ensaio: gatilho zz_trava_nivel em clientes -> exigir_nivel (security definer, ganha a
# guarda da zzz399): a verificação logo depois da zzz410 passa por ele (desfeito antes dos testes por etapa)
P -f testes/sql/esbocos-trava-nivel.sql >/dev/null
P -c 'create function public.zz_ensaio() returns int language plpgsql security definer as $$begin return 1; end$$'
bash .github/publicar/ensaio-agencias.sh > "$DIR/ensaio.sql"; saida=$(P -f "$DIR/ensaio.sql" 2>&1 || true)
if ! printf '%s' "$saida" | grep -q 'ENSAIO: {"protegidas" : 2, ' \
   || ! printf '%s' "$saida" | grep -q '"nomes_protegidas" : \["exigir_nivel(text,integer)","zz_ensaio()"\]' \
   || ! printf '%s' "$saida" | grep -Eq '"clientes_b7" : [0-9]+, "verificacao" : \{"ok": true, ' \
   || ! printf '%s' "$saida" | grep -q '"dono_auth_usage_depois": false' \
   || ! printf '%s' "$saida" | grep -q 'WARNING:  ENSAIO-PASSO: zzz409_agencias_dono.sql [0-9:]*$' \
   || ! printf '%s' "$saida" | grep -q 'WARNING:  ENSAIO-PASSO: resumo [0-9:]*$' \
   || ! printf '%s' "$saida" | grep -q '"usa_auth": {"n": [0-9]' \
   || ! printf '%s' "$saida" | grep -q '"reescrita_pulada_dinamica": {"n": [0-9]' \
   || ! printf '%s' "$saida" | grep -q '"por_dono": {' \
   || ! printf '%s' "$saida" | grep -Eq '"isolamento" : \{"zzz409": \{"ms": [0-9]+, "ok": true, "marcador_puladas": \[[^]]*\]\}, "zzz410": \{"ms": [0-9]+, "ok": true, "marcador_puladas": \[[^]]*\]\}, "zzz411": \{"ms": [0-9]+, "ok": true, "marcador_puladas": \[[^]]*\]\}, "zzz412": \{"ms": [0-9]+, "ok": true, "marcador_puladas": \[[^]]*\]\}, "zzz410_repeticao": \{"ms": [0-9]+, "ok": true, "marcador_puladas": \[[^]]*\]\}\}, "clientes_b7"' \
   || ! printf '%s' "$saida" | grep -Eq '"tempos" : \{"zzz396": [0-9]+, "zzz397": [0-9]+, "zzz398": [0-9]+, "zzz399": [0-9]+, "zzz400": [0-9]+, "zzz401": [0-9]+, "zzz402": [0-9]+, "zzz403": [0-9]+, "zzz404": [0-9]+, "zzz405": [0-9]+, "zzz406": [0-9]+, "zzz407": [0-9]+, "zzz408": [0-9]+, "zzz409": [0-9]+, "zzz410": [0-9]+, "zzz411": [0-9]+, "zzz412": [0-9]+, "zzz413": [0-9]+, "verificar": [0-9]+\}\}'; then
  printf '%s\n' "$saida" | head -5; echo "FALHOU: ensaio sem o resumo esperado"; exit 1
fi
[ "$(P -tAc "select to_regclass('public.agencias') is null
              and to_regprocedure('public.exige_nao_parceira()') is null
              and to_regprocedure('public.agencias_verificar()') is null
              and to_regprocedure('public.agencias_listar()') is null
              and to_regprocedure('public._modulos_efetivos_base(uuid)') is null
              and to_regprocedure('public.auth_encerrar_sessoes(uuid[])') is null
              and to_regrole('agencias_dono') is null
              and to_regclass('public.agencias_tabelas_modulo') is null
              and to_regprocedure('public.exige_cliente_da_minha_agencia(uuid)') is null
              and to_regprocedure('public._cliente_ativo(uuid)') is null
              and position('_cliente_ativo(' in (select prosrc from pg_proc where oid = 'public.meu_dia()'::regprocedure)) = 0
              and pg_get_userbyid((select proowner from pg_proc where oid = 'public.zz_ensaio()'::regprocedure)) = 'postgres'
              and position('agencias' in pg_get_functiondef('public.zz_ensaio()'::regprocedure)) = 0")" = t ] \
  || { echo "FALHOU: o ensaio deixou mudanças"; exit 1; }
P -c 'drop function public.zz_ensaio()'
echo "ensaio: abortou com o resumo e não mudou nada"
# e quando a verificação falha (função quebrada: a zzz399 pula, a verificação acusa "sem guarda"), o resumo traz "erro"
P -c 'set check_function_bodies = off; create function public.zz_ensaio_quebrada() returns int language sql security definer as $$ select n from public.zz_nao_existe $$'
bash .github/publicar/ensaio-agencias.sh > "$DIR/ensaio.sql"; saida=$(P -f "$DIR/ensaio.sql" 2>&1 || true)
printf '%s' "$saida" | grep -q '"verificacao" : {\("dono": {.*}, \)\{0,1\}"erro": \[[^]]*zz_ensaio_quebrada() (sem guarda)' \
  || { printf '%s\n' "$saida" | head -5; echo "FALHOU: ensaio não acusou a verificação vermelha"; exit 1; }
P -c 'drop function public.zz_ensaio_quebrada()'
echo "ensaio: verificação vermelha aparece no resumo"
P -c 'drop trigger zz_trava_nivel on public.clientes; drop function public.trava_nivel_modulo();
      create or replace function public.exigir_nivel(p_modulo text, p_min integer) returns void language sql stable as $$ select $$'
# etapa 2: definições realistas das funções que a zzz402 embrulha/destrava (antes das migrações, como no banco real)
P -f testes/sql/esbocos-agencias-etapa2.sql >/dev/null
for f in supabase/sql/zzz39[6-9]_*.sql supabase/sql/zzz40[01]_*.sql; do
  [ -f "$f" ] || continue
  P -f "$f" >/dev/null; P -f "$f" >/dev/null   # idempotente
  echo "aplicada 2×: $f"
done
for t in testes/sql/agencias-*.test.sql; do
  [ -f "$t" ] || continue
  [ "$t" = testes/sql/agencias-emergencia.test.sql ] && continue   # roda abaixo, num banco novo
  case "$t" in testes/sql/agencias-etapa[2-9]*) continue ;; esac   # roda depois da zzz402 em diante
  PGOPTIONS="--client-min-messages=warning $ESBOCO -c esboco.portal_livre=on" psql -h "$DIR" -p $PORTA -U postgres -d postgres -v ON_ERROR_STOP=1 -q -f "$t"
  echo "passou: $t"   # (etapa 1: escrita sobre o esboço em que o portal vê tudo — veja esbocos-agencias-portal.sql)
done
# zzz402 em diante: pelo aplicador (embrulha e confere o isolamento na mesma transação), depois de novo embrulhada
novas=(); for f in supabase/sql/zzz4[0-9][0-9]_*.sql; do [ -f "$f" ] || continue; n=$(basename "$f"); [ "${n:3:3}" -ge 402 ] && novas+=("$f"); done
if [ ${#novas[@]} -gt 0 ]; then
  APLICAR() { B7_SQL_LOCAL="host=$DIR port=$PORTA user=postgres dbname=postgres options='$ESBOCO -c client_min_messages=warning'" bash .github/publicar/aplicar-sql.sh "$@" >/dev/null; }
  antes=(); depois=(); for f in "${novas[@]}"; do n=$(basename "$f"); if [ "${n:3:3}" -lt 409 ]; then antes+=("$f"); else depois+=("$f"); fi; done
  [ ${#antes[@]} -gt 0 ] && APLICAR "${antes[@]}"
  # objetos criados direto no banco depois da zzz408 (como no banco real em 14/12/2026): tabela sem RLS e security definer
  # sem guarda. Sem a seção 0 da zzz409 o portão (agencias_exigir_isolamento) acusa os dois; com ela, passa.
  P <<'SQL'
create table public.zz_obj_novo (id bigint primary key, nome text);
grant all on table public.zz_obj_novo to authenticated;
create table public.zz_obj_novo_rls (id bigint primary key, client_id uuid);
alter table public.zz_obj_novo_rls enable row level security;
create policy zz_le on public.zz_obj_novo_rls for select to authenticated using (true);
create function public.zz_obj_novo_ler(p text) returns bigint language plpgsql security definer set search_path = public as $$
begin return (select count(*) from public.zz_obj_novo where nome = p); end $$;
create function public.zz_obj_novo_sql() returns bigint language sql security definer set search_path = public as $$
  select count(*) from public.zz_obj_novo $$;
grant execute on function public.zz_obj_novo_ler(text), public.zz_obj_novo_sql() to authenticated;
SQL
  z409=$(ls supabase/sql/zzz409_*.sql)
  { echo 'begin isolation level repeatable read;'; sed '/^-- ===== 0) objetos novos/,/^-- ===== 1) papel/{/^-- ===== 1) papel/!d}' "$z409"
    printf '\n;\nselect public.agencias_exigir_isolamento();\ncommit;\n'; } > "$DIR/sem-secao0.sql"
  ! grep -q 'zzz409_inicio' "$DIR/sem-secao0.sql" || { echo "FALHOU: não tirei a seção 0"; exit 1; }
  if saida=$(P -f "$DIR/sem-secao0.sql" 2>&1); then echo "FALHOU: zzz409 sem a seção 0 passou com objetos novos"; exit 1; fi
  # (zz_obj_novo_rls tem client_id: a seção 7 da zzz409 já refaz a camada de toda tabela com cliente — não é acusada)
  for o in 'zz_obj_novo (sem agencia_camada)' 'zz_obj_novo_ler(text) (sem guarda)' 'zz_obj_novo_sql() (sem guarda)'; do
    printf '%s' "$saida" | grep -qF "$o" || { printf '%s\n' "$saida" | grep -m1 ERROR | cut -c1-400; echo "FALHOU: sem a seção 0 o portão não acusou $o"; exit 1; }
  done
  echo "zzz409 sem a seção 0: o portão acusa a tabela sem RLS e as 2 funções sem guarda"
  APLICAR "${depois[@]}"
  P <<'SQL'
do $$ begin
  assert (select relrowsecurity from pg_class where oid = 'public.zz_obj_novo'::regclass), 'zz_obj_novo: RLS ligado';
  assert exists (select 1 from pg_policy where polrelid = 'public.zz_obj_novo'::regclass and polname = 'agencia_legado' and polpermissive),
    'zz_obj_novo: agencia_legado (estava sem RLS)';
  assert not exists (select 1 from pg_policy where polrelid = 'public.zz_obj_novo_rls'::regclass and polname = 'agencia_legado'),
    'zz_obj_novo_rls: já tinha RLS, nada de agencia_legado (não abre nada)';
  assert (select count(*) from pg_policy where polname = 'agencia_camada' and not polpermissive
           and polrelid in ('public.zz_obj_novo'::regclass, 'public.zz_obj_novo_rls'::regclass)) = 2, 'agencia_camada nas duas';
  assert position('exige_nao_parceira() is null; /* agencias */' in (select prosrc from pg_proc where oid = 'public.zz_obj_novo_ler(text)'::regprocedure)) > 0,
    'zz_obj_novo_ler: guarda';
  assert left((select prosrc from pg_proc where oid = 'public.zz_obj_novo_sql()'::regprocedure), 51) = E'select public.exige_nao_parceira(); /* agencias */\n',
    'zz_obj_novo_sql: guarda';
end $$;
SQL
  echo "zzz409 com a seção 0: portão verde, camada e guarda nos objetos novos"
  { echo 'begin;'; sed -n '/^-- ===== 0) objetos novos/,/^-- ===== 1) papel/p' "$z409"
    echo "select current_setting('zzz409.novos');"; echo 'rollback;'; } > "$DIR/secao0.sql"
  [ "$(P -tA -f "$DIR/secao0.sql" | tail -n 1)" = '{"tabelas" : [], "rls_ligado" : [], "protegidas" : [], "puladas" : []}' ] \
    || { echo "FALHOU: a seção 0 da zzz409 não é no-op sem objeto novo"; exit 1; }
  echo "zzz409 seção 0 sem objeto novo: nada muda"
  for f in "${novas[@]}"; do
    [ "$(P -tAc "select count(*) from public.b7_migracoes where arquivo = '$(basename "$f")'")" = 1 ] || { echo "FALHOU: $f não registrada"; exit 1; }
    { echo 'begin isolation level repeatable read;'; cat "$f"; printf '\n;\nselect public.agencias_exigir_isolamento();\ncommit;\n'; } > "$DIR/embrulhada.sql"
    P -f "$DIR/embrulhada.sql" >/dev/null   # idempotente
    echo "aplicada pelo aplicador e de novo: $f"
  done
fi
for t in testes/sql/agencias-etapa[2-9]*.test.sql; do   # etapa 2, depois etapa 3 (zzz409: agencias_dono)
  [ -f "$t" ] || continue
  P -f "$t"; echo "passou: $t"
done
# ===== banco como o real: arquivo já registrado roda com o texto que estava no repositório quando foi aplicado =====
# O #302 mudou a zzz401 (já aplicada e registrada no banco real em 12/2026): o banco real tem agencias_verificar() da
# zzz401 VELHA (testes/sql/zzz401-producao.sql, o texto de antes do #302) mais as trocas da zzz402 e da zzz409. Aqui:
# zzz396..zzz400 + a zzz401 velha, registradas; zzz402..zzz409 pelo aplicador (como lá); o ensaio (só as não
# registradas, como o aplicador); zzz410..zzz412 pelo aplicador. No fim, agencias_verificar() tem de ser IGUAL à da
# cadeia de cima (zzz401 nova).
P -c 'create database producao' >/dev/null
Q() { PGOPTIONS="--client-min-messages=warning $ESBOCO" psql -h "$DIR" -p $PORTA -U postgres -d producao -v ON_ERROR_STOP=1 -q "$@"; }
APLICARP() { B7_SQL_LOCAL="host=$DIR port=$PORTA user=postgres dbname=producao options='$ESBOCO -c client_min_messages=warning'" bash .github/publicar/aplicar-sql.sh "$@" >/dev/null; }
for f in esbocos-agencias esbocos-auth esbocos-agencias-reais esbocos-agencias-portal esbocos-agencias-etapa2; do Q -f "testes/sql/$f.sql" >/dev/null; done
Q -f "$DIR/corpos-zzz413.sql" >/dev/null
for f in supabase/sql/zzz39[6-9]_*.sql supabase/sql/zzz400_*.sql testes/sql/zzz401-producao.sql; do Q -f "$f" >/dev/null; done
for f in supabase/sql/zzz39[6-9]_*.sql supabase/sql/zzz40[01]_*.sql; do
  Q -c "insert into public.b7_migracoes (arquivo, versao) values ('$(basename "$f")', 'producao')" >/dev/null
done
ate409=(); depois409=()
for f in supabase/sql/zzz4[0-9][0-9]_*.sql; do n=$(basename "$f"); [ "${n:3:3}" -ge 402 ] || continue
  if [ "${n:3:3}" -le 409 ]; then ate409+=("$f"); else depois409+=("$f"); fi; done
APLICARP "${ate409[@]}"
echo "produção: zzz401 velha + zzz402..zzz409 pelo aplicador"
# o ensaio aqui pula as registradas (zzz396..zzz409) e roda só zzz410..zzz413 sobre a zzz401 velha, como o banco real
bash .github/publicar/ensaio-agencias.sh > "$DIR/ensaio-p.sql"; saida=$(Q -f "$DIR/ensaio-p.sql" 2>&1 || true)
pul='"puladas" : \["zzz396", "zzz397", "zzz398", "zzz399", "zzz400", "zzz401", "zzz402", "zzz403", "zzz404", "zzz405", "zzz406", "zzz407", "zzz408", "zzz409"\]'
if ! printf '%s' "$saida" | grep -q "$pul" \
   || ! printf '%s' "$saida" | grep -Eq '"clientes_b7" : [0-9]+, "verificacao" : \{"ok": true, ' \
   || ! printf '%s' "$saida" | grep -Eq '"isolamento" : \{"zzz410": \{"ms": [0-9]+, "ok": true, [^}]*\}, "zzz411": \{"ms": [0-9]+, "ok": true, [^}]*\}, "zzz412": \{"ms": [0-9]+, "ok": true, [^}]*\}, "zzz410_repeticao": \{"ms": [0-9]+, "ok": true' \
   || ! printf '%s' "$saida" | grep -q 'ENSAIO-PASSO: zzz409_agencias_dono.sql (registrada: pulada)'; then
  printf '%s\n' "$saida" | grep -E 'ERROR|ENSAIO:' | cut -c1-600 | head -5; echo "FALHOU: ensaio no banco como o real"; exit 1
fi
[ "$(Q -tAc "select count(*) from public.b7_migracoes where arquivo like 'zzz41%'")" = 0 ] || { echo "FALHOU: o ensaio registrou"; exit 1; }
echo "produção: o ensaio pulou as registradas e rodou zzz410..zzz413 verde"
APLICARP "${depois409[@]}" || { echo "FALHOU: zzz410..zzz412 não aplicam sobre o banco real (zzz401 velha)"; exit 1; }
[ "$(Q -tAc "select md5(prosrc) from pg_proc where oid = 'public.agencias_verificar()'::regprocedure")" \
  = "$(P -tAc "select md5(prosrc) from pg_proc where oid = 'public.agencias_verificar()'::regprocedure")" ] \
  || { echo "FALHOU: agencias_verificar() do banco real (zzz401 velha) difere da cadeia com a zzz401 nova"; exit 1; }
echo "produção: zzz410..zzz413 aplicadas pelo aplicador; agencias_verificar() igual à da cadeia nova"
# destrava de emergência (supabase/sql/agencias-emergencia.sql): num banco NOVO só com o esboço (precisa do "antes")
P -c 'create database emergencia' >/dev/null
E() { PGOPTIONS=--client-min-messages=warning psql -h "$DIR" -p $PORTA -U postgres -d emergencia -v ON_ERROR_STOP=1 -q "$@"; }
E -f testes/sql/esbocos-agencias.sql >/dev/null
E -f testes/sql/esbocos-agencias-reais.sql >/dev/null
E -f testes/sql/agencias-emergencia.test.sql; echo "passou: testes/sql/agencias-emergencia.test.sql"
echo "OK: agências"
