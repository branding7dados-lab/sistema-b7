-- AGÊNCIAS PARCEIRAS — ETAPA 3: RPCs DO CADASTRO E DA EQUIPE DO PORTAL LIBERADAS COM FILTRO
-- Sem begin/commit próprios: o aplicador (.github/publicar/aplicar-sql.sh) envolve o arquivo numa transação e confere
-- public.agencias_exigir_isolamento() antes do commit. Pode rodar mais de uma vez. Roda depois da zzz405.
-- Toda função alterada é corrigida NA DEFINIÇÃO QUE ESTÁ NO AR (pg_get_functiondef + substituição conferida: contagem
-- exata, senão a migração inteira volta). Nenhum corpo é impresso: notices e erros só trazem nomes.
-- Função que não é security definer (os stubs do esboço local) é pulada com notice: ela não passa por cima de nada.
--
--   1) public.exige_cliente_da_minha_agencia(p uuid): void, security definer, do agencias_dono, só ele executa.
--      42501 ('Recurso não liberado para a sua agência.') se not cliente_da_minha_agencia(p), se not
--      agencia_libera_tabela('clientes') (parceira sem o módulo clientes) ou, no portal (cliente_da_minha_agencia é
--      sempre verdade para ele), se p não é cliente da agência do perfil. A B7 nos clientes dela passa como antes.
--   2) cliente_cadastro(uuid), cliente_cadastro_salvar(uuid, jsonb), cliente_pessoas(uuid) e
--      cliente_definir_papel(uuid, uuid, text): a linha de guarda da zzz399 (exige_nao_parceira, antes do BEGIN de topo)
--      sai e entra, como primeira instrução do BEGIN de topo, a linha
--        perform public.exige_cliente_da_minha_agencia(<1º argumento>); /* agencias:cliente */
--      Corpo com "exception when" (um bloco que poderia engolir a recusa) não é trocado: a migração volta.
--      cliente_cadastro_salvar: para a parceira (sou_parceira()), logo depois da guarda, 42501 com as chaves pacote,
--      pacote_id, n7_cliente_id (no topo ou em interno) e logo_n7, e com equipe/responsaveis que citem perfil que não é
--      da agência do cliente (ou que não existe). Para a B7 nada muda.
--      cliente_definir_papel: o insert em auditoria (tabela da B7, fechada para a parceira: 42501 dentro do
--      agencias_dono) passa a rodar só para quem não é de parceira, como a auditoria de exclusão da zzz405.
--  2b) nas mesmas quatro, auth.uid() vira public.agencias_uid() (o agencias_dono não tem USAGE em auth) e, se a zzz404
--      as deixou do postgres por 'usa auth.*', voltam ao agencias_dono; sobrando outro auth.* no corpo, a migração volta.
--  2c) _posso_gerir_cliente(uuid) e meu_papel_cliente(uuid), que as liberadas chamam, e exigir_nivel(text, integer), que
--      o gatilho zz_trava_nivel (clientes e outras 12 tabelas) chama: a guarda da zzz399 sai e elas entram em
--      agencias_funcoes_sem_guarda (a parceira levava 42501 dentro da RPC liberada / ao gravar o próprio cliente).
--  2d) em_silencio(uuid, timestamptz) e silencio_de(uuid) (gatilho notif_silencio, no aviso do portal da parceira à
--      B7): sem a guarda e sem EXECUTE para public/anon/authenticated (internas); _silencio_valido(jsonb) sem a guarda.
--   3) cliente_cadastro_pessoas(): a guarda sai, a lista passa a filtrar p.agencia_id = public.minha_agencia() e a
--      função entra em agencias_funcoes_sem_guarda ('filtra por agência'). Continua do agencias_dono.
--   4) _cliente_avisar_b7(uuid, text, text): avisa os eh_admin da agência do cliente (não mais "todos os eh_admin").
--      A b7-auth a chama sem sessão (service role): dentro do agencias_dono ela não acharia o cliente da parceira.
--      O 6º argumento de _acesso_notificar (vira a chave NOT NULL de eventos_dominio) deixa de ser null: um uuid novo por
--      aviso (antes todo aviso dava 23502).
--      Volta para o postgres (exceção "chamada sem sessão pela b7-auth ...") com o execute do agencias_dono
--      (cliente_definir_papel a chama).
--   5) agencias_verificar(): a checagem estrutural da guarda (plpgsql) aceita também a linha do item 2 — primeira
--      instrução do PRIMEIRO begin do corpo, com um parâmetro de ENTRADA uuid da própria função, e sem "exception when"
--      no corpo (substituição conferida, como a zzz402/zzz404).
--   A zzz399 reaplicada depois desta (o ensaio reaplica zzz396..zzz406) não conhece a guarda nova e põe a velha de volta
--   nas funções liberadas: aqui ela sai de novo (contagem exata), e a migração converge.
-- Continuam com a guarda antiga (decisão desta etapa): pacotes, gravação fixa, projetos avulsos, pedidos, satisfação,
-- resumo por e-mail, suporte, push e Núcleo 7.

