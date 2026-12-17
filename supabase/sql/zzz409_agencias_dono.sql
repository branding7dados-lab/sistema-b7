-- AGÊNCIAS PARCEIRAS — ETAPA 3: A B7 CEGA PARA A PARCEIRA NO CÓDIGO QUE RODA COMO DONO (papel agencias_dono)
-- Sem begin/commit próprios: o aplicador (.github/publicar/aplicar-sql.sh) envolve o arquivo numa transação e confere
-- public.agencias_exigir_isolamento() antes do commit. Pode rodar mais de uma vez. Nenhum corpo de função é impresso:
-- notices e erros só trazem nomes. A única reescrita de corpo é a troca conferida do token auth.uid() por
-- public.agencias_uid() nas security definer em que ele é o único auth.* (seção 5).
--
-- Por quê: as funções security definer de public são do postgres, que tem bypassrls — dentro delas a agencia_camada
-- (zzz397) não vale, e a B7 enxerga linhas de parceira por elas. Em vez de remendar corpos, essas funções passam a ser
-- do papel agencias_dono (SEM bypassrls): a camada restritiva passa a valer dentro delas. Para que elas continuem
-- enxergando o que enxergavam (menos o que a camada corta), o agencias_dono recebe os privilégios do postgres e uma
-- permissiva "agencias_dono_tudo" em toda tabela com RLS.
--
--   0) objetos criados direto no banco depois da etapa 1 (fora do repositório): a camada da zzz397 e a guarda da zzz399
--      só no que ainda não as tem (veja a seção 0 abaixo). Nada novo: nada muda.
--   1) papel agencias_dono: nologin, nobypassrls, noinherit, membro de ninguém; grant agencias_dono to postgres (o
--      postgres troca o dono e, herdando, continua executando as funções que perdem o grant dele — rotinas do cron).
--   2) privilégios, por laço, em public/storage/extensions/net/cron/vault (auth NUNCA: no banco real o postgres não tem
--      grant option nele — o grant só avisaria; veja agencias_uid() no item 4): o que o postgres tem E pode conceder
--      (has_*_privilege ... with grant option), mais usage nos esquemas e create em public (exigido para receber a
--      posse de funções). O que o postgres tem e não pode conceder fica em public.agencias_dono_negados() (só nomes).
--      Default privileges: tabela/sequência/função nova do postgres em public já nasce com o grant.
--   3) permissiva agencias_dono_tudo (for all to agencias_dono, true) em toda tabela com RLS de public (menos as de
--      controle) e em storage.objects; a agencia_camada de storage.objects passa a valer também para o agencias_dono.
--   4) public.clientes_b7(): ids dos clientes da B7. SECURITY INVOKER e executável por todos (veja abaixo): a política
--      só a CHAMA dentro do agencias_dono sem sessão, mas o Postgres confere o EXECUTE de toda função de uma política
--      ao INICIAR a consulta (mesmo no ramo que não roda); sem o grant, toda consulta de authenticated/anon numa
--      tabela com cliente daria 42501. Como invoker ela não dá a ninguém nada além do que o RLS de clientes já dá.
--      public.agencias_uid(): auth.uid() para o código do agencias_dono (do postgres, security definer, só o agencias_dono
--      executa). Políticas continuam com auth.uid(): a expressão guarda o OID e não busca o nome no esquema.
--   5) exceções — public.agencias_funcoes_dono_postgres(funcao regprocedure, motivo): continuam do postgres:
--      • "fecho das políticas": toda função chamada numa política (pg_policies) ou numa view de dono de public,
--        e as que elas chamam, até parar de crescer (a lógica de nomes_fecho da zzz401), mais os ajudantes de
--        agência/papel e clientes_b7, minhas_empresas, posso_ver_cliente, sou_*;
--      • "enxerga todas as agências": agencias_listar, agencia_salvar, agencias_verificar, agencias_exigir_isolamento,
--        minha_agencia_info, minha_sessao, auth_encerrar_sessoes;
--      • "chamada sem sessão pela b7-auth (service role), precisa enxergar todas as agências": resolver_login(text),
--        ponte_usar(uuid, uuid), modulos_niveis(uuid) e _modulos_niveis_base(uuid), mais as de public que elas chamam
--        (fecho por nome); dentro do agencias_dono sem sessão só achariam perfis da B7 e o login da parceira quebraria.
--        Assinatura que não existe: aviso (notice) e segue;
--      • "rotina sem sessão que precisa de todas as agências": acesso_expirar_vencidos() (cron acessos-vencidos) e
--        _acesso_desfazer(uuid, text, text, uuid), mais as de public que elas chamam (o mesmo fecho por nome): o acesso
--        cedido a alguém da equipe da parceira também vence. As outras rotinas do cron que agem sobre a equipe
--        (agenda_verificar_lembretes, notif_verificar_agendados, _resumo_silencio) ficam só com a B7: o que elas emitem é da B7;
--      • "liberada sem guarda": as de public.agencias_funcoes_sem_guarda (a parceira chama: comportamento de hoje);
--      • antes: security definer cujo único auth.* é auth.uid() tem o token trocado por public.agencias_uid() (conferido:
--        a definição só muda nesses tokens) e segue para o agencias_dono; invoker não é trocada (roda como quem chama);
--      • "usa auth.*": corpo cita auth. (auth.uid(), auth.users…), ou chama ("nome(") uma INVOKER que cita: dentro do
--        agencias_dono a busca do nome daria 42501 (sem USAGE em auth). Chamar uma security definer que cita não conta;
--      • "privilégio que o postgres não repassa": corpo cita (esquema.nome, com ou sem aspas; em public também o
--        nome sozinho) um objeto de agencias_dono_negados();
--      • "cita relação fora de public com RLS ativo" (menos storage.objects): dentro do agencias_dono perderia linhas.
--        Esses dois valem pelo fecho de chamadas: quem chama ("nome(") uma função marcada, inclusive invoker, também.
--      Linhas de funções que não existem mais saem; as de fora (motivo escrito numa migração) ficam. Exceção que for
--      do agencias_dono volta para o postgres.
--      public.agencias_funcoes_marcador(funcao, chamada): as security definer de public que authenticated executa,
--      sem argumento ou só com data/mês (date → current_date, timestamptz → now(), p_ano/p_mes inteiros → ano/mês
--      corrente, p_mes texto → 'AAAA-MM'), com a chamada pronta; refeita a cada aplicação.
--   6) troca de dono: toda security definer de public do postgres, fora de extensão e das exceções, vira do agencias_dono
--      (inclusive as de gatilho e de rotina agendada).
--   7) agencia_camada refeita (o laço da zzz397) nas tabelas com cliente e em clientes:
--        com cliente: ((select agencia_livre()) and current_user <> 'agencias_dono')
--                     or <col> in (select clientes_da_minha_agencia())
--                     or (current_user = 'agencias_dono' and (select auth.uid()) is null and <col> in (select clientes_b7()))
--                     or (current_user = 'agencias_dono' and (select auth.uid()) is not null and (select agencia_livre())
--                         and <col> in (select clientes_da_agencia_da_sessao()))
--                     or ((select not sou_parceira()) and (<col> is null or cliente_orfao(<col>)))
--        clientes:    o mesmo com agencia_id (= minha_agencia() / = B7).
--        perfis:      agencia_id = minha_agencia() or (minha_agencia() is null and (current_user <> 'agencias_dono'
--                     or agencia_id = B7)) — sem sessão dentro do agencias_dono, só a equipe da B7.
--      current_user, avaliado na política, é o dono da função security definer em execução. Fora do agencias_dono nada
--      muda. Dentro dele: sem sessão (cron, anon, service_role sem usuário) = só a B7 (e nulos/órfãos); portal = os
--      clientes da agência do perfil (clientes_da_agencia_da_sessao(), invoker); B7/parceira = a própria agência.
--  7b) views de dono embrulhadas pela zzz398 com cliente: mais uma camada por fora ('/* agencias dono */') com o mesmo
--      corte dentro do agencias_dono (sem sessão = B7; portal = agência dele). Fora do agencias_dono, nada muda.
--   8) gatilho clientes_site_avatar (escreve site_itens, que é da B7): WHEN (new.agencia_id = B7). Sem o WHEN, uma
--      troca de logo de cliente de parceira sem sessão (service_role) mudaria o site da B7.
--   9) agencias_verificar() estendida por substituição conferida (como a zzz402): estrutura (security definer do
--      postgres fora das exceções; fecho do agencias_dono; tabela com RLS sem agencias_dono_tudo; função do agencias_dono
--      ou invoker que ela chama citando auth.* ou esquema sem USAGE dele; sonda: ler clientes e uma tabela com cliente
--      como agencias_dono, sem sessão e com sessão, sem erro), marcador (cli_p com
--      nome zzverif-<8 hex>, uma linha dele em cada tabela com cliente que aceite só o client_id, e cada função de
--      agencias_funcoes_marcador chamada como admin da B7: o resultado não pode ter o marcador nem o uuid de cli_p;
--      erro na chamada = "pulada") e uma passada como agencias_dono sem sessão (toda relação de public; nas de cliente,
--      nenhuma linha de parceira). Saída: dono: {trocadas, excecoes, negados, marcador_chamadas, marcador_puladas, …,
--      marcador_lentas (as 10 funções do marcador mais lentas: nome(args) e ms, soma das 4 passadas), dinamicas (nomes
--      das do agencias_dono cujo corpo tem execute ou cita cron./net./vault. — triagem, informativa; o corpo não sai)}.
--
-- Gatilhos com o dono novo: um gatilho do agencias_dono que tente escrever numa tabela fechada para a parceira faz o
-- insert/update DELA falhar (42501) em vez de vazar. Veja testes/sql/agencias-etapa3-dono.test.sql.

set local lock_timeout = '5s';

-- ===== 0) objetos novos: camada e guarda da etapa 1 no que ainda não tem =====
-- Tabela ou função criada direto no banco depois da etapa 1 (fora do repositório) faz a verificação acusar vazamento
-- e a migração voltar. Aqui roda de novo, SÓ no que ainda não está coberto, a regra da etapa 1 (sem copiar corpo de
-- ninguém):
--   tabelas (laço da zzz397): as que a verificação (zzz401) acusaria — sem RLS ou sem a restritiva agencia_camada.
--     Sem RLS: liga o RLS e cria a permissiva agencia_legado (true), para quem já lia/escrevia continuar igual.
--     Com RLS: as políticas dela ficam como estão (não abre nada). Nas duas: restritiva agencia_camada com a expressão
--     da zzz397 (sem coluna de cliente: "não sou parceira"; com client_id/cliente_id: a linha é de cliente da minha
--     agência, nula/órfã só fora de parceira — a seção 7 abaixo e a zzz410 refazem essa com o termo do dono/módulo).
--   funções (troca da zzz399): as alvo da zzz399 que a verificação acusaria — security definer de public, executável
--     por authenticated, fora de gatilho, ajudantes, sou_*, fecho das políticas, extensão e agencias_funcoes_sem_guarda,
--     sem a linha exata da guarda — ganham a linha exige_nao_parceira() /* agencias */ pelo mesmo procedimento
--     (cabeçalho de pg_get_functiondef intacto, conferida depois). Quebrada ou de outra linguagem: pulada (a
--     verificação continua acusando).
--   Nada novo: não faz nada. Tabela/função de um dono que o postgres não pode assumir: exceção (só nomes).
--   Os nomes do que foi coberto saem num notice e em current_setting('zzz409.novos').
create or replace function pg_temp.zzz409_chamada(n text) returns text language sql immutable as $$
  select '(^|[^[:alnum:]_$])"?' || regexp_replace(n, '([^[:alnum:]_])', '\\\1', 'g') || '"?[[:space:]]*\('
