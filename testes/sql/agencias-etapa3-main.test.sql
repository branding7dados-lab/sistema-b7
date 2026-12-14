-- Sobreposição com a main: zzz404..zzz408 (excluir cliente em cascata, ajuste do pacote, demanda ao gravar) vêm ANTES
-- da etapa 3 (zzz409..zzz412). Prova que a etapa 3 não desfaz nada delas: os corpos que ficam no banco são os da main
-- (reaplicar a main por cima não muda nenhum), o EXECUTE em _pacote_valido continua revogado de quem a zzz405 tirou, e
-- o gatilho gravacao_item_demanda segue lá. As de security definer passam a ser do agencias_dono (zzz409), como toda
-- função do postgres fora das exceções. Roda DEPOIS da zzz402 em diante (agencias.sh: agencias-etapa[2-9]*).
\set ON_ERROR_STOP 1
create temp table antes as
  select p.oid, p.proname, md5(p.prosrc) as corpo, p.prosecdef, p.proowner::regrole::text as dono, coalesce(p.proconfig, '{}') as cfg
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.proname in ('_gravacao_protege_roteiros', '_clientes_pacote_ajuste', '_gravacao_item_demanda');
do $$ begin
  assert (select count(*) from antes) = 3, 'as três funções da main existem: ' || (select string_agg(proname, ',') from antes);
  assert (select bool_and(dono = 'agencias_dono') from antes where prosecdef),
    'as de security definer da main são do agencias_dono: ' || (select string_agg(proname || '=' || dono, ',') from antes);
  assert (select dono from antes where proname = '_clientes_pacote_ajuste') = 'postgres', '_clientes_pacote_ajuste (invoker) segue do postgres';
  -- zzz405 da main: o ajuste mudado chama _pacote_valido com os direitos do dono de cliente_cadastro_salvar, que depois
  -- da zzz409 é o agencias_dono — ele precisa do EXECUTE (o laço de grants da zzz409); a etapa 3 não dá a mais ninguém
  assert has_function_privilege('agencias_dono', 'public._pacote_valido(jsonb)', 'EXECUTE'),
    'agencias_dono executa _pacote_valido (cliente_cadastro_salvar, dono agencias_dono, dispara _clientes_pacote_ajuste)';
  assert (select p.proowner::regrole::text from pg_proc p where p.oid = 'public.cliente_cadastro_salvar(uuid,jsonb)'::regprocedure) = 'agencias_dono'
      or not (select prosecdef from pg_proc where oid = 'public.cliente_cadastro_salvar(uuid,jsonb)'::regprocedure),
    'cliente_cadastro_salvar (definer) é do agencias_dono';
  assert exists (select 1 from pg_trigger where tgname = 'gravacao_item_demanda' and tgrelid = 'public.gravacao_itens'::regclass
                    and tgfoid = 'public._gravacao_item_demanda()'::regprocedure),
    'zzz406..408 da main: gatilho gravacao_item_demanda segue em gravacao_itens';
  assert exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'demandas_edicao'
                    and column_name = 'criada_ao_gravar'), 'zzz406 da main: demandas_edicao.criada_ao_gravar';
end $$;
begin;
\i supabase/sql/zzz404_excluir_cliente_cascata.sql
\i supabase/sql/zzz405_clientes_pacote_ajuste.sql
\i supabase/sql/zzz406_demanda_ao_gravar.sql
\i supabase/sql/zzz407_demanda_ao_gravar_videomaker.sql
\i supabase/sql/zzz408_demanda_ao_gravar_sem_editor.sql
do $$ begin
  assert not exists (select 1 from antes a join pg_proc p on p.oid = a.oid
                      where md5(p.prosrc) <> a.corpo or p.prosecdef <> a.prosecdef or coalesce(p.proconfig, '{}') <> a.cfg),
    'a etapa 3 não mudou corpo/definer/search_path de função da main: '
      || (select string_agg(a.proname, ',') from antes a join pg_proc p on p.oid = a.oid where md5(p.prosrc) <> a.corpo);
end $$;
rollback;
drop table antes;