set local lock_timeout = '5s';

-- ===== 1) a guarda nova =====
create or replace function public.exige_cliente_da_minha_agencia(p uuid)
returns void language plpgsql volatile security definer set search_path = public as $$
begin
  if not coalesce(public.cliente_da_minha_agencia(p), false)
     or not coalesce(public.agencia_libera_tabela('clientes'), false)
     or (public.agencias_uid() is not null and public.agencia_livre()   -- portal: só empresa da agência do perfil
         and not exists (select 1 from public.clientes zz6c where zz6c.id = p and zz6c.agencia_id = public.minha_agencia())) then
    raise exception 'Recurso não liberado para a sua agência.' using errcode = '42501';
  end if;
end $$;
revoke all on function public.exige_cliente_da_minha_agencia(uuid) from public, anon, authenticated, service_role;
do $$ begin
  if pg_get_userbyid((select proowner from pg_proc where oid = 'public.exige_cliente_da_minha_agencia(uuid)'::regprocedure)) <> 'agencias_dono' then
    alter function public.exige_cliente_da_minha_agencia(uuid) owner to agencias_dono;
  end if;
end $$;
grant execute on function public.cliente_da_minha_agencia(uuid), public.agencia_livre(), public.minha_agencia() to agencias_dono;

-- tira a linha de guarda da zzz399 (plpgsql) de uma função, na definição que está no ar: a linha exata 1 vez e o
-- marcador '/* agencias */' 1 vez, senão exceção. Usada quando a zzz399 é reaplicada (o ensaio reaplica tudo) depois da
-- zzz406: ela só conhece a guarda velha e a poria de volta nas funções liberadas.
create or replace function pg_temp.zzz406_tirar_guarda_velha(o oid, nome text) returns void language plpgsql as $$
declare
  velha constant text := 'declare _guarda_parceira boolean := public.exige_nao_parceira() is null; /* agencias */' || chr(10);
  s text := (select prosrc from pg_proc where oid = o); d text := pg_get_functiondef(o);
begin
  if (length(s) - length(replace(s, velha, ''))) / length(velha) <> 1
     or (length(s) - length(replace(s, '/* agencias */', ''))) / length('/* agencias */') <> 1
     or (length(d) - length(replace(d, s, ''))) / length(s) <> 1 then
    raise exception 'zzz406: não consegui tirar a guarda velha de %.', nome;
  end if;
  execute replace(d, s, replace(s, velha, ''));
  if position('/* agencias */' in (select prosrc from pg_proc where oid = o)) > 0 then
    raise exception 'zzz406: a guarda velha de % não saiu.', nome;
  end if;
  raise notice 'zzz406: guarda velha (de novo) tirada de %', nome;
end $$;

-- ===== 2) as RPCs liberadas: guarda nova no lugar da velha =====
do $$
declare
  alvos constant text[] := array['public.cliente_cadastro(uuid)', 'public.cliente_cadastro_salvar(uuid, jsonb)',
                                 'public.cliente_pessoas(uuid)', 'public.cliente_definir_papel(uuid, uuid, text)'];
  velha constant text := 'declare _guarda_parceira boolean := public\.exige_nao_parceira\(\) is null; /\* agencias \*/\n(begin)([^[:alnum:]_$])';
  a text; o oid; s text; d text; n text; param text; extra text; ret_ok boolean;
