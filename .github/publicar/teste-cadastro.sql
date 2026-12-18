-- TESTE (desfeito no fim): cada usuário de agência parceira tenta criar um cliente como o front faz
-- (insert em clientes com nome + observacoes, returning). Tudo numa transação que termina em raise: nada fica.
begin;
set local lock_timeout = '5s';
set local statement_timeout = '60s';
do $t$
declare
  u record; r jsonb := '[]'::jsonb; novo uuid; st text; passos jsonb; k int; msg text; n int := 0;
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
    passos := '{}'::jsonb;
    if novo is not null then
      -- o resto da etapa 1 do "Novo cliente": contrato no cliente + cliente_cadastro_salvar (como o front da parceira manda)
      begin update public.clientes set contrato = 'mensal' where id = novo; get diagnostics k = row_count; passos := passos || jsonb_build_object('atualizar', k);
      exception when others then passos := passos || jsonb_build_object('atualizar', sqlstate || ' ' || left(split_part(sqlerrm, chr(10), 1), 140)); end;
      begin perform public.cliente_cadastro_salvar(novo, '{"interno":{"contrato_meses":null,"cnpj":"","cidade":"Teste","inicio_servico":null,"resp_nome":"","resp_cargo":"","resp_whatsapp":"","resp_email":""},"perfil":{"nicho":"Clínica odontológica","instagram":"","site":""}}'::jsonb);
        passos := passos || jsonb_build_object('cadastro_salvar', 'ok');
      exception when others then passos := passos || jsonb_build_object('cadastro_salvar', sqlstate || ' ' || left(split_part(sqlerrm, chr(10), 1), 140)); end;
      begin perform public.cliente_cadastro(novo); passos := passos || jsonb_build_object('cadastro_ler', 'ok');
      exception when others then passos := passos || jsonb_build_object('cadastro_ler', sqlstate || ' ' || left(split_part(sqlerrm, chr(10), 1), 140)); end;
      begin perform public.cliente_cadastro_pessoas(); passos := passos || jsonb_build_object('pessoas', 'ok');
      exception when others then passos := passos || jsonb_build_object('pessoas', sqlstate || ' ' || left(split_part(sqlerrm, chr(10), 1), 140)); end;
    end if;
    execute 'reset role';
    r := r || jsonb_build_object('agencia', u.agencia, 'agencia_ativa', u.ativa, 'modulo_clientes', u.mod_clientes,
                                 'usuario', u.ini, 'criou', novo is not null, 'etapa1', passos, 'sqlstate', st, 'erro', msg);
  end loop;
  raise exception 'ENSAIO: %', jsonb_build_object('usuarios', n, 'resultado', r)::text;
end
$t$;
