-- AGÊNCIAS PARCEIRAS — GUARDA NAS RPCs SECURITY DEFINER (etapa 1, tarefa 5)
-- Função de public que é security definer, executável por authenticated, não é de gatilho, não é ajudante
-- de agência/papel e não está no FECHO das políticas ganha como primeira instrução a guarda
-- public.exige_nao_parceira() (recusa quem é de parceira com 42501; B7, portal e anon passam como antes).
--   FECHO: funções chamadas em qualquer política (pg_policies, todos os schemas) ou na view public.minha_sessao
--   (a parceira precisa dela para entrar, na etapa 2), mais toda função de public chamada ("nome(") no corpo
--   de uma que já está no fecho, até parar de crescer. Guardar essas faria o RLS da parceira dar ERRO em vez de
--   devolver zero linhas. Os nomes do fecho saem num notice.
-- A guarda é UMA linha exata, com o marcador /* agencias */:
--   plpgsql (logo depois do primeiro BEGIN de topo, achado por varredura que pula strings, comentários,
--            identificadores entre aspas e dollar quotes):   E'\n  perform public.exige_nao_parceira(); /* agencias */'
--   sql com corpo em texto (primeira instrução):           E'select public.exige_nao_parceira(); /* agencias */\n'
--   sql com corpo padrão (BEGIN ATOMIC; a forma RETURN vira BEGIN ATOMIC ... RETURN ...; END, equivalente):
--                                                           E'\n SELECT public.exige_nao_parceira() AS "/* agencias */";'
-- O corpo é trocado com create or replace (cabeçalho de pg_get_functiondef intacto: SET, SECURITY DEFINER,
-- volatilidade, parallel, cost, rows, strict; dono e grants ficam). Depois confere a linha; sem ela, exceção
-- (a migração inteira volta). Função que já tem o marcador é pulada. Pode rodar mais de uma vez.
-- Dono de função protegida que não executa exige_nao_parceira() ganha esse grant (só ele; notice).
-- Nenhum corpo é impresso: notices e erros só trazem nome(args) e SQLSTATE.
--
-- REVERSÃO (migração futura, sem depender de corpos impressos): para cada função com '/* agencias */',
--   plpgsql/sql: prosrc := regexp_replace(prosrc, E'\n  perform public\\.exige_nao_parceira\\(\\); /\\* agencias \\*/', '')
--                prosrc := regexp_replace(prosrc, E'^select public\\.exige_nao_parceira\\(\\); /\\* agencias \\*/\n', '')
--                e recria com o cabeçalho de pg_get_functiondef (como abaixo);
--   BEGIN ATOMIC: def := regexp_replace(pg_get_functiondef(oid),
--                        E'\n SELECT (public\\.)?exige_nao_parceira\\(\\) AS "/\\* agencias \\*/";', ''); execute def;
--                (opcional, forma RETURN: E'\nBEGIN ATOMIC\n RETURN ([^\n]*);\nEND\n$' -> E'\nRETURN \\1\n').
-- Limitação: em plpgsql com EXCEPTION no bloco de topo, um "when others" pode engolir a recusa (o corpo não roda,
-- mas o tratador sim). Essas funções saem listadas num notice para revisão.

begin;
set local lock_timeout = '5s';

-- regex de chamada a uma função pelo nome ("nome(", com ou sem schema/aspas)
create or replace function pg_temp.zzz399_chamada(n text) returns text language sql immutable as $$
  select '(^|[^[:alnum:]_$])"?' || regexp_replace(n, '([^[:alnum:]_])', '\\\1', 'g') || '"?[[:space:]]*\('
$$;

-- varre um corpo plpgsql: fim = posição do último caractere do primeiro BEGIN de topo;
-- captura = há EXCEPTION no bloco de topo (fora de RAISE). Pula comentários (-- e /* */ aninhados),
-- strings ('', E'' com \), identificadores "..." e dollar quotes. Fica em pg_temp até o fim da sessão.
create or replace function pg_temp.zzz399_inicio(src text, out fim int, out captura boolean)
language plpgsql immutable as $$
declare
  c text[] := regexp_split_to_array(src, '');
  n int := coalesce(array_length(c, 1), 0);
  i int := 1; j int; k int; w text; nw text; ant text := ''; prof int := 0; aninh int; tag text; esc boolean;