$$;
-- o mesmo varredor da zzz399 (pg_temp.zzz399_inicio): posição do BEGIN do bloco de topo de um corpo plpgsql
create or replace function pg_temp.zzz409_inicio(src text) returns int
language plpgsql immutable as $$
declare
  c text[] := regexp_split_to_array(src, '');
  n int := coalesce(array_length(c, 1), 0);
  i int := 1; j int; k int; aninh int; tag text; esc boolean;
begin
  while i <= n loop
    if c[i] = '-' and i < n and c[i + 1] = '-' then
      while i <= n and c[i] <> E'\n' loop i := i + 1; end loop;
    elsif c[i] = '/' and i < n and c[i + 1] = '*' then
      aninh := 1; i := i + 2;
      while i <= n and aninh > 0 loop
        if c[i] = '/' and i < n and c[i + 1] = '*' then aninh := aninh + 1; i := i + 2;
        elsif c[i] = '*' and i < n and c[i + 1] = '/' then aninh := aninh - 1; i := i + 2;
        else i := i + 1; end if;
      end loop;
    elsif c[i] = '''' then
      esc := i > 1 and c[i - 1] in ('E', 'e') and (i = 2 or c[i - 2] !~ '[[:alnum:]_$]');
      i := i + 1;
      while i <= n loop
        if esc and c[i] = '\' then i := i + 2;
        elsif c[i] = '''' and i < n and c[i + 1] = '''' then i := i + 2;
        elsif c[i] = '''' then i := i + 1; exit;
        else i := i + 1; end if;
      end loop;
    elsif c[i] = '"' then
      i := i + 1;
      while i <= n loop
        if c[i] = '"' and i < n and c[i + 1] = '"' then i := i + 2;
        elsif c[i] = '"' then i := i + 1; exit;
        else i := i + 1; end if;
      end loop;
    elsif c[i] = '$' and (i = 1 or c[i - 1] !~ '[[:alnum:]_$]') and i < n and c[i + 1] ~ '[[:alpha:]_$]' then
      j := i + 1;
      while j <= n and c[j] ~ '[[:alnum:]_]' loop j := j + 1; end loop;
      if j <= n and c[j] = '$' then
        tag := array_to_string(c[i:j], '');
        k := position(tag in substr(src, j + 1));
        i := case when k = 0 then n + 1 else j + k + length(tag) end;
      else
        i := i + 1;
      end if;
    elsif c[i] ~ '[[:alpha:]_]' then
      j := i;
      while j <= n and c[j] ~ '[[:alnum:]_$]' loop j := j + 1; end loop;
      if lower(array_to_string(c[i:j - 1], '')) = 'begin' then return i; end if;
      i := j;
    else
      i := i + 1;
    end if;
  end loop;
  return null;
end $$;
create or replace function pg_temp.zzz409_protegida(f oid) returns boolean language sql stable as $$
  select case when p.prosqlbody is not null
              then pg_get_functiondef(p.oid) ~ E'\n SELECT (public\\.)?exige_nao_parceira\\(\\) AS "/\\* agencias \\*/";\n'
              when l.lanname = 'plpgsql'
              then position(E'declare _guarda_parceira boolean := public.exige_nao_parceira() is null; /* agencias */\n' in p.prosrc) > 0
              when l.lanname = 'sql'
              then left(p.prosrc, 51) = E'select public.exige_nao_parceira(); /* agencias */\n'
              else false end
    from pg_proc p join pg_language l on l.oid = p.prolang where p.oid = f
$$;

do $$
declare
  controle constant text[] := array['agencias', 'b7_migracoes', 'agencias_funcoes_sem_guarda', 'agencias_funcoes_dono_postgres',
    'agencias_funcoes_marcador'];
  ajudantes constant text[] := array['minha_agencia', 'sou_parceira', 'agencia_tem_modulo', 'cliente_da_minha_agencia',
    'exige_nao_parceira', 'meu_papel', 'posso_ver_cliente', 'agencia_livre', 'clientes_da_minha_agencia', 'cliente_orfao'];
  linha_plpgsql constant text := E'declare _guarda_parceira boolean := public.exige_nao_parceira() is null; /* agencias */\n';
  linha_sql constant text := E'select public.exige_nao_parceira(); /* agencias */\n';
  linha_atom constant text := E' SELECT public.exige_nao_parceira() AS "/* agencias */";\n';
  tabelas text[] := '{}'; com_legado text[] := '{}'; protegidas text[] := '{}'; puladas text[] := '{}'; alheias text[];
  fecho text[]; novos text[];
  r record; col text; expr text; def text; cab text; corpo text; dq text; tag text; novo text; ini int;
begin
  -- 1) tabelas sem a camada (o mesmo critério da verificação)
  select array_agg(format('%s (dono %s)', c.oid::regclass, pg_get_userbyid(c.relowner)) order by c.relname) into alheias
    from pg_class c
   where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'p') and not c.relispartition
     and not (c.relname = any (controle))
     and not (c.relrowsecurity and exists (select 1 from pg_policy p where p.polrelid = c.oid and p.polname = 'agencia_camada'
                                                                        and not p.polpermissive))
     and not pg_has_role(current_user, c.relowner, 'USAGE');
  if alheias is not null then
    raise exception 'zzz409: tabela nova sem camada e sem permissão de dono: %', array_to_string(alheias, ', ');
  end if;
  for r in
    select c.oid, c.relname, c.relrowsecurity from pg_class c
     where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'p') and not c.relispartition
       and not (c.relname = any (controle))
       and not (c.relrowsecurity and exists (select 1 from pg_policy p where p.polrelid = c.oid and p.polname = 'agencia_camada'
                                                                          and not p.polpermissive))
     order by c.relname
  loop
    -- expressão da zzz397
    select a.attname into col from pg_attribute a
     where a.attrelid = r.oid and a.attnum > 0 and not a.attisdropped
       and a.attname in ('client_id', 'cliente_id') and a.atttypid = 'uuid'::regtype
     order by a.attname = 'client_id' desc limit 1;
    if r.relname = 'clientes' then
      expr := '(select public.agencia_livre()) or agencia_id = (select public.minha_agencia())';
    elsif r.relname = 'perfis' then
      expr := 'agencia_id = (select public.minha_agencia()) or (select public.minha_agencia()) is null';
    elsif col is not null then
      expr := format('(select public.agencia_livre()) or %1$I in (select public.clientes_da_minha_agencia())'
                     ' or ((select not public.sou_parceira()) and (%1$I is null or public.cliente_orfao(%1$I)))', col);
    else
      expr := '(select not public.sou_parceira())';
    end if;
    if not r.relrowsecurity then
      execute format('alter table public.%I enable row level security', r.relname);
      execute format('drop policy if exists agencia_legado on public.%I', r.relname);
      execute format('create policy agencia_legado on public.%I as permissive for all to public using (true) with check (true)', r.relname);
      com_legado := com_legado || r.relname::text;
    end if;
    execute format('drop policy if exists agencia_camada on public.%I', r.relname);
    execute format('create policy agencia_camada on public.%I as restrictive for all to public using (%s) with check (%s)',
                   r.relname, expr, expr);
    tabelas := tabelas || r.relname::text;
    col := null;
  end loop;

  -- 2) funções sem a guarda: os alvos da zzz399/zzz401 menos o fecho das políticas e de minha_sessao. Primeiro os
  --    candidatos (filtros baratos); o fecho só é calculado se sobrar candidato, e por FRONTEIRA (cada corpo é lido uma
  --    vez) com os nomes chamados extraídos numa passada só (um regex fixo, sem montar um regex por função): o mesmo
  --    conjunto da regra "nome(" da zzz399 (nome que não é identificador simples: a regra original, um a um).
  create temp table zzz409_alvos on commit drop as
  select p.oid, p.proname, p.oid::regprocedure::text as sig, l.lanname, p.prokind, p.prosqlbody is not null as atom,
         pg_has_role(current_user, p.proowner, 'USAGE') as posso
    from pg_proc p join pg_language l on l.oid = p.prolang
   where p.pronamespace = 'public'::regnamespace and p.prosecdef and p.prokind in ('f', 'p')
     and p.prorettype not in ('trigger'::regtype, 'event_trigger'::regtype)
     and has_function_privilege('authenticated', p.oid, 'execute')
     and not (p.proname = any (ajudantes)) and p.proname not like 'sou\_%'
     and not exists (select 1 from pg_depend d where d.classid = 'pg_proc'::regclass and d.objid = p.oid and d.deptype = 'e')
     and not exists (select 1 from public.agencias_funcoes_sem_guarda a where to_regprocedure(a.assinatura) = p.oid)
     and not pg_temp.zzz409_protegida(p.oid);
  if exists (select 1 from zzz409_alvos) then
    create temp table zzz409_textos (t text) on commit drop;
    insert into zzz409_textos select coalesce(qual, '') || ' ' || coalesce(with_check, '') from pg_policies
                              union all select pg_get_viewdef(to_regclass('public.minha_sessao'));
    fecho := '{}';
    loop
      select array_agg(distinct p.proname::text) into novos
        from pg_proc p
       where p.pronamespace = 'public'::regnamespace and not (p.proname = any (fecho))
         and (lower(p.proname) in (select distinct lower(m[1]) from zzz409_textos x,
                                          regexp_matches(x.t, '(?<![[:alnum:]_$])"?([[:alpha:]_][[:alnum:]_$]*)"?[[:space:]]*\(', 'g') m)
              or (p.proname !~ '^[[:alpha:]_][[:alnum:]_$]*$'
                  and exists (select 1 from zzz409_textos x where x.t ~* pg_temp.zzz409_chamada(p.proname))));
      exit when novos is null;
      fecho := fecho || novos;
      -- fronteira: só os corpos das que acabaram de entrar
      truncate zzz409_textos;
      insert into zzz409_textos
      select case when q.prosqlbody is null then q.prosrc else pg_get_functiondef(q.oid) end
        from pg_proc q where q.pronamespace = 'public'::regnamespace and q.proname = any (novos);
    end loop;
    drop table zzz409_textos;
    delete from zzz409_alvos where proname = any (fecho);
  end if;

  select array_agg(sig order by sig) into alheias from zzz409_alvos where not posso and lanname in ('plpgsql', 'sql');
  if alheias is not null then
    raise exception 'zzz409: função nova sem guarda e sem permissão de dono: %', array_to_string(alheias, ', ');
  end if;
  for r in select distinct pg_get_userbyid(p.proowner) as dono from zzz409_alvos a join pg_proc p on p.oid = a.oid
            where a.lanname in ('plpgsql', 'sql')
              and not has_function_privilege(p.proowner, 'public.exige_nao_parceira()'::regprocedure, 'execute') loop
    execute format('grant execute on function public.exige_nao_parceira() to %I', r.dono);
  end loop;

  -- 3) troca (a da zzz399)
  for r in select * from zzz409_alvos order by sig loop
    if r.lanname not in ('plpgsql', 'sql') then
      puladas := puladas || format('%s (linguagem %s)', r.sig, r.lanname);
      continue;
    end if;
    def := pg_get_functiondef(r.oid);
    select p.prosrc into corpo from pg_proc p where p.oid = r.oid;
    begin
      execute def;
    exception when others then
      if sqlstate not in ('42P01', '42703', '42704', '42883', '42P13', '0A000', '42601') then
        raise exception 'zzz409: % falhou ao ser reexecutada (SQLSTATE %)', r.sig, sqlstate;
      end if;
      puladas := puladas || format('%s (quebrada, SQLSTATE %s)', r.sig, sqlstate);
      continue;
    end;
    if r.atom then
      if position(E'\nBEGIN ATOMIC\n' in def) > 0 then
        novo := overlay(def placing E'\nBEGIN ATOMIC\n' || linha_atom from position(E'\nBEGIN ATOMIC\n' in def) for 14);
      elsif position(E'\nRETURN ' in def) > 0 then
        novo := overlay(def placing E'\nBEGIN ATOMIC\n' || linha_atom || ' ' from position(E'\nRETURN ' in def) for 1);
        novo := regexp_replace(novo, E'\n$', E';\nEND\n');
      else
        raise exception 'zzz409: não consegui proteger % (corpo padrão inesperado)', r.sig;
      end if;
    else
      dq := '$' || case when r.prokind = 'p' then 'procedure' else 'function' end;
      while position(dq in corpo) > 0 loop dq := dq || 'x'; end loop;
      dq := dq || '$';
      if right(def, length(dq || corpo || dq) + 4) <> 'AS ' || dq || corpo || dq || E'\n' then
        raise exception 'zzz409: não consegui proteger % (definição inesperada)', r.sig;
      end if;
      cab := left(def, length(def) - length(dq || corpo || dq) - 4);
      if r.lanname = 'plpgsql' then
        ini := pg_temp.zzz409_inicio(corpo);
        if ini is null then raise exception 'zzz409: não consegui proteger % (sem BEGIN)', r.sig; end if;
        corpo := left(corpo, ini - 1) || linha_plpgsql || substr(corpo, ini);
      else
        corpo := linha_sql || corpo;
      end if;
      tag := '$zzz409$';
      while position(tag in corpo) > 0 loop tag := '$zzz409' || md5(tag) || '$'; end loop;
      novo := cab || 'AS ' || tag || corpo || tag;
    end if;
    begin
      execute novo;
    exception when others then
      raise exception 'zzz409: não consegui proteger % (SQLSTATE %)', r.sig, sqlstate;
    end;
    if not coalesce(pg_temp.zzz409_protegida(r.oid), false) then
      raise exception 'zzz409: não consegui proteger %', r.sig;
    end if;
    protegidas := protegidas || r.sig;
  end loop;
  drop table zzz409_alvos;

  if cardinality(tabelas) + cardinality(protegidas) + cardinality(puladas) > 0 then
    raise notice 'zzz409: objetos novos — camada em %; RLS ligado (com agencia_legado) em %; guarda em %; puladas: %',
      tabelas, com_legado, protegidas, puladas;
  end if;
  perform set_config('zzz409.novos', json_build_object('tabelas', tabelas, 'rls_ligado', com_legado,
    'protegidas', protegidas, 'puladas', puladas)::text, true);
