-- AGÊNCIAS PARCEIRAS — ETAPA 2 (cadastro da agência, módulos por agência, inicialização da parceira)
-- Sem begin/commit próprios: o aplicador (.github/publicar/aplicar-sql.sh) envolve o arquivo numa transação e, quando
-- public.agencias_exigir_isolamento() já existe (reaplicação; zzz403 em diante), a chama antes do commit. Esta migração
-- cria a função; a própria zzz402 é conferida pelo passo de verificação do workflow sql. Pode rodar mais de uma vez.
-- Nada muda para a B7, o portal ou anon.
--
--   1) agencias_exigir_isolamento(): agencias_verificar() + raise 'vazamento: <nomes>' se vier "erro"; só o dono.
--   2) agencias_listar() / agencia_salvar(...): só administrador pleno da B7 (com a linha de guarda: parceira = 42501).
--      minha_agencia_info(): a própria agência, para qualquer autenticado (sem guarda; em agencias_funcoes_sem_guarda).
--   3) perfis: gatilho before insert recusa agencia_id de agência inativa.
--   4) sistema_config: a parceira LÊ só as chaves liberadas (agencia_camada) e não escreve (with check +
--      agencia_camada_apagar). agencias_verificar() passa a descontar essas chaves na contagem da parceira.
--   5) modulos_efetivos(uuid), modulos_niveis(uuid), tem_acesso_modulo(text), nivel_modulo(text, uuid): a definição
--      que está no ar é COPIADA para public._<nome>_base (troca só o nome no cabeçalho de pg_get_functiondef; nunca
--      copia de novo se a _base já existe) e o nome de sempre (mesmo OID, mesmo cabeçalho) vira um embrulho que chama
--      a _base e cruza com os módulos da agência:
--        • modulos_efetivos(p) / modulos_niveis(p): da agência do perfil p (B7, sem perfil: igual à _base);
--        • tem_acesso_modulo(m): agencia_tem_modulo(m) de quem chama;
--        • nivel_modulo(m, p): agencia_tem_modulo(m) de quem chama E os módulos da agência do perfil p (senão 0);
--        • parceira consultando perfil de OUTRA agência: vazio / 0.
--      Para a B7 (e portal/anon) o embrulho devolve exatamente a _base. As _base perdem o execute de
--      public/anon/authenticated (só os embrulhos, security definer, chamam). Os embrulhos estão no fecho das
--      políticas/minha_sessao (zzz399): não levam guarda.
--   6) sistema_avisos(), textos_padrao(), minhas_acoes(): a linha de guarda sai (regex do cabeçalho da zzz399) e a
--      função entra em agencias_funcoes_sem_guarda SÓ se o corpo passa na lista de permissão (falha fechado: nenhuma
--      relação de public além de sistema_config, nenhuma função de public fora dos ajudantes de papel/agência, sem
--      execute); senão fica com a guarda (notice só com o nome). Sem guarda hoje: nada a fazer.
-- Nenhum corpo é impresso: notices e erros só trazem nomes.

set local lock_timeout = '5s';

-- ===== 1) exigência de isolamento (o aplicador chama antes do commit) =====
create or replace function public.agencias_exigir_isolamento()
returns void language plpgsql volatile security invoker set search_path = public, pg_catalog as $$
declare v jsonb := public.agencias_verificar();
begin
  if v ? 'erro' or not coalesce((v ->> 'ok')::boolean, false) then
    raise exception 'vazamento: %',
      coalesce((select string_agg(x, '; ') from jsonb_array_elements_text(v -> 'erro') x), 'verificação sem ok');
  end if;
end $$;
revoke all on function public.agencias_exigir_isolamento() from public, anon, authenticated, service_role;

-- ===== 2) cadastro da agência =====
create or replace function public.agencias_listar()
returns table (id uuid, nome text, ativa boolean, modulos text[], recursos jsonb, criada_em timestamptz,
               usuarios int, clientes int, conteudos int)
language plpgsql stable security definer set search_path = public as $$
declare _guarda_parceira boolean := public.exige_nao_parceira() is null; /* agencias */
begin
  if not public.sou_admin_pleno() then
    raise exception 'Só administrador da B7 vê as agências.' using errcode = '42501';
  end if;
  return query
    select a.id, a.nome, a.ativa, a.modulos, a.recursos, a.criada_em,
           (select count(*)::int from public.perfis p where p.agencia_id = a.id),
           (select count(*)::int from public.clientes c where c.agencia_id = a.id),
           (select count(*)::int from public.conteudos t join public.clientes c on c.id = t.client_id where c.agencia_id = a.id)
      from public.agencias a
     where a.id <> '00000000-0000-0000-0000-0000000000b7'::uuid
     order by a.criada_em, a.nome;