begin
  captura := false;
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
      w := lower(array_to_string(c[i:j - 1], ''));
      i := j;
      if fim is null then
        if w = 'begin' then fim := i - 1; prof := 1; end if;
      elsif w in ('begin', 'case') then
        prof := prof + 1;
      elsif w = 'end' then
        k := i;
        while k <= n and c[k] ~ '[[:space:]]' loop k := k + 1; end loop;
        j := k;
        while j <= n and c[j] ~ '[[:alnum:]_$]' loop j := j + 1; end loop;
        nw := lower(array_to_string(c[k:j - 1], ''));
        if nw in ('if', 'loop') then i := j;
        else
          prof := prof - 1;
          if nw = 'case' then i := j; end if;
        end if;
      elsif w = 'exception' and prof = 1 and ant <> 'raise' then
        captura := true;
      end if;
      ant := w;
    else
      i := i + 1;
    end if;
  end loop;
end $$;

do $$
declare
  ajudantes constant text[] := array['minha_agencia', 'sou_parceira', 'agencia_tem_modulo', 'cliente_da_minha_agencia',
    'exige_nao_parceira', 'meu_papel', 'posso_ver_cliente', 'agencia_livre', 'clientes_da_minha_agencia', 'cliente_orfao'];
  linha_plpgsql constant text := E'\n  perform public.exige_nao_parceira(); /* agencias */';
  linha_sql constant text := E'select public.exige_nao_parceira(); /* agencias */\n';
  linha_atom constant text := E' SELECT public.exige_nao_parceira() AS "/* agencias */";\n';
  fecho text[]; novos text[]; protegidas text[] := '{}'; captura text[] := '{}'; outras text[] := '{}'; alheias text[];
  r record; v record; def text; cab text; corpo text; dq text; tag text; novo text; ok boolean;
