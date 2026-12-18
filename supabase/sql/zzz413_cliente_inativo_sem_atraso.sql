-- zzz413: CLIENTE DESATIVADO NÃO GERA ATRASO (5.27.1)
-- Pedido: "colocar o cliente como inativo sem perder o que foi feito (fica salvo caso ele retorne), mas sem as
-- publicações aparecendo como atrasadas" — em todas as telas. Desativar (Clientes → ⋯ → Desativar cliente, só
-- administração) já existia: grava clientes.servico = 'pausado' ou 'cancelado' e não apaga nada. As telas passam a
-- ignorar os itens desses clientes pela situação ATUAL (js/database.js clientesInativos/semInativos; edge:
-- idsClientesB7Ativos). Aqui, o que roda no banco:
--   • public._cliente_ativo(uuid): a regra, num lugar só (sem cliente ou servico vazio/'ativo' = ativo); ela e o gatilho
--     abaixo são do agencias_dono quando o papel existe (regra 4 do AGENCIAS.md);
--   • avisos por item de prazo e atraso (video.* / design.* prazo_amanha, prazo_hoje, atrasado*) de cliente
--     desativado não entram em eventos_dominio — gatilho antes do insert, que devolve null. Quem insere esses tipos
--     (_video_alertas_prazo / _design_alertas_prazo / video_verificar_alertas_prazo) já trata "nada inserido"
--     (returning id into evid → evid nulo → *_processar_evento(null) não acha e sai) e a chave não fica gravada:
--     reativou, o aviso volta a sair na próxima varredura;
--   • o mesmo filtro entra NA DEFINIÇÃO QUE ESTÁ NO AR (pg_get_functiondef + trocas conferidas, como a zzz410 seção 0 e
--     a zzz411) — nunca uma cópia do repo, que apagaria o que foi mudado direto no banco (guardas da zzz399/zzz409,
--     auth.uid() trocado por agencias_uid(), ajustes feitos fora do repo). Cada troca é um trecho curto "antes → depois"
--     que tem de aparecer o número exato de vezes; senão a migração inteira aborta com
--     "zzz413: <função> âncora <n> (<rótulo>) achada <k> vezes" (nunca o corpo). Função que não existe: aborta
--     nomeando-a. Função que já tem "_cliente_ativo(": pulada (rodar de novo não faz nada). O entregue/histórico
--     continua contando:
--       prazos_em_risco()            "vence hoje/amanhã e não começou" (aviso das 9h, resumo, Painel da coordenação)
--       meu_dia()                    contador do menu do perfil
--       gestao_prazos()              Gestão → Prazos, "atrasadas hoje"
--       gestao_colaboradores()       Gestão → Equipe: na mão, atrasados, vencem, parados, pendências, sem dono
--       relatorio_mes()              atrasadas/atrasados em aberto por pessoa
--       widget_hoje()                widget do celular (prazos, atrasos, gravações, publicações)
--       _notif_resumo_diario()       push "Resumo do dia"
--       agencia_semana_dados()       resumo semanal da IA (atrasadas e "clientes que pedem atenção")
--       _producao_alertas_lembretes() gravação amanhã com roteiro aberto, gravação sem conclusão, conteúdo parado na revisão
--       _design_alertas_parados()    design parado na revisão / esperando o cliente
--     O cabeçalho (dono, security definer, search_path) vem de pg_get_functiondef e os grants ficam (create or
--     replace). Se o dono de uma delas não pode executar _cliente_ativo (ex.: agencias_dono), ganha o EXECUTE nela.
-- Nada de RLS muda; nenhum dado é alterado. Sem begin/commit (zzz402+).

create or replace function public._cliente_ativo(p_client uuid)
returns boolean language sql stable security definer set search_path to 'public' as $$
  select p_client is null or coalesce((select coalesce(c.servico::text, 'ativo') = 'ativo' from public.clientes c where c.id = p_client), true)
$$;
revoke all on function public._cliente_ativo(uuid) from public, anon, authenticated;

create or replace function public._evento_cliente_inativo()
returns trigger language plpgsql security definer set search_path to 'public' as $$
begin
  if new.client_id is not null
     and new.tipo ~ '^(video|design)\.(atrasado|prazo_)'
     and not public._cliente_ativo(new.client_id) then
    return null;   -- cliente desativado: o aviso de prazo/atraso não nasce
  end if;
  return new;
end $$;
revoke all on function public._evento_cliente_inativo() from public, anon, authenticated;

drop trigger if exists eventos_cliente_inativo on public.eventos_dominio;
create trigger eventos_cliente_inativo before insert on public.eventos_dominio
  for each row execute function public._evento_cliente_inativo();