end $$;

create or replace function public.agencia_salvar(p_id uuid, p_nome text, p_modulos text[], p_recursos jsonb, p_ativa boolean)
returns uuid language plpgsql volatile security definer set search_path = public as $$
declare
  v_id uuid;
  v_nome text := btrim(coalesce(p_nome, ''));
  v_modulos text[];
  /* os mesmos de zzz393 (c_modulos) e de B7.Perm.MODULOS (js/permissoes.js) */
  c_modulos constant text[] := array[
    'clientes', 'linhas', 'roteiros', 'gravacoes', 'video', 'legendas', 'design', 'publicacoes', 'aprovacoes',
    'semanas', 'kanban', 'calendario', 'oportunidades', 'whatsapp', 'lixeira', 'equipe', 'operacoes', 'site'];
declare _guarda_parceira boolean := public.exige_nao_parceira() is null; /* agencias */
begin
  if not public.sou_admin_pleno() then
    raise exception 'Só administrador da B7 cadastra agências.' using errcode = '42501';
  end if;
  if p_id = '00000000-0000-0000-0000-0000000000b7'::uuid then
    raise exception 'A B7 não é alterada por aqui.';
  end if;
  if char_length(v_nome) not between 1 and 80 then
    raise exception 'O nome precisa ter de 1 a 80 letras.';
  end if;
  if exists (select 1 from unnest(coalesce(p_modulos, '{}')) m where m is null or not (m = any (c_modulos))) then
    raise exception 'Módulo desconhecido.';
  end if;
  if p_recursos is not null and jsonb_typeof(p_recursos) <> 'object' then
    raise exception 'Recursos precisam ser um objeto.';
  end if;
  select coalesce(array_agg(x.m order by array_position(c_modulos, x.m)), '{}') into v_modulos
    from (select distinct m from unnest(coalesce(p_modulos, '{}')) m) x;

  if p_id is null then
    insert into public.agencias (id, nome, ativa, modulos, recursos)
    values (gen_random_uuid(), v_nome, coalesce(p_ativa, true), v_modulos, coalesce(p_recursos, '{}'::jsonb))
    returning agencias.id into v_id;
  else
    update public.agencias a
       set nome = v_nome, ativa = coalesce(p_ativa, a.ativa), modulos = v_modulos, recursos = coalesce(p_recursos, a.recursos)
     where a.id = p_id
    returning a.id into v_id;
    if v_id is null then raise exception 'Agência não encontrada.'; end if;
  end if;
  return v_id;
end $$;

create or replace function public.minha_agencia_info()
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object('id', a.id, 'nome', a.nome, 'parceira', a.id <> '00000000-0000-0000-0000-0000000000b7'::uuid,
                            'modulos', to_jsonb(a.modulos), 'recursos', a.recursos, 'ativa', a.ativa)
    from public.agencias a where a.id = public.minha_agencia()
$$;

revoke all on function public.agencias_listar(), public.agencia_salvar(uuid, text, text[], jsonb, boolean),
  public.minha_agencia_info() from public, anon;
grant execute on function public.agencias_listar(), public.agencia_salvar(uuid, text, text[], jsonb, boolean),
  public.minha_agencia_info() to authenticated;
insert into public.agencias_funcoes_sem_guarda (assinatura, motivo)
values ('public.minha_agencia_info()', 'só a própria agência')
on conflict (assinatura) do nothing;

-- ===== 3) perfil novo não entra em agência inativa =====
create or replace function public.perfis_agencia_ativa()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.agencia_id is not null and exists (select 1 from public.agencias a where a.id = new.agencia_id and not a.ativa) then
    raise exception 'Agência inativa: não recebe usuário novo.' using errcode = '23514';
  end if;
  return new;
end $$;
revoke all on function public.perfis_agencia_ativa() from public, anon, authenticated;
drop trigger if exists perfis_agencia_ativa on public.perfis;
create trigger perfis_agencia_ativa before insert on public.perfis
  for each row execute function public.perfis_agencia_ativa();

-- ===== 4) sistema_config: leitura das chaves liberadas, escrita fechada para parceira =====
drop policy if exists agencia_camada on public.sistema_config;
create policy agencia_camada on public.sistema_config as restrictive for all to public
  using (not (select public.sou_parceira())
         or chave = any (array['aparencia', 'modulos_desligados', 'recursos', 'ia', 'novidades', 'novidades_ocultas', 'atualizacao']))
  with check ((select not public.sou_parceira()));
