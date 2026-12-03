-- auth.sessions / auth.refresh_tokens mínimos do GoTrue, só com as colunas que a zzz403 (auth_encerrar_sessoes) usa.
-- À parte do esbocos-agencias.sql (gerado, não se edita à mão) e carregado pelo agencias.sh logo depois dele, ANTES do
-- ensaio: a zzz403 termina chamando a função, e o ensaio precisa das tabelas como no banco real.
create table if not exists auth.sessions (id uuid primary key, user_id uuid not null);
create table if not exists auth.refresh_tokens (id bigserial primary key, token text, user_id varchar(255),
  session_id uuid references auth.sessions (id) on delete cascade);