begin
  foreach a in array alvos loop
    o := to_regprocedure(a);
    if o is null then raise exception 'zzz406: % não existe.', a; end if;
    if not (select prosecdef from pg_proc where oid = o) then
      raise notice 'zzz406: % não é security definer (esboço) — nada a fazer', a;
      continue;
    end if;
    if (select l.lanname from pg_proc p join pg_language l on l.oid = p.prolang where p.oid = o) <> 'plpgsql' then
      raise exception 'zzz406: % não é plpgsql.', a;
    end if;
    select p.prosrc, p.proargnames[1], p.proargtypes[0] = 'uuid'::regtype into s, param, ret_ok from pg_proc p where p.oid = o;
    if not ret_ok or param is null then raise exception 'zzz406: % sem o uuid do cliente no 1º argumento.', a; end if;
    if position('/* agencias:cliente */' in s) > 0 then   -- já trocada
      -- a zzz399 reaplicada (ensaio) não conhece a guarda nova e põe a velha de volta: sai de novo (contagem exata)
      if position('/* agencias */' in s) > 0 then
        perform pg_temp.zzz406_tirar_guarda_velha(o, a);
      end if;
      continue;
    end if;
    if s ~* 'exception[[:space:]]+when' then
      raise exception 'zzz406: % tem bloco EXCEPTION (poderia engolir a recusa) — revisar antes.', a;
    end if;
    if (select count(*) from regexp_matches(s, velha, 'gi')) <> 1
       or (length(s) - length(replace(s, '/* agencias */', ''))) / length('/* agencias */') <> 1 then
      raise exception 'zzz406: não achei a guarda de % (antes do BEGIN de topo).', a;
    end if;
    extra := '';
    if a = 'public.cliente_cadastro_salvar(uuid, jsonb)' then
      extra := format(E'\n  if public.sou_parceira() then  /* zzz406: o que a parceira não grava */'
        || E'\n    if p_dados ?| array[''pacote'', ''pacote_id'', ''n7_cliente_id'', ''logo_n7'']'
        || E'\n       or coalesce(jsonb_typeof(p_dados -> ''interno'') = ''object'' and (p_dados -> ''interno'') ? ''n7_cliente_id'', false)'
        || E'\n       or exists (select 1 from (select jsonb_path_query(p_dados, ''lax $.equipe.*'') as zz6v'
        || E'\n                                 union all select jsonb_path_query(p_dados, ''lax $.responsaveis.*'')) zz6e'
        || E'\n                   where jsonb_typeof(zz6e.zz6v) <> ''null'''
        || E'\n                     and not exists (select 1 from public.perfis zz6p join public.clientes zz6c on zz6c.agencia_id = zz6p.agencia_id'
        || E'\n                                      where zz6c.id = %1$I and zz6p.id::text = zz6e.zz6v #>> ''{}'')) then'
        || E'\n      raise exception ''Recurso não liberado para a sua agência.'' using errcode = ''42501'';'
        || E'\n    end if;'
        || E'\n  end if;', param);
      if (select proargnames[2] from pg_proc where oid = o) is distinct from 'p_dados' then
        raise exception 'zzz406: % sem o p_dados no 2º argumento.', a;
      end if;
    end if;
    n := regexp_replace(s, velha,
           '\1' || format(E'\n  perform public.exige_cliente_da_minha_agencia(%I); /* agencias:cliente */', param) || extra || '\2', 'i');
    d := pg_get_functiondef(o);
    if (length(d) - length(replace(d, s, ''))) / length(s) <> 1 then
      raise exception 'zzz406: definição inesperada de %.', a;
    end if;
    execute replace(d, s, n);
    s := (select prosrc from pg_proc where oid = o);
    if position('/* agencias */' in s) > 0 or (select count(*) from regexp_matches(s, '/\* agencias:cliente \*/', 'g')) <> 1 then
      raise exception 'zzz406: % não recebeu a guarda nova.', a;
    end if;
    raise notice 'zzz406: % com a guarda nova', a;
  end loop;