-- regra 4 do AGENCIAS.md: security definer nova de public é do agencias_dono (do postgres fora de
-- agencias_funcoes_dono_postgres, a verificação das agências acusa e a migração volta). Nenhuma das duas é chamada por
-- política nem executável por authenticated; dentro do agencias_dono, cliente que a camada esconde conta como ativo
-- (quem chama também não enxerga os itens dele). Banco sem agências (sem o papel): ficam do postgres.
do $$ begin
  if to_regrole('agencias_dono') is not null then
    alter function public._cliente_ativo(uuid) owner to agencias_dono;
    alter function public._evento_cliente_inativo() owner to agencias_dono;
  end if;
end $$;

-- troca conferida na definição que está no ar. p_trocas: {rótulo, antes, depois, vezes}; cada "antes" tem de aparecer
-- exatamente "vezes" vezes no corpo (já com as trocas anteriores). A mensagem de erro nunca traz o corpo.
create or replace function pg_temp.zzz413_remendar(p_sig text, p_trocas text[]) returns void language plpgsql as $f$
declare
  o oid := to_regprocedure(p_sig);
  s text; d text; n text; k int; dono name; atom boolean;
begin
  if o is null then raise exception 'zzz413: % não existe em produção — conferir antes', p_sig; end if;
  select p.prosrc, p.prosqlbody is not null, pg_get_userbyid(p.proowner) into s, atom, dono from pg_proc p where p.oid = o;
  if atom then raise exception 'zzz413: % tem corpo BEGIN ATOMIC — conferir antes', p_sig; end if;
  if position('_cliente_ativo(' in s) > 0 then
    raise notice 'zzz413: % já tem o filtro — pulada', p_sig;
    return;
  end if;
  d := pg_get_functiondef(o);
  if coalesce(length(s), 0) = 0 or (length(d) - length(replace(d, s, ''))) / length(s) <> 1 then
    raise exception 'zzz413: % com definição inesperada (o corpo não aparece 1 vez em pg_get_functiondef)', p_sig;
  end if;
  n := s;
  for i in 1 .. array_length(p_trocas, 1) loop
    k := (length(n) - length(replace(n, p_trocas[i][2], ''))) / length(p_trocas[i][2]);
    if k <> p_trocas[i][4]::int then
      raise exception 'zzz413: % âncora % (%) achada % vezes (esperava %)', p_sig, i, p_trocas[i][1], k, p_trocas[i][4];
    end if;
    n := replace(n, p_trocas[i][2], p_trocas[i][3]);
  end loop;
  if not has_function_privilege(dono, 'public._cliente_ativo(uuid)', 'execute') then
    execute format('grant execute on function public._cliente_ativo(uuid) to %I', dono);
    raise notice 'zzz413: execute em _cliente_ativo(uuid) para o dono %', dono;
  end if;
  begin
    execute replace(d, s, n);
  exception when others then
    raise exception 'zzz413: % não recompilou com o filtro (SQLSTATE %: %)', p_sig, sqlstate, left(split_part(sqlerrm, chr(10), 1), 150);
  end;
  if (select p.prosrc from pg_proc p where p.oid = o) is distinct from n then
    raise exception 'zzz413: % não ficou com o corpo esperado', p_sig;
  end if;
  raise notice 'zzz413: % com o filtro', p_sig;
end $f$;

-- "vence hoje/amanhã e não começou": design, vídeo e post
select pg_temp.zzz413_remendar('public.prazos_em_risco()', array[
  array['design', $$v.deliverable_id = d.id)))$$, $$v.deliverable_id = d.id))) and public._cliente_ativo(d.client_id)$$, '1'],
  array['video', $$d.editing_status = 'pendente'$$, $$d.editing_status = 'pendente' and public._cliente_ativo(d.client_id)$$, '1'],
  array['post', $$ct.status in ('Ideia', 'Em criação', 'Em revisão')$$,
        $$ct.status in ('Ideia', 'Em criação', 'Em revisão') and public._cliente_ativo(ct.client_id)$$, '1']]);

select pg_temp.zzz413_remendar('public.meu_dia()', array[
  array['video', $$editing_status in ('pendente', 'em_edicao', 'correcao')$$,
        $$editing_status in ('pendente', 'em_edicao', 'correcao') and public._cliente_ativo(client_id)$$, '1'],
  array['design', $$status in ('aguardando_producao', 'em_criacao', 'ajustes', 'ajustes_cliente')$$,
        $$status in ('aguardando_producao', 'em_criacao', 'ajustes', 'ajustes_cliente') and public._cliente_ativo(client_id)$$, '1']]);

-- abertas atrasadas (design + vídeo) da Gestão → Prazos
select pg_temp.zzz413_remendar('public.gestao_prazos(integer)', array[
  array['abertas', $$'standby')) x),$$, $$'standby')) x where public._cliente_ativo(x.client_id)),$$, '1']]);

