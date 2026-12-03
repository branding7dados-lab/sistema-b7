-- AGÊNCIAS PARCEIRAS — BASE (etapa 1, tarefa 2)
-- Cria public.agencias (a B7 é a linha fixa ...0b7), agencia_id em perfis e clientes, os ajudantes
-- minha_agencia / sou_parceira / agencia_tem_modulo / cliente_da_minha_agencia / exige_nao_parceira,
-- a leitura da própria agência e o fechamento de sou_admin_pleno() para quem é de parceira.
-- Quem já existe fica na B7, então nada muda para a B7 nem para o portal. Pode rodar mais de uma vez.

begin;
set local lock_timeout = '5s';

create table if not exists public.agencias (
  id uuid primary key,
  nome text not null,
  ativa boolean not null default true,
  modulos text[] not null default '{}',
  recursos jsonb not null default '{}'::jsonb,
  criada_em timestamptz not null default now()
);

insert into public.agencias (id, nome, modulos) values (
  '00000000-0000-0000-0000-0000000000b7', 'B7',
  array['clientes', 'linhas', 'roteiros', 'gravacoes', 'video', 'legendas', 'design', 'publicacoes', 'aprovacoes',
        'semanas', 'kanban', 'calendario', 'oportunidades', 'whatsapp', 'lixeira', 'equipe', 'operacoes', 'site'])
on conflict do nothing;

-- colunas: primeiro anuláveis com padrão, preenche, só então não nulas + FK + índice
alter table public.perfis   add column if not exists agencia_id uuid default '00000000-0000-0000-0000-0000000000b7';
alter table public.clientes add column if not exists agencia_id uuid default '00000000-0000-0000-0000-0000000000b7';
update public.perfis   set agencia_id = '00000000-0000-0000-0000-0000000000b7' where agencia_id is null;
update public.clientes set agencia_id = '00000000-0000-0000-0000-0000000000b7' where agencia_id is null;
alter table public.perfis   alter column agencia_id set not null;
alter table public.clientes alter column agencia_id set not null;
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'perfis_agencia_id_fkey' and conrelid = 'public.perfis'::regclass) then
    alter table public.perfis add constraint perfis_agencia_id_fkey foreign key (agencia_id) references public.agencias(id);
  end if;
  if not exists (select 1 from pg_constraint where conname = 'clientes_agencia_id_fkey' and conrelid = 'public.clientes'::regclass) then
    alter table public.clientes add constraint clientes_agencia_id_fkey foreign key (agencia_id) references public.agencias(id);
  end if;
end $$;
create index if not exists perfis_agencia_id_idx on public.perfis (agencia_id);
create index if not exists clientes_agencia_id_idx on public.clientes (agencia_id);

-- ajudantes (a agência do perfil não depende do estado dele: perfil inativo de parceira continua parceira)
create or replace function public.minha_agencia()
returns uuid language sql stable security definer set search_path = public as $$
  select p.agencia_id from public.perfis p where p.id = auth.uid()
$$;

create or replace function public.sou_parceira()
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce(public.minha_agencia() <> '00000000-0000-0000-0000-0000000000b7'::uuid, false)
$$;

create or replace function public.agencia_tem_modulo(p text)
returns boolean language sql stable security definer set search_path = public as $$
  select not public.sou_parceira()
      or coalesce((select p = any (a.modulos) from public.agencias a where a.id = public.minha_agencia()), false)
$$;

create or replace function public.cliente_da_minha_agencia(p uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select case
    when auth.uid() is null or public.meu_papel() = 'cliente' then true
    when p is null or not exists (select 1 from public.clientes c where c.id = p) then not public.sou_parceira()  -- nulo ou órfão
    else exists (select 1 from public.clientes c where c.id = p and c.agencia_id = public.minha_agencia())
  end
$$;

create or replace function public.exige_nao_parceira()
returns void language plpgsql volatile security definer set search_path = public as $$
begin
  if public.sou_parceira() then
    raise exception 'Recurso não liberado para a sua agência.' using errcode = '42501';
  end if;
end $$;

revoke all on function public.minha_agencia(), public.sou_parceira(), public.agencia_tem_modulo(text),
  public.cliente_da_minha_agencia(uuid), public.exige_nao_parceira() from public;
grant execute on function public.minha_agencia(), public.sou_parceira(), public.agencia_tem_modulo(text),
  public.cliente_da_minha_agencia(uuid), public.exige_nao_parceira() to authenticated, anon;

-- RLS: cada agência lê só a própria linha; escrita só por RPC (etapa 2)
alter table public.agencias enable row level security;
drop policy if exists agencias_leitura on public.agencias;
create policy agencias_leitura on public.agencias for select to authenticated using (id = public.minha_agencia());
grant select on public.agencias to authenticated;

-- sou_admin_pleno() ganha "and not sou_parceira()", NA DEFINIÇÃO QUE ESTÁ NO AR (como a zzz394)
do $$
declare d text; n text;
begin
  select pg_get_functiondef(p.oid) into d from pg_proc p join pg_namespace s on s.oid = p.pronamespace
   where s.nspname = 'public' and p.proname = 'sou_admin_pleno' and pg_get_function_identity_arguments(p.oid) = '';
  if d is null then raise exception 'zzz396: sou_admin_pleno não existe.'; end if;
  if position('sou_parceira' in d) = 0 then
    n := regexp_replace(d, '(AS \$(\w*)\$)(.*)(\$\2\$)', '\1select (\3) and not public.sou_parceira()\4');
    if n = d then raise exception 'zzz396: não achei o corpo de sou_admin_pleno.'; end if;
    execute n;
  end if;
  select pg_get_functiondef(p.oid) into d from pg_proc p join pg_namespace s on s.oid = p.pronamespace
   where s.nspname = 'public' and p.proname = 'sou_admin_pleno' and pg_get_function_identity_arguments(p.oid) = '';
  if position('sou_parceira' in d) = 0 then raise exception 'zzz396: sou_admin_pleno não recebeu sou_parceira.'; end if;
end $$;

commit;
