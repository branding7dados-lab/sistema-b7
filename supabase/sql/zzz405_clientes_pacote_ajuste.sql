-- zzz405: DESATIVAR/EDITAR CLIENTE VOLTA A FUNCIONAR ("permission denied for function _pacote_valido")
-- O gatilho _clientes_pacote_ajuste (zzz389, before update em clientes, roda com os direitos de quem
-- chama) tinha num IF só: "ajuste mudou E não _pacote_valido(ajuste)". O Postgres confere o EXECUTE da
-- função ao montar a expressão, mesmo quando a primeira parte já é falsa — e _pacote_valido nasceu
-- depois da migration_consolida_banco (padrão: função nova sem EXECUTE para quem está logado). Então
-- TODO update direto em clientes pelo app falhava com 42501: desativar, reativar, editar.
-- Sem mudar permissão nenhuma: a chamada a _pacote_valido vai para um IF de dentro, que só roda quando
-- o ajuste do pacote mudou de verdade (o que o app faz pela RPC cliente_cadastro_salvar, que roda como
-- dono). Mesmo comportamento de antes. Função de gatilho: fora da Regra 2 do AGENCIAS.md. Sem begin/commit.
create or replace function public._clientes_pacote_ajuste()
returns trigger language plpgsql set search_path to 'public' as $$
begin
  if new.pacote_id is distinct from old.pacote_id and new.pacote_ajuste is not distinct from old.pacote_ajuste then
    new.pacote_ajuste := null;
  end if;
  if new.pacote_id is null then new.pacote_ajuste := null; end if;
  -- o ajuste entra na conta do Contratado × entregue: lixo aqui derrubaria a Gestão de todo mundo
  if new.pacote_ajuste is not null and new.pacote_ajuste is distinct from old.pacote_ajuste then
    if not public._pacote_valido(new.pacote_ajuste) then
      raise exception 'O ajuste do pacote está inválido: use de 1 a 120 conteúdos no mês.';
    end if;
  end if;
  return new;
end $$;
