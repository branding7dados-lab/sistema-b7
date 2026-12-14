-- zzz408: A DEMANDA GERADA AO MARCAR "GRAVADO" VOLTA A NASCER SEM EDITOR (desfaz a zzz407)
-- O Kevin: "é a gente que define o editor depois, ou às vezes a gente nem coloca". A zzz407 punha o
-- videomaker da gravação como editor; isso sai. Quem precisa ver a demanda (o videomaker) passa a ver as
-- demandas sem editor no Painel e na "Minha fila" (js/database.js painelDemandasAtivas e js/video.js, 5.24.10).
--   • a demanda nasce sem editor de novo (pendente);
--   • desmarcar continua retirando a intocada;
--   • as que a zzz407 pôs no nome do videomaker da gravação e ainda estão intocadas (pendente, criadas ao
--     marcar, editor = videomaker da gravação) voltam a ficar sem editor.
-- Gatilho; sem begin/commit (zzz402+).
create or replace function public._gravacao_item_demanda()
returns trigger language plpgsql security definer set search_path to 'public' as $$
declare g public.gravacoes%rowtype; nova uuid; tit text; vm uuid;
begin
  if new.removido_em is not null then return new; end if;
  select * into g from public.gravacoes where id = new.gravacao_id and deleted_at is null;
  if not found or g.client_id is null then return new; end if;
  -- zzz408: sem editor — quem define o editor é a coordenação, depois (ou não define)
  vm := null;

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
          p_gravacao_id => g.id, p_videomaker_id => vm, p_roteiro_id => new.roteiro_id);
        update public.demandas_edicao set gravacao_item_id = new.id, criada_ao_gravar = true where id = nova;
      else
        select x.demanda_id into nova from public.video_gerar_demandas_de_itens(g.id, array[new.id], vm) x where not x.ja_existia limit 1;
        if nova is not null then update public.demandas_edicao set criada_ao_gravar = true where id = nova; end if;
      end if;
    exception when others then
      raise notice 'zzz406: demanda de edição não gerada ao marcar o item % (%): a marcação vale igual', new.id, sqlerrm;
    end;
  elsif not new.gravado and coalesce(old.gravado, false) then
    update public.demandas_edicao set deleted_at = now()
     where criada_ao_gravar and gravacao_item_id = new.id and deleted_at is null
       and editing_status = 'pendente' and (videomaker_id is null or videomaker_id = g.videomaker_id);
  end if;
  return new;
end $$;
revoke all on function public._gravacao_item_demanda() from public, anon, authenticated;

update public.demandas_edicao d set videomaker_id = null, updated_at = now()
  from public.gravacoes g
 where d.criada_ao_gravar and d.deleted_at is null and d.editing_status = 'pendente'
   and g.id = d.gravacao_id and d.videomaker_id is not null and d.videomaker_id = g.videomaker_id;
