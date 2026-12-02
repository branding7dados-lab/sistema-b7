-- Definições REAIS (versionadas em supabase/sql) dos ajudantes de papel, recriadas depois do esboço,
-- cujas funções são só stubs. Cópia fiel: meu_papel/sou_equipe/sou_admin (migration_auth.sql),
-- sou_equipe_interna (migration_video.sql), sou_financeiro/sou_admin_pleno (zzz387_financeiro.sql).
create or replace function public.meu_papel()
returns text
language sql stable security definer set search_path = public
as $$
  select p.papel from public.perfis p
   where p.id = auth.uid() and p.estado = 'ativa'
$$;

create or replace function public.sou_equipe()
returns boolean
language sql stable security definer set search_path = public
as $$
  select coalesce(public.meu_papel() in ('admin', 'coordenador'), false)
$$;

create or replace function public.sou_admin()
returns boolean
language sql stable security definer set search_path = public
as $$
  select coalesce(public.meu_papel() = 'admin', false)
$$;

create or replace function public.sou_equipe_interna()
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce(public.meu_papel() in ('admin', 'coordenador', 'designer', 'videomaker'), false)
$$;

create or replace function public.sou_financeiro()
returns boolean language sql stable security definer set search_path to 'public'
as $$ select coalesce((select financeiro from public.perfis where id = auth.uid()), false) $$;
create or replace function public.sou_admin_pleno()
returns boolean language sql stable security definer set search_path to 'public'
as $$ select coalesce(public.sou_admin(), false) and not public.sou_financeiro() $$;
grant execute on function public.meu_papel(), public.sou_equipe(), public.sou_admin(), public.sou_equipe_interna(),
  public.sou_financeiro(), public.sou_admin_pleno() to authenticated, anon;
