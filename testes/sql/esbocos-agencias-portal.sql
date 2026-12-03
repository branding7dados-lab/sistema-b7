-- Esboço local: o portal (papel 'cliente') só enxerga as linhas dos clientes dele, como no banco real.
-- O esboço gerado (esboco-agencias.mjs) troca toda permissiva por using (true): o portal veria tudo, e a camada deixa o
-- portal livre (agencia_livre) — no banco real quem o fecha são as permissivas originais (posso_ver_cliente etc.).
-- Aqui as permissivas de leitura (select/all) das tabelas com cliente passam a usar esboco.zz_portal_ve(<cliente>):
-- verdade para quem não é portal; para o portal, só cliente ligado a ele em perfil_clientes. Continuam permissivas:
-- uma permissiva a mais, frouxa, ainda vaza (é o que a agencias_verificar() precisa poder acusar).
-- Os testes da etapa 1 (escritos sobre o portal que vê tudo) rodam com esboco.portal_livre = on (agencias.sh).
-- Fora do schema public e com nome sem par em public: não entra no fecho das políticas da zzz399/agencias_verificar.
create schema if not exists esboco;
grant usage on schema esboco to public;
create or replace function esboco.zz_portal_ve(p uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select current_setting('esboco.portal_livre', true) = 'on'
      or coalesce((select pe.papel from public.perfis pe where pe.id = auth.uid()), '') <> 'cliente'
      or exists (select 1 from public.perfil_clientes pc where pc.perfil_id = auth.uid() and pc.client_id = p)
$$;
grant execute on function esboco.zz_portal_ve(uuid) to public;
do $$
declare r record;
begin
  for r in
    select pol.polname, c.oid::regclass as t,
           case when c.relname = 'clientes' then 'id'
                else (select a.attname from pg_attribute a
                       where a.attrelid = c.oid and a.attnum > 0 and not a.attisdropped
                         and a.attname in ('client_id', 'cliente_id') and a.atttypid = 'uuid'::regtype
                       order by a.attname = 'client_id' desc limit 1) end as col
      from pg_policy pol join pg_class c on c.oid = pol.polrelid
     where c.relnamespace = 'public'::regnamespace and pol.polpermissive and pol.polcmd in ('r', '*')
  loop
    continue when r.col is null;
    execute format('alter policy %I on %s using (esboco.zz_portal_ve(%I))', r.polname, r.t, r.col);
  end loop;
end $$;
-- posso_ver_cliente (stub true no esboço): as views de dono do portal (conteudos_portal etc.) filtram por ela (donas
-- ignoram RLS). Aqui, como no banco real, o portal só passa no cliente ligado a ele; os demais, como o stub (true).
create or replace function public.posso_ver_cliente(alvo uuid) returns boolean
language sql stable as $$ select esboco.zz_portal_ve(alvo) $$;