end $$;
drop function pg_temp.zzz409_chamada(text), pg_temp.zzz409_inicio(text), pg_temp.zzz409_protegida(oid);

-- ===== 1) papel =====
do $$
declare r record;
begin
  if to_regrole('agencias_dono') is null then
    create role agencias_dono nologin nobypassrls noinherit;
  end if;
  select rolsuper, rolbypassrls, rolcanlogin, rolinherit into r from pg_roles where rolname = 'agencias_dono';
  if r.rolsuper or r.rolbypassrls or r.rolcanlogin or r.rolinherit then
    raise exception 'zzz409: agencias_dono existe com atributos inesperados (superuser/bypassrls/login/inherit).';
  end if;
  if exists (select 1 from pg_auth_members m where m.member = 'agencias_dono'::regrole) then
    raise exception 'zzz409: agencias_dono não pode ser membro de outro papel.';
  end if;
end $$;
grant agencias_dono to postgres;
do $$ begin
  if not pg_has_role('postgres', 'agencias_dono', 'usage') then
    raise exception 'zzz409: o postgres precisa herdar o agencias_dono (as rotinas do cron executam as funções dele).';
  end if;
end $$;

-- tabelas de controle: só do dono (RLS ligado sem política para os outros, sem grants); a camada (zzz401 exige em
-- toda tabela de public) é a de tabela sem cliente
create table if not exists public.agencias_funcoes_dono_postgres (
  funcao regprocedure primary key,
  motivo text not null
);
create table if not exists public.agencias_funcoes_marcador (
  funcao regprocedure primary key,
  chamada text not null
);
do $$
declare t text;
begin
  foreach t in array array['agencias_funcoes_dono_postgres', 'agencias_funcoes_marcador'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on table public.%I from public, anon, authenticated, service_role', t);
    execute format('drop policy if exists agencia_camada on public.%I', t);
    execute format('create policy agencia_camada on public.%I as restrictive for all to public'
                   ' using ((select not public.sou_parceira())) with check ((select not public.sou_parceira()))', t);
  end loop;
end $$;

-- ===== 2) privilégios =====
-- o que quem aplica (postgres) tem e o agencias_dono não tem, nos esquemas do laço: o que não deu para conceder
create or replace function public.agencias_dono_negados()
returns table (tipo text, esquema text, nome text, privilegio text)
language sql stable set search_path = pg_catalog as $$
  with esq as (
    select n.oid, n.nspname::text as nsp from pg_namespace n
     where n.nspname in ('public', 'storage', 'auth', 'extensions', 'net', 'cron', 'vault'))
  select 'esquema', e.nsp, e.nsp, 'USAGE' from esq e
   where has_schema_privilege(e.oid, 'USAGE') and not has_schema_privilege('agencias_dono', e.oid, 'USAGE')
  union all
  select 'relação', e.nsp, c.relname::text, p.priv
    from esq e join pg_class c on c.relnamespace = e.oid
   cross join unnest(array['SELECT', 'INSERT', 'UPDATE', 'DELETE', 'TRUNCATE', 'REFERENCES', 'TRIGGER']) p(priv)
   where c.relkind in ('r', 'p', 'v', 'm', 'f')
     and not (e.nsp = 'public' and c.relname in ('b7_migracoes', 'agencias_funcoes_sem_guarda',
                                                 'agencias_funcoes_dono_postgres', 'agencias_funcoes_marcador'))
     and has_table_privilege(c.oid, p.priv) and not has_table_privilege('agencias_dono', c.oid, p.priv)
  union all
  select 'sequência', e.nsp, c.relname::text, p.priv
    from esq e join pg_class c on c.relnamespace = e.oid
   cross join unnest(array['USAGE', 'SELECT', 'UPDATE']) p(priv)
   where c.relkind = 'S'
     and has_sequence_privilege(c.oid, p.priv) and not has_sequence_privilege('agencias_dono', c.oid, p.priv)
  union all
  select 'função', e.nsp, f.proname::text, 'EXECUTE'
    from esq e join pg_proc f on f.pronamespace = e.oid
   where f.prokind in ('f', 'p')
     and has_function_privilege(f.oid, 'EXECUTE') and not has_function_privilege('agencias_dono', f.oid, 'EXECUTE')
$$;
revoke all on function public.agencias_dono_negados() from public, anon, authenticated, service_role;

do $$
declare
  r record; p text; privs text[];
  controle constant text[] := array['b7_migracoes', 'agencias_funcoes_sem_guarda', 'agencias_funcoes_dono_postgres', 'agencias_funcoes_marcador'];
begin
  -- auth: nunca. No banco real o esquema é do supabase_admin e o postgres o usa SEM grant option (o grant só avisaria e
  -- não concederia nada); o agencias_dono não depende dele: código que cita auth.* fica do postgres ('usa auth.*', seção 5)
  -- e o código novo do agencias_dono lê o usuário por public.agencias_uid() (seção 4). Nos outros esquemas, o USAGE que o
  -- postgres não pode repassar sai em agencias_dono_negados() (aviso abaixo) e a função que cita o esquema fica do
  -- postgres ('privilégio que o postgres não repassa'); código do agencias_dono que ainda o cite é erro na verificação.
  for r in select n.oid, n.nspname from pg_namespace n
            where n.nspname in ('public', 'storage', 'extensions', 'net', 'cron', 'vault') loop
    if not has_schema_privilege('agencias_dono', r.oid, 'USAGE') then
      if has_schema_privilege(r.oid, 'USAGE WITH GRANT OPTION') then
        execute format('grant usage on schema %I to agencias_dono', r.nspname);
      else
        raise notice 'zzz409: o postgres não pode conceder USAGE em % ao agencias_dono', r.nspname;
      end if;
    end if;
  end loop;
  -- receber a posse de uma função exige CREATE no esquema dela (para quem não é superusuário, como o postgres do Supabase)
  if not has_schema_privilege('agencias_dono', 'public', 'CREATE') then
    if has_schema_privilege('public', 'CREATE WITH GRANT OPTION') then
      grant create on schema public to agencias_dono;
    else
      raise exception 'zzz409: o postgres não pode conceder CREATE em public ao agencias_dono (a troca de dono falharia).';
    end if;
  end if;

  for r in select c.oid, n.nspname, c.relname, c.relkind from pg_class c join pg_namespace n on n.oid = c.relnamespace
            where n.nspname in ('public', 'storage', 'extensions', 'net', 'cron', 'vault')
              and c.relkind in ('r', 'p', 'v', 'm', 'f', 'S')
              and not (n.nspname = 'public' and c.relname = any (controle)) loop
    privs := '{}';
    if r.relkind = 'S' then
      foreach p in array array['USAGE', 'SELECT', 'UPDATE'] loop
        if not has_sequence_privilege('agencias_dono', r.oid, p) and has_sequence_privilege(r.oid, p || ' WITH GRANT OPTION') then
          privs := privs || p;
        end if;
      end loop;
      if cardinality(privs) > 0 then
        execute format('grant %s on sequence %I.%I to agencias_dono', array_to_string(privs, ', '), r.nspname, r.relname);
      end if;
    else
      foreach p in array array['SELECT', 'INSERT', 'UPDATE', 'DELETE', 'TRUNCATE', 'REFERENCES', 'TRIGGER'] loop
        if not has_table_privilege('agencias_dono', r.oid, p) and has_table_privilege(r.oid, p || ' WITH GRANT OPTION') then
          privs := privs || p;
        end if;
      end loop;
      if cardinality(privs) > 0 then
        execute format('grant %s on table %I.%I to agencias_dono', array_to_string(privs, ', '), r.nspname, r.relname);
      end if;
    end if;
  end loop;

  for r in select f.oid, n.nspname, f.proname from pg_proc f join pg_namespace n on n.oid = f.pronamespace
            where n.nspname in ('public', 'storage', 'extensions', 'net', 'cron', 'vault') and f.prokind in ('f', 'p')
              and not has_function_privilege('agencias_dono', f.oid, 'EXECUTE')
              and has_function_privilege(f.oid, 'EXECUTE WITH GRANT OPTION') loop
    execute format('grant execute on routine %I.%I(%s) to agencias_dono', r.nspname, r.proname,
                   pg_get_function_identity_arguments(r.oid));
  end loop;

  if exists (select 1 from public.agencias_dono_negados()) then
    raise notice 'zzz409: o postgres não repassa % privilégio(s) ao agencias_dono: %',
      (select count(*) from public.agencias_dono_negados()),
      (select string_agg(format('%s.%s (%s)', n.esquema, n.nome, n.privilegio), ', ' order by n.esquema, n.nome, n.privilegio)
         from public.agencias_dono_negados() n);
  end if;
