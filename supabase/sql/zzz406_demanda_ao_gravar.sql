-- zzz406: MARCOU "GRAVADO" → A DEMANDA DE EDIÇÃO NASCE SOZINHA (pedido do Kevin)
-- Antes, marcar um item da gravação como gravado só registrava a marcação; a demanda de edição dependia
-- de alguém abrir "Nova demanda de edição" na gravação. Agora, ao marcar (na lista da gravação, no
-- teleprompter ou pelo status "Gravado" do roteiro — todos passam por gravacao_itens.gravado):
--   • roteiro → uma demanda ligada ao roteiro (o mesmo video_criar_demanda do botão), se ele ainda não
--     tiver demanda viva;
--   • trend / conteúdo / avulso → o mesmo video_gerar_demandas_de_itens do botão (link da trend, observação),
--     que já não duplica.
-- Desmarcou: a demanda que nasceu da marcação sai, desde que ainda esteja intocada (pendente, sem editor).
-- Se a demanda não puder nascer (ex.: quem marcou não pode criar demandas), a MARCAÇÃO VALE IGUAL: o erro
-- fica só neste bloco. Gatilho (fora da Regra 2 do AGENCIAS.md). Sem begin/commit (zzz402+).
alter table public.demandas_edicao add column if not exists criada_ao_gravar boolean not null default false;

create or replace function public._gravacao_item_demanda()
returns trigger language plpgsql security definer set search_path to 'public' as $$
declare g public.gravacoes%rowtype; nova uuid; tit text;
begin
  if new.removido_em is not null then return new; end if;
  select * into g from public.gravacoes where id = new.gravacao_id and deleted_at is null;
  if not found or g.client_id is null then return new; end if;

  if new.gravado and not coalesce(old.gravado, false) then
    begin
      if new.tipo = 'roteiro' then
        if new.roteiro_id is null then return new; end if;
        -- o roteiro já tem demanda viva: nada a fazer
        if exists (select 1 from public.demandas_edicao d where d.deleted_at is null and d.editing_status <> 'descartado'
                     and (d.roteiro_id = new.roteiro_id
                          or exists (select 1 from public.demandas_edicao_roteiros dr where dr.demanda_id = d.id and dr.roteiro_id = new.roteiro_id))) then
          return new;
        end if;
        tit := left(coalesce(nullif(btrim(new.titulo), ''), (select nullif(btrim(r.titulo), '') from public.roteiros r where r.id = new.roteiro_id), 'Roteiro'), 120);
        nova := public.video_criar_demanda(
          p_client_id => g.client_id, p_titulo => tit, p_codigo => public._video_proximo_codigo_gravacao(g.id),
          p_competencia_ano => extract(year from coalesce(g.data_gravacao, now()))::int,
          p_competencia_mes => extract(month from coalesce(g.data_gravacao, now()))::int,
          p_gravacao_id => g.id, p_roteiro_id => new.roteiro_id);
        update public.demandas_edicao set gravacao_item_id = new.id, criada_ao_gravar = true where id = nova;
      else
        select x.demanda_id into nova from public.video_gerar_demandas_de_itens(g.id, array[new.id]) x where not x.ja_existia limit 1;
        if nova is not null then update public.demandas_edicao set criada_ao_gravar = true where id = nova; end if;
      end if;
    exception when others then
      raise notice 'zzz406: demanda de edição não gerada ao marcar o item % (%): a marcação vale igual', new.id, sqlerrm;
    end;
  elsif not new.gravado and coalesce(old.gravado, false) then
    update public.demandas_edicao set deleted_at = now()
     where criada_ao_gravar and gravacao_item_id = new.id and deleted_at is null
       and editing_status = 'pendente' and videomaker_id is null;
  end if;
  return new;
end $$;
revoke all on function public._gravacao_item_demanda() from public, anon, authenticated;

drop trigger if exists gravacao_item_demanda on public.gravacao_itens;
create trigger gravacao_item_demanda after update of gravado on public.gravacao_itens
  for each row execute function public._gravacao_item_demanda();
