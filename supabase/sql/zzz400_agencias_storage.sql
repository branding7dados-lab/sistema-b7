-- AGÊNCIAS PARCEIRAS — STORAGE (etapa 1, tarefa 6)
-- Camada restritiva em storage.objects: quem é de parceira não lê nem escreve nenhum arquivo dos buckets
-- (as políticas permissivas existentes seguem valendo para B7, portal e anon; a restritiva só soma a regra
-- "não é de parceira" para authenticated). anon fica fora por desenho (to authenticated): não tem perfil.
-- Se o dono de storage.objects impedir o create policy, o erro sobe e a migração inteira volta.
-- Pode rodar mais de uma vez.

begin;
set local lock_timeout = '5s';

drop policy if exists agencia_camada on storage.objects;
create policy agencia_camada on storage.objects
  as restrictive for all to authenticated
  using ((select not public.sou_parceira()))
  with check ((select not public.sou_parceira()));

commit;
