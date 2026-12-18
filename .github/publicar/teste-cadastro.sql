-- TESTE (desfeito no fim): cada usuário de agência parceira tenta criar um cliente como o front faz
-- (insert em clientes com nome + observacoes, returning). Tudo numa transação que termina em raise: nada fica.
begin;
set local lock_timeout = '5s';
set local statement_timeout = '60s';
do $t$
declare
  u record; r jsonb := '[]'::jsonb; novo uuid; st text; msg text; n int := 0;
begin
  for u in
    select p.id, a.nome as agencia, a.ativa, ('clientes' = any(a.modulos)) as mod_clientes,
           upper(left(coalesce(p.nome, '?'), 1)) || upper(coalesce(left(split_part(p.nome, ' ', 2), 1), '')) as ini
      from public.perfis p join public.agencias a on a.id = p.agencia_id
     where p.agencia_id <> '00000000-0000-0000-0000-0000000000b7'
     order by a.nome, p.nome
  loop
    n := n + 1; novo := null; st := null; msg := null;
    perform set_config('request.jwt.claims', json_build_object('sub', u.id, 'role', 'authenticated')::text, true);
    perform set_config('request.jwt.claim.sub', u.id::text, true);
    perform set_config('request.jwt.claim.role', 'authenticated', true);
    begin
      execute 'set local role authenticated';
      insert into public.clientes (nome, observacoes) values ('Teste cadastro desfeito ' || n, '') returning id into novo;
    exception when others then
      st := sqlstate; msg := regexp_replace(left(split_part(sqlerrm, chr(10), 1), 140), '[0-9a-f-]{20,}', '#', 'g');
    end;
    execute 'reset role';
    r := r || jsonb_build_object('agencia', u.agencia, 'agencia_ativa', u.ativa, 'modulo_clientes', u.mod_clientes,
                                 'usuario', u.ini, 'criou', novo is not null, 'sqlstate', st, 'erro', msg);
  end loop;
  raise exception 'ENSAIO: %', jsonb_build_object('usuarios', n, 'resultado', r)::text;
end
$t$;