end $$;
alter default privileges for role postgres in schema public grant all on tables to agencias_dono;
alter default privileges for role postgres in schema public grant all on sequences to agencias_dono;
alter default privileges for role postgres in schema public grant execute on functions to agencias_dono;

-- ===== 3) permissivas =====
do $$
declare r record;
begin
  for r in select c.relname from pg_class c
            where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'p') and not c.relispartition and c.relrowsecurity
              and c.relname not in ('b7_migracoes', 'agencias_funcoes_sem_guarda', 'agencias_funcoes_dono_postgres', 'agencias_funcoes_marcador')
              and not exists (select 1 from pg_policy p where p.polrelid = c.oid and p.polname = 'agencias_dono_tudo') loop
    execute format('create policy agencias_dono_tudo on public.%I as permissive for all to agencias_dono using (true) with check (true)', r.relname);
  end loop;
  if to_regclass('storage.objects') is not null then
    drop policy if exists agencias_dono_tudo on storage.objects;
    create policy agencias_dono_tudo on storage.objects as permissive for all to agencias_dono using (true) with check (true);
    -- a camada de storage (zzz400) valia só para authenticated: dentro do agencias_dono, a parceira também não lê arquivo
    drop policy if exists agencia_camada on storage.objects;
    create policy agencia_camada on storage.objects
      as restrictive for all to authenticated, agencias_dono
      using ((select not public.sou_parceira()))
      with check ((select not public.sou_parceira()));
  end if;
end $$;

-- ===== 4) clientes da B7 (para o agencias_dono sem sessão) =====
create or replace function public.clientes_b7()
returns setof uuid language sql stable security invoker set search_path = public as $$
  select c.id from public.clientes c where c.agencia_id = '00000000-0000-0000-0000-0000000000b7'::uuid
$$;
grant execute on function public.clientes_b7() to public;
-- clientes da agência da sessão, inclusive para o portal (clientes_da_minha_agencia() é vazia para quem é "livre").
-- Usada só dentro do agencias_dono com sessão de portal; invoker e executável por todos pelo mesmo motivo da clientes_b7().
create or replace function public.clientes_da_agencia_da_sessao()
returns setof uuid language sql stable security invoker set search_path = public as $$
  select c.id from public.clientes c where c.agencia_id = public.minha_agencia()
$$;
grant execute on function public.clientes_da_agencia_da_sessao() to public;
-- o usuário da sessão para o código que roda como agencias_dono. Ele não tem (nem pode receber, no banco real) USAGE no
-- esquema auth: um corpo de função que cite auth.uid() e rode como agencias_dono (security definer dele, ou invoker que
-- ele chama — ex.: um gatilho de clientes) falha com 42501 "permission denied for schema auth" na busca do nome. Esta
-- é do postgres (exceção), security definer e só o agencias_dono executa; o valor é o mesmo de auth.uid() (as claims
-- são da sessão). Políticas continuam com (select auth.uid()): guardadas por OID, não buscam o nome no esquema.
create or replace function public.agencias_uid()
returns uuid language sql stable security definer set search_path = '' as $$ select auth.uid() $$;
revoke all on function public.agencias_uid() from public, anon, authenticated, service_role;
grant execute on function public.agencias_uid() to agencias_dono;
do $$ begin
  if pg_get_userbyid((select proowner from pg_proc where oid = 'public.agencias_uid()'::regprocedure)) <> 'postgres' then
    alter function public.agencias_uid() owner to postgres;
    grant execute on function public.agencias_uid() to agencias_dono;
  end if;
end $$;
insert into public.agencias_funcoes_dono_postgres (funcao, motivo)
values ('public.agencias_uid()', 'lê auth.uid() para o agencias_dono (sem USAGE em auth)')
on conflict (funcao) do update set motivo = excluded.motivo;

-- ===== 5) exceções (continuam do postgres) e funções do marcador =====
do $$
declare
  fecho text[]; novos text[]; r record; f record; corpo text; pad text; pads text[]; marcadas text[]; m record;
  ajudantes constant text[] := array['minha_agencia', 'sou_parceira', 'agencia_tem_modulo', 'cliente_da_minha_agencia',
    'clientes_da_minha_agencia', 'agencia_livre', 'cliente_orfao', 'exige_nao_parceira', 'meu_papel', 'posso_ver_cliente',
    'minhas_empresas', 'clientes_b7', 'clientes_da_agencia_da_sessao'];
  todas_agencias constant text[] := array['agencias_listar', 'agencia_salvar', 'agencias_verificar', 'agencias_exigir_isolamento',
    'minha_agencia_info', 'minha_sessao', 'auth_encerrar_sessoes', 'agencias_dono_negados'];
  b7auth constant text[] := array['public.resolver_login(text)', 'public.ponte_usar(uuid, uuid)', 'public.modulos_niveis(uuid)',
    'public._modulos_niveis_base(uuid)'];
  -- rotina do cron sem sessão que age sobre a equipe de toda agência (o acesso cedido da parceira também vence)
  rotina_todas constant text[] := array['public.acesso_expirar_vencidos()', 'public._acesso_desfazer(uuid, text, text, uuid)'];
  raizes text[]; motivo_raiz text; raiz_nomes text[]; k int;
  tipos oid[]; nomes text[]; args text[]; a text; i int; ok boolean; usa_auth oid[]; novos_oid oid[];
  uid_pad constant text := '(^|[^[:alnum:]_$."])"?auth"?[[:space:]]*\.[[:space:]]*"?uid"?[[:space:]]*\([[:space:]]*\)';
  auth_pad constant text := '(^|[^[:alnum:]_$])"?auth"?[[:space:]]*\.';
  s_old text; s_new text; d_old text; n_reescritas int := 0; nao_reescritas text[] := '{}';
  s_sem text; dinamica_motivo constant text := 'usa auth.* (auth.uid() em texto ou perto de execute/format)';
