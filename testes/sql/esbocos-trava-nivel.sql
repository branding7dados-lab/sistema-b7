-- Só para o ensaio em testes/sql/agencias.sh (desfeito depois). Forma do banco real (corpos NÃO versionados — só a forma): o gatilho zz_trava_nivel de clientes chama
-- exigir_nivel(módulo, nível), security definer que authenticated executa (a zzz399 lhe dá a guarda). Reproduz a
-- verificação da zzz405 ("parceira exclui o próprio cliente" passa por aqui).
create or replace function public.exigir_nivel(p_modulo text, p_min integer)
returns void language plpgsql stable security definer set search_path = public as $$
begin
  if not public.pode_nivel(p_modulo, p_min) then raise exception 'Sem nível no módulo.' using errcode = '42501'; end if;
end $$;
grant execute on function public.exigir_nivel(text, integer) to authenticated;
create or replace function public.trava_nivel_modulo()
returns trigger language plpgsql as $$
begin
  perform public.exigir_nivel(tg_argv[0], case when tg_op = 'DELETE' then 3 else 2 end);
  return coalesce(new, old);
end $$;
drop trigger if exists zz_trava_nivel on public.clientes;
create trigger zz_trava_nivel before insert or update or delete on public.clientes
  for each row execute function public.trava_nivel_modulo('clientes');