end $$;

-- cliente_definir_papel: a auditoria é da B7 (sem cliente, fechada para a parceira)
do $$
declare
  o oid := to_regprocedure('public.cliente_definir_papel(uuid, uuid, text)');
  s text; d text; n text;
  ins constant text := '(insert[[:space:]]+into[[:space:]]+public\.auditoria[[:space:]]*\([^;]*;)';
begin
  if not (select prosecdef from pg_proc where oid = o) then return; end if;   -- esboço (veja acima)
  s := (select prosrc from pg_proc where oid = o);
  if position('zzz406: auditoria' in s) > 0 then return; end if;
  if (select count(*) from regexp_matches(s, ins, 'gi')) <> 1 then
    raise exception 'zzz406: não achei a auditoria de cliente_definir_papel.';
  end if;
  n := regexp_replace(s, ins, E'if not public.sou_parceira() then  /* zzz406: auditoria é da B7 */\n  \\1\n  end if;', 'i');
  d := pg_get_functiondef(o);
  if (length(d) - length(replace(d, s, ''))) / length(s) <> 1 then
    raise exception 'zzz406: definição inesperada de cliente_definir_papel.';
  end if;
  execute replace(d, s, n);
  if position('zzz406: auditoria' in (select prosrc from pg_proc where oid = o)) = 0 then
    raise exception 'zzz406: cliente_definir_papel não recebeu o filtro da auditoria.';
  end if;
end $$;

-- ===== 2b) as RPCs liberadas leem o usuário por public.agencias_uid() =====
-- Rodam como agencias_dono (a camada vale dentro delas), que não tem USAGE em auth: auth.uid() no corpo daria 42501
-- "permission denied for schema auth" para todo mundo, e a zzz404 as teria deixado do postgres ('usa auth.*') — a parceira
-- as chamaria sem a camada. Aqui auth.uid() vira public.agencias_uid() (o mesmo valor), na definição que está no ar;
-- se ainda sobrar auth.* no corpo, a migração volta (revisar à mão). Então saem da exceção 'usa auth.*' e voltam ao
-- agencias_dono.
do $$
declare
  alvos constant text[] := array['public.cliente_cadastro(uuid)', 'public.cliente_cadastro_salvar(uuid, jsonb)',
                                 'public.cliente_pessoas(uuid)', 'public.cliente_definir_papel(uuid, uuid, text)'];
  uid constant text := '(^|[^[:alnum:]_$."])"?auth"?[[:space:]]*\.[[:space:]]*"?uid"?[[:space:]]*\([[:space:]]*\)';
  a text; o oid; s text; d text; n text;
begin
  foreach a in array alvos loop
    o := to_regprocedure(a);
    continue when o is null or not (select prosecdef from pg_proc where oid = o);   -- esboço (veja acima)
    s := (select prosrc from pg_proc where oid = o);
    if s ~* uid then
      n := regexp_replace(s, uid, '\1(select public.agencias_uid())', 'gi');
      d := pg_get_functiondef(o);
      if (length(d) - length(replace(d, s, ''))) / length(s) <> 1 then
        raise exception 'zzz406: definição inesperada de % (auth.uid).', a;
      end if;
      execute replace(d, s, n);
      raise notice 'zzz406: % lê o usuário por agencias_uid()', a;
    end if;
    if (select prosrc from pg_proc where oid = o) ~* '(^|[^[:alnum:]_$])"?auth"?[[:space:]]*\.' then
      raise exception 'zzz406: % ainda cita auth.* (não roda como agencias_dono) — revisar.', a;
    end if;
    delete from public.agencias_funcoes_dono_postgres where funcao = o and motivo = 'usa auth.*';
    if not exists (select 1 from public.agencias_funcoes_dono_postgres where funcao = o)
       and pg_get_userbyid((select proowner from pg_proc where oid = o)) = 'postgres' then
      execute format('alter routine %s owner to agencias_dono', o::regprocedure);
      raise notice 'zzz406: % voltou para o agencias_dono', a;
    end if;
  end loop;
end $$;