drop policy if exists agencia_camada_apagar on public.sistema_config;
create policy agencia_camada_apagar on public.sistema_config as restrictive for delete to public
  using ((select not public.sou_parceira()));

-- agencias_verificar() (zzz401): na passada como parceira, sistema_config conta só as chaves NÃO liberadas
-- (as liberadas são da plataforma e a parceira lê de propósito). Na definição que está no ar, como a zzz394.
do $$
declare
  d text; n text;
  velho constant text := $v$execute format('select count(*) from %s', r.oid::regclass) into n;$v$;
  novo constant text := $v$execute format('select count(*) from %s%s', r.oid::regclass,  /* zzz402: chaves liberadas de sistema_config */
              case when r.oid = to_regclass('public.sistema_config')
                   then ' where not (chave = any (array[''aparencia'', ''modulos_desligados'', ''recursos'', ''ia'', ''novidades'', ''novidades_ocultas'', ''atualizacao'']))'
                   else '' end) into n;$v$;
begin
  d := pg_get_functiondef('public.agencias_verificar()'::regprocedure);
  if position('zzz402: chaves liberadas de sistema_config' in d) = 0 then
    if (length(d) - length(replace(d, velho, ''))) / length(velho) <> 1 then
      raise exception 'zzz402: não achei a contagem da parceira em agencias_verificar.';
    end if;
    n := replace(d, velho, novo);
    execute n;
  end if;
  if position('zzz402: chaves liberadas de sistema_config' in pg_get_functiondef('public.agencias_verificar()'::regprocedure)) = 0 then
    raise exception 'zzz402: agencias_verificar não recebeu as chaves liberadas.';
  end if;
end $$;
revoke all on function public.agencias_verificar() from public, anon, authenticated, service_role;

-- ===== 5) módulos por agência: _base (cópia exata) + embrulho com o mesmo OID =====
do $$
declare
  f record; o oid; k int; base regprocedure; d text; n text; corpo text; cab text; dq text; lang text; pos int;
