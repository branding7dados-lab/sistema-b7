-- zzz404 (5.24.x): EXCLUIR CLIENTE COM GRAVAÇÕES QUE TÊM ROTEIROS
-- A proteção da 4.13.1 (_gravacao_protege_roteiros) não deixa apagar de vez uma gravação que ainda tem
-- roteiros fora da lixeira. Ela também disparava na cascata de "Excluir cliente": a janela avisa que
-- gravações, roteiros e cenas vão junto (e pede o nome do cliente digitado), mas o banco recusava com
-- "Esta gravação tem N roteiro(s)…". Agora a proteção vale para a gravação apagada sozinha e sai do
-- caminho quando o próprio cliente está sendo excluído (na cascata, a linha do cliente já não existe).
-- Função de gatilho: fora da Regra 2 do AGENCIAS.md (sem linha de guarda). Sem begin/commit (zzz402+).
create or replace function public._gravacao_protege_roteiros() returns trigger
language plpgsql security definer set search_path = public as $$
declare n int;
begin
  -- o cliente inteiro está sendo excluído (cascata): a janela já pediu o nome digitado
  if not exists (select 1 from public.clientes where id = old.client_id) then return old; end if;
  select count(*) into n from public.roteiros where recording_session_id = old.id and deleted_at is null;
  if n > 0 then
    raise exception 'Esta gravação tem % roteiro(s). Mova os roteiros para outra gravação ou mande-os para a lixeira antes de apagar a gravação.', n
      using errcode = 'P0001';
  end if;
  return old;
end $$;
revoke all on function public._gravacao_protege_roteiros() from public, anon, authenticated;