-- ===== 2c) ajudantes que as RPCs liberadas chamam: sem a guarda velha =====
-- _posso_gerir_cliente(uuid) (cliente_pessoas e cliente_definir_papel: "sou admin ou dono deste cliente") e
-- meu_papel_cliente(uuid) (o papel de QUEM CHAMA no cliente) são security definer que authenticated executa: a zzz399
-- lhes deu a guarda exige_nao_parceira(), e o portal/admin da parceira levava 42501 ("Recurso não liberado...") dentro
-- da RPC já liberada. exigir_nivel(text, integer): o mesmo, no gatilho zz_trava_nivel, quando a parceira grava o próprio
-- cliente; ela só confere o nível de quem chama (void) e continua valendo para a equipe da parceira. A guarda sai (contagem exata) e elas entram em agencias_funcoes_sem_guarda: só devolvem um
-- booleano/papel sobre quem chama, e as RPCs que as chamam já exigem cliente da agência (agencias:cliente).
do $$
declare
  ajud constant text[] := array['public._posso_gerir_cliente(uuid)', 'public.meu_papel_cliente(uuid)', 'public.exigir_nivel(text, integer)'];
  linha_sql constant text := 'select public.exige_nao_parceira(); /* agencias */' || chr(10);
  a text; o oid; s text; d text; lang text;
begin
  foreach a in array ajud loop
    o := to_regprocedure(a);
    if o is null then raise notice 'zzz406: % não existe — nada a fazer', a; continue; end if;
    select p.prosrc, l.lanname into s, lang from pg_proc p join pg_language l on l.oid = p.prolang where p.oid = o;
    if (select prosecdef from pg_proc where oid = o) and position('/* agencias */' in s) > 0 then
      if lang = 'sql' then
        if left(s, length(linha_sql)) <> linha_sql
           or (length(s) - length(replace(s, '/* agencias */', ''))) / length('/* agencias */') <> 1 then
          raise exception 'zzz406: não achei a guarda de % (1ª linha do corpo sql).', a;
        end if;
        d := pg_get_functiondef(o);
        if (length(d) - length(replace(d, s, ''))) / length(s) <> 1 then
          raise exception 'zzz406: definição inesperada de %.', a;
        end if;
        execute replace(d, s, substr(s, length(linha_sql) + 1));
      elsif lang = 'plpgsql' then
        perform pg_temp.zzz406_tirar_guarda_velha(o, a);
      else
        raise exception 'zzz406: % em linguagem inesperada (%).', a, lang;
      end if;
      if position('/* agencias */' in (select prosrc from pg_proc where oid = o)) > 0 then
        raise exception 'zzz406: a guarda de % não saiu.', a;
      end if;
      raise notice 'zzz406: % sem a guarda velha', a;
    end if;
    insert into public.agencias_funcoes_sem_guarda (assinatura, motivo)
    values (a, case when a = 'public.exigir_nivel(text, integer)'
                    then 'zzz406: checa o nível de QUEM CHAMA no módulo (void; nivel_modulo por agência, zzz402); o gatilho zz_trava_nivel a chama'
                    else 'ajudante das RPCs liberadas (zzz406): diz só o papel de quem chama no cliente' end)
    on conflict (assinatura) do update set motivo = excluded.motivo;
  end loop;
end $$;

-- ===== 2d) silêncio do destinatário (gatilho notif_silencio): internas, sem a guarda =====
-- Quando o portal da parceira muda um papel, _cliente_avisar_b7 avisa os admins e o gatilho notif_silencio de
-- notificacoes consulta em_silencio(destinatário) -> silencio_de; elas ganharam a guarda da zzz399 (no banco real o
-- authenticated as executa) e a parceira levava 42501. São internas (a tela não as chama; migration_horario_silencio
-- as fechou): a guarda sai e o EXECUTE de public/anon/authenticated também — assim ninguém de fora, nem a parceira,
-- consulta o silêncio da equipe da B7; quem as chama (gatilho, rotina, security definer) roda como o dono dele.
-- _silencio_valido(jsonb) (só valida o json recebido, não lê nada): se tiver a guarda, ela sai e entra em
-- agencias_funcoes_sem_guarda. Invoker que chame em_silencio/silencio_de rodaria como quem chama: a migração volta.
do $$
declare
  internas constant text[] := array['public.em_silencio(uuid, timestamp with time zone)', 'public.silencio_de(uuid)'];
  linha_sql constant text := 'select public.exige_nao_parceira(); /* agencias */' || chr(10);
  a text; o oid; s text; d text; lang text; quem text;
