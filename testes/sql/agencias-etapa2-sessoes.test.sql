-- Asserções da zzz403 (auth_encerrar_sessoes): apaga sessões e refresh tokens só das pessoas dadas;
-- só o service role executa (authenticated/anon recebem 42501). Transação desfeita no fim.
\set ON_ERROR_STOP 1
begin;

insert into auth.sessions (id, user_id) values
  ('00000000-0000-0000-0000-00000403a5a1', '00000000-0000-0000-0000-00000403aaa1'),
  ('00000000-0000-0000-0000-00000403a5a2', '00000000-0000-0000-0000-00000403aaa1'),
  ('00000000-0000-0000-0000-00000403a5b1', '00000000-0000-0000-0000-00000403bbb1'),
  ('00000000-0000-0000-0000-00000403a5c1', '00000000-0000-0000-0000-00000403ccc1');
insert into auth.refresh_tokens (token, user_id, session_id) values
  ('ta1', '00000000-0000-0000-0000-00000403aaa1', '00000000-0000-0000-0000-00000403a5a1'),
  ('ta-antigo', '00000000-0000-0000-0000-00000403aaa1', null),          -- refresh antigo, sem sessão
  ('tb1', '00000000-0000-0000-0000-00000403bbb1', '00000000-0000-0000-0000-00000403a5b1'),
  ('tc1', '00000000-0000-0000-0000-00000403ccc1', '00000000-0000-0000-0000-00000403a5c1');

do $$
declare n int; r text;
begin
  -- quem não é service role não executa
  foreach r in array array['authenticated', 'anon'] loop
    begin
      execute format('set local role %I', r);
      perform public.auth_encerrar_sessoes(array['00000000-0000-0000-0000-00000403ccc1'::uuid]);
      raise exception 'FALHOU: % executou auth_encerrar_sessoes', r;
    exception when insufficient_privilege then null;
    end;
    reset role;
  end loop;
  assert not has_function_privilege('authenticated', 'public.auth_encerrar_sessoes(uuid[])', 'execute'), 'authenticated sem execute';
  assert not has_function_privilege('anon', 'public.auth_encerrar_sessoes(uuid[])', 'execute'), 'anon sem execute';
  assert has_function_privilege('service_role', 'public.auth_encerrar_sessoes(uuid[])', 'execute'), 'service_role executa';
  assert (select count(*) from auth.sessions where user_id = '00000000-0000-0000-0000-00000403ccc1') = 1, 'recusa não apagou nada';

  -- vazio: 0, nada some
  assert public.auth_encerrar_sessoes('{}'::uuid[]) = 0, 'lista vazia devolve 0';
  assert public.auth_encerrar_sessoes(null) = 0, 'nulo devolve 0';
  assert (select count(*) from auth.sessions where id::text like '00000000-0000-0000-0000-00000403a5%') = 4, 'vazio não apaga';

  -- como service_role: apaga as de A e B, mantém C
  set local role service_role;
  n := public.auth_encerrar_sessoes(array['00000000-0000-0000-0000-00000403aaa1', '00000000-0000-0000-0000-00000403bbb1']::uuid[]);
  reset role;
  assert n = 3, 'devolve as sessões apagadas (veio ' || n || ')';
  assert (select count(*) from auth.sessions where user_id in ('00000000-0000-0000-0000-00000403aaa1', '00000000-0000-0000-0000-00000403bbb1')) = 0, 'sessões de A e B apagadas';
  assert (select count(*) from auth.refresh_tokens where token in ('ta1', 'ta-antigo', 'tb1')) = 0, 'refresh tokens de A e B (inclusive o antigo) apagados';
  assert (select count(*) from auth.sessions where user_id = '00000000-0000-0000-0000-00000403ccc1') = 1, 'sessão de C mantida';
  assert (select count(*) from auth.refresh_tokens where token = 'tc1') = 1, 'refresh de C mantido';

  -- não é alvo da verificação de guarda (authenticated não executa)
  assert not exists (select 1 from pg_proc p where p.oid = 'public.auth_encerrar_sessoes(uuid[])'::regprocedure
    and has_function_privilege('authenticated', p.oid, 'execute')), 'fora dos alvos da agencias_verificar';
end $$;

rollback;
\echo 'OK: auth_encerrar_sessoes'
