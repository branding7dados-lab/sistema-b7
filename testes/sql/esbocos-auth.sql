-- auth.sessions / auth.refresh_tokens mínimos do GoTrue, só com as colunas que a zzz403 (auth_encerrar_sessoes) usa.
-- À parte do esbocos-agencias.sql (gerado, não se edita à mão) e carregado pelo agencias.sh logo depois dele, ANTES do
-- ensaio: a zzz403 termina chamando a função, e o ensaio precisa das tabelas como no banco real.
create table if not exists auth.sessions (id uuid primary key, user_id uuid not null);
create table if not exists auth.refresh_tokens (id bigserial primary key, token text, user_id varchar(255),
  session_id uuid references auth.sessions (id) on delete cascade);

-- Como no banco real: o esquema auth é do supabase_admin e o postgres o usa SEM grant option — um
-- "grant usage on schema auth to agencias_dono" do postgres só avisa ("no privileges were granted") e não concede.
-- Aqui o postgres é superusuário (o grant passaria): este gatilho de evento desfaz, no fim de todo GRANT, o USAGE em
-- auth que o agencias_dono tiver recebido. Assim os testes reproduzem o 42501 "permission denied for schema auth".
revoke usage on schema auth from public;
create schema if not exists esboco;
create or replace function esboco.zz_esboco_auth_sem_dono() returns event_trigger language plpgsql as $$
begin
  if to_regrole('agencias_dono') is not null and has_schema_privilege('agencias_dono', 'auth', 'USAGE') then
    revoke usage on schema auth from agencias_dono;
  end if;
end $$;
drop event trigger if exists zz_esboco_auth_sem_dono;
create event trigger zz_esboco_auth_sem_dono on ddl_command_end when tag in ('GRANT')
  execute function esboco.zz_esboco_auth_sem_dono();
