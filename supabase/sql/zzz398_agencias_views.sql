-- AGÊNCIAS PARCEIRAS — VIEWS (etapa 1, tarefa 4)
-- View com security_invoker já passa pela camada agencia_camada das tabelas (zzz397): nada muda nela.
-- View SEM security_invoker roda com os direitos do dono e ignora o RLS, então ganha o filtro de agência por fora:
--   create or replace view <v> with (<reloptions de hoje>) as
--     select * from (<definição no ar>) agencias_v where '/* agencias */'::text is not null and (<filtro>)
--   • expõe client_id (ou cliente_id): a linha é de cliente da minha agência (mesma regra de
--     cliente_da_minha_agencia: portal/anon livres; nulo ou órfão = só fora de parceira);
--   • clientes_resumo: o mesmo com id;  • status_itens_portal: o mesmo pelo cliente do status (report_id);
--   • demais: não sou parceira.
-- minha_sessao fica como está enquanto só devolver a linha de quem chama (where id = auth.uid()).
-- Colunas, dono, grants e comentários seguem (create or replace view os mantém); as reloptions são repostas.
-- O marcador '/* agencias */' é um literal (comentário SQL não sobrevive em pg_get_viewdef): view que já o tem é pulada.
-- As partes caras rodam UMA vez por consulta, como na zzz397. Pode rodar mais de uma vez.

begin;
set local lock_timeout = '5s';

do $$
declare
  r record; def text; col text; filtro text; opcoes text; cli text;
  livre constant text := '(select public.agencia_livre())';
  nao_parceira constant text := '(select not public.sou_parceira())';
begin
  for r in
    select c.oid, c.relname, c.reloptions from pg_class c
     where c.relnamespace = 'public'::regnamespace and c.relkind = 'v'
       and not coalesce((select o.option_value::boolean from pg_options_to_table(c.reloptions) o
                          where o.option_name = 'security_invoker'), false)
     order by c.relname
  loop
    def := pg_get_viewdef(r.oid);
    continue when position('/* agencias */' in def) > 0;
    continue when r.relname = 'minha_sessao' and def ~* 'where\s+\(?\s*id\s*=\s*auth\.uid\(\)\s*\)?\s*;?\s*$';
    def := regexp_replace(def, ';\s*$', '');

    select a.attname into col from pg_attribute a
     where a.attrelid = r.oid and a.attnum > 0 and not a.attisdropped
       and a.attname in ('client_id', 'cliente_id') and a.atttypid = 'uuid'::regtype
     order by a.attname = 'client_id' desc limit 1;
    if col is null and r.relname = 'clientes_resumo' then col := 'id'; end if;

    if col is not null then
      cli := format('agencias_v.%I', col);
      filtro := format('%s or %s in (select public.clientes_da_minha_agencia())'
                       ' or (%s and (%s is null or public.cliente_orfao(%s)))', livre, cli, nao_parceira, cli, cli);
    elsif r.relname = 'status_itens_portal' then
      filtro := format('%s or agencias_v.report_id in (select s.id from public.status_semanais s'
                       ' where s.client_id in (select public.clientes_da_minha_agencia())'
                       ' or (%s and (s.client_id is null or public.cliente_orfao(s.client_id))))', livre, nao_parceira);
    else
      filtro := nao_parceira;
    end if;

    opcoes := case when r.reloptions is null then ''
                   else format(' with (%s)', array_to_string(r.reloptions, ', ')) end;
    execute format('create or replace view public.%I%s as select * from (%s) agencias_v'
                   ' where ''/* agencias */''::text is not null and (%s)', r.relname, opcoes, def, filtro);
    raise notice 'zzz398: view % filtrada por agência', r.relname;
    col := null;
  end loop;
end $$;

commit;