begin
  select string_agg(p.oid::regprocedure::text, ', ') into quem from pg_proc p
   where p.pronamespace = 'public'::regnamespace and not p.prosecdef
     and p.prosrc ~* '(^|[^[:alnum:]_$])(em_silencio|silencio_de)[[:space:]]*\(';
  if quem is not null then
    raise exception 'zzz406: invoker chama em_silencio/silencio_de (%): revisar antes de fechar o EXECUTE.', quem;
  end if;
  foreach a in array internas || 'public._silencio_valido(jsonb)'::text loop
    o := to_regprocedure(a);
    if o is null then raise notice 'zzz406: % não existe — nada a fazer', a; continue; end if;
    select p.prosrc, l.lanname into s, lang from pg_proc p join pg_language l on l.oid = p.prolang where p.oid = o;
    if (select prosecdef from pg_proc where oid = o) and position('/* agencias */' in s) > 0 then
      if lang = 'sql' then
        if left(s, length(linha_sql)) <> linha_sql
           or (length(s) - length(replace(s, '/* agencias */', ''))) / length('/* agencias */') <> 1 then
          raise exception 'zzz406: não achei a guarda de % (1ª linha do corpo sql).', a;
        end if;
        d := pg_get_functiondef(o);
        if (length(d) - length(replace(d, s, ''))) / length(s) <> 1 then
          raise exception 'zzz406: definição inesperada de %.', a;
        end if;
        execute replace(d, s, substr(s, length(linha_sql) + 1));
      elsif lang = 'plpgsql' then
        perform pg_temp.zzz406_tirar_guarda_velha(o, a);
      else
        raise exception 'zzz406: % em linguagem inesperada (%).', a, lang;
      end if;
      if position('/* agencias */' in (select prosrc from pg_proc where oid = o)) > 0 then
        raise exception 'zzz406: a guarda de % não saiu.', a;
      end if;
      raise notice 'zzz406: % sem a guarda velha', a;
    end if;
    if a = any (internas) then
      if exists (select 1 from public.agencias_funcoes_dono_postgres e where e.funcao = o and e.motivo = 'fecho das políticas') then
        raise exception 'zzz406: % é chamada por política/view (fecho): revisar antes de fechar o EXECUTE.', a;
      end if;
      execute format('revoke all on function %s from public, anon, authenticated', o::regprocedure);
      execute format('grant execute on function %s to agencias_dono', o::regprocedure);
    elsif (select prosecdef from pg_proc where oid = o) then
      insert into public.agencias_funcoes_sem_guarda (assinatura, motivo)
      values (a, 'zzz406: só valida o json recebido (silêncio), não lê dado; chamada no aviso da parceira à B7')
      on conflict (assinatura) do update set motivo = excluded.motivo;
    end if;
  end loop;
end $$;

-- ===== 3) cliente_cadastro_pessoas: sem guarda, filtrada por agência =====
do $$
declare
  o oid := to_regprocedure('public.cliente_cadastro_pessoas()');
  s text; d text; n text;
  velha constant text := 'declare _guarda_parceira boolean := public.exige_nao_parceira() is null; /* agencias */' || chr(10);
  filtro constant text := 'from public.perfis p where p.agencia_id = public.minha_agencia() and ';