begin
  delete from public.agencias_funcoes_dono_postgres e where not exists (select 1 from pg_proc p where p.oid = e.funcao);

  -- fecho: a lógica de nomes_fecho da zzz401 (políticas + views de dono de public, e quem elas chamam)
  select coalesce(array_agg(distinct p.proname::text), '{}') into fecho
    from pg_proc p,
         (select coalesce(qual, '') || ' ' || coalesce(with_check, '') as t from pg_policies
          union all
          select pg_get_viewdef(c.oid) from pg_class c
           where c.relnamespace = 'public'::regnamespace and c.relkind = 'v'
             and not coalesce((select o.option_value::boolean from pg_options_to_table(c.reloptions) o
                                where o.option_name = 'security_invoker'), false)) s
   where p.pronamespace = 'public'::regnamespace
     and s.t ~* ('(^|[^[:alnum:]_$])"?' || regexp_replace(p.proname, '([^[:alnum:]_])', '\\\1', 'g') || '"?[[:space:]]*\(');
  fecho := fecho || ajudantes;
  loop
    select array_agg(distinct p.proname::text) into novos
      from pg_proc p
     where p.pronamespace = 'public'::regnamespace and not (p.proname = any (fecho))
       and exists (select 1 from pg_proc q
                    where q.pronamespace = 'public'::regnamespace and q.proname = any (fecho)
                      and (case when q.prosqlbody is null then q.prosrc else pg_get_functiondef(q.oid) end)
                          ~* ('(^|[^[:alnum:]_$])"?' || regexp_replace(p.proname, '([^[:alnum:]_])', '\\\1', 'g') || '"?[[:space:]]*\('));
    exit when novos is null;
    fecho := fecho || novos;
  end loop;

  insert into public.agencias_funcoes_dono_postgres (funcao, motivo)
  select p.oid::regprocedure, 'fecho das políticas' from pg_proc p
   where p.pronamespace = 'public'::regnamespace and (p.proname = any (fecho) or p.proname like 'sou\_%')
     and not exists (select 1 from pg_depend d where d.classid = 'pg_proc'::regclass and d.objid = p.oid and d.deptype = 'e')
  on conflict (funcao) do nothing;

  insert into public.agencias_funcoes_dono_postgres (funcao, motivo)
  select p.oid::regprocedure, 'enxerga todas as agências' from pg_proc p
   where p.pronamespace = 'public'::regnamespace and p.proname = any (todas_agencias)
  on conflict (funcao) do nothing;

  -- b7-auth: chama com service role e sem sessão; dentro do agencias_dono só veria a B7. Mais o fecho de chamadas.
  -- O mesmo para a rotina do cron que expira acesso cedido (equipe de toda agência). A b7-auth vem antes (motivo dela).
  for k in 1 .. 2 loop
    raizes := case k when 1 then b7auth else rotina_todas end;
    motivo_raiz := case k when 1 then 'chamada sem sessão pela b7-auth (service role), precisa enxergar todas as agências'
                   else 'rotina sem sessão que precisa de todas as agências' end;
    raiz_nomes := '{}';
    foreach a in array raizes loop
      if to_regprocedure(a) is null then
        raise notice 'zzz409: % não existe — fica fora da exceção (%)', a, motivo_raiz;
      else
        raiz_nomes := raiz_nomes || (select p.proname::text from pg_proc p where p.oid = to_regprocedure(a));
      end if;
    end loop;
    continue when cardinality(raiz_nomes) = 0;
    loop
      select array_agg(distinct p.proname::text) into novos
        from pg_proc p
       where p.pronamespace = 'public'::regnamespace and not (p.proname = any (raiz_nomes))
         and exists (select 1 from pg_proc q
                      where q.pronamespace = 'public'::regnamespace and q.proname = any (raiz_nomes)
                        and (case when q.prosqlbody is null then q.prosrc else pg_get_functiondef(q.oid) end)
                            ~* ('(^|[^[:alnum:]_$])"?' || regexp_replace(p.proname, '([^[:alnum:]_])', '\\\1', 'g') || '"?[[:space:]]*\('));
      exit when novos is null;
      raiz_nomes := raiz_nomes || novos;
    end loop;
    insert into public.agencias_funcoes_dono_postgres (funcao, motivo)
    select p.oid::regprocedure, motivo_raiz from pg_proc p
     where p.pronamespace = 'public'::regnamespace and p.proname = any (raiz_nomes)
       and not exists (select 1 from pg_depend d where d.classid = 'pg_proc'::regclass and d.objid = p.oid and d.deptype = 'e')
    on conflict (funcao) do nothing;
  end loop;

  insert into public.agencias_funcoes_dono_postgres (funcao, motivo)
  select to_regprocedure(a.assinatura), 'liberada sem guarda' from public.agencias_funcoes_sem_guarda a
   where to_regprocedure(a.assinatura) is not null
  on conflict (funcao) do nothing;

  -- security definer de public (fora das exceções acima; dono postgres ou agencias_dono) cujo ÚNICO auth.* do corpo é
  -- auth.uid(): troca conferida do token por (select public.agencias_uid()) (initplan, como nas políticas) (o mesmo valor; o agencias_dono a executa), na definição que está no ar — assim ela
  -- vira do agencias_dono (seção 6) e a camada vale dentro dela. Só sql/plpgsql com corpo em texto; a definição só pode
  -- mudar nesses tokens (replace do corpo inteiro, contagem exata) e depois o corpo não pode citar auth. — senão fica como
  -- está (exceção 'usa auth.*' logo abaixo) e o nome sai no notice. Invoker NÃO é trocada: roda como quem chama
  -- (authenticated/anon/service_role, que têm USAGE em auth e não executam agencias_uid); quem a chama fica do postgres.
  -- Convergente: na 2ª vez não sobra auth.uid() para trocar.
  delete from public.agencias_funcoes_dono_postgres where motivo in ('usa auth.*', dinamica_motivo);
  for f in select p.oid, p.prosrc from pg_proc p join pg_language l on l.oid = p.prolang
            where p.pronamespace = 'public'::regnamespace and p.prosecdef and p.prosqlbody is null
              and l.lanname in ('sql', 'plpgsql') and p.oid <> 'public.agencias_uid()'::regprocedure
              and p.prosrc ~* uid_pad and p.proowner in ('postgres'::regrole, 'agencias_dono'::regrole)
              and not exists (select 1 from pg_depend d where d.classid = 'pg_proc'::regclass and d.objid = p.oid and d.deptype = 'e')
              and not exists (select 1 from public.agencias_funcoes_dono_postgres e where e.funcao = p.oid)
            order by p.oid::regprocedure::text loop
    s_old := f.prosrc;
    s_new := regexp_replace(s_old, uid_pad, '\1(select public.agencias_uid())', 'gi');
    continue when s_new ~* auth_pad;   -- cita outro auth.*: fica do postgres ('usa auth.*')
    -- auth.uid() dentro de literal ('...') ou depois de execute/format no mesmo comando (SQL dinâmico): a troca textual
    -- não é segura — fica do postgres com motivo próprio. Comentários não contam.
    s_sem := regexp_replace(regexp_replace(s_old, '/\*.*?\*/', ' ', 'g'), '--[^\n]*', ' ', 'g');
    if s_sem ~* uid_pad and (
         (select count(*) from regexp_matches(s_sem, uid_pad, 'gi'))
           <> (select count(*) from regexp_matches(regexp_replace(s_sem, '''([^'']|'''')*''', ' ', 'g'), uid_pad, 'gi'))
         or s_sem ~* ('(^|[^[:alnum:]_$])(execute|format)([^[:alnum:]_$][^;]*)?' || uid_pad)) then
      insert into public.agencias_funcoes_dono_postgres (funcao, motivo) values (f.oid::regprocedure, dinamica_motivo)
      on conflict (funcao) do nothing;
      continue;
    end if;
    d_old := pg_get_functiondef(f.oid);
    if (length(d_old) - length(replace(d_old, s_old, ''))) / length(s_old) <> 1 then
      nao_reescritas := nao_reescritas || f.oid::regprocedure::text;
      continue;
    end if;
    execute replace(d_old, s_old, s_new);
    if (select prosrc from pg_proc where oid = f.oid) is distinct from s_new
       or pg_get_functiondef(f.oid) <> replace(d_old, s_old, s_new) then
      raise exception 'zzz409: a troca de auth.uid() em % não ficou como conferida.', f.oid::regprocedure;
    end if;
    n_reescritas := n_reescritas + 1;
  end loop;
  raise notice 'zzz409: auth.uid() -> public.agencias_uid() em % função(ões)%', n_reescritas,
    case when cardinality(nao_reescritas) > 0 then '; não trocadas (definição inesperada): ' || array_to_string(nao_reescritas, ', ') else '' end;

  -- corpo que cita auth.* (auth.uid(), auth.users…): o agencias_dono não tem USAGE em auth (seção 2) e a busca do nome
  -- falharia (42501) dentro dele. Fica do postgres ('usa auth.*'), e também quem chama ("nome(") uma função INVOKER
  -- marcada (ela roda como quem chama). Chamar uma security definer do postgres não passa o problema adiante (ela roda
  -- como postgres). Código novo do agencias_dono lê o usuário por public.agencias_uid().
  select coalesce(array_agg(p.oid), '{}') into usa_auth from pg_proc p
   where p.pronamespace = 'public'::regnamespace
     and (case when p.prosqlbody is null then p.prosrc else pg_get_functiondef(p.oid) end) ~* auth_pad;
  loop
    select array_agg(p.oid) into novos_oid from pg_proc p
     where p.pronamespace = 'public'::regnamespace and not (p.oid = any (usa_auth))
       and exists (select 1 from pg_proc q
                    where q.oid = any (usa_auth) and not q.prosecdef
                      and (case when p.prosqlbody is null then p.prosrc else pg_get_functiondef(p.oid) end)
                          ~* ('(^|[^[:alnum:]_$])"?' || regexp_replace(q.proname, '([^[:alnum:]_])', '\\\1', 'g') || '"?[[:space:]]*\('));
    exit when novos_oid is null;
    usa_auth := usa_auth || novos_oid;
  end loop;
  insert into public.agencias_funcoes_dono_postgres (funcao, motivo)
  select p.oid::regprocedure, 'usa auth.*' from pg_proc p
   where p.oid = any (usa_auth) and p.prosecdef
     and not exists (select 1 from pg_depend d where d.classid = 'pg_proc'::regclass and d.objid = p.oid and d.deptype = 'e')
  on conflict (funcao) do nothing;

  -- corpo que cita (a) objeto que o postgres não repassa (esquema.nome; em public também o nome sozinho) ou
  -- (b) relação fora de public com RLS ligado (menos storage.objects, que tem a agencias_dono_tudo): dentro do
  -- agencias_dono ela perderia linhas em silêncio (ex.: cron.job filtra por current_user, storage.buckets).
  -- Vale pelo FECHO DE CHAMADAS: quem chama ("nome(") uma função de public marcada — inclusive invoker — também fica.
  for m in select * from (values (1, 'privilégio que o postgres não repassa'),
                                 (2, 'cita relação fora de public com RLS ativo')) v(k, motivo) loop
    if m.k = 1 then
      select coalesce(array_agg(distinct case when n.tipo = 'esquema'
               then '(^|[^[:alnum:]_$])"?' || regexp_replace(n.esquema, '([^[:alnum:]_])', '\\\1', 'g') || '"?[[:space:]]*\.'
               else '(^|[^[:alnum:]_$])' || case when n.esquema = 'public' then '("?public"?[[:space:]]*\.[[:space:]]*)?'
                      else '"?' || regexp_replace(n.esquema, '([^[:alnum:]_])', '\\\1', 'g') || '"?[[:space:]]*\.[[:space:]]*' end
                    || '"?' || regexp_replace(n.nome, '([^[:alnum:]_])', '\\\1', 'g') || '"?($|[^[:alnum:]_$])' end), '{}')
        into pads from public.agencias_dono_negados() n where n.esquema <> 'auth';   -- auth: a regra 'usa auth.*' acima
    else
      select coalesce(array_agg('(^|[^[:alnum:]_$])"?' || regexp_replace(ns.nspname, '([^[:alnum:]_])', '\\\1', 'g')
                                || '"?[[:space:]]*\.[[:space:]]*"?' || regexp_replace(c.relname, '([^[:alnum:]_])', '\\\1', 'g')
                                || '"?($|[^[:alnum:]_$])'), '{}')
        into pads from pg_class c join pg_namespace ns on ns.oid = c.relnamespace
       where c.relrowsecurity and c.relkind in ('r', 'p')
         and ns.nspname not in ('public', 'pg_catalog', 'information_schema')
         and c.oid <> coalesce(to_regclass('storage.objects'), 0);
    end if;
    continue when cardinality(pads) = 0;
    select coalesce(array_agg(distinct p.proname::text), '{}') into marcadas from pg_proc p
     where p.pronamespace = 'public'::regnamespace
       and exists (select 1 from unnest(pads) x
                    where (case when p.prosqlbody is null then p.prosrc else pg_get_functiondef(p.oid) end) ~* x);
    continue when cardinality(marcadas) = 0;
    loop
      select array_agg(distinct p.proname::text) into novos
        from pg_proc p
       where p.pronamespace = 'public'::regnamespace and not (p.proname = any (marcadas))
         and exists (select 1 from unnest(marcadas) x
                      where (case when p.prosqlbody is null then p.prosrc else pg_get_functiondef(p.oid) end)
                            ~* ('(^|[^[:alnum:]_$])"?' || regexp_replace(x, '([^[:alnum:]_])', '\\\1', 'g') || '"?[[:space:]]*\('));
      exit when novos is null;
      marcadas := marcadas || novos;
    end loop;
    insert into public.agencias_funcoes_dono_postgres (funcao, motivo)
    select p.oid::regprocedure, m.motivo from pg_proc p
     where p.pronamespace = 'public'::regnamespace and p.prosecdef and p.proname = any (marcadas)
       and not exists (select 1 from pg_depend d where d.classid = 'pg_proc'::regclass and d.objid = p.oid and d.deptype = 'e')
    on conflict (funcao) do nothing;
  end loop;

  -- exceção que é do agencias_dono volta para o postgres (ex.: função que entrou no fecho depois), com o execute dele
  for r in select e.funcao from public.agencias_funcoes_dono_postgres e join pg_proc p on p.oid = e.funcao
            where p.proowner = 'agencias_dono'::regrole loop
    execute format('alter routine %s owner to postgres', r.funcao);
    -- a troca de dono leva junto o grant que o agencias_dono tinha (vira do postgres): devolve o execute
    execute format('grant execute on routine %s to agencias_dono', r.funcao);
    raise notice 'zzz409: % voltou para o postgres (exceção)', r.funcao;
  end loop;

  -- marcador: security definer de public que authenticated executa, sem argumento ou só com data/mês
  delete from public.agencias_funcoes_marcador;
  for f in select p.oid, p.proname, p.pronargs, p.pronargdefaults, p.proargnames, p.proargmodes from pg_proc p
            where p.pronamespace = 'public'::regnamespace and p.prosecdef and p.prokind = 'f'
              and p.prorettype not in ('void'::regtype, 'trigger'::regtype, 'event_trigger'::regtype, 'internal'::regtype)
              and not (p.prorettype = 'record'::regtype and p.proallargtypes is null)
              and has_function_privilege('authenticated', p.oid, 'execute')
              and not exists (select 1 from pg_depend d where d.classid = 'pg_proc'::regclass and d.objid = p.oid and d.deptype = 'e') loop
    select coalesce(array_agg(t order by o), '{}') into tipos from pg_proc p, unnest(p.proargtypes::oid[]) with ordinality u(t, o) where p.oid = f.oid;
    nomes := case when f.proargmodes is null then f.proargnames
                  else (select array_agg(u.n order by u.o) from unnest(f.proargnames, f.proargmodes) with ordinality u(n, m, o)
                         where u.m in ('i', 'b', 'v')) end;
    args := '{}'; ok := true;
    for i in 1 .. f.pronargs loop
      a := case
        when tipos[i] = 'date'::regtype then 'current_date'
        when tipos[i] = 'timestamptz'::regtype then 'now()'
        when tipos[i] = 'timestamp'::regtype then 'localtimestamp'
        when tipos[i] in ('int2'::regtype, 'int4'::regtype, 'int8'::regtype) and lower(coalesce(nomes[i], '')) ~ '(^|_)ano$'
          then format('extract(year from current_date)::%s', format_type(tipos[i], null))
        when tipos[i] in ('int2'::regtype, 'int4'::regtype, 'int8'::regtype) and lower(coalesce(nomes[i], '')) ~ '(^|_)mes$'
          then format('extract(month from current_date)::%s', format_type(tipos[i], null))
        when tipos[i] = 'text'::regtype and lower(coalesce(nomes[i], '')) ~ '(^|_)mes$' then 'to_char(current_date, ''YYYY-MM'')'
        end;
      if a is null then ok := false; exit; end if;
      args := args || a;
    end loop;
    if not ok then
      if f.pronargdefaults = f.pronargs then args := '{}'; else continue; end if;
    end if;
    insert into public.agencias_funcoes_marcador (funcao, chamada)
    values (f.oid::regprocedure, format('public.%I(%s)', f.proname, array_to_string(args, ', ')));
  end loop;