begin
  -- 1) fecho das políticas e de minha_sessao
  select coalesce(array_agg(distinct p.proname::text), '{}') into fecho
    from pg_proc p,
         (select coalesce(qual, '') || ' ' || coalesce(with_check, '') as t from pg_policies
          union all
          select pg_get_viewdef(to_regclass('public.minha_sessao'))) s
   where p.pronamespace = 'public'::regnamespace and s.t ~* pg_temp.zzz399_chamada(p.proname);
  loop
    select array_agg(distinct p.proname::text) into novos
      from pg_proc p
     where p.pronamespace = 'public'::regnamespace and not (p.proname = any (fecho))
       and exists (select 1 from pg_proc q
                    where q.pronamespace = 'public'::regnamespace and q.proname = any (fecho)
                      and (case when q.prosqlbody is null then q.prosrc else pg_get_functiondef(q.oid) end)
                          ~* pg_temp.zzz399_chamada(p.proname));
    exit when novos is null;
    fecho := fecho || novos;
  end loop;
  raise notice 'zzz399: fora da guarda por política/minha_sessao (%): %', cardinality(fecho),
    (select string_agg(x, ', ' order by x) from unnest(fecho) x);

  -- 2) alvos
  create temp table zzz399_alvos on commit drop as
  select p.oid, p.oid::regprocedure::text as sig, l.lanname, p.prokind, p.prosqlbody is not null as atom,
         pg_has_role(current_user, p.proowner, 'USAGE') as posso
    from pg_proc p join pg_language l on l.oid = p.prolang
   where p.pronamespace = 'public'::regnamespace and p.prosecdef and p.prokind in ('f', 'p')
     and p.prorettype not in ('trigger'::regtype, 'event_trigger'::regtype)
     and has_function_privilege('authenticated', p.oid, 'execute')
     and not (p.proname = any (ajudantes)) and p.proname not like 'sou\_%'
     and not (p.proname = any (fecho))
     and not exists (select 1 from pg_depend d where d.classid = 'pg_proc'::regclass and d.objid = p.oid and d.deptype = 'e')
     and position('/* agencias */' in (case when p.prosqlbody is null then p.prosrc else pg_get_functiondef(p.oid) end)) = 0;

  select array_agg(sig order by sig) into alheias from zzz399_alvos where not posso and lanname in ('plpgsql', 'sql');
  if alheias is not null then
    raise exception 'zzz399: sem permissão de dono para proteger: %', array_to_string(alheias, ', ');
  end if;

  -- dono de função protegida precisa executar a guarda (ela roda com os direitos dele)
  for r in select distinct pg_get_userbyid(p.proowner) as dono from zzz399_alvos a join pg_proc p on p.oid = a.oid
            where a.lanname in ('plpgsql', 'sql')
              and not has_function_privilege(p.proowner, 'public.exige_nao_parceira()'::regprocedure, 'execute') loop
    execute format('grant execute on function public.exige_nao_parceira() to %I', r.dono);
    raise notice 'zzz399: execute em exige_nao_parceira() para o dono %', r.dono;
  end loop;

  -- 3) troca
  for r in select * from zzz399_alvos order by sig loop
    if r.lanname not in ('plpgsql', 'sql') then
      outras := outras || r.sig;
      continue;
    end if;
    def := pg_get_functiondef(r.oid);
    select p.prosrc into corpo from pg_proc p where p.oid = r.oid;
    if r.atom then
      if position(E'\nBEGIN ATOMIC\n' in def) > 0 then
        novo := overlay(def placing E'\nBEGIN ATOMIC\n' || linha_atom from position(E'\nBEGIN ATOMIC\n' in def) for 14);
      elsif position(E'\nRETURN ' in def) > 0 then
        novo := overlay(def placing E'\nBEGIN ATOMIC\n' || linha_atom || ' ' from position(E'\nRETURN ' in def) for 1);
        novo := regexp_replace(novo, E'\n$', E';\nEND\n');
      else
        raise exception 'zzz399: não consegui proteger % (corpo padrão inesperado)', r.sig;
      end if;
    else
      -- cabeçalho = def menos o "AS $function$<prosrc>$function$\n" que pg_get_functiondef põe no fim
      dq := '$' || case when r.prokind = 'p' then 'procedure' else 'function' end;
      while position(dq in corpo) > 0 loop dq := dq || 'x'; end loop;
      dq := dq || '$';
      if right(def, length(dq || corpo || dq) + 4) <> 'AS ' || dq || corpo || dq || E'\n' then
        raise exception 'zzz399: não consegui proteger % (definição inesperada)', r.sig;
      end if;
      cab := left(def, length(def) - length(dq || corpo || dq) - 4);
      if r.lanname = 'plpgsql' then
        select * into v from pg_temp.zzz399_inicio(corpo);
        if v.fim is null then raise exception 'zzz399: não consegui proteger % (sem BEGIN)', r.sig; end if;
        if v.captura then captura := captura || r.sig; end if;
        corpo := left(corpo, v.fim) || linha_plpgsql || substr(corpo, v.fim + 1);
      else
        corpo := linha_sql || corpo;
      end if;
      tag := '$zzz399$';
      while position(tag in corpo) > 0 loop tag := '$zzz399' || md5(tag) || '$'; end loop;
      novo := cab || 'AS ' || tag || corpo || tag;
    end if;
    begin
      execute novo;
    exception when others then
      raise exception 'zzz399: não consegui proteger % (SQLSTATE %)', r.sig, sqlstate;
    end;
    -- confere a linha exata
    select case when p.prosqlbody is not null
                then pg_get_functiondef(p.oid) ~ E'\n SELECT (public\\.)?exige_nao_parceira\\(\\) AS "/\\* agencias \\*/";\n'
                when l.lanname = 'plpgsql' then position(linha_plpgsql in p.prosrc) > 0
                else left(p.prosrc, length(linha_sql)) = linha_sql end
      into ok from pg_proc p join pg_language l on l.oid = p.prolang where p.oid = r.oid;
    if not coalesce(ok, false) then
      raise exception 'zzz399: não consegui proteger %', r.sig;
    end if;
    protegidas := protegidas || r.sig;
  end loop;

  raise notice 'zzz399: protegidas (%): %', cardinality(protegidas), coalesce(array_to_string(protegidas, ', '), '');
  if cardinality(captura) > 0 then
    raise notice 'zzz399: protegidas com EXCEPTION no bloco de topo, revisar (%): %', cardinality(captura), array_to_string(captura, ', ');
  end if;
  if cardinality(outras) > 0 then
    raise notice 'zzz399: linguagem sem guarda automática (%): %', cardinality(outras), array_to_string(outras, ', ');
  end if;
end $$;

commit;