begin
  if o is null then raise exception 'zzz406: cliente_cadastro_pessoas() não existe.'; end if;
  if not (select prosecdef from pg_proc where oid = o) then
    raise notice 'zzz406: cliente_cadastro_pessoas() não é security definer (esboço) — nada a fazer';
    return;
  end if;
  s := (select prosrc from pg_proc where oid = o);
  if position(filtro in s) = 0 then
    if (length(s) - length(replace(s, velha, ''))) / length(velha) <> 1
       or (length(s) - length(replace(s, '/* agencias */', ''))) / length('/* agencias */') <> 1 then
      raise exception 'zzz406: não achei a guarda de cliente_cadastro_pessoas().';
    end if;
    if (select count(*) from regexp_matches(s, 'from public\.perfis p where ', 'g')) <> 1 then
      raise exception 'zzz406: não achei a lista de perfis de cliente_cadastro_pessoas().';
    end if;
    n := replace(replace(s, velha, ''), 'from public.perfis p where ', filtro);
    d := pg_get_functiondef(o);
    if (length(d) - length(replace(d, s, ''))) / length(s) <> 1 then
      raise exception 'zzz406: definição inesperada de cliente_cadastro_pessoas().';
    end if;
    execute replace(d, s, n);
  elsif position('/* agencias */' in s) > 0 then
    perform pg_temp.zzz406_tirar_guarda_velha(o, 'cliente_cadastro_pessoas()');   -- a zzz399 reaplicada a pôs de volta
  end if;
  s := (select prosrc from pg_proc where oid = o);
  if position('/* agencias' in s) > 0 or (length(s) - length(replace(s, filtro, ''))) / length(filtro) <> 1 then
    raise exception 'zzz406: cliente_cadastro_pessoas() sem o filtro (ou com guarda).';
  end if;
  insert into public.agencias_funcoes_sem_guarda (assinatura, motivo)
  values ('public.cliente_cadastro_pessoas()', 'filtra por agência')
  on conflict (assinatura) do update set motivo = excluded.motivo;
end $$;

-- ===== 4) _cliente_avisar_b7: os eh_admin da agência do cliente; do postgres (a b7-auth chama sem sessão) =====
do $$
declare
  f regprocedure := to_regprocedure('public._cliente_avisar_b7(uuid, text, text)');
  s text; d text; n text; param text;
  onde constant text := '([[:<:]]where[[:space:]]+)(([[:alnum:]_]+\.)?)eh_admin[[:>:]]';
begin
  if f is null then raise exception 'zzz406: _cliente_avisar_b7 não existe.'; end if;
  if not (select prosecdef from pg_proc where oid = f) then
    raise notice 'zzz406: _cliente_avisar_b7 não é security definer (esboço) — nada a fazer';
    return;
  end if;
  select p.prosrc, p.proargnames[1] into s, param from pg_proc p where p.oid = f;
  if position('zzz406: agência do cliente' in s) = 0 then
    if (select count(*) from regexp_matches(s, onde, 'gi')) <> 1 or param is null then
      raise exception 'zzz406: não achei a lista de eh_admin de _cliente_avisar_b7.';
    end if;
    n := regexp_replace(s, onde, format('\1\2agencia_id = (select zz6c.agencia_id from public.clientes zz6c where zz6c.id = %I)'
                                        ' /* zzz406: agência do cliente */ and \2eh_admin', param), 'i');
    d := pg_get_functiondef(f);
    if (length(d) - length(replace(d, s, ''))) / length(s) <> 1 then
      raise exception 'zzz406: definição inesperada de _cliente_avisar_b7.';
    end if;
    execute replace(d, s, n);
    if position('zzz406: agência do cliente' in (select prosrc from pg_proc where oid = f)) = 0 then
      raise exception 'zzz406: _cliente_avisar_b7 não recebeu o filtro de agência.';
    end if;
  end if;
  -- _acesso_notificar (corpo só no banco real) monta a chave de eventos_dominio (NOT NULL, única) com o 6º argumento
  -- (o "pedido"/alvo: os outros chamadores passam o id do lead/pedido); daqui ia null e todo aviso dava 23502. Passa um
  -- uuid novo por aviso (único: dois avisos nunca colidem na chave); o cliente continua em dados.client_id.
  s := (select prosrc from pg_proc where oid = f);
  if position('zzz406: chave do aviso' in s) = 0 then
    if (select count(*) from regexp_matches(s, '(_acesso_notificar\([^;]*''#/cliente/''[[:space:]]*\|\|[[:space:]]*[[:alnum:]_]+,[[:space:]]*)null([[:space:]]*,)', 'gi')) <> 1 then
      raise exception 'zzz406: não achei o null do pedido na chamada de _acesso_notificar em _cliente_avisar_b7.';
    end if;
    n := regexp_replace(s, '(_acesso_notificar\([^;]*''#/cliente/''[[:space:]]*\|\|[[:space:]]*[[:alnum:]_]+,[[:space:]]*)null([[:space:]]*,)',
                        '\1gen_random_uuid() /* zzz406: chave do aviso */\2', 'i');
    d := pg_get_functiondef(f);
    if (length(d) - length(replace(d, s, ''))) / length(s) <> 1 then
      raise exception 'zzz406: definição inesperada de _cliente_avisar_b7 (chave).';
    end if;
    execute replace(d, s, n);
    if position('zzz406: chave do aviso' in (select prosrc from pg_proc where oid = f)) = 0 then
      raise exception 'zzz406: _cliente_avisar_b7 não recebeu a chave do aviso.';
    end if;
  end if;
  insert into public.agencias_funcoes_dono_postgres (funcao, motivo)
  values (f, 'chamada sem sessão pela b7-auth (service role), precisa enxergar a agência do cliente')
  on conflict (funcao) do update set motivo = excluded.motivo;
  if pg_get_userbyid((select proowner from pg_proc where oid = f)) <> 'postgres' then
    execute format('alter routine %s owner to postgres', f);
  end if;
  execute format('revoke all on function %s from public, anon, authenticated', f);
  execute format('grant execute on routine %s to agencias_dono', f);
