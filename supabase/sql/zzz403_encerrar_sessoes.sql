-- ENCERRAR SESSÕES DE VERDADE (agências parceiras, etapa 2)
-- Sem begin/commit próprios: o aplicador (.github/publicar/aplicar-sql.sh) envolve o arquivo numa transação e
-- confere public.agencias_exigir_isolamento() antes do commit. Pode rodar mais de uma vez.
--
-- auth.admin.signOut() do supabase-js recebe o JWT da sessão, não o id da pessoa: o b7-auth chamava
-- signOut(<perfil_id>, 'global'), que falhava em silêncio e não derrubava nada. Esta função apaga as sessões
-- (auth.sessions) e os refresh tokens (auth.refresh_tokens, também os antigos sem session_id) das pessoas
-- dadas e devolve quantas sessões caíram. O access token já emitido vale até expirar (~1 h); o b7-auth recusa.
--
-- Só o service role executa (o b7-auth, depois de conferir quem pede): sem grant para public/anon/authenticated,
-- então não é função alvo da agencias_verificar() (que olha só o que authenticated executa) e não leva a guarda.

create or replace function public.auth_encerrar_sessoes(p_ids uuid[])
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare n integer;
begin
  if p_ids is null or cardinality(p_ids) = 0 then
    -- mesmo sem ninguém, toca nas duas tabelas (delete + leitura de user_id, como o caminho de verdade):
    -- falta de permissão em auth.* aparece já na aplicação
    delete from auth.refresh_tokens where user_id = any ('{}'::text[]);
    delete from auth.sessions where user_id = any ('{}'::uuid[]);
    return 0;
  end if;
  /* refresh_tokens.user_id é texto; os de sessão também caem pelo cascade de session_id */
  delete from auth.refresh_tokens where user_id = any (select unnest(p_ids)::text);
  delete from auth.sessions where user_id = any (p_ids);
  get diagnostics n = row_count;
  return n;
end
$$;
revoke all on function public.auth_encerrar_sessoes(uuid[]) from public, anon, authenticated;
grant execute on function public.auth_encerrar_sessoes(uuid[]) to service_role;

-- falha aqui (e no ensaio) se o dono não puder mexer em auth.sessions/auth.refresh_tokens
select public.auth_encerrar_sessoes('{}'::uuid[]);