begin
  for f in select * from (values
    ('modulos_efetivos', 'uuid', 'text[]', $e$
  select case
    when public.sou_parceira()
         and (select pf.agencia_id from public.perfis pf where pf.id = $1) is distinct from public.minha_agencia() then '{}'::text[]
    when a.modulos is null or b.r is null then b.r
    else coalesce((select array_agg(u.m order by u.o) from unnest(b.r) with ordinality u(m, o) where u.m = any (a.modulos)), '{}'::text[])
  end
  from (select public._modulos_efetivos_base($1) as r) b
  left join (select ag.modulos from public.perfis pf join public.agencias ag on ag.id = pf.agencia_id
              where pf.id = $1 and pf.agencia_id <> '00000000-0000-0000-0000-0000000000b7'::uuid) a on true
$e$),
    ('modulos_niveis', 'uuid', 'jsonb', $e$
  select case
    when public.sou_parceira()
         and (select pf.agencia_id from public.perfis pf where pf.id = $1) is distinct from public.minha_agencia() then '{}'::jsonb
    when a.modulos is null or b.r is null then b.r
    when jsonb_typeof(b.r) = 'object'
      then coalesce((select jsonb_object_agg(e.key, e.value) from jsonb_each(b.r) e where e.key = any (a.modulos)), '{}'::jsonb)
    else '{}'::jsonb
  end
  from (select public._modulos_niveis_base($1) as r) b
  left join (select ag.modulos from public.perfis pf join public.agencias ag on ag.id = pf.agencia_id
              where pf.id = $1 and pf.agencia_id <> '00000000-0000-0000-0000-0000000000b7'::uuid) a on true
$e$),
    ('tem_acesso_modulo', 'text', 'boolean', $e$
  select public._tem_acesso_modulo_base($1) and public.agencia_tem_modulo($1)
$e$),
    ('nivel_modulo', 'text,uuid', 'integer', $e$
  select case
    when not public.agencia_tem_modulo($1) then 0
    when public.sou_parceira()
         and (select pf.agencia_id from public.perfis pf where pf.id = $2) is distinct from public.minha_agencia() then 0
    when exists (select 1 from public.perfis pf join public.agencias ag on ag.id = pf.agencia_id
                  where pf.id = $2 and pf.agencia_id <> '00000000-0000-0000-0000-0000000000b7'::uuid
                    and not ($1 = any (ag.modulos))) then 0
    else public._nivel_modulo_base($1, $2)
  end
$e$)) v(nome, args, ret, expr)
  loop
    select count(*), min(p.oid) into k, o from pg_proc p
     where p.pronamespace = 'public'::regnamespace and p.proname = f.nome;
    if k <> 1 then raise exception 'zzz402: esperava uma função public.% (há %).', f.nome, k; end if;
    if (select string_agg(format_type(t, null), ',' order by i) from pg_proc p, unnest(p.proargtypes) with ordinality x(t, i)
         where p.oid = o) is distinct from f.args
       or pg_get_function_result(o) <> f.ret then
      raise exception 'zzz402: % com assinatura inesperada.', f.nome;
    end if;
    select l.lanname into lang from pg_proc p join pg_language l on l.oid = p.prolang where p.oid = o;
    if lang not in ('sql', 'plpgsql') then raise exception 'zzz402: % em linguagem inesperada.', f.nome; end if;

    -- a cópia: uma vez só (se a _base já existe, o nome de sempre já é o embrulho)
    base := to_regprocedure(format('public._%s_base(%s)', f.nome, f.args));
    if base is null then
      d := pg_get_functiondef(o);
      if position(format('_%s_base(', f.nome) in d) > 0 then
        raise exception 'zzz402: % já é embrulho, mas a _base sumiu.', f.nome;
      end if;
      n := regexp_replace(d, format('^CREATE OR REPLACE FUNCTION public\.%s\(', f.nome),
                             format('CREATE OR REPLACE FUNCTION public._%s_base(', f.nome));
      if n = d then raise exception 'zzz402: cabeçalho inesperado em %.', f.nome; end if;
      execute n;
      base := to_regprocedure(format('public._%s_base(%s)', f.nome, f.args));
      if base is null or (select prosrc from pg_proc where oid = base) <> (select prosrc from pg_proc where oid = o) then
        raise exception 'zzz402: a cópia de % não confere.', f.nome;
      end if;
      if (select proowner from pg_proc where oid = base) <> (select proowner from pg_proc where oid = o) then
        execute format('alter function %s owner to %I', base, (select pg_get_userbyid(proowner) from pg_proc where oid = o));
      end if;
      if (select prosecdef from pg_proc where oid = o) then
        execute format('revoke all on function %s from public, anon, authenticated', base);
      else
        raise notice 'zzz402: % não é security definer — _base fica com o execute padrão', f.nome;
      end if;
    end if;

    -- o embrulho: mesmo cabeçalho (nome, argumentos e padrões, retorno, linguagem, volatilidade, segurança, SET)
    corpo := case lang when 'sql' then f.expr else E'\nbegin\n  return (' || f.expr || E');\nend\n' end;
    if (select prosrc from pg_proc where oid = o) is distinct from corpo then
      d := pg_get_functiondef(o);
      if (select prosqlbody is not null from pg_proc where oid = o) then
        pos := position(E'\nBEGIN ATOMIC\n' in d);
        if pos = 0 then pos := position(E'\nRETURN ' in d); end if;
        if pos = 0 then raise exception 'zzz402: corpo padrão inesperado em %.', f.nome; end if;
        cab := left(d, pos);
      else
        select p.prosrc into n from pg_proc p where p.oid = o;
        dq := '$function';
        while position(dq in n) > 0 loop dq := dq || 'x'; end loop;
        dq := dq || '$';
        if right(d, length(dq || n || dq) + 4) <> 'AS ' || dq || n || dq || E'\n' then
          raise exception 'zzz402: definição inesperada em %.', f.nome;
        end if;
        cab := left(d, length(d) - length(dq || n || dq) - 4);
      end if;
      execute cab || 'AS $zzz402$' || corpo || '$zzz402$';
    end if;
    if to_regprocedure(format('public.%s(%s)', f.nome, f.args)) is distinct from o::regprocedure
       or (select prosrc from pg_proc where oid = o) is distinct from corpo then
      raise exception 'zzz402: o embrulho de % não confere.', f.nome;
    end if;
  end loop;
end $$;

-- ===== 6) inicialização da parceira: tirar a guarda SÓ de quem comprovadamente não lê dado da B7 =====
-- Lista de permissão (falha FECHADO): a guarda sai só se o corpo, já sem a linha de guarda,
--   • não cita (palavra inteira) nenhuma relação de public (tabela, view, matview, estrangeira) além de sistema_config;
--   • não chama ("nome(") nenhuma função de public fora de sou_*, meu_papel, sessao_valida, minha_agencia, sou_parceira,
--     agencia_tem_modulo (funções de pg_catalog/auth, como now/coalesce/auth.uid, não são de public);
--   • não tem "execute" (SQL dinâmico).
-- Qualquer outra coisa: fica com a guarda (notice só com o nome).
do $$
declare
  nome text; o oid; d text; n text; s text; corpo text; lang text; atom boolean; guardada boolean;
  rels text[]; funcs text[]; motivo text;
