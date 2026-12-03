-- Teste do destrava de emergência (supabase/sql/agencias-emergencia.sql), num banco NOVO só com o esboço:
-- semeia dados (tudo da B7, como antes das zzz), conta o que AB (admin B7), UC (portal) e anon veem em toda
-- relação de public e storage.objects (e o resultado de funções definer de amostra), aplica zzz396..zzz401,
-- roda o destrava e confere: nenhuma agencia_camada, nenhuma linha de guarda, views e funções de volta à
-- definição de antes, e as mesmas contagens de antes para AB, UC e anon. Rodado por testes/sql/agencias.sh.
\set ON_ERROR_STOP 1

-- dados (antes das zzz: sem agencia_id)
insert into perfis (id, nome, username, papel) values
  ('00000000-0000-0000-0000-0000000e00a1', 'Admin B7', 'emg_ab', 'admin'),
  ('00000000-0000-0000-0000-0000000e00c1', 'Portal', 'emg_uc', 'cliente');
insert into clientes (id, nome) values ('00000000-0000-0000-0000-0000000e0cb0', 'CB emergência');
insert into perfil_clientes (client_id, perfil_id) values ('00000000-0000-0000-0000-0000000e0cb0', '00000000-0000-0000-0000-0000000e00c1');
insert into conteudos (client_id) values ('00000000-0000-0000-0000-0000000e0cb0');
insert into roteiros (client_id) values ('00000000-0000-0000-0000-0000000e0cb0'), (null);
insert into storage.objects (bucket_id, name) values ('emg', 'b7.png');
-- tabela sem RLS (a zzz397 liga o RLS com agencia_legado; o destrava desliga de novo)
create table public.zz_emg_sem_rls (id int, client_id uuid);
grant select on public.zz_emg_sem_rls to authenticated, anon;
insert into public.zz_emg_sem_rls values (1, '00000000-0000-0000-0000-0000000e0cb0'), (2, null);
-- funções definer de amostra (as três formas que a zzz399 protege) e uma procedure
create function public.zz_emg_pl() returns bigint language plpgsql security definer as $$
declare n bigint;
begin
  select count(*) into n from public.conteudos;
  return n;
end $$;
create function public.zz_emg_sql() returns bigint language sql stable security definer as $$ select count(*) from public.roteiros $$;
create function public.zz_emg_atom(p int) returns int language sql immutable security definer begin atomic select p + 1; end;
create function public.zz_emg_ret(p int) returns int language sql immutable strict security definer return p + 2;

-- fotografia: o que cada um vê, definições de views e funções, políticas
create or replace function pg_temp.foto() returns table (quem text, obj text, n text) language plpgsql as $$
declare u record; r record; v text;
begin
  for u in select * from (values ('AB', '00000000-0000-0000-0000-0000000e00a1'), ('UC', '00000000-0000-0000-0000-0000000e00c1'),
                                 ('anon', null)) x(q, uid) loop
    perform set_config('teste.uid', coalesce(u.uid, ''), false);
    for r in select c.oid::regclass::text as rel from pg_class c
              where (c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'p', 'v', 'm')
                     and c.relname not in ('agencias', 'agencias_funcoes_sem_guarda'))   -- criadas pelas zzz
                 or c.oid = 'storage.objects'::regclass
              union all select x from unnest(array['zz_emg_pl()', 'zz_emg_sql()', 'zz_emg_atom(1)', 'zz_emg_ret(1)']) x
              order by 1 loop
      if u.uid is null then set role anon; else set role authenticated; end if;
      begin
        if r.rel like '%(%' then execute 'select public.' || r.rel || '::text' into v;
        else execute format('select count(*)::text from %s', r.rel) into v; end if;
      exception when others then v := 'ERRO:' || sqlstate;
      end;
      reset role;
      quem := u.q; obj := r.rel; n := v; return next;
    end loop;
  end loop;
  perform set_config('teste.uid', '', false);
end $$;
create temp table antes_vistas as select * from pg_temp.foto();
create temp table antes_views as
select c.relname, pg_get_viewdef(c.oid) as def, c.reloptions from pg_class c
 where c.relnamespace = 'public'::regnamespace and c.relkind = 'v';
create temp table antes_funcoes as
select p.oid::regprocedure::text as sig, pg_get_functiondef(p.oid) as def, p.proacl::text as acl, p.proowner
  from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind in ('f', 'p');
create temp table antes_politicas as
select c.oid::regclass::text as rel, p.polname, c.relrowsecurity from pg_policy p join pg_class c on c.oid = p.polrelid;
create temp table antes_rls as
select c.oid::regclass::text as rel, c.relrowsecurity from pg_class c
 where c.relnamespace in ('public'::regnamespace, 'storage'::regnamespace) and c.relkind in ('r', 'p');

-- aplica as migrações
\i supabase/sql/zzz396_agencias_base.sql
\i supabase/sql/zzz397_agencias_camada.sql
\i supabase/sql/zzz398_agencias_views.sql
\i supabase/sql/zzz399_agencias_rpcs.sql
\i supabase/sql/zzz400_agencias_storage.sql
\i supabase/sql/zzz401_agencias_verificacao.sql
-- complementar como a da zzz402 (agencia_camada_apagar em sistema_config): o destrava também tira
create policy agencia_camada_apagar on public.sistema_config as restrictive for delete to public
  using ((select not public.sou_parceira()));