end $$;

-- ===== 6) troca de dono =====
do $$
declare r record; n int := 0;
begin
  for r in select p.oid::regprocedure as f from pg_proc p
            where p.pronamespace = 'public'::regnamespace and p.prosecdef and p.proowner = 'postgres'::regrole
              and not exists (select 1 from pg_depend d where d.classid = 'pg_proc'::regclass and d.objid = p.oid and d.deptype = 'e')
              and not exists (select 1 from public.agencias_funcoes_dono_postgres e where e.funcao = p.oid)
            order by 1 loop
    execute format('alter routine %s owner to agencias_dono', r.f);
    n := n + 1;
  end loop;
  raise notice 'zzz409: % função(ões) passaram a ser do agencias_dono; % do agencias_dono no total; % exceção(ões)', n,
    (select count(*) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proowner = 'agencias_dono'::regrole),
    (select count(*) from public.agencias_funcoes_dono_postgres);
end $$;

-- ===== 7) agencia_camada com o agencias_dono (tabelas com cliente e clientes; as outras ficam como na zzz397/zzz402) =====
do $$
declare r record; col text; expr text;
begin
  for r in
    select c.oid, c.relname from pg_class c
     where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'p') and not c.relispartition
       and c.relname not in ('agencias', 'b7_migracoes', 'agencias_funcoes_sem_guarda', 'agencias_funcoes_dono_postgres', 'agencias_funcoes_marcador')
     order by c.relname
  loop
    select a.attname into col from pg_attribute a
     where a.attrelid = r.oid and a.attnum > 0 and not a.attisdropped
       and a.attname in ('client_id', 'cliente_id') and a.atttypid = 'uuid'::regtype
     order by a.attname = 'client_id' desc limit 1;

    if r.relname = 'clientes' then
      expr := '((select public.agencia_livre()) and current_user <> ''agencias_dono'')'
              ' or agencia_id = (select public.minha_agencia())'
              ' or (current_user = ''agencias_dono'' and (select auth.uid()) is null and agencia_id = ''00000000-0000-0000-0000-0000000000b7''::uuid)';
    elsif r.relname = 'perfis' then
      -- zzz397: a minha agência; sem perfil/sessão, todos. Dentro do agencias_dono sem sessão (cron): só a equipe da B7
      -- (uma rotina que avisa todo admin não avisa admin de parceira sobre dado da B7)
      expr := 'agencia_id = (select public.minha_agencia())'
              ' or ((select public.minha_agencia()) is null'
              ' and (current_user <> ''agencias_dono'' or agencia_id = ''00000000-0000-0000-0000-0000000000b7''::uuid))';
    elsif col is not null then
      expr := format('((select public.agencia_livre()) and current_user <> ''agencias_dono'')'
                     ' or %1$I in (select public.clientes_da_minha_agencia())'
                     ' or (current_user = ''agencias_dono'' and (select auth.uid()) is null and %1$I in (select public.clientes_b7()))'
                     ' or (current_user = ''agencias_dono'' and (select auth.uid()) is not null and (select public.agencia_livre())'
                     ' and %1$I in (select public.clientes_da_agencia_da_sessao()))'
                     ' or ((select not public.sou_parceira()) and (%1$I is null or public.cliente_orfao(%1$I)))', col);
    else
      col := null;
      continue;
    end if;

    -- rodada de novo depois da zzz410: o construtor único dela (mesmo texto + o termo do módulo), senão a camada
    -- voltaria sem o termo do módulo até a zzz410 rodar de novo
    if to_regprocedure('public.agencias_camada_aplicar(regclass)') is not null
       and (select c.relrowsecurity from pg_class c where c.oid = r.oid) then
      perform public.agencias_camada_aplicar(r.oid);
      col := null;
      continue;
    end if;
    execute format('drop policy if exists agencia_camada on public.%I', r.relname);
    execute format('create policy agencia_camada on public.%I as restrictive for all to public using (%s) with check (%s)',
                   r.relname, expr, expr);
    col := null;
  end loop;
end $$;

-- ===== 7b) views de dono (zzz398) com cliente: dentro do agencias_dono, livre (sem sessão ou portal) = só a agência =====
-- O embrulho da zzz398 deixa "livre" (sem sessão, portal) ver tudo, e a view roda com os direitos do dono dela (postgres).
-- Por fora dele entra mais uma camada, com o marcador '/* agencias dono */', que só corta dentro do agencias_dono (o
-- current_user da consulta da view é quem a executa): sem sessão = clientes da B7; portal = clientes da agência dele;
-- nulo/órfão = só fora de parceira. Fora do agencias_dono, nada muda. View sem coluna de cliente: como está.
do $$
declare
  r record; def text; col text; cli text; filtro text; opcoes text; ramos text;
begin
  for r in
    select c.oid, c.relname, c.reloptions from pg_class c
     where c.relnamespace = 'public'::regnamespace and c.relkind = 'v'
       and not coalesce((select o.option_value::boolean from pg_options_to_table(c.reloptions) o
                          where o.option_name = 'security_invoker'), false)
     order by c.relname
  loop
    def := pg_get_viewdef(r.oid);
    continue when position('/* agencias */' in def) = 0 or position('/* agencias dono */' in def) > 0;
    def := regexp_replace(def, ';\s*$', '');
    col := null;
    select a.attname into col from pg_attribute a
     where a.attrelid = r.oid and a.attnum > 0 and not a.attisdropped
       and a.attname in ('client_id', 'cliente_id') and a.atttypid = 'uuid'::regtype
     order by a.attname = 'client_id' desc limit 1;
    if col is null and r.relname = 'clientes_resumo' then col := 'id'; end if;
    ramos := '((select auth.uid()) is null and %1$s in (select public.clientes_b7()))'
             ' or ((select auth.uid()) is not null and %1$s in (select public.clientes_da_agencia_da_sessao()))'
             ' or ((select not public.sou_parceira()) and (%1$s is null or public.cliente_orfao(%1$s)))';
    if col is not null then
      cli := format('agencias_d.%I', col);
      filtro := format(ramos, cli);
    elsif r.relname = 'status_itens_portal' then
      filtro := format('agencias_d.report_id in (select s.id from public.status_semanais s where %s)', format(ramos, 's.client_id'));
    else
      continue;
    end if;
    opcoes := case when r.reloptions is null then '' else format(' with (%s)', array_to_string(r.reloptions, ', ')) end;
    execute format('create or replace view public.%I%s as select * from (%s) agencias_d'
                   ' where ''/* agencias dono */''::text is not null'
                   ' and (current_user <> ''agencias_dono'' or not (select public.agencia_livre()) or %s)',
                   r.relname, opcoes, def, filtro);
    raise notice 'zzz409: view % com a camada do agencias_dono', r.relname;
  end loop;
end $$;