end $$;

-- ===== 5) agencias_verificar(): a linha /* agencias:cliente */ vale como guarda =====
do $$
declare
  d text; n text;
  velho constant text := $v$              then position(E'declare _guarda_parceira boolean := public.exige_nao_parceira() is null; /* agencias */\n' in p.prosrc) > 0
$v$;
  novo constant text := $v$              then position(E'declare _guarda_parceira boolean := public.exige_nao_parceira() is null; /* agencias */\n' in p.prosrc) > 0
                   or /* zzz406: agencias:cliente */ (coalesce((
                         -- a linha é a 1ª instrução do PRIMEIRO begin do corpo, com um parâmetro de entrada uuid
                         select exists (select 1 from unnest(p.proargnames,
                                                             coalesce(p.proargmodes::text[], array_fill('i'::text, array[coalesce(cardinality(p.proargnames), 0)])),
                                                             coalesce(p.proallargtypes, p.proargtypes::oid[])) u(nome, modo, tipo)
                                         where u.nome = g.m[1] and u.modo in ('i', 'b') and u.tipo = 'uuid'::regtype)
                           from regexp_match(substr(p.prosrc, length(coalesce((regexp_match(p.prosrc, '^(.*?)[[:<:]]begin[[:>:]]', 'i'))[1], p.prosrc)) + 1),
                                             E'^begin\\n  perform public\\.exige_cliente_da_minha_agencia\\(([[:alnum:]_]+)\\); /\\* agencias:cliente \\*/\\n',
                                             'i') as g(m)), false)
                       and p.prosrc !~* 'exception[[:space:]]+when')
$v$;
begin
  d := pg_get_functiondef('public.agencias_verificar()'::regprocedure);
  if position('zzz405: parceira exclui' in d) = 0 then
    raise exception 'zzz406: agencias_verificar sem as partes da zzz405 (rode a zzz405 antes).';
  end if;
  if position('zzz406: agencias:cliente' in d) = 0 then
    if (length(d) - length(replace(d, velho, ''))) / length(velho) <> 1 then
      raise exception 'zzz406: não achei o ponto da guarda plpgsql em agencias_verificar.';
    end if;
    execute replace(d, velho, novo);
  end if;
  if position('zzz406: agencias:cliente' in pg_get_functiondef('public.agencias_verificar()'::regprocedure)) = 0 then
    raise exception 'zzz406: agencias_verificar não recebeu a guarda nova.';
  end if;
end $$;
revoke all on function public.agencias_verificar() from public, anon, authenticated, service_role;
