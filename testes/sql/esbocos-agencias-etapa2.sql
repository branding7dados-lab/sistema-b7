-- Etapa 2 (zzz402): definições REALISTAS das funções que a zzz402 embrulha ou destrava, recriadas sobre os stubs do
-- esboço ANTES das zzz396..zzz401 (como estão no banco real quando a zzz402 chega). Carregado pelo agencias.sh depois
-- do ensaio (o ensaio roda sobre o esboço puro) e antes das migrações.
--   • modulos_efetivos(uuid) e tem_acesso_modulo(text): cópia de supabase/sql/migration_funcoes_e_acessos.sql;
--   • nivel_modulo(text, uuid) e modulos_niveis(uuid): não versionadas (zzz215/zzz216 foram aplicadas direto no banco);
--     aqui uma versão fiel ao relatório zzz215 (0 sem acesso, 1 ver, 2 editar, 3 total; admin sempre 3; p_id padrão
--     auth.uid(), como a política "nivel_modulo('video')" da migration_acoes pressupõe);
--   • minhas_acoes(): supabase/sql/migration_acoes.sql;  • sistema_avisos(): supabase/sql/migration_abertura_cenas.sql
--     (a mais nova);  • textos_padrao(): supabase/sql/migration_textos_e_recursos.sql.
-- Todas security definer, sem anon, executáveis por authenticated (como no inventário do banco real).
-- No banco real tem_acesso_modulo e nivel_modulo são chamadas por políticas (inventário: em_politica): a tabela
-- zz_esboco_fecho_modulos só existe para pô-las no FECHO da zzz399 aqui também (senão ganhariam a guarda).

create or replace function public.modulos_efetivos(p_id uuid) returns text[]
language sql stable security definer set search_path = public as $$
  select case
    when p_id is distinct from auth.uid() and not public.sou_admin() then '{}'::text[]
    else coalesce((
      select case
        when p.estado <> 'ativa' or p.papel = 'cliente' then '{}'::text[]
        when p.eh_admin then (select array_agg(m.id order by m.ordem) from public.modulos m)
        else (select array_agg(m.id order by m.ordem) from public.modulos m
               where (exists (select 1 from public.funcao_modulos fm where fm.funcao = p.funcao and fm.modulo = m.id)
                      or exists (select 1 from public.perfil_modulos pm where pm.perfil_id = p.id and pm.modulo = m.id and pm.efeito = 'permitir'))
                 and not exists (select 1 from public.perfil_modulos pm where pm.perfil_id = p.id and pm.modulo = m.id and pm.efeito = 'negar'))
      end
      from public.perfis p where p.id = p_id), '{}'::text[])
  end
$$;

create or replace function public.tem_acesso_modulo(p_modulo text) returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce(p_modulo = any(public.modulos_efetivos(auth.uid())), false)
$$;

create or replace function public.nivel_modulo(p_modulo text, p_id uuid default auth.uid()) returns integer
language sql stable security definer set search_path = public as $$
  select coalesce((
    select case
      when p.estado <> 'ativa' or p.papel = 'cliente' then 0
      when p.eh_admin then 3
      when exists (select 1 from public.perfil_modulos pm where pm.perfil_id = p.id and pm.modulo = p_modulo and pm.efeito = 'negar') then 0
      else coalesce(greatest(
        (select max(case coalesce(pm.nivel, 'total') when 'ver' then 1 when 'editar' then 2 else 3 end)
           from public.perfil_modulos pm where pm.perfil_id = p.id and pm.modulo = p_modulo and pm.efeito = 'permitir'),
        (select max(case fm.nivel when 'ver' then 1 when 'editar' then 2 else 3 end)
           from public.funcao_modulos fm where fm.funcao = p.funcao and fm.modulo = p_modulo)), 0)
    end
    from public.perfis p where p.id = p_id), 0)
$$;