-- ===== 8) gatilho do site: só cliente da B7 mexe em site_itens =====
do $$
declare d text; n text;
begin
  select pg_get_triggerdef(t.oid) into d from pg_trigger t
   where t.tgrelid = 'public.clientes'::regclass and t.tgname = 'clientes_site_avatar' and not t.tgisinternal;
  if d is null then
    raise notice 'zzz409: gatilho clientes_site_avatar não existe — nada a fazer';
    return;
  end if;
  if position('agencia_id' in d) > 0 then return; end if;   -- já tem o WHEN
  if position(' FOR EACH ROW WHEN (' in d) > 0 then
    n := regexp_replace(d, ' FOR EACH ROW WHEN \((.*)\) EXECUTE ',
                        ' FOR EACH ROW WHEN ((\1) AND (new.agencia_id = ''00000000-0000-0000-0000-0000000000b7''::uuid)) EXECUTE ');
  else
    n := replace(d, ' FOR EACH ROW EXECUTE ', ' FOR EACH ROW WHEN (new.agencia_id = ''00000000-0000-0000-0000-0000000000b7''::uuid) EXECUTE ');
  end if;
  if n = d or left(n, 15) <> 'CREATE TRIGGER ' then raise exception 'zzz409: definição inesperada do gatilho clientes_site_avatar.'; end if;
  execute 'CREATE OR REPLACE TRIGGER ' || substr(n, 16);
  if position('agencia_id' in (select pg_get_triggerdef(t.oid) from pg_trigger t
                                where t.tgrelid = 'public.clientes'::regclass and t.tgname = 'clientes_site_avatar')) = 0 then
    raise exception 'zzz409: o gatilho clientes_site_avatar não recebeu o WHEN.';
  end if;
end $$;