begin
  select coalesce(array_agg(c.relname::text), '{}') into rels from pg_class c
   where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'p', 'v', 'm', 'f') and c.relname <> 'sistema_config';
  select coalesce(array_agg(distinct p.proname::text), '{}') into funcs from pg_proc p
   where p.pronamespace = 'public'::regnamespace and p.proname not like 'sou\_%'
     and p.proname not in ('meu_papel', 'sessao_valida', 'minha_agencia', 'sou_parceira', 'agencia_tem_modulo');

  foreach nome in array array['sistema_avisos', 'textos_padrao', 'minhas_acoes'] loop
    o := to_regprocedure(format('public.%s()', nome));
    if o is null then raise notice 'zzz402: %() não existe — nada a fazer', nome; continue; end if;
    select l.lanname, p.prosqlbody is not null,
           case when p.prosqlbody is not null
                then pg_get_functiondef(p.oid) ~ E'\n SELECT (public\\.)?exige_nao_parceira\\(\\) AS "/\\* agencias \\*/";\n'
                when l.lanname = 'plpgsql'
                then position(E'declare _guarda_parceira boolean := public.exige_nao_parceira() is null; /* agencias */\n' in p.prosrc) > 0
                when l.lanname = 'sql'
                then left(p.prosrc, 51) = E'select public.exige_nao_parceira(); /* agencias */\n'
                else false end
      into lang, atom, guardada
      from pg_proc p join pg_language l on l.oid = p.prolang where p.oid = o;
    if not guardada then raise notice 'zzz402: %() sem guarda — nada a tirar', nome; continue; end if;

    -- definição sem a guarda (regex do cabeçalho da zzz399) e o corpo que sobra
    d := pg_get_functiondef(o);
    if atom then
      n := regexp_replace(d, E'\n SELECT (public\\.)?exige_nao_parceira\\(\\) AS "/\\* agencias \\*/";', '');
      corpo := n;
    else
      select prosrc into s from pg_proc where oid = o;
      if (length(d) - length(replace(d, s, ''))) / length(s) <> 1 then
        raise exception 'zzz402: definição inesperada em %().', nome;
      end if;
      corpo := case lang
        when 'plpgsql' then regexp_replace(s, E'declare _guarda_parceira boolean := public\\.exige_nao_parceira\\(\\) is null; /\\* agencias \\*/\n', '')
        else regexp_replace(s, E'^select public\\.exige_nao_parceira\\(\\); /\\* agencias \\*/\n', '') end;
      n := replace(d, s, corpo);
    end if;
    if n = d then raise exception 'zzz402: não achei a guarda de %().', nome; end if;
    if atom then  -- no corpo padrão, o que conta é só o que vem depois do cabeçalho
      corpo := substr(corpo, greatest(position(E'\nBEGIN ATOMIC\n' in corpo), position(E'\nRETURN ' in corpo), 1));
    end if;

    motivo := null;
    if corpo ~* '(^|[^[:alnum:]_$])execute($|[^[:alnum:]_$])' then
      motivo := 'execute';
    elsif exists (select 1 from unnest(rels) r
                   where corpo ~* ('(^|[^[:alnum:]_$])"?' || regexp_replace(r, '([^[:alnum:]_])', '\\\1', 'g') || '"?($|[^[:alnum:]_$])')) then
      motivo := 'relação';
    elsif exists (select 1 from unnest(funcs) f
                   where corpo ~* ('(^|[^[:alnum:]_$])"?' || regexp_replace(f, '([^[:alnum:]_])', '\\\1', 'g') || '"?[[:space:]]*\(')) then
      motivo := 'função';
    end if;
    if motivo is not null then
      raise notice 'zzz402: %() fica com a guarda (cita % fora da lista de permissão)', nome, motivo;
      continue;
    end if;

    execute n;
    if position('/* agencias */' in (select prosrc from pg_proc where oid = o)) > 0
       or position('/* agencias */' in pg_get_functiondef(o)) > 0 then
      raise exception 'zzz402: a guarda de %() não saiu.', nome;
    end if;
    insert into public.agencias_funcoes_sem_guarda (assinatura, motivo)
    values (format('public.%s()', nome), 'inicialização: sem dado de cliente (zzz402)')
    on conflict (assinatura) do nothing;
    raise notice 'zzz402: %() só lê sistema_config — guarda tirada', nome;
  end loop;
end $$;
