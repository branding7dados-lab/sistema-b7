-- AGÊNCIAS PARCEIRAS — CAMADA RESTRITIVA (etapa 1, tarefa 3)
-- Em toda tabela de public (menos agencias e b7_migracoes) entra a política RESTRITIVA agencia_camada, que só
-- estreita o que as políticas de hoje já liberam: a B7 não vê nada de parceira e a parceira não vê nada da B7.
--   • tabela com client_id (ou cliente_id) uuid: a linha é de cliente da minha agência; nulo = só fora de parceira;
--   • clientes: o cliente é da minha agência;  • perfis: perfil da minha agência (sem agência/sessão: como hoje);
--   • demais: não sou parceira.
-- Portal (papel 'cliente') e anon não são filtrados (mesma regra de cliente_da_minha_agencia).
-- Tabela ainda sem RLS ganha RLS + permissiva agencia_legado (true), para manter o comportamento de hoje.
-- Desempenho: as partes caras rodam UMA vez por consulta ((select ...) vira initplan; o "in (select ...)" vira
-- subplano com hash), em vez de uma chamada por linha. Pode rodar mais de uma vez.

begin;
set local lock_timeout = '5s';

-- sem sessão ou portal: a camada não filtra (primeiro ramo de cliente_da_minha_agencia)
create or replace function public.agencia_livre()
returns boolean language sql stable security definer set search_path = public as $$
  select auth.uid() is null or coalesce(public.meu_papel() = 'cliente', false)
$$;

-- ids dos clientes da minha agência (ignora o RLS de clientes: quem não lê clientes também é filtrado certo)
create or replace function public.clientes_da_minha_agencia()
returns setof uuid language sql stable security definer set search_path = public as $$
  select c.id from public.clientes c where c.agencia_id = public.minha_agencia()
$$;

revoke all on function public.agencia_livre(), public.clientes_da_minha_agencia() from public;
grant execute on function public.agencia_livre(), public.clientes_da_minha_agencia() to authenticated, anon;

do $$
declare
  r record; col text; expr text; sem_rls text[] := '{}';
begin
  for r in
    select c.oid, c.relname, c.relrowsecurity from pg_class c
     where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'p') and not c.relispartition
       and c.relname not in ('agencias', 'b7_migracoes')
     order by c.relname
  loop
    select a.attname into col from pg_attribute a
     where a.attrelid = r.oid and a.attnum > 0 and not a.attisdropped
       and a.attname in ('client_id', 'cliente_id') and a.atttypid = 'uuid'::regtype
     order by a.attname = 'client_id' desc limit 1;

    if r.relname = 'clientes' then
      expr := '(select public.agencia_livre()) or agencia_id = (select public.minha_agencia())';
    elsif r.relname = 'perfis' then
      expr := 'agencia_id = (select public.minha_agencia()) or (select public.minha_agencia()) is null';
    elsif col is not null then
      expr := format('(select public.agencia_livre()) or (%1$I is null and (select not public.sou_parceira()))'
                     ' or %1$I in (select public.clientes_da_minha_agencia())', col);
    else
      expr := '(select not public.sou_parceira())';
    end if;

    if not r.relrowsecurity then
      execute format('alter table public.%I enable row level security', r.relname);
      execute format('drop policy if exists agencia_legado on public.%I', r.relname);
      execute format('create policy agencia_legado on public.%I as permissive for all to public using (true) with check (true)', r.relname);
      sem_rls := sem_rls || r.relname::text;
    end if;

    execute format('drop policy if exists agencia_camada on public.%I', r.relname);
    execute format('create policy agencia_camada on public.%I as restrictive for all to public using (%s) with check (%s)',
                   r.relname, expr, expr);
    col := null;
  end loop;

  if cardinality(sem_rls) > 0 then
    raise notice 'zzz397: RLS ativado (com agencia_legado) em: %', array_to_string(sem_rls, ', ');
  end if;
end $$;

commit;
