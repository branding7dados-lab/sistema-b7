-- zzz413: cliente desativado (clientes.servico 'pausado'/'cancelado') não gera prazo/atraso; o entregue continua
-- contando; reativou, volta. Roda depois da zzz413 (sobre esbocos-gestao.sql + esbocos-cliente-inativo.sql).
do $$
declare
  adm uuid := gen_random_uuid(); vm uuid := gen_random_uuid(); dz uuid := gen_random_uuid();
  ca uuid; cp uuid; cn uuid; c uuid; hoje date := current_date; r jsonb; n int;
begin
  insert into perfis (id, nome, papel) values (adm, 'Adm', 'admin'), (vm, 'Vito', 'videomaker'), (dz, 'Dani', 'designer');
  insert into clientes (nome, servico) values ('Ativo', 'ativo') returning id into ca;
  insert into clientes (nome, servico) values ('Pausado', 'pausado') returning id into cp;
  insert into clientes (nome, servico) values ('Sem servico', null) returning id into cn;   -- vazio = ativo
  foreach c in array array[ca, cp, cn] loop
    insert into demandas_edicao (client_id, videomaker_id, editing_status, prazo, titulo) values
      (c, vm, 'pendente', hoje, 'vence hoje'), (c, vm, 'em_edicao', hoje - 3, 'atrasada');
    -- entregue hoje ao meio-dia de Brasília (histórico do mês, nas contas em UTC e em America/Sao_Paulo)
    insert into demandas_edicao (client_id, videomaker_id, editing_status, prazo, titulo, entregue_em, created_at) values
      (c, vm, 'entregue', hoje - 1, 'entregue', (hoje + time '12:00') at time zone 'America/Sao_Paulo',
       (hoje + time '09:00') at time zone 'America/Sao_Paulo');
    insert into design_deliverables (client_id, designer_id, status, prazo, titulo) values
      (c, dz, 'aguardando_producao', hoje + 1, 'arte amanhã'), (c, dz, 'em_criacao', hoje - 2, 'arte atrasada');
    insert into conteudos (client_id, status, data_postagem, titulo) values (c, 'Ideia', hoje + 1, 'post amanhã');
  end loop;

  for passo in 1 .. 2 loop   -- 1: Pausado desativado; 2: reativado (nada foi apagado, tudo volta)
    -- prazos_em_risco: design (amanhã, não começou), vídeo (hoje, pendente) e post (amanhã) — só de cliente ativo
    n := (select count(*) from prazos_em_risco() x where x.client_id = cp);
    assert n = case passo when 1 then 0 else 3 end, format('passo %s: prazos_em_risco do Pausado = %s', passo, n);
    assert (select count(*) from prazos_em_risco() x where x.client_id = ca) = 3, 'prazos_em_risco do Ativo';
    assert (select count(*) from prazos_em_risco() x where x.client_id = cn) = 3, 'prazos_em_risco de servico vazio (= ativo)';

    -- meu_dia (videomaker): abertas/hoje/atrasadas só de cliente ativo
    perform set_config('teste.uid', vm::text, true);
    r := meu_dia();
    assert (r->>'abertas')::int = case passo when 1 then 4 else 6 end, format('passo %s: meu_dia abertas = %s', passo, r->>'abertas');
    assert (r->>'hoje')::int = case passo when 1 then 2 else 3 end, format('passo %s: meu_dia hoje = %s', passo, r->>'hoje');
    assert (r->>'atrasadas')::int = case passo when 1 then 2 else 3 end, format('passo %s: meu_dia atrasadas = %s', passo, r->>'atrasadas');

    perform set_config('teste.uid', adm::text, true);
    -- gestao_prazos: atrasados_hoje sem o desativado; as entregas (histórico) contam todas
    r := gestao_prazos(1);
    n := (select (x->>'atrasados_hoje')::int from jsonb_array_elements(r->'pessoas') x where x->>'nome' = 'Vito');
    assert n = case passo when 1 then 2 else 3 end, format('passo %s: gestao_prazos atrasados_hoje do Vito = %s', passo, n);
    n := (select (m->>'entregas')::int from jsonb_array_elements(r->'pessoas') x, jsonb_array_elements(x->'meses') m
           where x->>'nome' = 'Vito' and m->>'mes' = to_char(hoje, 'YYYY-MM'));
    assert n = 3, format('passo %s: gestao_prazos entregas do Vito = %s (histórico conta)', passo, n);
    n := (select (x->>'atrasados_hoje')::int from jsonb_array_elements(r->'clientes') x where x->>'id' = cp::text);
    assert n = case passo when 1 then 0 else 2 end, format('passo %s: gestao_prazos atrasados_hoje do Pausado = %s', passo, n);

    -- relatorio_mes: atrasados em aberto sem o desativado; entregues contam todos
    r := relatorio_mes(extract(year from hoje)::int, extract(month from hoje)::int);
    n := (select (x->>'videos_atrasados_abertos')::int from jsonb_array_elements(r->'pessoas') x where x->>'nome' = 'Vito');
    assert n = case passo when 1 then 2 else 3 end, format('passo %s: relatorio_mes videos_atrasados_abertos = %s', passo, n);
    n := (select (x->>'artes_atrasadas_abertas')::int from jsonb_array_elements(r->'pessoas') x where x->>'nome' = 'Dani');
    assert n = case passo when 1 then 2 else 3 end, format('passo %s: relatorio_mes artes_atrasadas_abertas = %s', passo, n);
    n := (select (x->>'videos')::int from jsonb_array_elements(r->'pessoas') x where x->>'nome' = 'Vito');
    assert n = 3, format('passo %s: relatorio_mes videos entregues = %s (histórico conta)', passo, n);

    -- gatilho: aviso de prazo/atraso do desativado não nasce; outros tipos e clientes passam
    insert into eventos_dominio (tipo, chave, client_id) values
      ('video.atrasado', 'p' || passo || 'a', cp), ('design.prazo_hoje', 'p' || passo || 'b', cp),
      ('video.entregue', 'p' || passo || 'c', cp), ('video.atrasado', 'p' || passo || 'd', ca);
    n := (select count(*) from eventos_dominio where chave like 'p' || passo || '%');
    assert n = case passo when 1 then 2 else 4 end, format('passo %s: eventos inseridos = %s', passo, n);

    update clientes set servico = 'ativo' where id = cp;   -- reativa
  end loop;
  -- cancelado também é desativado
  update clientes set servico = 'cancelado' where id = cp;
  assert (select count(*) from prazos_em_risco() x where x.client_id = cp) = 0, 'cancelado sai de prazos_em_risco';
  raise notice 'cliente-inativo.test.sql: ok';
end $$;