-- coluna "ativo" em vid/des; o aberto (na mão, atrasados, vencem, parados, pendências, sem dono) só conta cliente
-- ativo; o entregue/finalizado fica
select pg_temp.zzz413_remendar('public.gestao_colaboradores(date,date)', array[
  array['vid coluna', $$entregue, c.nome cliente$$, $$entregue, c.nome cliente, public._cliente_ativo(d.client_id) ativo$$, '1'],
  array['des coluna', $$finalizado, c.nome cliente$$, $$finalizado, c.nome cliente, public._cliente_ativo(d.client_id) ativo$$, '1'],
  array['vid pendencias', $$v.pid is not null and v.st in$$, $$v.pid is not null and v.ativo and v.st in$$, '1'],
  array['des pendencias', $$d.pid is not null and d.st in$$, $$d.pid is not null and d.ativo and d.st in$$, '1'],
  array['vid por pessoa', $$from vid where pid = p.id and st in ('pendente',$$, $$from vid where pid = p.id and ativo and st in ('pendente',$$, '3'],
  array['des por pessoa', $$from des where pid = p.id and st in ('aguardando_producao',$$,
        $$from des where pid = p.id and ativo and st in ('aguardando_producao',$$, '3'],
  array['vid sem dono', $$from vid where pid is null and st in$$, $$from vid where pid is null and ativo and st in$$, '1'],
  array['des sem dono', $$from des where pid is null and st in$$, $$from des where pid is null and ativo and st in$$, '1']]);

select pg_temp.zzz413_remendar('public.relatorio_mes(integer,integer)', array[
  array['design atrasadas', $$'aprovado_cliente') group by 1$$, $$'aprovado_cliente') and public._cliente_ativo(client_id) group by 1$$, '1'],
  array['video atrasados', $$('entregue', 'descartado') group by 1$$,
        $$('entregue', 'descartado') and public._cliente_ativo(client_id) group by 1$$, '1']]);

-- todo lugar que já tira o cliente de teste tira também o desativado (prazos, atrasos, gravações, publicações)
select pg_temp.zzz413_remendar('public.widget_hoje(text)', array[
  array['sem teste', $$not coalesce(c.teste, false)$$, $$not coalesce(c.teste, false) and public._cliente_ativo(c.id)$$, '8']]);

select pg_temp.zzz413_remendar('public._notif_resumo_diario()', array[
  array['video hoje', $$d.prazo = hoje and d.videomaker_id = p.id)$$,
        $$d.prazo = hoje and d.videomaker_id = p.id and public._cliente_ativo(d.client_id))$$, '1'],
  array['design hoje', $$dd.prazo = hoje and dd.designer_id = p.id)$$,
        $$dd.prazo = hoje and dd.designer_id = p.id and public._cliente_ativo(dd.client_id))$$, '1'],
  array['gravacao amanha', $$::date = hoje + 1$$, $$::date = hoje + 1 and public._cliente_ativo(g.client_id)$$, '1'],
  array['publicacao hoje', $$<> 'Publicado';$$, $$<> 'Publicado' and public._cliente_ativo(c.client_id);$$, '1'],
  array['video atrasado', $$and d.prazo < hoje;$$, $$and d.prazo < hoje and public._cliente_ativo(d.client_id);$$, '1']]);

select pg_temp.zzz413_remendar('public.agencia_semana_dados()', array[
  array['video atrasadas', $$(v_abertas_video) and prazo < hoje)$$,
        $$(v_abertas_video) and prazo < hoje and public._cliente_ativo(client_id))$$, '1'],
  array['design atrasadas', $$'finalizado' and prazo < hoje)$$,
        $$'finalizado' and prazo < hoje and public._cliente_ativo(client_id))$$, '1'],
  array['clientes atencao', $$from public.clientes c where c.deleted_at is null) t$$,
        $$from public.clientes c where c.deleted_at is null and public._cliente_ativo(c.id)) t$$, '1']]);

select pg_temp.zzz413_remendar('public._producao_alertas_lembretes()', array[
  array['gravacao amanha', $$where g.dia = hoje + 1$$, $$where g.dia = hoje + 1 and public._cliente_ativo(g.client_id)$$, '1'],
  array['gravacao sem conclusao', $$in ('Agendada', 'Pendente')$$,
        $$in ('Agendada', 'Pendente') and public._cliente_ativo(g.client_id)$$, '1'],
  array['conteudo na revisao', $$c.status = 'Em revisão'$$, $$c.status = 'Em revisão' and public._cliente_ativo(c.client_id)$$, '1']]);

select pg_temp.zzz413_remendar('public._design_alertas_parados()', array[
  array['revisao interna', $$d.status = 'revisao_interna'$$, $$d.status = 'revisao_interna' and public._cliente_ativo(d.client_id)$$, '1'],
  array['aguardando cliente', $$d.status = 'aguardando_cliente'$$,
        $$d.status = 'aguardando_cliente' and public._cliente_ativo(d.client_id)$$, '1']]);

drop function pg_temp.zzz413_remendar(text, text[]);
