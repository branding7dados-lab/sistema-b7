-- Simula o banco real: definições no ar com mudanças feitas FORA do repo, sobre as do repo (cliente-inativo.sh, cenário 2).
-- A zzz413 tem de aplicar o filtro e manter cada uma destas mudanças.
create or replace function pg_temp.zz_trocar(f regprocedure, antes text, depois text) returns void language plpgsql as $$
declare s text := (select prosrc from pg_proc where oid = f); d text := pg_get_functiondef(f);
begin
  if position(antes in s) = 0 then raise exception 'esboço: % sem o trecho %', f, antes; end if;
  execute replace(d, s, replace(s, antes, depois));
end $$;
-- guarda da zzz399 no começo (sql: 1ª instrução; plpgsql: declare antes do begin) e auth.uid() trocado pela zzz409
do $$ declare s text := (select prosrc from pg_proc where oid = 'public.meu_dia()'::regprocedure);
begin   -- como a zzz399 faz em sql: a linha antes do corpo inteiro
  execute replace(pg_get_functiondef('public.meu_dia()'::regprocedure), s, E'select public.exige_nao_parceira(); /* agencias */\n' || s);
end $$;
select pg_temp.zz_trocar('public.meu_dia()', 'auth.uid()', 'public.agencias_uid()');
select pg_temp.zz_trocar('public.gestao_prazos(integer)', E'\nbegin\n',
  E'\ndeclare _guarda_parceira boolean := public.exige_nao_parceira() is null; /* agencias */\nbegin\n');
select pg_temp.zz_trocar('public.widget_hoje(text)', E'\nbegin\n',
  E'\ndeclare _guarda_parceira boolean := public.exige_nao_parceira() is null; /* agencias */\nbegin\n');
-- comentário e texto mudados no banco, longe das âncoras
select pg_temp.zz_trocar('public.prazos_em_risco()', '''ninguém pegou''', '''ninguém pegou ainda'' /* ajuste no banco */');
select pg_temp.zz_trocar('public.relatorio_mes(integer,integer)', '''versoes_por_arte'', de.versoes,',
  '''versoes_por_arte'', de.versoes, ''extra_no_banco'', true,');
-- dono que não é superusuário (como o agencias_dono da zzz409) e grants que têm de ficar
do $$ begin create role zz_dono nologin; exception when duplicate_object then null; end $$;
do $$ begin create role agencias_dono nologin; exception when duplicate_object then null; end $$;   -- dono das 2 novas
grant usage on schema public, auth to zz_dono, agencias_dono;
grant select on all tables in schema public to zz_dono, agencias_dono;   -- (no banco real a zzz409 dá os privilégios ao agencias_dono)
grant execute on function public.notif_hoje(), public.sou_equipe(), public.sou_equipe_interna(), public.exige_nao_parceira(),
  public.agencias_uid() to zz_dono;
alter function public.meu_dia() owner to zz_dono;
alter function public.meu_dia() set statement_timeout = '7s';
grant execute on function public.meu_dia(), public.gestao_prazos(integer) to authenticated;