create or replace function public.modulos_niveis(p_id uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce((select jsonb_object_agg(m, public.nivel_modulo(m, p_id)) from unnest(public.modulos_efetivos(p_id)) m), '{}'::jsonb)
$$;

create or replace function public.minhas_acoes()
returns jsonb language sql stable security definer set search_path = public as $$
  select case when auth.uid() is null then '{}'::jsonb
    else coalesce((select jsonb_object_agg(a.id, (public._acao_de(a.id, auth.uid()) ->> 'v')::boolean) from public.acoes a), '{}'::jsonb) end
$$;

create or replace function public.sistema_avisos()
 returns jsonb
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select jsonb_build_object('agora', now(), 'sessao', public.sessao_valida(),
    'aparencia', case when public.sou_equipe_interna()
                      then coalesce((select valor from public.sistema_config where chave = 'aparencia'), '{}'::jsonb) end,
    'abertura', (select coalesce(c.valor -> 'pessoas' ->> auth.uid()::text, c.valor ->> 'padrao')
                   from public.sistema_config c where c.chave = 'abertura'),
    'carregamento', (select c.valor ->> 'carregamento' from public.sistema_config c where c.chave = 'abertura'),
    'manutencao', (
    select c.valor - 'por'
      from public.sistema_config c
     where c.chave = 'manutencao'
       and coalesce((c.valor ->> 'ativo')::boolean, false)
       and (c.valor ->> 'fim' is null or (c.valor ->> 'fim')::timestamptz > now())
       and (public.sou_equipe_interna() or coalesce((c.valor ->> 'portal')::boolean, false))
       and (public.sou_admin() or (c.valor ->> 'inicio')::timestamptz <= now() + interval '10 minutes')));
$function$;

create or replace function public.textos_padrao()
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  select coalesce((
    select case when public.sou_equipe_interna() then c.valor
                else (select coalesce(jsonb_object_agg(t.key, t.value), '{}'::jsonb)
                        from jsonb_each(c.valor) t where t.key like 'portal\_%') end
      from public.sistema_config c where c.chave = 'textos'), '{}'::jsonb);
$$;

revoke all on function public.modulos_efetivos(uuid), public.tem_acesso_modulo(text), public.nivel_modulo(text, uuid),
  public.modulos_niveis(uuid), public.minhas_acoes(), public.sistema_avisos(), public.textos_padrao() from public, anon;
grant execute on function public.modulos_efetivos(uuid), public.tem_acesso_modulo(text), public.nivel_modulo(text, uuid),
  public.modulos_niveis(uuid), public.minhas_acoes(), public.sistema_avisos(), public.textos_padrao() to authenticated;

create table if not exists public.zz_esboco_fecho_modulos (id int);
alter table public.zz_esboco_fecho_modulos enable row level security;
grant select on public.zz_esboco_fecho_modulos to authenticated;
drop policy if exists zz_esboco_fecho on public.zz_esboco_fecho_modulos;
create policy zz_esboco_fecho on public.zz_esboco_fecho_modulos for select to authenticated
  using (public.tem_acesso_modulo('kanban') or public.nivel_modulo('video') > 0);

-- "antes" da zzz402 (para o teste conferir que a cópia _base é exata e que o OID se mantém)
create schema if not exists teste;
drop table if exists teste.funcoes_antes;
create table teste.funcoes_antes as
  select p.proname::text as nome, p.oid as oid, p.oid::regprocedure::text as sig, p.prosrc, p.proconfig::text as config,
         p.provolatile, p.prosecdef, pg_get_function_arguments(p.oid) as args, pg_get_function_result(p.oid) as resultado
    from pg_proc p
   where p.pronamespace = 'public'::regnamespace
     and p.proname in ('modulos_efetivos', 'tem_acesso_modulo', 'nivel_modulo', 'modulos_niveis',
                       'minhas_acoes', 'sistema_avisos', 'textos_padrao');

-- no banco real arquivo é a chave primária (zzz384); o esboço não traz restrições e o aplicador usa "on conflict (arquivo)"
create unique index if not exists b7_migracoes_arquivo_esboco on public.b7_migracoes (arquivo);