-- o teste só vale se as zzz de fato mudaram as coisas
do $$
begin
  assert (select count(*) from pg_policy where polname = 'agencia_camada') > 100, 'pré: agencia_camada aplicada';
  assert exists (select 1 from pg_policy where polname = 'agencia_legado' and polrelid = 'public.zz_emg_sem_rls'::regclass), 'pré: agencia_legado';
  assert (select count(*) from pg_proc p where p.pronamespace = 'public'::regnamespace
            and position('/* agencias */' in pg_get_functiondef(p.oid)) > 0 and p.proname like 'zz\_emg\_%') = 4, 'pré: 4 guardas';
  assert (select count(*) from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind = 'v'
            and position('/* agencias */' in pg_get_viewdef(c.oid)) > 0) > 0, 'pré: views embrulhadas';
  assert (public.agencias_verificar() ->> 'ok')::boolean, 'pré: verificação ok';
end $$;

-- com agência parceira cadastrada, o destrava recusa e não muda nada
insert into agencias (id, nome) values ('00000000-0000-0000-0000-0000000e00e7', 'P emergência');
\echo '(erro esperado a seguir: agencias-emergencia ... há agência parceira cadastrada)'
\set ON_ERROR_STOP 0
\i supabase/sql/agencias-emergencia.sql
\set ON_ERROR_STOP 1
select set_config('teste.emg', :'LAST_ERROR_MESSAGE', false) is null;
do $$
begin
  assert current_setting('teste.emg') like 'agencias-emergencia: há agência parceira cadastrada%', 'recusa com parceira: ' || current_setting('teste.emg');
  assert (select count(*) from pg_policy where polname = 'agencia_camada') > 100, 'recusa: nada mudou';
end $$;
delete from agencias where id = '00000000-0000-0000-0000-0000000e00e7';

-- destrava (duas vezes: a segunda não acha nada)
\i supabase/sql/agencias-emergencia.sql
\i supabase/sql/agencias-emergencia.sql

do $$
declare v text;
begin
  select string_agg(c.oid::regclass::text || ' ' || p.polname, ', ') into v from pg_policy p join pg_class c on c.oid = p.polrelid
   where p.polname = 'agencia_camada' or p.polname like 'agencia\_camada\_%';
  assert v is null, 'sobrou agencia_camada em: ' || v;
  select string_agg(p.oid::regprocedure::text, ', ') into v from pg_proc p
   where p.pronamespace = 'public'::regnamespace and p.proname <> 'agencias_verificar'
     and (position('exige_nao_parceira() is null; /* agencias */' in p.prosrc) > 0
          or position('select public.exige_nao_parceira(); /* agencias */' in p.prosrc) > 0
          or position('AS "/* agencias */"' in pg_get_functiondef(p.oid)) > 0);
  assert v is null, 'sobrou guarda em: ' || v;
  -- políticas e RLS: iguais a antes (agencia_legado saiu com o RLS desligado de novo)
  select string_agg(coalesce(a.rel, d.rel) || '.' || coalesce(a.polname, d.polname), ', ') into v
    from antes_politicas a
    full join (select c.oid::regclass::text as rel, p.polname from pg_policy p join pg_class c on c.oid = p.polrelid) d
      on d.rel = a.rel and d.polname = a.polname
   where (a.rel is null or d.rel is null) and coalesce(a.rel, d.rel) <> 'agencias';   -- agencias (zzz396) fica
  assert v is null, 'políticas diferentes de antes: ' || v;
  select string_agg(a.rel, ', ') into v from antes_rls a join pg_class c on c.oid = a.rel::regclass
   where c.relrowsecurity <> a.relrowsecurity;
  assert v is null, 'RLS diferente de antes em: ' || v;
  -- views: a definição de antes (desembrulhadas), mesmas reloptions
  select string_agg(a.relname, ', ') into v from antes_views a join pg_class c on c.relname = a.relname and c.relnamespace = 'public'::regnamespace
   where pg_get_viewdef(c.oid) <> a.def or c.reloptions is distinct from a.reloptions;
  assert v is null, 'views diferentes de antes: ' || v;
  -- funções: a definição de antes (a forma RETURN volta como BEGIN ATOMIC … RETURN …; END), mesmo dono e grants;
  -- sou_admin_pleno fica com o "and not sou_parceira()" da zzz396 (documentado)
  select string_agg(a.sig, ', ') into v from antes_funcoes a join pg_proc p on p.oid = a.sig::regprocedure
   where a.sig <> 'sou_admin_pleno()'
     and (regexp_replace(pg_get_functiondef(p.oid), E'\nBEGIN ATOMIC\n RETURN ([^\n]*);\nEND\n$', E'\nRETURN \\1\n') <> a.def
          or p.proacl::text is distinct from a.acl or p.proowner <> a.proowner);
  assert v is null, 'funções diferentes de antes: ' || v;
  -- o que AB, UC e anon veem: igual a antes
  select string_agg(format('%s %s: %s -> %s', coalesce(a.quem, d.quem), coalesce(a.obj, d.obj), a.n, d.n), '; ') into v
    from antes_vistas a full join pg_temp.foto() d using (quem, obj)
   where a.n is distinct from d.n;
  assert v is null, 'B7/portal/anon veem diferente de antes: ' || v;
  assert (select count(*) from antes_vistas where n not like 'ERRO:%' and n <> '0') >= 30, 'a comparação conta linhas de verdade';
end $$;