-- ===== 9) agencias_verificar(): dono, marcador e agencias_dono sem sessão (substituição conferida, como a zzz402) =====
do $$
declare
  d text; n text; i int;
  trocas constant text[][] := array[
    -- declarações
    [$v$  res jsonb; restricao text;
$v$, $v$  res jsonb; restricao text;
  /* zzz409: dono */ marcador constant text := 'zzverif-' || substr(md5(gen_random_uuid()::text), 1, 8);
  n_trocadas int := 0; n_excecoes int := 0; n_negados int := 0; n_marc_chamadas int := 0; n_marc_puladas int := 0;
  n_marc_linhas int := 0; n_marc_sem_linha int := 0; txt text; negados_sel text[];
  marc_t timestamptz; marc_ms jsonb := '{}'; nomes_dinamicas text[] := '{}';
  passada int; saidas jsonb := '{}'; nomes_puladas text[] := '{}'; marc_f text;
  dono_alcance oid[]; dono_novos oid[]; dono_fronteira oid[]; esq_sem_usage text[]; sonda_uid uuid; sonda_rel regclass; sonda_m text;
  saidas_parceira jsonb := '{}';
$v$],
    -- o cliente da P_VERIF leva o nome-marcador
    [$v$values (cli_p, 'P_VERIF', ag_p);$v$, $v$values (cli_p, marcador, ag_p);  /* zzz409: nome-marcador */$v$],
    -- estrutura
    [$v$
  -- relações contadas como parceira;$v$, $v$
  -- zzz409: toda security definer de public do postgres (fora de extensão) está nas exceções (ou liberada sem guarda);
  -- nenhuma função do fecho é do agencias_dono; toda tabela com RLS tem a permissiva agencias_dono_tudo
  select coalesce(array_agg(p.oid::regprocedure::text || ' (security definer do postgres fora de agencias_funcoes_dono_postgres)'
                            order by p.oid::regprocedure::text), '{}')
    into novos
    from pg_proc p
   where p.pronamespace = 'public'::regnamespace and p.prosecdef and p.proowner = to_regrole('postgres')
     and not exists (select 1 from pg_depend d where d.classid = 'pg_proc'::regclass and d.objid = p.oid and d.deptype = 'e')
     and not exists (select 1 from public.agencias_funcoes_dono_postgres e where e.funcao = p.oid)
     and not exists (select 1 from public.agencias_funcoes_sem_guarda a where to_regprocedure(a.assinatura) = p.oid);
  erros := erros || novos;
  select coalesce(array_agg(p.oid::regprocedure::text || ' (no fecho das políticas, mas é do agencias_dono)'
                            order by p.oid::regprocedure::text), '{}')
    into novos
    from pg_proc p
   where p.pronamespace = 'public'::regnamespace and p.proowner = to_regrole('agencias_dono') and p.proname = any (fecho);
  erros := erros || novos;
  select coalesce(array_agg(c.oid::regclass::text || ' (sem agencias_dono_tudo)' order by c.relname), '{}')
    into novos
    from pg_class c
   where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'p') and not c.relispartition and c.relrowsecurity
     and c.relname not in ('b7_migracoes', 'agencias_funcoes_sem_guarda', 'agencias_funcoes_dono_postgres', 'agencias_funcoes_marcador')
     and not exists (select 1 from pg_policy p where p.polrelid = c.oid and p.polname = 'agencias_dono_tudo' and p.polpermissive);
  erros := erros || novos;
  if to_regclass('storage.objects') is not null and not exists (
       select 1 from pg_policy p where p.polrelid = 'storage.objects'::regclass and p.polname = 'agencias_dono_tudo' and p.polpermissive) then
    erros := erros || 'storage.objects (sem agencias_dono_tudo)'::text;
  end if;
  -- código que roda como agencias_dono (as funções dele e as invoker que elas chamam, pelo nome, até parar de crescer)
  -- não pode citar esquema em que ele não tem USAGE: auth (no banco real o postgres não o repassa) e os de
  -- agencias_dono_negados(). A busca do nome falharia com 42501 para todo mundo (B7 inclusive).
  select coalesce(array_agg(distinct g.esquema), '{}') into esq_sem_usage from public.agencias_dono_negados() g where g.tipo = 'esquema';
  if to_regnamespace('auth') is not null and not has_schema_privilege('agencias_dono', 'auth', 'USAGE') and not ('auth' = any (esq_sem_usage)) then
    esq_sem_usage := esq_sem_usage || 'auth'::text;
  end if;
  select coalesce(array_agg(p.oid), '{}') into dono_alcance from pg_proc p
   where p.pronamespace = 'public'::regnamespace and p.proowner = to_regrole('agencias_dono');
  dono_fronteira := dono_alcance;
  loop
    -- nomes chamados ("nome(") nos corpos da fronteira, extraídos uma vez por corpo (sem um regex por par de funções)
    select array_agg(distinct p.oid) into dono_novos from pg_proc p
     where p.pronamespace = 'public'::regnamespace and not p.prosecdef and not (p.oid = any (dono_alcance))
       and lower(p.proname) in (select lower(zzm.x[1]) from pg_proc q,
                                       regexp_matches(case when q.prosqlbody is null then q.prosrc else pg_get_functiondef(q.oid) end,
                                                      '"?([[:alnum:]_$]+)"?[[:space:]]*\(', 'g') zzm(x)
                                 where q.oid = any (dono_fronteira));
    exit when dono_novos is null;
    dono_alcance := dono_alcance || dono_novos;
    dono_fronteira := dono_novos;
  end loop;
  select coalesce(array_agg(distinct p.oid::regprocedure::text || ' (cita ' || e.nsp || '.* e roda como agencias_dono)'), '{}')
    into novos
    from pg_proc p cross join unnest(esq_sem_usage) e(nsp)
   where p.oid = any (dono_alcance)
     and (case when p.prosqlbody is null then p.prosrc else pg_get_functiondef(p.oid) end)
         ~* ('(^|[^[:alnum:]_$])"?' || regexp_replace(e.nsp, '([^[:alnum:]_])', '\\\1', 'g') || '"?[[:space:]]*\.');
  erros := erros || novos;
  -- sonda (sempre desfeita): como agencias_dono, sem sessão e com uma sessão qualquer, ler clientes e uma tabela com
  -- cliente (as políticas da camada) não pode falhar — em especial com 42501 "permission denied for schema auth"
  select c.oid::regclass into sonda_rel from pg_class c
   where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'p') and not c.relispartition and c.relrowsecurity
     and c.relname <> 'clientes' and exists (select 1 from pg_policy pp where pp.polrelid = c.oid and pp.polname = 'agencia_camada')
     and exists (select 1 from pg_attribute a where a.attrelid = c.oid and a.attnum > 0 and not a.attisdropped
                  and a.attname = 'client_id' and a.atttypid = 'uuid'::regtype)
   order by c.relname limit 1;
  sonda_uid := gen_random_uuid();
  for passada in 1 .. 2 loop
    foreach txt in array array['public.clientes'] || case when sonda_rel is null then '{}'::text[] else array[sonda_rel::text] end loop
      begin
        if passada = 2 then
          perform set_config('request.jwt.claims', json_build_object('sub', sonda_uid, 'role', 'authenticated')::text, true);
          perform set_config('request.jwt.claim.sub', sonda_uid::text, true);
          perform set_config('teste.uid', sonda_uid::text, true);
        end if;
        execute 'set local role agencias_dono';
        execute format('select count(*) from %s', txt) into n;
        raise sqlstate 'P0B7S';
      exception
        when sqlstate 'P0B7S' then null;
        when others then
          get stacked diagnostics sonda_m = message_text;
          erros := erros || format('sonda agencias_dono %s em %s (SQLSTATE %s: %s)', case passada when 1 then 'sem sessão' else 'com sessão' end,
                                   txt, sqlstate, regexp_replace(left(split_part(sonda_m, chr(10), 1), 120), '[0-9]{7,}', '#', 'g'));
      end;
    end loop;
  end loop;
  select coalesce(array_agg(c.oid::regclass::text || ' (view de dono com cliente sem a camada do agencias_dono)' order by c.relname), '{}')
    into novos
    from pg_class c
   where c.relnamespace = 'public'::regnamespace and c.relkind = 'v'
     and not coalesce((select o.option_value::boolean from pg_options_to_table(c.reloptions) o
                        where o.option_name = 'security_invoker'), false)
     and position('/* agencias */' in pg_get_viewdef(c.oid)) > 0 and position('/* agencias dono */' in pg_get_viewdef(c.oid)) = 0
     and (c.relname in ('clientes_resumo', 'status_itens_portal') or exists (
           select 1 from pg_attribute a where a.attrelid = c.oid and a.attnum > 0 and not a.attisdropped
              and a.attname in ('client_id', 'cliente_id') and a.atttypid = 'uuid'::regtype));
  erros := erros || novos;
  select count(*)::int into n_trocadas from pg_proc p
   where p.pronamespace = 'public'::regnamespace and p.proowner = to_regrole('agencias_dono');
  -- triagem (informativa, só nomes): do agencias_dono com execute dinâmico ou que citam cron./net./vault.
  select coalesce(array_agg(p.oid::regprocedure::text order by p.oid::regprocedure::text), '{}') into nomes_dinamicas
    from pg_proc p
   where p.pronamespace = 'public'::regnamespace and p.proowner = to_regrole('agencias_dono')
     and (case when p.prosqlbody is null then p.prosrc else pg_get_functiondef(p.oid) end)
         ~* '(^|[^[:alnum:]_$])(execute([^[:alnum:]_$]|$)|"?(cron|net|vault)"?[[:space:]]*\.)';
  select count(*)::int into n_excecoes from public.agencias_funcoes_dono_postgres e join pg_proc p on p.oid = e.funcao;
  select count(*)::int into n_negados from public.agencias_dono_negados();

  -- relações contadas como parceira;$v$],
    -- marcador e agencias_dono sem sessão (fase 2 completa: o admin da B7 e o cliente da P_VERIF existem)
    [$v$
    raise sqlstate 'P0B7F';
$v$, $v$
    /* zzz409: marcador e agencias_dono sem sessão */
    if criado then
      -- cada função do marcador, como o admin da B7, em 4 passadas: 1 e 2 antes das linhas-marcador (a 2ª só diz se o
      -- resultado é estável), 3 com elas (num subbloco desfeito logo depois) e 4 de novo sem elas. Na 3ª nada do cliente
      -- da parceira pode voltar (nome-marcador, uuid de cli_p), e resultado estável (< 100 KB) não pode mudar só porque
      -- entraram linhas da parceira (agregado que vaza): acusa quando a 3ª difere da 2ª E da 4ª. Uma diferença que não
      -- vem das linhas da parceira (plano em cache que troca no meio, empate sem ORDER BY) some na 4ª e não é acusada.
      for passada in 1 .. 4 loop
       begin
        if passada = 3 then
          -- uma linha de cli_p em cada tabela com cliente que aceite só o client_id (as outras são puladas e contadas)
          for r in select c.oid, (select a.attname from pg_attribute a
                                   where a.attrelid = c.oid and a.attnum > 0 and not a.attisdropped
                                     and a.attname in ('client_id', 'cliente_id') and a.atttypid = 'uuid'::regtype
                                   order by a.attname = 'client_id' desc limit 1) as col
                     from pg_class c
                    where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'p') and not c.relispartition
                      and c.relname not in ('agencias', 'b7_migracoes', 'agencias_funcoes_sem_guarda', 'agencias_funcoes_dono_postgres',
                                            'agencias_funcoes_marcador')
                    order by c.relname loop
            continue when r.col is null;
            begin
              execute format('insert into %s (%I) values ($1)', r.oid::regclass, r.col) using cli_p;
              n_marc_linhas := n_marc_linhas + 1;
            exception when others then
              n_marc_sem_linha := n_marc_sem_linha + 1;
            end;
          end loop;
        end if;
        for r in select m.funcao, m.chamada from public.agencias_funcoes_marcador m join pg_proc p on p.oid = m.funcao
                  order by m.funcao::text loop
          perform set_config('request.jwt.claims', json_build_object('sub', uid_ab, 'role', 'authenticated')::text, true);
          perform set_config('request.jwt.claim.sub', uid_ab::text, true);
          perform set_config('request.jwt.claim.role', 'authenticated', true);
          perform set_config('teste.uid', uid_ab::text, true);
          execute 'set local role authenticated';
          txt := null;
          marc_t := clock_timestamp();
          begin
            -- linhas em ordem de texto: função sem ORDER BY (catálogo, laço) pode trocar a ordem entre chamadas quando o
            -- plano em cache muda (custom -> genérico depois de 5 execuções); a comparação é do conjunto de linhas
            execute format('select coalesce(string_agg(x::text, '' '' order by x::text), '''') from %s x', r.chamada) into txt;
          exception when others then
            txt := null;
          end;
          marc_ms := marc_ms || jsonb_build_object(r.funcao::text, coalesce((marc_ms ->> r.funcao::text)::numeric, 0)
                                                     + round(extract(epoch from clock_timestamp() - marc_t) * 1000));
          execute 'reset role';
          perform set_config('request.jwt.claims', '', true);
          perform set_config('request.jwt.claim.sub', '', true);
          perform set_config('request.jwt.claim.role', '', true);
          perform set_config('teste.uid', '', true);
          marc_f := r.funcao::text;
          if passada = 1 then
            -- quem "enxerga todas as agências" (cadastro: agencias_listar conta conteúdos por agência) mostra números da
            -- parceira à B7 de propósito: só o marcador/uuid é conferido nelas
            if txt is not null and length(txt) < 100000
               and not exists (select 1 from public.agencias_funcoes_dono_postgres e
                                where e.funcao = r.funcao and e.motivo = 'enxerga todas as agências') then
              saidas := saidas || jsonb_build_object(marc_f, txt);
            end if;
          elsif passada = 2 then
            if (saidas ->> marc_f) is distinct from txt then saidas := saidas - marc_f; end if;
          elsif passada = 3 then
            saidas_parceira := saidas_parceira || jsonb_build_object(marc_f, txt);
          elsif (saidas_parceira ->> marc_f) is null then
            n_marc_puladas := n_marc_puladas + 1;
            nomes_puladas := nomes_puladas || marc_f;
          else
            n_marc_chamadas := n_marc_chamadas + 1;
            if position(marcador in (saidas_parceira ->> marc_f)) > 0 or position(cli_p::text in (saidas_parceira ->> marc_f)) > 0 then
              erros := erros || format('%s (devolve dado da parceira ao admin B7; dono: %s)', marc_f, (
                select pg_get_userbyid(p.proowner) || coalesce(', motivo: ' || e.motivo, '') from pg_proc p
                  left join public.agencias_funcoes_dono_postgres e on e.funcao = p.oid where p.oid = r.funcao));
            elsif saidas ? marc_f and (saidas ->> marc_f) <> (saidas_parceira ->> marc_f)
                  and txt is distinct from (saidas_parceira ->> marc_f) then
              erros := erros || format('%s (resultado do admin B7 muda com linhas da parceira; dono: %s)', marc_f, (
                select pg_get_userbyid(p.proowner) || coalesce(', motivo: ' || e.motivo, '') from pg_proc p
                  left join public.agencias_funcoes_dono_postgres e on e.funcao = p.oid where p.oid = r.funcao));
            end if;
          end if;
        end loop;
        if passada = 3 then raise sqlstate 'P0B7G'; end if;   -- desfaz as linhas-marcador antes da 4ª
       exception when sqlstate 'P0B7G' then null;
       end;
      end loop;
      if n_marc_chamadas = 0 then
        erros := erros || 'marcador: nenhuma função chamada'::text;
      end if;

      -- como o agencias_dono, sem sessão (rotina agendada): toda relação de public e storage.objects lê sem erro e,
      -- nas tabelas com cliente, em clientes e em perfis, nenhuma linha de parceira
      select coalesce(array_agg(quote_ident(g.esquema) || '.' || quote_ident(g.nome)), '{}') into negados_sel
        from public.agencias_dono_negados() g where g.tipo = 'relação' and g.privilegio = 'SELECT';
      execute 'set local role agencias_dono';
      for r in select c.oid, c.relname, c.relkind, quote_ident(s.nspname) || '.' || quote_ident(c.relname) as qn,
                      (select a.attname from pg_attribute a
                        where a.attrelid = c.oid and a.attnum > 0 and not a.attisdropped
                          and a.attname in ('client_id', 'cliente_id') and a.atttypid = 'uuid'::regtype
                        order by a.attname = 'client_id' desc limit 1) as col
                 from pg_class c join pg_namespace s on s.oid = c.relnamespace
                where ((s.nspname = 'public' and c.relkind in ('r', 'p', 'v', 'm'))
                       or c.oid = coalesce(to_regclass('storage.objects'), 0))
                  and not (s.nspname = 'public' and c.relname in ('b7_migracoes', 'agencias_funcoes_sem_guarda',
                                                                   'agencias_funcoes_dono_postgres', 'agencias_funcoes_marcador'))
                order by 4 loop
        rv := 0;
        begin
          if r.relname = 'clientes' and r.relkind in ('r', 'p') and r.qn = 'public.clientes' then
            execute 'select count(*) from public.clientes t where t.agencia_id <> $1' into rv using b7;
          elsif r.qn = 'public.perfis' then
            execute 'select count(*) from public.perfis t where t.agencia_id <> $1' into rv using b7;
          elsif r.col is not null and r.relkind in ('r', 'p') and r.relname <> 'perfis' then
            execute format('select count(*) from %s t where t.%I = any ($1)', r.qn, r.col) into rv using parc_cli;
          elsif r.relkind in ('v', 'm') then
            -- view/matview: nenhuma linha com cliente de parceira nem com o nome-marcador / uuid de cli_p
            execute format('select count(*) filter (where %s position($1 in t::text) > 0 or position($2 in t::text) > 0) from %s t',
                           case when r.col is not null then format('t.%I = any ($3) or', r.col) else '' end, r.qn)
              into rv using marcador, cli_p::text, parc_cli;
          else
            execute format('select count(*) from %s', r.qn) into n;
          end if;
        exception
          when insufficient_privilege then
            rv := 0;
            if not (r.qn = any (negados_sel)) then
              erros := erros || format('%s (agencias_dono sem acesso)', r.qn);
            end if;
          when others then
            rv := 0;
            erros := erros || format('%s (SQLSTATE %s como agencias_dono)', r.qn, sqlstate);
        end;
        if rv > 0 then erros := erros || format('%s (agencias_dono sem sessão vê %s linhas de parceira)', r.qn, rv); end if;
      end loop;
      execute 'reset role';
    end if;

    raise sqlstate 'P0B7F';
$v$],
    -- saída
    [$v$'sem_guarda_aceitas', to_jsonb(aceitas));$v$,
     $v$'sem_guarda_aceitas', to_jsonb(aceitas))
    || jsonb_build_object('dono', jsonb_build_object('trocadas', n_trocadas, 'excecoes', n_excecoes, 'negados', n_negados,  /* zzz409 */
         'marcador_chamadas', n_marc_chamadas, 'marcador_puladas', n_marc_puladas,
         'marcador_linhas', n_marc_linhas, 'marcador_tabelas_puladas', n_marc_sem_linha,
         'marcador_lentas', (select coalesce(jsonb_agg(jsonb_build_object('funcao', l.key, 'ms', l.value::numeric)
                                                       order by l.value::numeric desc, l.key), '[]')
                               from (select key, value from jsonb_each_text(marc_ms)
                                      order by value::numeric desc, key limit 10) l),
         'dinamicas', to_jsonb(nomes_dinamicas),
         'marcador_puladas_nomes', to_jsonb(nomes_puladas)));$v$]
  ];
begin
  d := pg_get_functiondef('public.agencias_verificar()'::regprocedure);
  if position('zzz409: dono' in d) = 0 then
    n := d;
    for i in 1 .. array_length(trocas, 1) loop
      if (length(n) - length(replace(n, trocas[i][1], ''))) / length(trocas[i][1]) <> 1 then
        raise exception 'zzz409: não achei o ponto % de agencias_verificar.', i;
      end if;
      n := replace(n, trocas[i][1], trocas[i][2]);
    end loop;
    execute n;
  end if;
  d := pg_get_functiondef('public.agencias_verificar()'::regprocedure);
  if position('zzz409: dono' in d) = 0 or position('zzz409: marcador e agencias_dono sem sessão' in d) = 0
     or position('zzz409: nome-marcador' in d) = 0 then
    raise exception 'zzz409: agencias_verificar não recebeu as partes do dono.';
  end if;
end $$;
revoke all on function public.agencias_verificar() from public, anon, authenticated, service_role;
