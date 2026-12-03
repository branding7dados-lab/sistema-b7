-- GERADO por testes/sql/esboco-agencias.mjs a partir do inventário do banco real. NÃO editar à mão.
-- Esboço local: políticas permissivas viram using (true); funções de política viram stubs (corpos NÃO copiados).
create schema if not exists auth;
create schema if not exists storage;
do $$ begin create role "anon" nologin; exception when duplicate_object then null; end $$;
do $$ begin create role "authenticated" nologin; exception when duplicate_object then null; end $$;
do $$ begin create role "service_role" nologin; exception when duplicate_object then null; end $$;
grant usage on schema public, auth, storage to authenticated, anon;
create or replace function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('teste.uid', true), '')::uuid $$;
grant execute on function auth.uid() to authenticated, anon;
-- auth.sessions / auth.refresh_tokens mínimos (zzz403: auth_encerrar_sessoes), com as colunas do GoTrue que importam
create table if not exists auth.sessions (id uuid primary key, user_id uuid not null);
create table if not exists auth.refresh_tokens (id bigserial primary key, token text, user_id varchar(255),
  session_id uuid references auth.sessions (id) on delete cascade);
create table if not exists storage.objects (id uuid primary key default gen_random_uuid(), bucket_id text, name text, owner uuid);
alter table storage.objects enable row level security;
grant select, insert, update, delete on storage.objects to authenticated;

-- Tabelas
create table public."_teste_ddl" (
  "id" integer
);
alter table public."_teste_ddl" enable row level security;
grant select, insert, update, delete on public."_teste_ddl" to authenticated;
create table public."acesso_aparelhos" (
  "chave" text not null,
  "descricao" text,
  "perfil_id" uuid not null,
  "primeiro_em" timestamp with time zone not null default now(),
  "ultimo_em" timestamp with time zone not null default now()
);
alter table public."acesso_aparelhos" enable row level security;
grant select, insert, update, delete on public."acesso_aparelhos" to authenticated;
create table public."acesso_pedidos" (
  "antes_efeito" text,
  "antes_nivel" text,
  "chamado_id" uuid,
  "created_at" timestamp with time zone not null default now(),
  "decidido_em" timestamp with time zone,
  "decidido_por" uuid,
  "estado" text not null default 'pendente'::text,
  "expira_em" timestamp with time zone,
  "id" uuid not null default gen_random_uuid(),
  "modulo" text not null,
  "motivo" text,
  "nivel" text not null,
  "nivel_dado" text,
  "origem" text not null default 'pedido'::text,
  "perfil_id" uuid not null,
  "resposta" text,
  "revogado_em" timestamp with time zone,
  "revogado_motivo" text,
  "revogado_por" uuid
);
alter table public."acesso_pedidos" enable row level security;
grant select, insert, update, delete on public."acesso_pedidos" to authenticated;
create table public."acoes" (
  "descricao" text,
  "id" text not null,
  "modulo" text not null,
  "nivel_min" integer not null default 2,
  "ordem" integer not null default 0,
  "padrao_funcoes" text[] not null default '{}'::text[],
  "rotulo" text not null
);
alter table public."acoes" enable row level security;
grant select, insert, update, delete on public."acoes" to authenticated;
create table public."aprovacao_notas_internas" (
  "anulacao_motivo" text,
  "aprovacao_id" uuid not null,
  "created_at" timestamp with time zone not null default now(),
  "id" uuid not null default gen_random_uuid(),
  "parte_id" uuid
);
alter table public."aprovacao_notas_internas" enable row level security;
grant select, insert, update, delete on public."aprovacao_notas_internas" to authenticated;
create table public."aprovacao_partes" (
  "anulacao_motivo" text,
  "anulacao_visivel_cliente" boolean not null default false,
  "anulada_em" timestamp with time zone,
  "anulada_por" uuid,
  "anulada_por_nome" text,
  "aprovacao_id" uuid not null,
  "created_at" timestamp with time zone default now(),
  "decidido_em" timestamp with time zone,
  "decidido_por" uuid,
  "decidido_por_nome" text,
  "id" uuid not null default gen_random_uuid(),
  "parte_id" uuid not null,
  "parte_rotulo" text,
  "parte_tipo" text not null default 'cena'::text,
  "situacao" text not null default 'pendente'::text,
  "situacao_anterior" text,
  "updated_at" timestamp with time zone default now()
);
alter table public."aprovacao_partes" enable row level security;
grant select, insert, update, delete on public."aprovacao_partes" to authenticated;
create table public."aprovacoes" (
  "alvo_id" uuid not null,
  "anulacao_motivo" text,
  "anulacao_visivel_cliente" boolean not null default false,
  "anulada_em" timestamp with time zone,
  "anulada_por" uuid,
  "anulada_por_nome" text,
  "canal_decisao" text,
  "client_id" uuid not null,
  "created_at" timestamp with time zone default now(),
  "decidido_em" timestamp with time zone,
  "decidido_por" uuid,
  "decidido_por_nome" text,
  "deleted_at" timestamp with time zone,
  "enviado_em" timestamp with time zone default now(),
  "enviado_por" uuid,
  "enviado_por_nome" text,
  "id" uuid not null default gen_random_uuid(),
  "motivo" text,
  "observacao_decisao" text,
  "observacao_envio" text,
  "origem_decisao" text,
  "registrado_por" uuid,
  "registrado_por_nome" text,
  "situacao" text not null default 'pendente'::text,
  "situacao_anterior" text,
  "snapshot" jsonb not null default '{}'::jsonb,
  "substituida_por" uuid,
  "tipo" text not null,
  "updated_at" timestamp with time zone default now(),
  "versao" integer not null default 1
);
alter table public."aprovacoes" enable row level security;
grant select, insert, update, delete on public."aprovacoes" to authenticated;
create table public."atividades" (
  "action_type" text not null,
  "client_id" uuid,
  "created_at" timestamp with time zone not null default now(),
  "description" text not null default ''::text,
  "entity_id" uuid,
  "entity_type" text not null,
  "id" uuid not null default gen_random_uuid(),
  "recording_id" uuid
);
alter table public."atividades" enable row level security;
grant select, insert, update, delete on public."atividades" to authenticated;
create table public."auditoria" (
  "acao" text not null,
  "alvo_descricao" text,
  "alvo_id" uuid,
  "alvo_tipo" text,
  "autor_id" uuid,
  "autor_username" text,
  "created_at" timestamp with time zone default now(),
  "detalhe" jsonb default '{}'::jsonb,
  "id" uuid not null default gen_random_uuid()
);
alter table public."auditoria" enable row level security;
grant select, insert, update, delete on public."auditoria" to authenticated;
create table public."b7_migracoes" (
  "aplicada_em" timestamp with time zone not null default now(),
  "arquivo" text not null,
  "versao" text
);
alter table public."b7_migracoes" enable row level security;
grant select, insert, update, delete on public."b7_migracoes" to authenticated;
create table public."b7_recados" (
  "arquivado_em" timestamp with time zone,
  "ate" date,
  "client_id" uuid,
  "created_at" timestamp with time zone not null default now(),
  "criado_por" uuid,
  "id" uuid not null default gen_random_uuid(),
  "texto" text,
  "tipo" text not null default 'info'::text,
  "titulo" text not null
);
alter table public."b7_recados" enable row level security;
grant select, insert, update, delete on public."b7_recados" to authenticated;
create table public."calendario_agendas" (
  "ativo" boolean not null default false,
  "conexao_id" uuid not null,
  "cor" text,
  "created_at" timestamp with time zone not null default now(),
  "escrita_padrao" boolean not null default false,
  "external_calendar_id" text not null,
  "id" uuid not null default gen_random_uuid(),
  "lembretes" boolean not null default true,
  "nome" text not null default ''::text,
  "papel_acesso" text,
  "provider" text not null default 'google'::text,
  "sync_token" text,
  "ultima_sincronizacao" timestamp with time zone
);
alter table public."calendario_agendas" enable row level security;
grant select, insert, update, delete on public."calendario_agendas" to authenticated;
create table public."calendario_conexoes" (
  "access_token" text,
  "conectado_em" timestamp with time zone not null default now(),
  "conectado_por" uuid,
  "conta_email" text not null default ''::text,
  "escopo" text not null default ''::text,
  "id" uuid not null default gen_random_uuid(),
  "provider" text not null default 'google'::text,
  "refresh_token" text not null,
  "status" text not null default 'ativa'::text,
  "token_expira_em" timestamp with time zone,
  "ultima_sincronizacao" timestamp with time zone,
  "ultimo_erro" text,
  "updated_at" timestamp with time zone not null default now()
);
alter table public."calendario_conexoes" enable row level security;
grant select, insert, update, delete on public."calendario_conexoes" to authenticated;
create table public."calendario_eventos" (
  "agenda_id" uuid not null,
  "created_at" timestamp with time zone not null default now(),
  "descricao" text,
  "dia_inteiro" boolean not null default false,
  "external_event_id" text not null,
  "external_updated_at" timestamp with time zone,
  "fim" timestamp with time zone,
  "id" uuid not null default gen_random_uuid(),
  "inicio" timestamp with time zone not null,
  "local" text,
  "responsavel_texto" text,
  "status_provider" text not null default 'confirmed'::text,
  "titulo" text not null default '(sem título)'::text,
  "updated_at" timestamp with time zone not null default now()
);
alter table public."calendario_eventos" enable row level security;
grant select, insert, update, delete on public."calendario_eventos" to authenticated;
create table public."calendario_oauth_estados" (
  "admin_id" uuid not null,
  "criado_em" timestamp with time zone not null default now(),
  "estado" text not null,
  "proposito" text not null default 'agenda'::text,
  "usado" boolean not null default false
);
alter table public."calendario_oauth_estados" enable row level security;
grant select, insert, update, delete on public."calendario_oauth_estados" to authenticated;
create table public."calendario_vinculos" (
  "evento_id" uuid not null,
  "gravacao_id" uuid not null,
  "id" uuid not null default gen_random_uuid(),
  "vinculado_em" timestamp with time zone not null default now(),
  "vinculado_por" uuid
);
alter table public."calendario_vinculos" enable row level security;
grant select, insert, update, delete on public."calendario_vinculos" to authenticated;
create table public."cct_leads" (
  "created_at" timestamp with time zone not null default now(),
  "email" text,
  "etapa" text not null default 'preencheu'::text,
  "id" uuid not null default gen_random_uuid(),
  "landing_page" text,
  "nome" text,
  "profissao" text,
  "telefone" text,
  "updated_at" timestamp with time zone not null default now(),
  "url_params" jsonb,
  "utm_campaign" text,
  "utm_medium" text,
  "utm_source" text,
  "visitor_id" text
);
alter table public."cct_leads" enable row level security;
grant select, insert, update, delete on public."cct_leads" to authenticated;
create table public."cenas" (
  "created_at" timestamp with time zone not null default now(),
  "direcao" text not null default ''::text,
  "funcao" text not null default ''::text,
  "id" uuid not null default gen_random_uuid(),
  "position" integer not null default 0,
  "script_id" uuid not null,
  "sugestao_cenas" text not null default ''::text,
  "texto" text not null default ''::text,
  "tipo" text not null default 'Narrativa'::text,
  "updated_at" timestamp with time zone not null default now()
);
alter table public."cenas" enable row level security;
grant select, insert, update, delete on public."cenas" to authenticated;
create table public."chat_comunicados" (
  "autor_id" uuid,
  "created_at" timestamp with time zone not null default now(),
  "destinos" uuid[] not null default '{}'::uuid[],
  "id" uuid not null default gen_random_uuid(),
  "texto" text not null
);
alter table public."chat_comunicados" enable row level security;
grant select, insert, update, delete on public."chat_comunicados" to authenticated;
create table public."chat_conversas" (
  "created_at" timestamp with time zone not null default now(),
  "criada_por" uuid,
  "id" uuid not null default gen_random_uuid(),
  "nome" text,
  "par" text,
  "tipo" text not null default 'direta'::text,
  "ultima_em" timestamp with time zone
);
alter table public."chat_conversas" enable row level security;
grant select, insert, update, delete on public."chat_conversas" to authenticated;
create table public."chat_mensagens" (
  "apagada_em" timestamp with time zone,
  "arquivo_mime" text,
  "arquivo_nome" text,
  "arquivo_path" text,
  "arquivo_tamanho" integer,
  "autor_id" uuid,
  "comunicado_id" uuid,
  "conversa_id" uuid not null,
  "created_at" timestamp with time zone not null default now(),
  "duracao_s" integer,
  "editada_em" timestamp with time zone,
  "id" uuid not null default gen_random_uuid(),
  "reacoes" jsonb,
  "resposta_id" uuid,
  "texto" text,
  "tipo" text not null default 'texto'::text
);
alter table public."chat_mensagens" enable row level security;
grant select, insert, update, delete on public."chat_mensagens" to authenticated;
create table public."chat_participantes" (
  "conversa_id" uuid not null,
  "entregue_ate" timestamp with time zone not null default '1970-01-01 00:00:00+00'::timestamp with time zone,
  "entrou_em" timestamp with time zone not null default now(),
  "lida_ate" timestamp with time zone not null default '1970-01-01 00:00:00+00'::timestamp with time zone,
  "perfil_id" uuid not null,
  "silenciada_ate" timestamp with time zone
);
alter table public."chat_participantes" enable row level security;
grant select, insert, update, delete on public."chat_participantes" to authenticated;
create table public."cliente_gravacao_fixa" (
  "antecedencia_dias" smallint not null default 7,
  "ativa" boolean not null default true,
  "atualizado_em" timestamp with time zone not null default now(),
  "atualizado_por" uuid,
  "client_id" uuid not null,
  "dia_mes" smallint,
  "dia_semana" smallint,
  "freq" text not null,
  "hora_fim" time without time zone,
  "hora_inicio" time without time zone
);
alter table public."cliente_gravacao_fixa" enable row level security;
grant select, insert, update, delete on public."cliente_gravacao_fixa" to authenticated;
create table public."cliente_inteligencia" (
  "client_id" uuid not null,
  "created_at" timestamp with time zone not null default now(),
  "descricao" text not null default ''::text,
  "ia_notas" text,
  "icp_caracteristicas" text not null default ''::text,
  "icp_decisor" text not null default ''::text,
  "icp_dores" text not null default ''::text,
  "icp_faturamento" text not null default ''::text,
  "icp_localizacao" text not null default ''::text,
  "icp_necessidades" text not null default ''::text,
  "icp_perfil" text not null default ''::text,
  "icp_porte" text not null default ''::text,
  "icp_segmento" text not null default ''::text,
  "instagram" text not null default ''::text,
  "nicho" text not null default ''::text,
  "observacoes" text not null default ''::text,
  "percepcao" text not null default ''::text,
  "posicionamento" text not null default ''::text,
  "publico_comportamentos" text not null default ''::text,
  "publico_desejos" text not null default ''::text,
  "publico_dores" text not null default ''::text,
  "publico_faixa" text not null default ''::text,
  "publico_interesses" text not null default ''::text,
  "publico_objecoes" text not null default ''::text,
  "publico_observacoes" text not null default ''::text,
  "publico_principal" text not null default ''::text,
  "publico_regiao" text not null default ''::text,
  "puv" text not null default ''::text,
  "site" text not null default ''::text,
  "updated_at" timestamp with time zone not null default now(),
  "voz_caracteristicas" text not null default ''::text,
  "voz_cta" text not null default ''::text,
  "voz_evitar" text not null default ''::text,
  "voz_observacoes" text not null default ''::text,
  "voz_proibidas" text not null default ''::text,
  "voz_tom" text not null default ''::text,
  "voz_usar" text not null default ''::text
);
alter table public."cliente_inteligencia" enable row level security;
grant select, insert, update, delete on public."cliente_inteligencia" to authenticated;
create table public."cliente_marca" (
  "client_id" uuid not null,
  "cores" jsonb not null default '[]'::jsonb,
  "estilo" text not null default ''::text,
  "fonte_texto" text not null default ''::text,
  "fonte_titulo" text not null default ''::text,
  "link" text not null default ''::text,
  "updated_at" timestamp with time zone not null default now()
);
alter table public."cliente_marca" enable row level security;
grant select, insert, update, delete on public."cliente_marca" to authenticated;
create table public."cliente_municipios" (
  "client_id" uuid not null,
  "criado_em" timestamp with time zone not null default now(),
  "criado_por" uuid,
  "municipio_ibge" text not null,
  "origem" text not null default 'manual'::text
);
alter table public."cliente_municipios" enable row level security;
grant select, insert, update, delete on public."cliente_municipios" to authenticated;
create table public."cliente_pedidos" (
  "client_id" uuid not null,
  "created_at" timestamp with time zone not null default now(),
  "descricao" text,
  "id" uuid not null default gen_random_uuid(),
  "kanban_id" uuid,
  "para_quando" date,
  "perfil_id" uuid,
  "situacao" text not null default 'recebido'::text,
  "tipo" text not null default 'outro'::text,
  "titulo" text not null,
  "updated_at" timestamp with time zone not null default now()
);
alter table public."cliente_pedidos" enable row level security;
grant select, insert, update, delete on public."cliente_pedidos" to authenticated;
create table public."cliente_responsaveis" (
  "client_id" uuid not null,
  "funcao" text not null,
  "perfil_id" uuid not null
);
alter table public."cliente_responsaveis" enable row level security;
grant select, insert, update, delete on public."cliente_responsaveis" to authenticated;
create table public."cliente_satisfacao" (
  "client_id" uuid not null,
  "comentario" text,
  "created_at" timestamp with time zone not null default now(),
  "id" uuid not null default gen_random_uuid(),
  "mes" date not null,
  "nota" smallint not null,
  "perfil_id" uuid not null
);
alter table public."cliente_satisfacao" enable row level security;
grant select, insert, update, delete on public."cliente_satisfacao" to authenticated;
create table public."cliente_saude_hist" (
  "client_id" uuid not null,
  "dia" date not null,
  "motivos" text[],
  "pontos" integer not null
);
alter table public."cliente_saude_hist" enable row level security;
grant select, insert, update, delete on public."cliente_saude_hist" to authenticated;
create table public."cliente_segmentos" (
  "client_id" uuid not null,
  "criado_em" timestamp with time zone not null default now(),
  "criado_por" uuid,
  "origem" text not null default 'manual'::text,
  "tema_id" text not null
);
alter table public."cliente_segmentos" enable row level security;
grant select, insert, update, delete on public."cliente_segmentos" to authenticated;
create table public."clientes" (
  "contrato" text not null default 'mensal'::text,
  "created_at" timestamp with time zone not null default now(),
  "deleted_at" timestamp with time zone,
  "id" uuid not null default gen_random_uuid(),
  "is_pinned" boolean not null default false,
  "logo_path" text,
  "logo_url" text,
  "modo" text not null default 'linha'::text,
  "no_site" boolean not null default false,
  "nome" text not null,
  "observacoes" text default ''::text,
  "pacote_ajuste" jsonb,
  "pacote_desde" date,
  "pacote_id" uuid,
  "servico" text default 'ativo'::text,
  "servico_desde" timestamp with time zone,
  "servico_mensagem" text,
  "servico_nota_interna" text,
  "site_ordem" integer not null default 0,
  "teste" boolean not null default false,
  "updated_at" timestamp with time zone not null default now(),
  "whatsapp_grupo" text default ''::text
);
alter table public."clientes" enable row level security;
grant select, insert, update, delete on public."clientes" to authenticated;
create table public."clientes_import_aliases" (
  "alias" text not null,
  "cliente_id" uuid not null,
  "created_at" timestamp with time zone not null default now(),
  "criado_por" uuid,
  "id" uuid not null default gen_random_uuid()
);
alter table public."clientes_import_aliases" enable row level security;
grant select, insert, update, delete on public."clientes_import_aliases" to authenticated;
create table public."clientes_interno" (
  "cidade" text,
  "client_id" uuid not null,
  "cnpj" text,
  "combinado" text,
  "contrato_meses" integer,
  "inicio_servico" date,
  "n7_cliente_id" text,
  "observacoes" text,
  "resp_cargo" text,
  "resp_email" text,
  "resp_nome" text,
  "resp_whatsapp" text,
  "servico_nota_interna" text,
  "updated_at" timestamp with time zone not null default now(),
  "whatsapp_grupo" text
);
alter table public."clientes_interno" enable row level security;
grant select, insert, update, delete on public."clientes_interno" to authenticated;
create table public."cmc_avaliacoes" (
  "created_at" timestamp with time zone not null default now(),
  "depoimento" text not null,
  "email" text,
  "gclid" text,
  "id" uuid not null default gen_random_uuid(),
  "landing_page" text,
  "media_tipo" text,
  "media_url" text,
  "nome" text,
  "nota" integer not null,
  "origem" text,
  "status" text not null default 'recebida'::text,
  "url_params" jsonb,
  "utm_campaign" text,
  "utm_medium" text,
  "utm_source" text,
  "visitor_id" text
);
alter table public."cmc_avaliacoes" enable row level security;
grant select, insert, update, delete on public."cmc_avaliacoes" to authenticated;
create table public."cmc_checkout_leads" (
  "capi_at" timestamp with time zone,
  "capi_resposta" text,
  "capi_status" text,
  "charge_id" text,
  "client_ip" text,
  "client_user_agent" text,
  "cpf_cnpj" text,
  "created_at" timestamp with time zone not null default now(),
  "dados" jsonb,
  "email" text,
  "fbc" text,
  "fbp" text,
  "form" text not null default 'checkout'::text,
  "forma" text,
  "gclid" text,
  "id" uuid not null default gen_random_uuid(),
  "landing_page" text,
  "nome" text,
  "origem" text,
  "paid_at" timestamp with time zone,
  "parcelas" integer,
  "plano_label" text,
  "product_id" text,
  "status" text not null default 'iniciado'::text,
  "status_checked_at" timestamp with time zone,
  "telefone" text,
  "updated_at" timestamp with time zone not null default now(),
  "url_params" jsonb,
  "utm_campaign" text,
  "utm_medium" text,
  "utm_source" text,
  "valor" numeric(12,2),
  "visitor_id" text
);
alter table public."cmc_checkout_leads" enable row level security;
grant select, insert, update, delete on public."cmc_checkout_leads" to authenticated;
create table public."cmc_cron_secret" (
  "id" integer not null default 1,
  "secret" text not null
);
alter table public."cmc_cron_secret" enable row level security;
grant select, insert, update, delete on public."cmc_cron_secret" to authenticated;
create table public."cmc_dashboard_access" (
  "email" text,
  "id" integer not null default 1,
  "senha_hash" text,
  "token" text not null
);
alter table public."cmc_dashboard_access" enable row level security;
grant select, insert, update, delete on public."cmc_dashboard_access" to authenticated;
create table public."cmc_events" (
  "created_at" timestamp with time zone not null default now(),
  "event" text not null,
  "id" bigint not null,
  "page" text,
  "params" jsonb,
  "referrer" text,
  "utm_campaign" text,
  "utm_medium" text,
  "utm_source" text,
  "visitor_id" text
);
alter table public."cmc_events" enable row level security;
grant select, insert, update, delete on public."cmc_events" to authenticated;
create table public."comentarios" (
  "aprovacao_id" uuid not null,
  "autor_id" uuid,
  "autor_nome" text,
  "autor_papel" text,
  "created_at" timestamp with time zone default now(),
  "id" uuid not null default gen_random_uuid(),
  "parte_id" uuid,
  "parte_rotulo" text,
  "resolvido" boolean default false,
  "resolvido_em" timestamp with time zone,
  "resolvido_por" uuid,
  "texto" text not null
);
alter table public."comentarios" enable row level security;
grant select, insert, update, delete on public."comentarios" to authenticated;
create table public."conteudos" (
  "archived_at" timestamp with time zone,
  "canal" text not null default ''::text,
  "client_id" uuid not null,
  "created_at" timestamp with time zone not null default now(),
  "cta" text not null default ''::text,
  "data_postagem" date,
  "deleted_at" timestamp with time zone,
  "direcao" text not null default ''::text,
  "formato_video" text not null default ''::text,
  "headline" text not null default ''::text,
  "id" uuid not null default gen_random_uuid(),
  "ideia_geral" text not null default ''::text,
  "is_pinned" boolean not null default false,
  "legenda" text not null default ''::text,
  "linha_id" uuid,
  "objetivo" text not null default ''::text,
  "observacao_design" text not null default ''::text,
  "oportunidade_id" uuid,
  "pilar_id" uuid,
  "position" integer not null default 0,
  "precisa_capa" boolean,
  "producao_video" text not null default 'gravacao'::text,
  "produto_id" uuid,
  "referencia_link" text not null default ''::text,
  "referencias" text,
  "script_id" uuid,
  "status" text not null default 'Ideia'::text,
  "sub_headline" text not null default ''::text,
  "tema" text not null default ''::text,
  "tipo" text not null default 'Reel'::text,
  "titulo" text not null default ''::text,
  "updated_at" timestamp with time zone not null default now(),
  "visivel_cliente" boolean default false
);
alter table public."conteudos" enable row level security;
grant select, insert, update, delete on public."conteudos" to authenticated;
create table public."creditos_leads" (
  "created_at" timestamp with time zone not null default now(),
  "creditos" integer,
  "email" text,
  "etapa" text not null default 'manual'::text,
  "id" uuid not null default gen_random_uuid(),
  "landing_page" text,
  "liberado_em" timestamp with time zone,
  "nome" text,
  "notas" text,
  "origem_cadastro" text not null default 'manual'::text,
  "pacote" text,
  "pago_em" timestamp with time zone,
  "promo" text not null,
  "status" text not null default 'aguardando'::text,
  "telefone" text,
  "updated_at" timestamp with time zone not null default now(),
  "url_params" jsonb,
  "utm_campaign" text,
  "utm_medium" text,
  "utm_source" text,
  "valor" numeric(12,2),
  "visitor_id" text
);
alter table public."creditos_leads" enable row level security;
grant select, insert, update, delete on public."creditos_leads" to authenticated;
create table public."demandas_edicao" (
  "client_id" uuid not null,
  "codigo" text not null default ''::text,
  "competencia_ano" integer not null,
  "competencia_mes" integer not null,
  "conteudo_id" uuid,
  "created_at" timestamp with time zone not null default now(),
  "criado_por" uuid,
  "deleted_at" timestamp with time zone,
  "editing_status" text not null default 'pendente'::text,
  "entregue_em" timestamp with time zone,
  "enviado_grupo_em" timestamp with time zone,
  "formato_video" text not null default ''::text,
  "gravacao_id" uuid,
  "gravacao_item_id" uuid,
  "id" uuid not null default gen_random_uuid(),
  "import_lote_id" uuid,
  "kanban_id" uuid,
  "link_material" text not null default ''::text,
  "observacoes" text not null default ''::text,
  "origem" text not null default 'manual'::text,
  "pacote" text not null default ''::text,
  "prazo" date,
  "prioridade" text not null default 'normal'::text,
  "prioridade_ordem" double precision,
  "projeto_id" uuid,
  "referencia_link" text not null default ''::text,
  "roteiro_id" uuid,
  "standby_revisar_em" date,
  "titulo" text not null,
  "upado_drive_em" timestamp with time zone,
  "updated_at" timestamp with time zone not null default now(),
  "videomaker_id" uuid
);
alter table public."demandas_edicao" enable row level security;
grant select, insert, update, delete on public."demandas_edicao" to authenticated;
create table public."demandas_edicao_eventos" (
  "ator_id" uuid,
  "ator_nome" text,
  "ator_papel" text,
  "created_at" timestamp with time zone not null default now(),
  "de_status" text,
  "demanda_id" uuid not null,
  "id" uuid not null default gen_random_uuid(),
  "mensagem" text,
  "para_status" text,
  "tipo" text not null
);
alter table public."demandas_edicao_eventos" enable row level security;
grant select, insert, update, delete on public."demandas_edicao_eventos" to authenticated;
create table public."demandas_edicao_import_linhas" (
  "cliente_id" uuid,
  "cliente_nome_planilha" text not null default ''::text,
  "confirmada" boolean not null default false,
  "created_at" timestamp with time zone not null default now(),
  "dados_originais" jsonb not null default '{}'::jsonb,
  "demanda_id" uuid,
  "id" uuid not null default gen_random_uuid(),
  "linha_numero" integer not null,
  "lote_id" uuid not null,
  "problemas" text[] not null default '{}'::text[],
  "resolvida" boolean not null default false
);
alter table public."demandas_edicao_import_linhas" enable row level security;
grant select, insert, update, delete on public."demandas_edicao_import_linhas" to authenticated;
create table public."demandas_edicao_import_lotes" (
  "created_at" timestamp with time zone not null default now(),
  "criado_por" uuid,
  "formato" text not null default 'csv'::text,
  "id" uuid not null default gen_random_uuid(),
  "linhas_erro" integer not null default 0,
  "linhas_ok" integer not null default 0,
  "nome_arquivo" text not null default ''::text,
  "status" text not null default 'processando'::text,
  "total_linhas" integer not null default 0
);
alter table public."demandas_edicao_import_lotes" enable row level security;
grant select, insert, update, delete on public."demandas_edicao_import_lotes" to authenticated;
create table public."demandas_edicao_roteiros" (
  "created_at" timestamp with time zone not null default now(),
  "criado_por" uuid,
  "demanda_id" uuid not null,
  "roteiro_id" uuid not null
);
alter table public."demandas_edicao_roteiros" enable row level security;
grant select, insert, update, delete on public."demandas_edicao_roteiros" to authenticated;
create table public."design_arquivos" (
  "altura" integer,
  "caminho" text not null,
  "caminho_thumb" text,
  "cliente_ajuste" text,
  "cliente_ajuste_canal" text,
  "cliente_ajuste_em" timestamp with time zone,
  "created_at" timestamp with time zone not null default now(),
  "enviado_por" uuid,
  "id" uuid not null default gen_random_uuid(),
  "largura" integer,
  "mime" text,
  "nome_original" text not null,
  "papel" text not null default 'preview'::text,
  "parte_id" uuid,
  "parte_posicao" integer,
  "parte_tipo" text,
  "posicao" integer not null default 0,
  "revisado_em" timestamp with time zone,
  "revisado_por" uuid,
  "revisao" text,
  "revisao_mensagem" text,
  "tamanho_bytes" bigint,
  "versao_id" uuid not null
);
alter table public."design_arquivos" enable row level security;
grant select, insert, update, delete on public."design_arquivos" to authenticated;
create table public."design_deliverables" (
  "briefing_desatualizado" boolean not null default false,
  "client_id" uuid,
  "conteudo_id" uuid,
  "created_at" timestamp with time zone not null default now(),
  "criado_por" uuid,
  "deleted_at" timestamp with time zone,
  "descricao" text not null default ''::text,
  "designer_id" uuid,
  "finalizado_em" timestamp with time zone,
  "id" uuid not null default gen_random_uuid(),
  "kanban_id" uuid,
  "linha_id" uuid,
  "linha_versao_confirmada" integer,
  "origem" text not null default 'linha'::text,
  "prazo" date,
  "prioridade" text not null default 'normal'::text,
  "status" text not null default 'aguardando_producao'::text,
  "tipo" text not null default 'card'::text,
  "titulo" text not null default ''::text,
  "updated_at" timestamp with time zone not null default now(),
  "versao_atual" integer not null default 0
);
alter table public."design_deliverables" enable row level security;
grant select, insert, update, delete on public."design_deliverables" to authenticated;
create table public."design_versoes" (
  "aprovada_em" timestamp with time zone,
  "aprovada_por" uuid,
  "canal_externo" text,
  "created_at" timestamp with time zone not null default now(),
  "deliverable_id" uuid not null,
  "designer_id" uuid,
  "enviada_em" timestamp with time zone,
  "estado" text not null default 'rascunho'::text,
  "id" uuid not null default gen_random_uuid(),
  "numero" integer not null,
  "observacao" text not null default ''::text,
  "updated_at" timestamp with time zone not null default now(),
  "via" text not null default 'upload'::text
);
alter table public."design_versoes" enable row level security;
grant select, insert, update, delete on public."design_versoes" to authenticated;
create table public."drive_conexoes" (
  "access_token" text,
  "conectado_em" timestamp with time zone not null default now(),
  "conectado_por" uuid,
  "conta_email" text,
  "id" uuid not null default gen_random_uuid(),
  "pasta_raiz_id" text,
  "refresh_token" text not null,
  "status" text not null default 'ativa'::text,
  "token_expira_em" timestamp with time zone,
  "ultimo_erro" text
);
alter table public."drive_conexoes" enable row level security;
grant select, insert, update, delete on public."drive_conexoes" to authenticated;
create table public."equipe_aniversarios" (
  "atualizado_em" timestamp with time zone not null default now(),
  "atualizado_por" uuid,
  "dia" smallint,
  "mes" smallint,
  "perfil_id" uuid not null
);
alter table public."equipe_aniversarios" enable row level security;
grant select, insert, update, delete on public."equipe_aniversarios" to authenticated;
create table public."equipe_ausencias" (
  "cancelado_em" timestamp with time zone,
  "created_at" timestamp with time zone not null default now(),
  "criado_por" uuid,
  "fim" date not null,
  "id" uuid not null default gen_random_uuid(),
  "inicio" date not null,
  "nota" text,
  "perfil_id" uuid not null,
  "tipo" text not null
);
alter table public."equipe_ausencias" enable row level security;
grant select, insert, update, delete on public."equipe_ausencias" to authenticated;
create table public."erros_app" (
  "dia" date not null,
  "id" uuid not null default gen_random_uuid(),
  "mensagem" text not null,
  "origem" text,
  "perfil_id" uuid,
  "plataforma" text,
  "primeiro_em" timestamp with time zone not null default now(),
  "tela" text,
  "ultimo_em" timestamp with time zone not null default now(),
  "versao" text,
  "vezes" integer not null default 1
);
alter table public."erros_app" enable row level security;
grant select, insert, update, delete on public."erros_app" to authenticated;
create table public."eventos_dominio" (
  "alvo_id" uuid,
  "alvo_tipo" text,
  "aprovacao_id" uuid,
  "ator_id" uuid,
  "ator_nome" text,
  "ator_papel" text,
  "chave" text not null,
  "client_id" uuid,
  "created_at" timestamp with time zone not null default now(),
  "erro" text,
  "id" uuid not null default gen_random_uuid(),
  "payload" jsonb not null default '{}'::jsonb,
  "processado_em" timestamp with time zone,
  "tentativas" integer not null default 0,
  "tipo" text not null,
  "versao" integer
);
alter table public."eventos_dominio" enable row level security;
grant select, insert, update, delete on public."eventos_dominio" to authenticated;
create table public."frames" (
  "content_id" uuid not null,
  "created_at" timestamp with time zone not null default now(),
  "direcao_visual" text not null default ''::text,
  "id" uuid not null default gen_random_uuid(),
  "position" integer not null default 0,
  "texto" text not null default ''::text,
  "updated_at" timestamp with time zone not null default now()
);
alter table public."frames" enable row level security;
grant select, insert, update, delete on public."frames" to authenticated;
create table public."funcao_acoes" (
  "acao" text not null,
  "alterado_em" timestamp with time zone not null default now(),
  "alterado_por" uuid,
  "funcao" text not null,
  "permitido" boolean not null
);
alter table public."funcao_acoes" enable row level security;
grant select, insert, update, delete on public."funcao_acoes" to authenticated;
create table public."funcao_modulos" (
  "funcao" text not null,
  "modulo" text not null,
  "nivel" text not null default 'total'::text
);
alter table public."funcao_modulos" enable row level security;
grant select, insert, update, delete on public."funcao_modulos" to authenticated;
create table public."funcoes_personalizadas" (
  "base" text not null,
  "created_at" timestamp with time zone not null default now(),
  "criado_por" uuid,
  "descricao" text,
  "id" text not null,
  "rotulo" text not null,
  "updated_at" timestamp with time zone not null default now()
);
alter table public."funcoes_personalizadas" enable row level security;
grant select, insert, update, delete on public."funcoes_personalizadas" to authenticated;
create table public."gravacao_historico" (
  "ator_id" uuid,
  "ator_nome" text,
  "criado_em" timestamp with time zone not null default now(),
  "dados" jsonb not null default '{}'::jsonb,
  "gravacao_id" uuid not null,
  "id" uuid not null default gen_random_uuid(),
  "tipo" text not null
);
alter table public."gravacao_historico" enable row level security;
grant select, insert, update, delete on public."gravacao_historico" to authenticated;
create table public."gravacao_itens" (
  "conteudo_id" uuid,
  "criado_em" timestamp with time zone not null default now(),
  "criado_por" uuid,
  "gravacao_id" uuid not null,
  "gravado" boolean not null default false,
  "gravado_em" timestamp with time zone,
  "gravado_por" uuid,
  "id" uuid not null default gen_random_uuid(),
  "observacao" text,
  "position" integer not null default 0,
  "removido_em" timestamp with time zone,
  "removido_por" uuid,
  "roteiro_id" uuid,
  "tipo" text not null,
  "titulo" text,
  "url" text
);
alter table public."gravacao_itens" enable row level security;
grant select, insert, update, delete on public."gravacao_itens" to authenticated;
create table public."gravacoes" (
  "archived_at" timestamp with time zone,
  "client_id" uuid not null,
  "competencia_ano" smallint,
  "competencia_mes" smallint,
  "concluida_em" timestamp with time zone,
  "concluida_por" uuid,
  "cover_style" text not null default 'gradient'::text,
  "created_at" timestamp with time zone not null default now(),
  "data_gravacao" date,
  "deleted_at" timestamp with time zone,
  "gravada_em" timestamp with time zone,
  "hora_fim" time without time zone,
  "hora_inicio" time without time zone,
  "id" uuid not null default gen_random_uuid(),
  "is_pinned" boolean not null default false,
  "local" text not null default ''::text,
  "nome" text not null,
  "observacoes" text not null default ''::text,
  "pelo_cliente" boolean not null default false,
  "projeto_id" uuid,
  "responsavel" text not null default ''::text,
  "situacao" text default 'Pendente'::text,
  "status" text not null default 'Rascunho'::text,
  "updated_at" timestamp with time zone not null default now(),
  "videomaker" text not null default ''::text,
  "videomaker_id" uuid,
  "videomakers_extra" uuid[] not null default '{}'::uuid[],
  "visivel_cliente" boolean default false,
  "visivel_cliente_em" timestamp with time zone
);
alter table public."gravacoes" enable row level security;
grant select, insert, update, delete on public."gravacoes" to authenticated;
create table public."gravacoes_demandas_seq" (
  "gravacao_id" uuid not null,
  "ultimo_numero" integer not null default 0,
  "updated_at" timestamp with time zone not null default now()
);
alter table public."gravacoes_demandas_seq" enable row level security;
grant select, insert, update, delete on public."gravacoes_demandas_seq" to authenticated;
create table public."gravacoes_ocorrencias" (
  "atual" boolean not null default true,
  "atualizado_em" timestamp with time zone not null default now(),
  "criado_em" timestamp with time zone not null default now(),
  "criado_por" uuid,
  "erro_sincronizacao" text,
  "evento_id" uuid,
  "fim" timestamp with time zone,
  "gravacao_id" uuid not null,
  "id" uuid not null default gen_random_uuid(),
  "inicio" timestamp with time zone not null,
  "motivo_cancelamento" text,
  "ocorrencia_anterior_id" uuid,
  "sem_horario" boolean not null default false,
  "status" text not null default 'marcada'::text
);
alter table public."gravacoes_ocorrencias" enable row level security;
grant select, insert, update, delete on public."gravacoes_ocorrencias" to authenticated;
create table public."ia_conversas" (
  "cliente_id" uuid,
  "created_at" timestamp with time zone not null default now(),
  "id" uuid not null default gen_random_uuid(),
  "perfil_id" uuid not null,
  "titulo" text not null default 'Nova conversa'::text,
  "updated_at" timestamp with time zone not null default now()
);
alter table public."ia_conversas" enable row level security;
grant select, insert, update, delete on public."ia_conversas" to authenticated;
create table public."ia_mensagens" (
  "acoes" jsonb,
  "conversa_id" uuid not null,
  "created_at" timestamp with time zone not null default now(),
  "id" uuid not null default gen_random_uuid(),
  "papel" text not null,
  "texto" text not null
);
alter table public."ia_mensagens" enable row level security;
grant select, insert, update, delete on public."ia_mensagens" to authenticated;
create table public."ia_uso" (
  "acao" text not null,
  "created_at" timestamp with time zone not null default now(),
  "custo" numeric,
  "duracao_ms" integer,
  "entidade_id" uuid,
  "entidade_tipo" text,
  "erro_categoria" text,
  "houve_fallback" boolean not null default false,
  "id" uuid not null default gen_random_uuid(),
  "modelo" text,
  "perfil_id" uuid not null,
  "provedor" text,
  "recurso" text not null,
  "status" text not null default 'andamento'::text,
  "tamanho_entrada" integer,
  "tamanho_saida" integer,
  "tentativas" jsonb not null default '[]'::jsonb,
  "tokens_entrada" integer,
  "tokens_saida" integer
);
alter table public."ia_uso" enable row level security;
grant select, insert, update, delete on public."ia_uso" to authenticated;
create table public."ideias" (
  "client_id" uuid not null,
  "content_id" uuid,
  "created_at" timestamp with time zone not null default now(),
  "deleted_at" timestamp with time zone,
  "formato" text not null default ''::text,
  "id" uuid not null default gen_random_uuid(),
  "objetivo" text not null default ''::text,
  "observacoes" text not null default ''::text,
  "pilar" text not null default ''::text,
  "status" text not null default 'Ideia'::text,
  "titulo" text not null default ''::text,
  "updated_at" timestamp with time zone not null default now()
);
alter table public."ideias" enable row level security;
grant select, insert, update, delete on public."ideias" to authenticated;
create table public."jogo_pontos" (
  "created_at" timestamp with time zone not null default now(),
  "id" uuid not null default gen_random_uuid(),
  "jogo" text not null default 'corta'::text,
  "perfil_id" uuid not null,
  "pontos" integer not null
);
alter table public."jogo_pontos" enable row level security;
grant select, insert, update, delete on public."jogo_pontos" to authenticated;
create table public."kanban_comentarios" (
  "autor_id" uuid,
  "autor_nome" text,
  "created_at" timestamp with time zone default now(),
  "demanda_id" uuid not null,
  "id" uuid not null default gen_random_uuid(),
  "resolvido_em" timestamp with time zone,
  "texto" text not null
);
alter table public."kanban_comentarios" enable row level security;
grant select, insert, update, delete on public."kanban_comentarios" to authenticated;
create table public."kanban_demandas" (
  "aprovacao_id" uuid,
  "aprovacao_situacao" text,
  "arquivada_em" timestamp with time zone,
  "automacao_travada" boolean not null default false,
  "aviso" text,
  "client_id" uuid,
  "coluna" text not null default 'a_fazer'::text,
  "concluida_em" timestamp with time zone,
  "created_at" timestamp with time zone default now(),
  "criado_por" uuid,
  "deleted_at" timestamp with time zone,
  "descricao" text,
  "id" uuid not null default gen_random_uuid(),
  "origem_evento" text,
  "posicao" double precision not null default 1000,
  "prazo" date,
  "prioridade" text default 'normal'::text,
  "referencias" text,
  "responsavel_id" uuid,
  "tipo" text default 'producao'::text,
  "tipo_vinculo" text,
  "titulo" text not null,
  "updated_at" timestamp with time zone default now(),
  "vinculo_id" uuid
);
alter table public."kanban_demandas" enable row level security;
grant select, insert, update, delete on public."kanban_demandas" to authenticated;
create table public."kanban_historico" (
  "autor_id" uuid,
  "autor_nome" text,
  "campo" text default 'coluna'::text,
  "created_at" timestamp with time zone default now(),
  "de" text,
  "demanda_id" uuid not null,
  "id" uuid not null default gen_random_uuid(),
  "para" text
);
alter table public."kanban_historico" enable row level security;
grant select, insert, update, delete on public."kanban_historico" to authenticated;
create table public."legenda_termos" (
  "client_id" uuid,
  "created_at" timestamp with time zone not null default now(),
  "criado_por" uuid,
  "id" uuid not null default gen_random_uuid(),
  "removido_em" timestamp with time zone,
  "termo" text not null
);
alter table public."legenda_termos" enable row level security;
grant select, insert, update, delete on public."legenda_termos" to authenticated;
create table public."legendas" (
  "alteradas" integer not null default 0,
  "client_id" uuid,
  "corrigido" text not null,
  "created_at" timestamp with time zone not null default now(),
  "criado_por" uuid,
  "deleted_at" timestamp with time zone,
  "demanda_id" uuid,
  "id" uuid not null default gen_random_uuid(),
  "nome_arquivo" text not null default 'legenda.srt'::text,
  "original" text not null,
  "total" integer not null default 0
);
alter table public."legendas" enable row level security;
grant select, insert, update, delete on public."legendas" to authenticated;
create table public."linha_ref_uso" (
  "conteudo_id" uuid,
  "decidido_em" timestamp with time zone not null default now(),
  "decidido_por" uuid,
  "id" uuid not null default gen_random_uuid(),
  "linha_id" uuid not null,
  "link" text not null,
  "uso" text not null
);
alter table public."linha_ref_uso" enable row level security;
grant select, insert, update, delete on public."linha_ref_uso" to authenticated;
create table public."linha_versoes" (
  "concluida_em" timestamp with time zone not null default now(),
  "concluida_por" uuid,
  "created_at" timestamp with time zone not null default now(),
  "id" uuid not null default gen_random_uuid(),
  "linha_id" uuid not null,
  "responsavel_design_id" uuid,
  "snapshot" jsonb not null default '{}'::jsonb,
  "versao" integer not null
);
alter table public."linha_versoes" enable row level security;
grant select, insert, update, delete on public."linha_versoes" to authenticated;
create table public."linhas_editoriais" (
  "ano" integer not null,
  "archived_at" timestamp with time zone,
  "canais" text not null default ''::text,
  "client_id" uuid not null,
  "concluida_em" timestamp with time zone,
  "concluida_por" uuid,
  "created_at" timestamp with time zone not null default now(),
  "deleted_at" timestamp with time zone,
  "finalizada_em" timestamp with time zone,
  "id" uuid not null default gen_random_uuid(),
  "is_pinned" boolean not null default false,
  "mes" integer not null,
  "meta_conteudos" integer,
  "nome" text not null default ''::text,
  "objetivo" text not null default ''::text,
  "objetivo_detalhe" text not null default ''::text,
  "onboarding_id" uuid,
  "percepcao" text not null default ''::text,
  "periodo_fim" date,
  "periodo_inicio" date,
  "posicionamento" text not null default ''::text,
  "puv" text not null default ''::text,
  "referencias" text,
  "status" text not null default 'Em criação'::text,
  "tom_voz" text not null default ''::text,
  "updated_at" timestamp with time zone not null default now(),
  "versao_design" integer not null default 0,
  "visivel_cliente" boolean default false
);
alter table public."linhas_editoriais" enable row level security;
grant select, insert, update, delete on public."linhas_editoriais" to authenticated;
create table public."modulos" (
  "id" text not null,
  "ordem" integer not null default 0,
  "rotulo" text not null
);
alter table public."modulos" enable row level security;
grant select, insert, update, delete on public."modulos" to authenticated;
create table public."municipios" (
  "atualizado_em" timestamp with time zone not null default now(),
  "ibge" text not null,
  "nome" text not null,
  "uf" text not null
);
alter table public."municipios" enable row level security;
grant select, insert, update, delete on public."municipios" to authenticated;
create table public."notificacoes" (
  "client_id" uuid,
  "created_at" timestamp with time zone not null default now(),
  "dados" jsonb not null default '{}'::jsonb,
  "destinatario_id" uuid not null,
  "evento_id" uuid not null,
  "id" uuid not null default gen_random_uuid(),
  "lida_em" timestamp with time zone,
  "link" text,
  "mensagem" text,
  "push_em" timestamp with time zone,
  "push_info" jsonb,
  "push_status" text,
  "tipo" text not null,
  "titulo" text not null
);
alter table public."notificacoes" enable row level security;
grant select, insert, update, delete on public."notificacoes" to authenticated;
create table public."onboardings" (
  "ano" integer not null,
  "archived_at" timestamp with time zone,
  "campanhas" text not null default ''::text,
  "client_id" uuid not null,
  "created_at" timestamp with time zone not null default now(),
  "datas" text not null default ''::text,
  "deleted_at" timestamp with time zone,
  "evitar" text not null default ''::text,
  "id" uuid not null default gen_random_uuid(),
  "mes" integer not null,
  "novidades" text not null default ''::text,
  "objetivo" text not null default ''::text,
  "obrigatorios" text not null default ''::text,
  "observacoes" text not null default ''::text,
  "ofertas" text not null default ''::text,
  "pedidos" text not null default ''::text,
  "prioritarios" text not null default ''::text,
  "quantidade" integer,
  "updated_at" timestamp with time zone not null default now()
);
alter table public."onboardings" enable row level security;
grant select, insert, update, delete on public."onboardings" to authenticated;
create table public."operacoes_marcas" (
  "ano" integer not null,
  "atualizado_em" timestamp with time zone not null default now(),
  "atualizado_por" uuid,
  "cliente_id" uuid not null,
  "coluna" text not null,
  "mes" integer not null,
  "nota" text,
  "status" text
);
alter table public."operacoes_marcas" enable row level security;
grant select, insert, update, delete on public."operacoes_marcas" to authenticated;
create table public."oportunidade_cliente_ajustes" (
  "client_id" uuid not null,
  "decisao" text not null,
  "em" timestamp with time zone not null default now(),
  "oportunidade_id" uuid not null,
  "por" uuid
);
alter table public."oportunidade_cliente_ajustes" enable row level security;
grant select, insert, update, delete on public."oportunidade_cliente_ajustes" to authenticated;
create table public."oportunidade_datas" (
  "data" date not null,
  "data_fim" date,
  "fonte_id" text,
  "oportunidade_id" uuid not null
);
alter table public."oportunidade_datas" enable row level security;
grant select, insert, update, delete on public."oportunidade_datas" to authenticated;
create table public."oportunidade_fontes" (
  "ativo" boolean not null default true,
  "atualizados_ultimo" integer,
  "autoridade" text not null,
  "criados_ultimo" integer,
  "descricao" text,
  "erro" text,
  "frequencia_dias" integer not null default 7,
  "id" text not null,
  "itens_referencia" integer,
  "itens_ultimo" integer,
  "metodo" text not null,
  "nome" text not null,
  "status" text not null default 'nunca'::text,
  "ultima_tentativa" timestamp with time zone,
  "ultimo_sucesso" timestamp with time zone,
  "url" text
);
alter table public."oportunidade_fontes" enable row level security;
grant select, insert, update, delete on public."oportunidade_fontes" to authenticated;
create table public."oportunidade_linhas" (
  "criado_em" timestamp with time zone not null default now(),
  "criado_por" uuid,
  "data_ocorrencia" date,
  "linha_id" uuid not null,
  "observacao" text,
  "oportunidade_id" uuid not null
);
alter table public."oportunidade_linhas" enable row level security;
grant select, insert, update, delete on public."oportunidade_linhas" to authenticated;
create table public."oportunidade_provas" (
  "ativo" boolean not null default true,
  "detalhe" text,
  "fonte_id" text not null,
  "id" uuid not null default gen_random_uuid(),
  "oportunidade_id" uuid not null,
  "referencia" text not null,
  "titulo_na_fonte" text,
  "url" text,
  "visto_em" timestamp with time zone not null default now()
);
alter table public."oportunidade_provas" enable row level security;
grant select, insert, update, delete on public."oportunidade_provas" to authenticated;
create table public."oportunidade_sync_execucoes" (
  "atualizados" integer,
  "buscados" integer,
  "criados" integer,
  "disparo" text,
  "erro" text,
  "fonte_id" text not null,
  "id" bigint not null,
  "iniciado_em" timestamp with time zone not null default now(),
  "para_revisao" integer,
  "status" text not null,
  "terminado_em" timestamp with time zone,
  "vinculados" integer
);
alter table public."oportunidade_sync_execucoes" enable row level security;
grant select, insert, update, delete on public."oportunidade_sync_execucoes" to authenticated;
create table public."oportunidades" (
  "abrangencia" text not null default 'nacional'::text,
  "aliases" text[] not null default '{}'::text[],
  "ativo" boolean not null default true,
  "atualizado_em" timestamp with time zone not null default now(),
  "categorias" text[] not null default '{}'::text[],
  "chave" text not null,
  "confiabilidade" text not null default 'pendente'::text,
  "criado_em" timestamp with time zone not null default now(),
  "descricao" text,
  "dia" integer,
  "duracao_dias" integer not null default 1,
  "geral" boolean not null default false,
  "id" uuid not null default gen_random_uuid(),
  "mes" integer,
  "municipio" text,
  "municipio_ibge" text,
  "natureza" text not null default 'comemorativa'::text,
  "nome" text not null,
  "possivel_duplicata_de" uuid,
  "regra" text,
  "revisao" text not null default 'ok'::text,
  "sincronizado_em" timestamp with time zone,
  "tags" text[] not null default '{}'::text[],
  "tipo_data" text not null,
  "uf" text,
  "verificado_em" timestamp with time zone
);
alter table public."oportunidades" enable row level security;
grant select, insert, update, delete on public."oportunidades" to authenticated;
create table public."pacotes_producao" (
  "arquivado_em" timestamp with time zone,
  "created_at" timestamp with time zone not null default now(),
  "criado_por" uuid,
  "descricao" text not null default ''::text,
  "dias_semana" integer[] not null default '{1,2,3,4,5}'::integer[],
  "id" uuid not null default gen_random_uuid(),
  "itens" jsonb not null default '[]'::jsonb,
  "nome" text not null,
  "updated_at" timestamp with time zone not null default now()
);
alter table public."pacotes_producao" enable row level security;
grant select, insert, update, delete on public."pacotes_producao" to authenticated;
create table public."perfil_acoes" (
  "acao" text not null,
  "alterado_em" timestamp with time zone not null default now(),
  "alterado_por" uuid,
  "efeito" text not null,
  "perfil_id" uuid not null
);
alter table public."perfil_acoes" enable row level security;
grant select, insert, update, delete on public."perfil_acoes" to authenticated;
create table public."perfil_clientes" (
  "client_id" uuid not null,
  "convidado_por" uuid,
  "created_at" timestamp with time zone default now(),
  "id" uuid not null default gen_random_uuid(),
  "papel" text not null default 'gestor'::text,
  "perfil_id" uuid not null
);
alter table public."perfil_clientes" enable row level security;
grant select, insert, update, delete on public."perfil_clientes" to authenticated;
create table public."perfil_funcoes_secundarias" (
  "alterado_em" timestamp with time zone not null default now(),
  "alterado_por" uuid,
  "funcao" text not null,
  "nivel_max" text not null default 'editar'::text,
  "perfil_id" uuid not null
);
alter table public."perfil_funcoes_secundarias" enable row level security;
grant select, insert, update, delete on public."perfil_funcoes_secundarias" to authenticated;
create table public."perfil_modulos" (
  "alterado_em" timestamp with time zone not null default now(),
  "alterado_por" uuid,
  "efeito" text not null,
  "modulo" text not null,
  "nivel" text,
  "perfil_id" uuid not null
);
alter table public."perfil_modulos" enable row level security;
grant select, insert, update, delete on public."perfil_modulos" to authenticated;
create table public."perfis" (
  "avatar_em" timestamp with time zone,
  "avatar_url" text,
  "created_at" timestamp with time zone default now(),
  "criado_por" uuid,
  "eh_admin" boolean not null default false,
  "email_resumo" text,
  "estado" text not null default 'ativa'::text,
  "financeiro" boolean not null default false,
  "funcao" text,
  "funcao_personalizada" text,
  "funcoes_adicionais" text[] not null default '{}'::text[],
  "id" uuid not null,
  "last_login_at" timestamp with time zone,
  "last_seen_at" timestamp with time zone,
  "nome" text not null,
  "papel" text not null default 'cliente'::text,
  "parceiro" boolean not null default false,
  "pode_aprovar" boolean default false,
  "preferencias" jsonb not null default '{}'::jsonb,
  "senha_provisoria" boolean not null default false,
  "status_em" timestamp with time zone,
  "status_presenca" text not null default 'disponivel'::text,
  "status_recado" text,
  "superadmin" text,
  "ultimo_acesso" timestamp with time zone,
  "updated_at" timestamp with time zone default now(),
  "username" text not null
);
alter table public."perfis" enable row level security;
grant select, insert, update, delete on public."perfis" to authenticated;
create table public."perfis_email" (
  "atualizado_em" timestamp with time zone not null default now(),
  "email" text not null,
  "perfil_id" uuid not null
);
alter table public."perfis_email" enable row level security;
grant select, insert, update, delete on public."perfis_email" to authenticated;
create table public."perfis_funcoes_extra" (
  "created_at" timestamp with time zone not null default now(),
  "criado_por" uuid,
  "funcao" text not null,
  "id" uuid not null default gen_random_uuid(),
  "perfil_id" uuid not null
);
alter table public."perfis_funcoes_extra" enable row level security;
grant select, insert, update, delete on public."perfis_funcoes_extra" to authenticated;
create table public."pilares" (
  "created_at" timestamp with time zone not null default now(),
  "funil" text not null default 'Topo'::text,
  "id" uuid not null default gen_random_uuid(),
  "linha_id" uuid not null,
  "nome" text not null default ''::text,
  "objetivo" text not null default ''::text,
  "observacoes" text not null default ''::text,
  "percentual" numeric(5,2) not null default 0,
  "position" integer not null default 0,
  "updated_at" timestamp with time zone not null default now()
);
alter table public."pilares" enable row level security;
grant select, insert, update, delete on public."pilares" to authenticated;
create table public."ponte_usados" (
  "jti" uuid not null,
  "perfil_id" uuid,
  "usado_em" timestamp with time zone not null default now()
);
alter table public."ponte_usados" enable row level security;
grant select, insert, update, delete on public."ponte_usados" to authenticated;
create table public."produtos" (
  "beneficios" text not null default ''::text,
  "client_id" uuid not null,
  "created_at" timestamp with time zone not null default now(),
  "cta" text not null default ''::text,
  "deleted_at" timestamp with time zone,
  "descricao" text not null default ''::text,
  "diferenciais" text not null default ''::text,
  "id" uuid not null default gen_random_uuid(),
  "nome" text not null default ''::text,
  "objecoes" text not null default ''::text,
  "observacoes" text not null default ''::text,
  "position" integer not null default 0,
  "preco" text not null default ''::text,
  "publico" text not null default ''::text,
  "updated_at" timestamp with time zone not null default now()
);
alter table public."produtos" enable row level security;
grant select, insert, update, delete on public."produtos" to authenticated;
create table public."projetos_avulsos" (
  "cancelado_em" timestamp with time zone,
  "client_id" uuid not null,
  "created_at" timestamp with time zone not null default now(),
  "criado_por" uuid,
  "deleted_at" timestamp with time zone,
  "drive_link" text not null default ''::text,
  "entregue_em" timestamp with time zone,
  "etapa" text not null,
  "gravacao_id" uuid,
  "id" uuid not null default gen_random_uuid(),
  "material_recebido_em" timestamp with time zone,
  "nome" text not null,
  "observacoes" text not null default ''::text,
  "prazo" date,
  "qtd_videos" integer not null default 1,
  "roteiro_aprovado_em" timestamp with time zone,
  "tipo" text not null,
  "ultimo_lembrete_em" timestamp with time zone,
  "updated_at" timestamp with time zone not null default now(),
  "videomaker_id" uuid
);
alter table public."projetos_avulsos" enable row level security;
grant select, insert, update, delete on public."projetos_avulsos" to authenticated;
create table public."promo1010_dashboard_access" (
  "id" integer not null default 1,
  "token" text not null
);
alter table public."promo1010_dashboard_access" enable row level security;
grant select, insert, update, delete on public."promo1010_dashboard_access" to authenticated;
create table public."promo1010_leads" (
  "attribution" jsonb,
  "contact_key" text,
  "created_at" timestamp with time zone not null default now(),
  "email" text,
  "gclid" text,
  "id" uuid not null default gen_random_uuid(),
  "landing_page" text,
  "name" text,
  "origem" text,
  "phone" text,
  "stage" text not null,
  "status" text not null default 'completo'::text,
  "url_params" jsonb,
  "utm_campaign" text,
  "utm_medium" text,
  "utm_source" text,
  "visitor_id" text
);
alter table public."promo1010_leads" enable row level security;
grant select, insert, update, delete on public."promo1010_leads" to authenticated;
create table public."promo1010_visits" (
  "created_at" timestamp with time zone not null default now(),
  "id" uuid not null default gen_random_uuid(),
  "landing_page" text,
  "origem" text,
  "stage" text not null,
  "url_params" jsonb,
  "utm_campaign" text,
  "utm_medium" text,
  "utm_source" text,
  "visitor_id" text
);
alter table public."promo1010_visits" enable row level security;
grant select, insert, update, delete on public."promo1010_visits" to authenticated;
create table public."provas" (
  "client_id" uuid not null,
  "created_at" timestamp with time zone not null default now(),
  "deleted_at" timestamp with time zone,
  "descricao" text not null default ''::text,
  "id" uuid not null default gen_random_uuid(),
  "numero" text not null default ''::text,
  "observacoes" text not null default ''::text,
  "position" integer not null default 0,
  "tipo" text not null default 'Case'::text,
  "titulo" text not null default ''::text,
  "updated_at" timestamp with time zone not null default now()
);
alter table public."provas" enable row level security;
grant select, insert, update, delete on public."provas" to authenticated;
create table public."push_subscricoes" (
  "auth" text not null,
  "created_at" timestamp with time zone not null default now(),
  "endpoint" text not null,
  "id" uuid not null default gen_random_uuid(),
  "p256dh" text not null,
  "perfil_id" uuid not null,
  "user_agent" text
);
alter table public."push_subscricoes" enable row level security;
grant select, insert, update, delete on public."push_subscricoes" to authenticated;
create table public."roteiros" (
  "archived_at" timestamp with time zone,
  "client_id" uuid,
  "content_id" uuid,
  "created_at" timestamp with time zone not null default now(),
  "deleted_at" timestamp with time zone,
  "escala" numeric(4,2) not null default 1.00,
  "escala_automatica" boolean not null default true,
  "formato" text not null default ''::text,
  "funil" text not null default ''::text,
  "id" uuid not null default gen_random_uuid(),
  "is_pinned" boolean not null default false,
  "nota_interna" text not null default ''::text,
  "objetivo" text not null default ''::text,
  "observacao_gravacao" text not null default ''::text,
  "pilar" text not null default ''::text,
  "position" integer not null default 0,
  "recording_session_id" uuid,
  "status" text not null default 'Em criação'::text,
  "tema" text not null default ''::text,
  "titulo" text not null default ''::text,
  "updated_at" timestamp with time zone not null default now()
);
alter table public."roteiros" enable row level security;
grant select, insert, update, delete on public."roteiros" to authenticated;
create table public."seguranca_2fa" (
  "atualizado_em" timestamp with time zone not null default now(),
  "email" text,
  "email_recuperacao" text,
  "ligado_em" timestamp with time zone,
  "metodo" text,
  "perfil_id" uuid not null,
  "totp_pendente" text,
  "totp_segredo" text
);
alter table public."seguranca_2fa" enable row level security;
grant select, insert, update, delete on public."seguranca_2fa" to authenticated;
create table public."seguranca_aparelhos" (
  "created_at" timestamp with time zone not null default now(),
  "descricao" text,
  "expira_em" timestamp with time zone not null,
  "id" uuid not null default gen_random_uuid(),
  "perfil_id" uuid not null,
  "revogado" boolean not null default false,
  "token_hash" text not null
);
alter table public."seguranca_aparelhos" enable row level security;
grant select, insert, update, delete on public."seguranca_aparelhos" to authenticated;
create table public."seguranca_codigos" (
  "alvo" uuid,
  "aprovado_em" timestamp with time zone,
  "codigo_hash" text,
  "created_at" timestamp with time zone not null default now(),
  "email" text,
  "envios" integer not null default 1,
  "expira_em" timestamp with time zone not null,
  "finalidade" text not null,
  "id" uuid not null default gen_random_uuid(),
  "link_hash" text,
  "metodo" text,
  "perfil_id" uuid not null,
  "refresh_token" text,
  "tentativas" integer not null default 0,
  "usado" boolean not null default false
);
alter table public."seguranca_codigos" enable row level security;
grant select, insert, update, delete on public."seguranca_codigos" to authenticated;
create table public."servico_historico" (
  "autor_id" uuid,
  "client_id" uuid not null,
  "created_at" timestamp with time zone default now(),
  "de" text,
  "id" uuid not null default gen_random_uuid(),
  "mensagem_publica" text,
  "nota_interna" text,
  "para" text
);
alter table public."servico_historico" enable row level security;
grant select, insert, update, delete on public."servico_historico" to authenticated;
create table public."sistema_config" (
  "atualizado_em" timestamp with time zone not null default now(),
  "atualizado_por" uuid,
  "chave" text not null,
  "valor" jsonb not null
);
alter table public."sistema_config" enable row level security;
grant select, insert, update, delete on public."sistema_config" to authenticated;
create table public."site_agendamentos" (
  "atualizado_em" timestamp with time zone,
  "created_at" timestamp with time zone not null default now(),
  "fim" timestamp with time zone not null,
  "id" uuid not null default gen_random_uuid(),
  "inicio" timestamp with time zone not null,
  "lead_id" uuid,
  "status" text not null default 'marcado'::text
);
alter table public."site_agendamentos" enable row level security;
grant select, insert, update, delete on public."site_agendamentos" to authenticated;
create table public."site_api_chaves" (
  "created_at" timestamp with time zone not null default now(),
  "criado_por" uuid,
  "id" uuid not null default gen_random_uuid(),
  "nome" text not null,
  "prefixo" text not null,
  "resumo" text not null,
  "revogada_em" timestamp with time zone,
  "ultimo_uso" timestamp with time zone,
  "usos" integer not null default 0
);
alter table public."site_api_chaves" enable row level security;
grant select, insert, update, delete on public."site_api_chaves" to authenticated;
create table public."site_config" (
  "atualizado_em" timestamp with time zone not null default now(),
  "atualizado_por" uuid,
  "dados" jsonb not null default '{}'::jsonb,
  "id" integer not null default 1
);
alter table public."site_config" enable row level security;
grant select, insert, update, delete on public."site_config" to authenticated;
create table public."site_eventos" (
  "created_at" timestamp with time zone not null default now(),
  "dispositivo" text,
  "id" bigint not null,
  "origem" jsonb not null default '{}'::jsonb,
  "pagina" text,
  "sessao" text not null,
  "tipo" text not null
);
alter table public."site_eventos" enable row level security;
grant select, insert, update, delete on public."site_eventos" to authenticated;
create table public."site_itens" (
  "avatar_url" text,
  "capa_url" text,
  "cargo_perfil" boolean not null default false,
  "categoria" text,
  "cliente_arroba" text,
  "cliente_nome" text,
  "comentarios" text,
  "created_at" timestamp with time zone not null default now(),
  "criado_por" uuid,
  "curtidas" text,
  "destaque" boolean not null default false,
  "foto_perfil" boolean not null default false,
  "icone" text,
  "id" uuid not null default gen_random_uuid(),
  "link" text,
  "ordem" integer not null default 0,
  "perfil_id" uuid,
  "publicado" boolean not null default true,
  "resultado" text,
  "texto" text,
  "tipo" text not null,
  "titulo" text,
  "updated_at" timestamp with time zone not null default now(),
  "video_url" text,
  "visualizacoes" text
);
alter table public."site_itens" enable row level security;
grant select, insert, update, delete on public."site_itens" to authenticated;
create table public."site_leads" (
  "alertado_em" timestamp with time zone,
  "atualizado_em" timestamp with time zone,
  "cidade" text,
  "created_at" timestamp with time zone not null default now(),
  "empresa" text,
  "id" uuid not null default gen_random_uuid(),
  "interesse" text,
  "mensagem" text,
  "nome" text not null,
  "notas" text,
  "origem" jsonb not null default '{}'::jsonb,
  "status" text not null default 'novo'::text,
  "whatsapp" text not null
);
alter table public."site_leads" enable row level security;
grant select, insert, update, delete on public."site_leads" to authenticated;
create table public."slides" (
  "content_id" uuid not null,
  "created_at" timestamp with time zone not null default now(),
  "direcao_visual" text not null default ''::text,
  "id" uuid not null default gen_random_uuid(),
  "position" integer not null default 0,
  "texto" text not null default ''::text,
  "titulo" text not null default ''::text,
  "updated_at" timestamp with time zone not null default now()
);
alter table public."slides" enable row level security;
grant select, insert, update, delete on public."slides" to authenticated;
create table public."status_itens" (
  "canal" text,
  "content_id" uuid,
  "created_at" timestamp with time zone default now(),
  "data" date,
  "data_postagem" date,
  "deleted_at" timestamp with time zone,
  "etapa" text default 'Produção'::text,
  "formato" text,
  "id" uuid not null default gen_random_uuid(),
  "observacao" text,
  "origem" text default 'manual'::text,
  "position" integer default 0,
  "recording_id" uuid,
  "report_id" uuid not null,
  "script_id" uuid,
  "situacao" text default 'Previsto'::text,
  "situacao_auto" boolean not null default true,
  "situacao_cliente" text,
  "source_snapshot" jsonb default '{}'::jsonb,
  "titulo" text,
  "updated_at" timestamp with time zone default now()
);
alter table public."status_itens" enable row level security;
grant select, insert, update, delete on public."status_itens" to authenticated;
create table public."status_semanais" (
  "archived_at" timestamp with time zone,
  "client_id" uuid not null,
  "created_at" timestamp with time zone default now(),
  "deleted_at" timestamp with time zone,
  "enviado_em" timestamp with time zone,
  "id" uuid not null default gen_random_uuid(),
  "linha_id" uuid,
  "mostrar_dias_vazios" boolean default true,
  "mostrar_legenda" text default 'auto'::text,
  "mostrar_observacoes" boolean default true,
  "observacao_geral" text,
  "preferencias" jsonb default '{}'::jsonb,
  "publicado_em" timestamp with time zone,
  "semana_fim" date not null,
  "semana_inicio" date not null,
  "situacao" text default 'Rascunho'::text,
  "titulo" text,
  "updated_at" timestamp with time zone default now()
);
alter table public."status_semanais" enable row level security;
grant select, insert, update, delete on public."status_semanais" to authenticated;
create table public."status_versoes" (
  "conteudo" jsonb not null,
  "created_at" timestamp with time zone default now(),
  "formato" text,
  "id" uuid not null default gen_random_uuid(),
  "report_id" uuid not null,
  "versao" integer not null
);
alter table public."status_versoes" enable row level security;
grant select, insert, update, delete on public."status_versoes" to authenticated;
create table public."super_aprovacoes" (
  "acao" text not null,
  "alvo_desc" text,
  "alvo_id" uuid,
  "alvo_tipo" text,
  "corpo" jsonb not null default '{}'::jsonb,
  "created_at" timestamp with time zone not null default now(),
  "decidido_em" timestamp with time zone,
  "decidido_por" uuid,
  "estado" text not null default 'pendente'::text,
  "id" uuid not null default gen_random_uuid(),
  "motivo" text,
  "pedido_por" uuid,
  "resposta" text,
  "resumo" text
);
alter table public."super_aprovacoes" enable row level security;
grant select, insert, update, delete on public."super_aprovacoes" to authenticated;
create table public."suporte_autoajuda" (
  "created_at" timestamp with time zone not null default now(),
  "desfecho" text not null,
  "faq_id" uuid,
  "id" bigint not null,
  "perfil_id" uuid not null,
  "texto" text not null default ''::text
);
alter table public."suporte_autoajuda" enable row level security;
grant select, insert, update, delete on public."suporte_autoajuda" to authenticated;
create table public."suporte_chamados" (
  "anexos" text[] not null default '{}'::text[],
  "atendente" text not null default 'equipe'::text,
  "avaliacao" smallint,
  "avaliacao_alvo" text,
  "avaliacao_comentario" text,
  "avaliado_em" timestamp with time zone,
  "contexto" jsonb not null default '{}'::jsonb,
  "created_at" timestamp with time zone not null default now(),
  "criado_por" uuid not null,
  "criado_por_nome" text,
  "descricao" text not null default ''::text,
  "do_cliente" boolean not null default false,
  "escalado_em" timestamp with time zone,
  "escalado_motivo" text,
  "id" uuid not null default gen_random_uuid(),
  "numero" bigint not null,
  "prioridade" text not null default 'normal'::text,
  "resolvido_em" timestamp with time zone,
  "resolvido_por" text,
  "status" text not null default 'novo'::text,
  "tipo" text not null,
  "titulo" text not null,
  "updated_at" timestamp with time zone not null default now(),
  "urgente" boolean not null default false
);
alter table public."suporte_chamados" enable row level security;
grant select, insert, update, delete on public."suporte_chamados" to authenticated;
create table public."suporte_faq" (
  "ativo" boolean not null default true,
  "created_at" timestamp with time zone not null default now(),
  "criado_por" uuid,
  "id" uuid not null default gen_random_uuid(),
  "ordem" integer not null default 100,
  "pergunta" text not null,
  "publico" text not null default 'equipe'::text,
  "resposta" text not null,
  "termos" text not null default ''::text,
  "tutorial_id" text,
  "updated_at" timestamp with time zone not null default now()
);
alter table public."suporte_faq" enable row level security;
grant select, insert, update, delete on public."suporte_faq" to authenticated;
create table public."suporte_mensagens" (
  "autor_id" uuid,
  "autor_nome" text,
  "chamado_id" uuid not null,
  "created_at" timestamp with time zone not null default now(),
  "ia" boolean not null default false,
  "id" uuid not null default gen_random_uuid(),
  "interno" boolean not null default false,
  "sistema" boolean not null default false,
  "texto" text not null
);
alter table public."suporte_mensagens" enable row level security;
grant select, insert, update, delete on public."suporte_mensagens" to authenticated;
create table public."suporte_votos" (
  "chamado_id" uuid not null,
  "created_at" timestamp with time zone not null default now(),
  "perfil_id" uuid not null
);
alter table public."suporte_votos" enable row level security;
grant select, insert, update, delete on public."suporte_votos" to authenticated;
create table public."temas" (
  "id" text not null,
  "nome" text not null,
  "ordem" integer not null default 100,
  "pai" text
);
alter table public."temas" enable row level security;
grant select, insert, update, delete on public."temas" to authenticated;
create table public."trends" (
  "arquivada_at" timestamp with time zone,
  "client_id" uuid,
  "created_at" timestamp with time zone not null default now(),
  "criado_por" uuid,
  "criado_por_nome" text not null default ''::text,
  "etiquetas" text[] not null default '{}'::text[],
  "id" uuid not null default gen_random_uuid(),
  "link" text not null default ''::text,
  "nota" text not null default ''::text,
  "titulo" text not null default ''::text,
  "updated_at" timestamp with time zone not null default now(),
  "usos" jsonb not null default '[]'::jsonb
);
alter table public."trends" enable row level security;
grant select, insert, update, delete on public."trends" to authenticated;
create table public."video_comentarios" (
  "autor_id" uuid,
  "created_at" timestamp with time zone not null default now(),
  "demanda_id" uuid not null,
  "id" uuid not null default gen_random_uuid(),
  "texto" text not null,
  "timecode_seg" integer not null,
  "versao_id" uuid not null
);
alter table public."video_comentarios" enable row level security;
grant select, insert, update, delete on public."video_comentarios" to authenticated;
create table public."video_competencias_fechadas" (
  "competencia_ano" integer not null,
  "competencia_mes" integer not null,
  "fechado_em" timestamp with time zone not null default now(),
  "fechado_por" uuid,
  "id" uuid not null default gen_random_uuid(),
  "reaberto_em" timestamp with time zone,
  "reaberto_por" uuid,
  "snapshot" jsonb not null default '{}'::jsonb
);
alter table public."video_competencias_fechadas" enable row level security;
grant select, insert, update, delete on public."video_competencias_fechadas" to authenticated;
create table public."video_pacotes" (
  "created_at" timestamp with time zone not null default now(),
  "criado_por" uuid,
  "id" uuid not null default gen_random_uuid(),
  "nome" text not null,
  "quantidade_contratada" integer
);
alter table public."video_pacotes" enable row level security;
grant select, insert, update, delete on public."video_pacotes" to authenticated;
create table public."video_versoes" (
  "arquivo_nome" text not null default ''::text,
  "arquivo_url" text not null default ''::text,
  "created_at" timestamp with time zone not null default now(),
  "criado_por" uuid,
  "decisao_canal" text,
  "decisao_cliente" text,
  "decisao_em" timestamp with time zone,
  "decisao_observacao" text not null default ''::text,
  "decisao_registrado_por" uuid,
  "demanda_id" uuid not null,
  "entregue_em" timestamp with time zone,
  "enviada_aprovacao_em" timestamp with time zone,
  "id" uuid not null default gen_random_uuid(),
  "numero" integer not null,
  "observacao" text not null default ''::text
);
alter table public."video_versoes" enable row level security;
grant select, insert, update, delete on public."video_versoes" to authenticated;
create table public."wa_assistente" (
  "alertas_ligados" boolean not null default true,
  "alertas_ultimo" timestamp with time zone,
  "apelidos_otto" text not null default ''::text,
  "ativo" boolean not null default false,
  "atualizado_em" timestamp with time zone not null default now(),
  "audio_cada" integer not null default 0,
  "audio_humano" boolean not null default false,
  "audio_max_s" integer not null default 40,
  "audio_misto" text not null default 'dados'::text,
  "audio_roteiro" text not null default 'auto'::text,
  "audio_variar" integer not null default 0,
  "avisos_regras" jsonb,
  "bom_dia_hora" text not null default '08:00'::text,
  "bom_dia_ligado" boolean not null default true,
  "bom_dia_ultimo" date,
  "bots" jsonb not null default '[]'::jsonb,
  "cobrar_ultimo" timestamp with time zone,
  "conexao_conferida_em" timestamp with time zone,
  "conexao_estado" text,
  "confirmar_acoes" boolean not null default false,
  "dono_perfil_id" uuid,
  "emojis" text not null default 'pouco'::text,
  "equipe" jsonb not null default '[]'::jsonb,
  "espera_max_s" integer not null default 9,
  "espera_min_s" integer not null default 4,
  "esperando_cliente_h" integer not null default 24,
  "fds_silencio" boolean not null default false,
  "ferramentas_off" text[] not null default '{}'::text[],
  "grupo_equipe" text,
  "grupos" jsonb not null default '{}'::jsonb,
  "horario" jsonb not null default '{"fim": "18:00", "ini": "08:00", "dias": [1, 2, 3, 4, 5], "ativo": false, "mensagem": "Oi! Nosso time está fora agora, mas já anotei aqui. Amanhã cedinho a gente te responde 😉"}'::jsonb,
  "id" integer not null default 1,
  "jeito" text not null default ''::text,
  "meu_lid" text,
  "modo_clientes" text not null default 'vigia'::text,
  "modo_restrito" boolean not null default false,
  "nome" text not null default 'Otto'::text,
  "ordens_quem" text[] not null default '{}'::text[],
  "ouvir_audio" boolean not null default true,
  "participar" text not null default 'pouco'::text,
  "pausa_min" integer not null default 30,
  "push_espera_min" integer not null default 15,
  "push_para" uuid[] not null default '{}'::uuid[],
  "push_ultimo" timestamp with time zone,
  "quem_e_quem" jsonb not null default '{}'::jsonb,
  "regras" text not null default ''::text,
  "regras_equipe" text not null default ''::text,
  "reiniciar_pedido" boolean not null default false,
  "responder_audio" boolean not null default true,
  "resumo_dia_hora" text not null default '18:00'::text,
  "resumo_dia_ligado" boolean not null default true,
  "resumo_dia_ultimo" date,
  "resumo_espera_min" integer not null default 30,
  "resumo_horas" integer not null default 3,
  "resumo_ultimo" timestamp with time zone,
  "se_apresenta_ia" boolean not null default false,
  "sem_marcacao" boolean not null default false,
  "tamanho" text not null default 'auto'::text,
  "velocidade" text not null default 'natural'::text,
  "vigia_min" integer not null default 20,
  "vigia_ultimo" timestamp with time zone,
  "voz" text not null default 'Orus'::text,
  "voz_eleven_id" text,
  "voz_estilo" text not null default 'animado, simpático e natural, como um colega de trabalho brasileiro mandando áudio no WhatsApp'::text,
  "voz_provedor" text not null default 'gemini'::text,
  "zoacao_espontanea" integer not null default 0,
  "zoacao_nivel" text not null default 'medio'::text
);
alter table public."wa_assistente" enable row level security;
grant select, insert, update, delete on public."wa_assistente" to authenticated;
create table public."wa_assistente_aprendizados" (
  "ativo" boolean not null default true,
  "criado_em" timestamp with time zone not null default now(),
  "grupo" text,
  "id" uuid not null default gen_random_uuid(),
  "pergunta" text not null,
  "respondido_por" text,
  "resposta" text not null
);
alter table public."wa_assistente_aprendizados" enable row level security;
grant select, insert, update, delete on public."wa_assistente_aprendizados" to authenticated;
create table public."wa_assistente_duvidas" (
  "autor" text,
  "avisos_ids" text[] not null default '{}'::text[],
  "criada_em" timestamp with time zone not null default now(),
  "grupo_nome" text,
  "id" uuid not null default gen_random_uuid(),
  "jid" text not null,
  "msg_id" text,
  "msg_raw" jsonb,
  "pergunta" text not null,
  "pergunta_equipe" text,
  "respondida_em" timestamp with time zone,
  "respondida_por" text,
  "resposta" text
);
alter table public."wa_assistente_duvidas" enable row level security;
grant select, insert, update, delete on public."wa_assistente_duvidas" to authenticated;
create table public."wa_assistente_registro" (
  "autor" text,
  "em" timestamp with time zone not null default now(),
  "grupo" text,
  "id" uuid not null default gen_random_uuid(),
  "jid" text,
  "modelo" text,
  "ms" integer,
  "pergunta" text,
  "provedor" text,
  "resposta" text,
  "tipo" text not null,
  "tokens_entrada" integer,
  "tokens_saida" integer
);
alter table public."wa_assistente_registro" enable row level security;
grant select, insert, update, delete on public."wa_assistente_registro" to authenticated;
create table public."wa_assistente_vistos" (
  "em" timestamp with time zone not null default now(),
  "msg_id" text not null
);
alter table public."wa_assistente_vistos" enable row level security;
grant select, insert, update, delete on public."wa_assistente_vistos" to authenticated;
create table public."wa_config" (
  "atualizado_em" timestamp with time zone not null default now(),
  "atualizado_por" uuid,
  "auto_arquivar_dias" integer not null default 0,
  "fotos_auto" boolean not null default true,
  "id" integer not null default 1,
  "respostas" jsonb not null default '[]'::jsonb
);
alter table public."wa_config" enable row level security;
grant select, insert, update, delete on public."wa_config" to authenticated;
create table public."wa_contatos" (
  "atualizado_em" timestamp with time zone not null default now(),
  "foto_url" text,
  "jid" text not null,
  "nome" text,
  "nome_fixo" boolean not null default false,
  "numero" text
);
alter table public."wa_contatos" enable row level security;
grant select, insert, update, delete on public."wa_contatos" to authenticated;
create table public."wa_conversas" (
  "aguardando_cliente_desde" timestamp with time zone,
  "arquivada" boolean not null default false,
  "arquivada_auto" boolean not null default false,
  "atualizado_em" timestamp with time zone not null default now(),
  "cliente_id" uuid,
  "criado_wa" timestamp with time zone,
  "descricao" text,
  "dono_jid" text,
  "esperando_desde" timestamp with time zone,
  "fixada" boolean not null default false,
  "foto_url" text,
  "jid" text not null,
  "membros_em" timestamp with time zone,
  "membros_qtd" integer,
  "nao_lidas" integer not null default 0,
  "nome" text,
  "nome_fixo" boolean not null default false,
  "numero_id" uuid not null,
  "previa" text,
  "previa_autor" text,
  "previa_de_mim" boolean not null default false,
  "push_avisado_em" timestamp with time zone,
  "responsavel_id" uuid,
  "so_admins_editam" boolean,
  "so_admins_enviam" boolean,
  "tipo" text not null default 'contato'::text,
  "ultima_em" timestamp with time zone,
  "vez" text,
  "vez_assunto" text,
  "vez_avaliada_em" timestamp with time zone,
  "vez_motivo" text
);
alter table public."wa_conversas" enable row level security;
grant select, insert, update, delete on public."wa_conversas" to authenticated;
create table public."wa_drive_pastas" (
  "chave" text not null,
  "criada_em" timestamp with time zone not null default now(),
  "drive_id" text not null
);
alter table public."wa_drive_pastas" enable row level security;
grant select, insert, update, delete on public."wa_drive_pastas" to authenticated;
create table public."wa_figurinhas" (
  "criada_em" timestamp with time zone not null default now(),
  "descricao" text,
  "msg_id" text not null,
  "sha" text not null,
  "usos" integer not null default 0
);
alter table public."wa_figurinhas" enable row level security;
grant select, insert, update, delete on public."wa_figurinhas" to authenticated;
create table public."wa_grupo_membros" (
  "admin" text,
  "atualizado_em" timestamp with time zone not null default now(),
  "grupo_jid" text not null,
  "membro_jid" text not null,
  "numero_id" uuid not null,
  "telefone" text
);
alter table public."wa_grupo_membros" enable row level security;
grant select, insert, update, delete on public."wa_grupo_membros" to authenticated;
create table public."wa_mensagens" (
  "apagada" boolean not null default false,
  "autor_jid" text,
  "autor_nome" text,
  "citada_autor" text,
  "citada_id" text,
  "citada_previa" text,
  "criada_em" timestamp with time zone not null default now(),
  "de_mim" boolean not null default false,
  "do_assistente" boolean not null default false,
  "drive_id" text,
  "duracao" integer,
  "editada" boolean not null default false,
  "enviada_por" uuid,
  "enviada_por_nome" text,
  "id" text not null,
  "jid" text not null,
  "midia_mime" text,
  "midia_nome" text,
  "midia_path" text,
  "midia_raw" jsonb,
  "midia_tamanho" bigint,
  "miniatura" text,
  "nota" boolean not null default false,
  "numero_id" uuid not null,
  "reacoes" jsonb not null default '{}'::jsonb,
  "status" text,
  "texto" text,
  "tipo" text not null default 'texto'::text
);
alter table public."wa_mensagens" enable row level security;
grant select, insert, update, delete on public."wa_mensagens" to authenticated;
create table public."wa_numeros" (
  "ativo" boolean not null default true,
  "cor" text not null default '#1B8F6A'::text,
  "criado_em" timestamp with time zone not null default now(),
  "equipes" text[] not null default '{}'::text[],
  "estado" text,
  "id" uuid not null default gen_random_uuid(),
  "instancia" text not null,
  "nome" text not null,
  "numero" text,
  "ordem" integer not null default 0,
  "padrao" boolean not null default false
);
alter table public."wa_numeros" enable row level security;
grant select, insert, update, delete on public."wa_numeros" to authenticated;
create table public."wa_otto_avisos" (
  "chave" text not null,
  "em" timestamp with time zone not null default now()
);
alter table public."wa_otto_avisos" enable row level security;
grant select, insert, update, delete on public."wa_otto_avisos" to authenticated;
create table public."wa_otto_confirmar" (
  "acoes" jsonb not null default '[]'::jsonb,
  "autor" text not null,
  "autor_nome" text,
  "criado_em" timestamp with time zone not null default now(),
  "id" uuid not null default gen_random_uuid(),
  "jid" text not null,
  "pedido" text,
  "resposta" text,
  "usado_em" timestamp with time zone
);
alter table public."wa_otto_confirmar" enable row level security;
grant select, insert, update, delete on public."wa_otto_confirmar" to authenticated;
create table public."wa_otto_memoria" (
  "ativo" boolean not null default true,
  "cliente_id" uuid,
  "criada_em" timestamp with time zone not null default now(),
  "criado_por" text,
  "id" uuid not null default gen_random_uuid(),
  "origem" text not null default 'pedido'::text,
  "sobre" text,
  "texto" text not null
);
alter table public."wa_otto_memoria" enable row level security;
grant select, insert, update, delete on public."wa_otto_memoria" to authenticated;
create table public."wa_relogio" (
  "id" integer not null,
  "segredo" text not null
);
alter table public."wa_relogio" enable row level security;
grant select, insert, update, delete on public."wa_relogio" to authenticated;
create table public."whatsapp_diagnostico" (
  "criado_em" timestamp with time zone not null default now(),
  "dados" jsonb,
  "etapa" text,
  "id" bigint not null,
  "motivo" text,
  "perfil_id" uuid
);
alter table public."whatsapp_diagnostico" enable row level security;
grant select, insert, update, delete on public."whatsapp_diagnostico" to authenticated;
create table public."whatsapp_envios" (
  "arquivo" text not null default ''::text,
  "cliente_id" uuid,
  "created_at" timestamp with time zone not null default now(),
  "grupo" text not null default ''::text,
  "id" uuid not null default gen_random_uuid(),
  "por" uuid,
  "por_nome" text not null default ''::text,
  "ref_id" uuid,
  "texto" text not null default ''::text,
  "tipo" text not null
);
alter table public."whatsapp_envios" enable row level security;
grant select, insert, update, delete on public."whatsapp_envios" to authenticated;
create table public."whatsapp_grupos" (
  "atualizado_por" uuid,
  "autor" text not null default ''::text,
  "cliente_id" uuid,
  "confirmado" boolean not null default false,
  "created_at" timestamp with time zone not null default now(),
  "ignorar" boolean not null default false,
  "minha" boolean not null default false,
  "nao_lidas" integer not null default 0,
  "nome" text not null,
  "previa" text not null default ''::text,
  "sem_espera" boolean not null default false,
  "tipo" text not null default ''::text,
  "ultima_em" timestamp with time zone,
  "visto_em" timestamp with time zone not null default now()
);
alter table public."whatsapp_grupos" enable row level security;
grant select, insert, update, delete on public."whatsapp_grupos" to authenticated;
create table public."widget_tokens" (
  "criado_em" timestamp with time zone not null default now(),
  "hash" text not null,
  "id" uuid not null default gen_random_uuid(),
  "perfil_id" uuid not null,
  "usado_em" timestamp with time zone
);
alter table public."widget_tokens" enable row level security;
grant select, insert, update, delete on public."widget_tokens" to authenticated;

-- Funções do inventário (stubs: booleanas retornam true; corpos reais não são copiados)
create or replace function public."_acao_de"(p_acao text, p_id uuid) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."_acao_de"(p_acao text, p_id uuid) to authenticated, anon;
create or replace function public."_acesso_desfazer"(p_id uuid, p_estado text, p_motivo text, p_quem uuid) returns void language sql stable as $$ select $$;
grant execute on function public."_acesso_desfazer"(p_id uuid, p_estado text, p_motivo text, p_quem uuid) to authenticated, anon;
create or replace function public."_acesso_notificar"(p_dest uuid, p_tipo text, p_titulo text, p_msg text, p_link text, p_pedido uuid, p_dados jsonb) returns void language sql stable as $$ select $$;
grant execute on function public."_acesso_notificar"(p_dest uuid, p_tipo text, p_titulo text, p_msg text, p_link text, p_pedido uuid, p_dados jsonb) to authenticated, anon;
create or replace function public."_aprov_lembrar_clientes"() returns integer language sql stable as $$ select null::integer $$;
grant execute on function public."_aprov_lembrar_clientes"() to authenticated, anon;
create or replace function public."_aprov_nota_interna"(p_aprovacao_id uuid, p_parte_id uuid, p_motivo text, p_visivel boolean) returns void language sql stable as $$ select $$;
grant execute on function public."_aprov_nota_interna"(p_aprovacao_id uuid, p_parte_id uuid, p_motivo text, p_visivel boolean) to authenticated, anon;
-- ignorada (assinatura não suportada no esboço): _auditar_cliente_excluido() returns trigger
-- ignorada (assinatura não suportada no esboço): _auditar_config() returns trigger
-- ignorada (assinatura não suportada no esboço): _auditoria_cofre() returns trigger
create or replace function public."_cadastro_pode_editar"() returns boolean language sql stable as $$ select true $$;
grant execute on function public."_cadastro_pode_editar"() to authenticated, anon;
create or replace function public."_cadastro_pode_ler"() returns boolean language sql stable as $$ select true $$;
grant execute on function public."_cadastro_pode_ler"() to authenticated, anon;
create or replace function public."_cadastro_serve"(p_perfil uuid, p_funcao text) returns boolean language sql stable as $$ select true $$;
grant execute on function public."_cadastro_serve"(p_perfil uuid, p_funcao text) to authenticated, anon;
create or replace function public."_carga_funcao"(p_area text) returns table(id uuid, nome text, abertas integer) language sql stable as $$ select null::uuid, null::text, null::integer where false $$;
grant execute on function public."_carga_funcao"(p_area text) to authenticated, anon;
create or replace function public."_cargos_de"(p_id uuid) returns text[] language sql stable as $$ select null::text[] $$;
grant execute on function public."_cargos_de"(p_id uuid) to authenticated, anon;
create or replace function public."_cliente_avisar_b7"(p_client uuid, p_titulo text, p_msg text) returns void language sql stable as $$ select $$;
grant execute on function public."_cliente_avisar_b7"(p_client uuid, p_titulo text, p_msg text) to authenticated, anon;
-- ignorada (assinatura não suportada no esboço): _cliente_pedido_sync() returns trigger
-- ignorada (assinatura não suportada no esboço): _clientes_contrato_avulso() returns trigger
-- ignorada (assinatura não suportada no esboço): _clientes_pacote_ajuste() returns trigger
-- ignorada (assinatura não suportada no esboço): _clientes_separar_interno() returns trigger
-- ignorada (assinatura não suportada no esboço): _clientes_trava_exclusao() returns trigger
create or replace function public."_conferir_permissoes_diario"() returns integer language sql stable as $$ select null::integer $$;
grant execute on function public."_conferir_permissoes_diario"() to authenticated, anon;
-- ignorada (assinatura não suportada no esboço): _config_critica() returns trigger
create or replace function public."_contratado"(p_ini date) returns table(client_id uuid, nome text, logo_url text, pacote text, itens jsonb, contratado integer, planejados integer, publicados integer) language sql stable as $$ select null::uuid, null::text, null::text, null::text, null::jsonb, null::integer, null::integer, null::integer where false $$;
grant execute on function public."_contratado"(p_ini date) to authenticated, anon;
create or replace function public."_design_alertas_parados"() returns integer language sql stable as $$ select null::integer $$;
grant execute on function public."_design_alertas_parados"() to authenticated, anon;
create or replace function public."_design_alertas_prazo"() returns void language sql stable as $$ select $$;
grant execute on function public."_design_alertas_prazo"() to authenticated, anon;
create or replace function public."_funcao_acao_limpar"(p_funcao text, p_acao text) returns void language sql stable as $$ select $$;
grant execute on function public."_funcao_acao_limpar"(p_funcao text, p_acao text) to authenticated, anon;
-- ignorada (assinatura não suportada no esboço): _grav_extra_avisar() returns trigger
create or replace function public."_grav_hist"(p_gravacao uuid, p_tipo text, p_dados jsonb) returns void language sql stable as $$ select $$;
grant execute on function public."_grav_hist"(p_gravacao uuid, p_tipo text, p_dados jsonb) to authenticated, anon;
-- ignorada (assinatura não suportada no esboço): _grav_hist_item_editado() returns trigger
-- ignorada (assinatura não suportada no esboço): _grav_hist_local() returns trigger
create or replace function public."_grav_notificar"(p_gravacao uuid, p_dest uuid, p_tipo text, p_titulo text, p_msg text) returns void language sql stable as $$ select $$;
grant execute on function public."_grav_notificar"(p_gravacao uuid, p_dest uuid, p_tipo text, p_titulo text, p_msg text) to authenticated, anon;
create or replace function public."_grav_notificar_equipe"(p_gravacao uuid, p_tipo text, p_titulo text, p_msg text) returns void language sql stable as $$ select $$;
grant execute on function public."_grav_notificar_equipe"(p_gravacao uuid, p_tipo text, p_titulo text, p_msg text) to authenticated, anon;
create or replace function public."_grav_pode_editar"() returns boolean language sql stable as $$ select true $$;
grant execute on function public."_grav_pode_editar"() to authenticated, anon;
create or replace function public."_gravacao_concluir_interno"(p_gravacao_id uuid, p_motivo text) returns boolean language sql stable as $$ select true $$;
grant execute on function public."_gravacao_concluir_interno"(p_gravacao_id uuid, p_motivo text) to authenticated, anon;
create or replace function public."_gravacao_fixa_proxima"(f cliente_gravacao_fixa, p_de date) returns date language sql stable as $$ select null::date $$;
grant execute on function public."_gravacao_fixa_proxima"(f cliente_gravacao_fixa, p_de date) to authenticated, anon;
-- ignorada (assinatura não suportada no esboço): _gravacao_protege_roteiros() returns trigger
create or replace function public."_gravacoes_canceladas_arquivar"() returns integer language sql stable as $$ select null::integer $$;
grant execute on function public."_gravacoes_canceladas_arquivar"() to authenticated, anon;
create or replace function public."_gravacoes_confirmar_avisar"() returns integer language sql stable as $$ select null::integer $$;
grant execute on function public."_gravacoes_confirmar_avisar"() to authenticated, anon;
create or replace function public."_gravacoes_fixas_gerar"() returns integer language sql stable as $$ select null::integer $$;
grant execute on function public."_gravacoes_fixas_gerar"() to authenticated, anon;
create or replace function public."_gravacoes_sem_data_avisar"() returns integer language sql stable as $$ select null::integer $$;
grant execute on function public."_gravacoes_sem_data_avisar"() to authenticated, anon;
-- ignorada (assinatura não suportada no esboço): _item_gravado_roteiro() returns trigger
-- ignorada (assinatura não suportada no esboço): _n7_avisar() returns trigger
create or replace function public."_nivel_num"(t text) returns integer language sql stable as $$ select null::integer $$;
grant execute on function public."_nivel_num"(t text) to authenticated, anon;
create or replace function public."_notif_resumo_diario"() returns integer language sql stable as $$ select null::integer $$;
grant execute on function public."_notif_resumo_diario"() to authenticated, anon;
-- ignorada (assinatura não suportada no esboço): _notif_silencio() returns trigger
create or replace function public."_op_norm"(t text) returns text language sql stable as $$ select null::text $$;
grant execute on function public."_op_norm"(t text) to authenticated, anon;
create or replace function public."_oportunidades_aviso_do_dia"() returns integer language sql stable as $$ select null::integer $$;
grant execute on function public."_oportunidades_aviso_do_dia"() to authenticated, anon;
create or replace function public."_pacote_efetivo"(p_cliente uuid) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."_pacote_efetivo"(p_cliente uuid) to authenticated, anon;
create or replace function public."_pacote_itens_cliente"(p_cliente uuid) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."_pacote_itens_cliente"(p_cliente uuid) to authenticated, anon;
create or replace function public."_pacote_valido"(itens jsonb) returns boolean language sql stable as $$ select true $$;
grant execute on function public."_pacote_valido"(itens jsonb) to authenticated, anon;
create or replace function public."_perfil_acao_limpar"(p_perfil uuid, p_acao text) returns void language sql stable as $$ select $$;
grant execute on function public."_perfil_acao_limpar"(p_perfil uuid, p_acao text) to authenticated, anon;
-- ignorada (assinatura não suportada no esboço): _perfis_espelho_extra() returns trigger
-- ignorada (assinatura não suportada no esboço): _perfis_modelo() returns trigger
-- ignorada (assinatura não suportada no esboço): _perfis_trava_financeiro() returns trigger
-- ignorada (assinatura não suportada no esboço): _perfis_trava_super() returns trigger
create or replace function public."_posso_gerir_cliente"(p_client uuid) returns boolean language sql stable as $$ select true $$;
grant execute on function public."_posso_gerir_cliente"(p_client uuid) to authenticated, anon;
create or replace function public."_prazos_risco_avisar"() returns integer language sql stable as $$ select null::integer $$;
grant execute on function public."_prazos_risco_avisar"() to authenticated, anon;
create or replace function public."_producao_alertas_lembretes"() returns integer language sql stable as $$ select null::integer $$;
grant execute on function public."_producao_alertas_lembretes"() to authenticated, anon;
create or replace function public."_projeto_liberar_edicao"(p_id uuid) returns void language sql stable as $$ select $$;
grant execute on function public."_projeto_liberar_edicao"(p_id uuid) to authenticated, anon;
-- ignorada (assinatura não suportada no esboço): _projeto_sync_demanda() returns trigger
-- ignorada (assinatura não suportada no esboço): _projeto_sync_gravacao() returns trigger
create or replace function public."_projetos_lembrar_material"() returns void language sql stable as $$ select $$;
grant execute on function public."_projetos_lembrar_material"() to authenticated, anon;
create or replace function public."_resumo_silencio"() returns integer language sql stable as $$ select null::integer $$;
grant execute on function public."_resumo_silencio"() to authenticated, anon;
-- ignorada (assinatura não suportada no esboço): _roteiro_cliente() returns trigger
create or replace function public."_saude_clientes"() returns table(client_id uuid, nome text, logo_url text, pontos integer, motivos text[]) language sql stable as $$ select null::uuid, null::text, null::text, null::integer, null::text[] where false $$;
grant execute on function public."_saude_clientes"() to authenticated, anon;
create or replace function public."_silencio_valido"(s jsonb) returns boolean language sql stable as $$ select true $$;
grant execute on function public."_silencio_valido"(s jsonb) to authenticated, anon;
create or replace function public."_site_agenda_cfg"() returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."_site_agenda_cfg"() to authenticated, anon;
create or replace function public."_site_api_conferir"(p_resumo text) returns boolean language sql stable as $$ select true $$;
grant execute on function public."_site_api_conferir"(p_resumo text) to authenticated, anon;
-- ignorada (assinatura não suportada no esboço): _site_avatar_segue_logo() returns trigger
create or replace function public."_site_cargo_de"(p_perfil uuid) returns text language sql stable as $$ select null::text $$;
grant execute on function public."_site_cargo_de"(p_perfil uuid) to authenticated, anon;
-- ignorada (assinatura não suportada no esboço): _site_equipe_segue_funcao() returns trigger
-- ignorada (assinatura não suportada no esboço): _site_equipe_segue_perfil() returns trigger
create or replace function public."_site_fonte"(o jsonb) returns text language sql stable as $$ select null::text $$;
grant execute on function public."_site_fonte"(o jsonb) to authenticated, anon;
-- ignorada (assinatura não suportada no esboço): _site_itens_cargo() returns trigger
create or replace function public."_site_leads_parados"() returns integer language sql stable as $$ select null::integer $$;
grant execute on function public."_site_leads_parados"() to authenticated, anon;
create or replace function public."_site_metricas"(p_dias integer) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."_site_metricas"(p_dias integer) to authenticated, anon;
create or replace function public."_site_n7_dados"(p_desde timestamp with time zone, p_ev_depois bigint, p_lim integer) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."_site_n7_dados"(p_desde timestamp with time zone, p_ev_depois bigint, p_lim integer) to authenticated, anon;
create or replace function public."_super_avisar"(p_tipo text, p_titulo text, p_msg text, p_link text, p_ref uuid) returns void language sql stable as $$ select $$;
grant execute on function public."_super_avisar"(p_tipo text, p_titulo text, p_msg text, p_link text, p_ref uuid) to authenticated, anon;
create or replace function public."_suporte_avisar_equipe"(p_chamado uuid, p_tipo text, p_titulo text, p_msg text) returns void language sql stable as $$ select $$;
grant execute on function public."_suporte_avisar_equipe"(p_chamado uuid, p_tipo text, p_titulo text, p_msg text) to authenticated, anon;
create or replace function public."_suporte_notificar"(p_dest uuid, p_tipo text, p_titulo text, p_msg text, p_chamado uuid) returns void language sql stable as $$ select $$;
grant execute on function public."_suporte_notificar"(p_dest uuid, p_tipo text, p_titulo text, p_msg text, p_chamado uuid) to authenticated, anon;
create or replace function public."_trabalho_parado_avisar"() returns integer language sql stable as $$ select null::integer $$;
grant execute on function public."_trabalho_parado_avisar"() to authenticated, anon;
create or replace function public."_video_alertas_prazo"(p_videomaker uuid) returns void language sql stable as $$ select $$;
grant execute on function public."_video_alertas_prazo"(p_videomaker uuid) to authenticated, anon;
create or replace function public."_video_carga_equipe_base"() returns table(videomaker_id uuid, videomaker_nome text, para_iniciar integer, em_edicao integer, correcao integer, aguardando_aprovacao integer, standby integer, atrasadas integer, vence_hoje integer, total_ativo integer) language sql stable as $$ select null::uuid, null::text, null::integer, null::integer, null::integer, null::integer, null::integer, null::integer, null::integer, null::integer where false $$;
grant execute on function public."_video_carga_equipe_base"() to authenticated, anon;
create or replace function public."_video_checar_roteiros_disponiveis"(p_ids uuid[], p_excluir_demanda uuid) returns void language sql stable as $$ select $$;
grant execute on function public."_video_checar_roteiros_disponiveis"(p_ids uuid[], p_excluir_demanda uuid) to authenticated, anon;
create or replace function public."_video_gestao_resumo_base"(p_ano integer, p_mes integer) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."_video_gestao_resumo_base"(p_ano integer, p_mes integer) to authenticated, anon;
create or replace function public."_video_producao_por_cliente_base"(p_ano integer, p_mes integer) returns table(client_id uuid, client_nome text, pacote text, quantidade_contratada integer, total integer, entregues integer, em_producao integer, aguardando_aprovacao integer, correcao integer) language sql stable as $$ select null::uuid, null::text, null::text, null::integer, null::integer, null::integer, null::integer, null::integer, null::integer where false $$;
grant execute on function public."_video_producao_por_cliente_base"(p_ano integer, p_mes integer) to authenticated, anon;
create or replace function public."_video_proximo_codigo_gravacao"(p_gravacao_id uuid) returns text language sql stable as $$ select null::text $$;
grant execute on function public."_video_proximo_codigo_gravacao"(p_gravacao_id uuid) to authenticated, anon;
create or replace function public."_video_relatorio_por_videomaker_base"(p_ano integer, p_mes integer) returns table(videomaker_id uuid, videomaker_nome text, entregues integer, em_edicao integer, aguardando_aprovacao integer, correcao integer, entregues_com_atraso integer, tempo_medio_producao_dias numeric) language sql stable as $$ select null::uuid, null::text, null::integer, null::integer, null::integer, null::integer, null::integer, null::numeric where false $$;
grant execute on function public."_video_relatorio_por_videomaker_base"(p_ano integer, p_mes integer) to authenticated, anon;
create or replace function public."_video_sem_dono_avisar"() returns integer language sql stable as $$ select null::integer $$;
grant execute on function public."_video_sem_dono_avisar"() to authenticated, anon;
create or replace function public."abertura_config"() returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."abertura_config"() to authenticated, anon;
create or replace function public."abertura_definir"(p_valor jsonb) returns void language sql stable as $$ select $$;
grant execute on function public."abertura_definir"(p_valor jsonb) to authenticated, anon;
create or replace function public."acesso_ceder"(p_perfil uuid, p_modulo text, p_nivel text, p_dias integer, p_chamado uuid, p_motivo text) returns uuid language sql stable as $$ select null::uuid $$;
grant execute on function public."acesso_ceder"(p_perfil uuid, p_modulo text, p_nivel text, p_dias integer, p_chamado uuid, p_motivo text) to authenticated, anon;
create or replace function public."acesso_decidir"(p_id uuid, p_aprovar boolean, p_nivel text, p_resposta text) returns void language sql stable as $$ select $$;
grant execute on function public."acesso_decidir"(p_id uuid, p_aprovar boolean, p_nivel text, p_resposta text) to authenticated, anon;
create or replace function public."acesso_expirar_vencidos"() returns integer language sql stable as $$ select null::integer $$;
grant execute on function public."acesso_expirar_vencidos"() to authenticated, anon;
create or replace function public."acesso_pedido_cancelar"(p_id uuid) returns void language sql stable as $$ select $$;
grant execute on function public."acesso_pedido_cancelar"(p_id uuid) to authenticated, anon;
create or replace function public."acesso_pedidos_listar"() returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."acesso_pedidos_listar"() to authenticated, anon;
create or replace function public."acesso_pedir"(p_modulo text, p_nivel text, p_motivo text) returns uuid language sql stable as $$ select null::uuid $$;
grant execute on function public."acesso_pedir"(p_modulo text, p_nivel text, p_motivo text) to authenticated, anon;
create or replace function public."acesso_prazo"(p_id uuid, p_dias integer) returns void language sql stable as $$ select $$;
grant execute on function public."acesso_prazo"(p_id uuid, p_dias integer) to authenticated, anon;
create or replace function public."acesso_revogar"(p_id uuid, p_motivo text) returns void language sql stable as $$ select $$;
grant execute on function public."acesso_revogar"(p_id uuid, p_motivo text) to authenticated, anon;
create or replace function public."acessos_historico"(p_perfil uuid, p_limite integer) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."acessos_historico"(p_perfil uuid, p_limite integer) to authenticated, anon;
create or replace function public."acoes_painel"() returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."acoes_painel"() to authenticated, anon;
create or replace function public."agencia_semana_dados"() returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."agencia_semana_dados"() to authenticated, anon;
create or replace function public."agenda_tipo_compromisso"(p_titulo text) returns text language sql stable as $$ select null::text $$;
grant execute on function public."agenda_tipo_compromisso"(p_titulo text) to authenticated, anon;
create or replace function public."agenda_verificar_lembretes"() returns integer language sql stable as $$ select null::integer $$;
grant execute on function public."agenda_verificar_lembretes"() to authenticated, anon;
create or replace function public."ajuda_video_definir"(p_id text, p_url text) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."ajuda_video_definir"(p_id text, p_url text) to authenticated, anon;
create or replace function public."ajuda_videos"() returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."ajuda_videos"() to authenticated, anon;
create or replace function public."aparencia_definir"(p_valor jsonb) returns void language sql stable as $$ select $$;
grant execute on function public."aparencia_definir"(p_valor jsonb) to authenticated, anon;
create or replace function public."aprov_anular"(p_aprovacao_id uuid, p_escopo text, p_parte_id uuid, p_motivo text, p_visivel_cliente boolean) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."aprov_anular"(p_aprovacao_id uuid, p_escopo text, p_parte_id uuid, p_motivo text, p_visivel_cliente boolean) to authenticated, anon;
create or replace function public."aprov_ator"() returns text language sql stable as $$ select null::text $$;
grant execute on function public."aprov_ator"() to authenticated, anon;
create or replace function public."aprov_decidir"(p_aprovacao_id uuid, p_situacao text, p_motivo text, p_versao integer) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."aprov_decidir"(p_aprovacao_id uuid, p_situacao text, p_motivo text, p_versao integer) to authenticated, anon;
create or replace function public."aprov_decidir_parte"(p_aprovacao_id uuid, p_parte_id uuid, p_rotulo text, p_situacao text, p_comentario text, p_parte_tipo text) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."aprov_decidir_parte"(p_aprovacao_id uuid, p_parte_id uuid, p_rotulo text, p_situacao text, p_comentario text, p_parte_tipo text) to authenticated, anon;
create or replace function public."aprov_emitir"(p_tipo text, p_chave text, a aprovacoes, p_ator perfis, p_payload jsonb) returns uuid language sql stable as $$ select null::uuid $$;
grant execute on function public."aprov_emitir"(p_tipo text, p_chave text, a aprovacoes, p_ator perfis, p_payload jsonb) to authenticated, anon;
create or replace function public."aprov_enviar"(p_client_id uuid, p_tipo text, p_alvo_id uuid, p_snapshot jsonb, p_observacao text) returns text language sql stable as $$ select null::text $$;
grant execute on function public."aprov_enviar"(p_client_id uuid, p_tipo text, p_alvo_id uuid, p_snapshot jsonb, p_observacao text) to authenticated, anon;
create or replace function public."aprov_pode_decidir"(p_client_id uuid) returns boolean language sql stable as $$ select true $$;
grant execute on function public."aprov_pode_decidir"(p_client_id uuid) to authenticated, anon;
create or replace function public."aprov_processar_evento"(p_evento_id uuid) returns void language sql stable as $$ select $$;
grant execute on function public."aprov_processar_evento"(p_evento_id uuid) to authenticated, anon;
create or replace function public."aprov_registrar_externa"(p_aprovacao_id uuid, p_situacao text, p_canal text, p_observacao text) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."aprov_registrar_externa"(p_aprovacao_id uuid, p_situacao text, p_canal text, p_observacao text) to authenticated, anon;
create or replace function public."aprov_reprocessar"(p_evento_id uuid) returns void language sql stable as $$ select $$;
grant execute on function public."aprov_reprocessar"(p_evento_id uuid) to authenticated, anon;
create or replace function public."aprov_rotulo_tipo"(t text) returns text language sql stable as $$ select null::text $$;
grant execute on function public."aprov_rotulo_tipo"(t text) to authenticated, anon;
create or replace function public."aprov_rotulo_tipo_de"(t text) returns text language sql stable as $$ select null::text $$;
grant execute on function public."aprov_rotulo_tipo_de"(t text) to authenticated, anon;
create or replace function public."aprov_titulo"(a aprovacoes) returns text language sql stable as $$ select null::text $$;
grant execute on function public."aprov_titulo"(a aprovacoes) to authenticated, anon;
-- ignorada (assinatura não suportada no esboço): aprovacoes_protege_material() returns trigger
create or replace function public."b7_grant_anon_se_aberto"(v text) returns void language sql stable as $$ select $$;
grant execute on function public."b7_grant_anon_se_aberto"(v text) to authenticated, anon;
create or replace function public."calendario_agenda_alternar_lembretes"(p_agenda_id uuid, p_ativo boolean) returns void language sql stable as $$ select $$;
grant execute on function public."calendario_agenda_alternar_lembretes"(p_agenda_id uuid, p_ativo boolean) to authenticated, anon;
create or replace function public."calendario_agenda_definir_escrita_padrao"(p_agenda_id uuid) returns void language sql stable as $$ select $$;
grant execute on function public."calendario_agenda_definir_escrita_padrao"(p_agenda_id uuid) to authenticated, anon;
create or replace function public."calendario_alternar_agenda"(p_id uuid, p_ativo boolean) returns void language sql stable as $$ select $$;
grant execute on function public."calendario_alternar_agenda"(p_id uuid, p_ativo boolean) to authenticated, anon;
create or replace function public."calendario_criar_gravacao_de_evento"(p_event_id uuid, p_client_id uuid, p_nome text, p_data_gravacao date, p_local text, p_observacoes text) returns uuid language sql stable as $$ select null::uuid $$;
grant execute on function public."calendario_criar_gravacao_de_evento"(p_event_id uuid, p_client_id uuid, p_nome text, p_data_gravacao date, p_local text, p_observacoes text) to authenticated, anon;
create or replace function public."calendario_desvincular"(p_event_id uuid) returns void language sql stable as $$ select $$;
grant execute on function public."calendario_desvincular"(p_event_id uuid) to authenticated, anon;
create or replace function public."calendario_gravacao_excluir"(p_ocorrencia_id uuid) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."calendario_gravacao_excluir"(p_ocorrencia_id uuid) to authenticated, anon;
create or replace function public."calendario_marcar_gravacao"(p_client_id uuid, p_nome text, p_inicio timestamp with time zone, p_fim timestamp with time zone, p_local text, p_observacoes text, p_competencia_ano integer, p_competencia_mes integer) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."calendario_marcar_gravacao"(p_client_id uuid, p_nome text, p_inicio timestamp with time zone, p_fim timestamp with time zone, p_local text, p_observacoes text, p_competencia_ano integer, p_competencia_mes integer) to authenticated, anon;
create or replace function public."calendario_ocorrencia_cancelar"(p_ocorrencia_id uuid, p_motivo text) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."calendario_ocorrencia_cancelar"(p_ocorrencia_id uuid, p_motivo text) to authenticated, anon;
create or replace function public."calendario_ocorrencia_concluir"(p_ocorrencia_id uuid) returns void language sql stable as $$ select $$;
grant execute on function public."calendario_ocorrencia_concluir"(p_ocorrencia_id uuid) to authenticated, anon;
create or replace function public."calendario_ocorrencia_marcar_erro_sync"(p_ocorrencia_id uuid, p_erro text) returns void language sql stable as $$ select $$;
grant execute on function public."calendario_ocorrencia_marcar_erro_sync"(p_ocorrencia_id uuid, p_erro text) to authenticated, anon;
create or replace function public."calendario_ocorrencia_remarcar"(p_ocorrencia_id uuid, p_novo_inicio timestamp with time zone, p_novo_fim timestamp with time zone) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."calendario_ocorrencia_remarcar"(p_ocorrencia_id uuid, p_novo_inicio timestamp with time zone, p_novo_fim timestamp with time zone) to authenticated, anon;
create or replace function public."calendario_status_conexao"() returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."calendario_status_conexao"() to authenticated, anon;
create or replace function public."calendario_vincular_gravacao"(p_event_id uuid, p_gravacao_id uuid) returns void language sql stable as $$ select $$;
grant execute on function public."calendario_vincular_gravacao"(p_event_id uuid, p_gravacao_id uuid) to authenticated, anon;
create or replace function public."cct_save_lead"(p_visitor_id text, p_nome text, p_email text, p_telefone text, p_profissao text, p_etapa text, p_utm_source text, p_utm_medium text, p_utm_campaign text, p_url_params jsonb, p_landing_page text) returns void language sql stable as $$ select $$;
grant execute on function public."cct_save_lead"(p_visitor_id text, p_nome text, p_email text, p_telefone text, p_profissao text, p_etapa text, p_utm_source text, p_utm_medium text, p_utm_campaign text, p_url_params jsonb, p_landing_page text) to authenticated, anon;
create or replace function public."chat_abrir_direta"(p_outro uuid) returns uuid language sql stable as $$ select null::uuid $$;
grant execute on function public."chat_abrir_direta"(p_outro uuid) to authenticated, anon;
create or replace function public."chat_apagar"(p_mensagem uuid) returns text language sql stable as $$ select null::text $$;
grant execute on function public."chat_apagar"(p_mensagem uuid) to authenticated, anon;
create or replace function public."chat_comunicado"(p_texto text, p_destinos uuid[]) returns uuid language sql stable as $$ select null::uuid $$;
grant execute on function public."chat_comunicado"(p_texto text, p_destinos uuid[]) to authenticated, anon;
create or replace function public."chat_comunicado_lidos"(p_id uuid) returns table(perfil_id uuid, nome text, entregue boolean, lida boolean, lida_em timestamp with time zone) language sql stable as $$ select null::uuid, null::text, null::boolean, null::boolean, null::timestamp with time zone where false $$;
grant execute on function public."chat_comunicado_lidos"(p_id uuid) to authenticated, anon;
create or replace function public."chat_comunicados_lista"() returns table(id uuid, texto text, created_at timestamp with time zone, total integer, lidos integer) language sql stable as $$ select null::uuid, null::text, null::timestamp with time zone, null::integer, null::integer where false $$;
grant execute on function public."chat_comunicados_lista"() to authenticated, anon;
create or replace function public."chat_definir_resposta"(p_mensagem uuid, p_resposta uuid) returns text language sql stable as $$ select null::text $$;
grant execute on function public."chat_definir_resposta"(p_mensagem uuid, p_resposta uuid) to authenticated, anon;
create or replace function public."chat_editar"(p_mensagem uuid, p_texto text) returns text language sql stable as $$ select null::text $$;
grant execute on function public."chat_editar"(p_mensagem uuid, p_texto text) to authenticated, anon;
create or replace function public."chat_enviar"(p_conversa uuid, p_tipo text, p_texto text, p_arquivo jsonb) returns text language sql stable as $$ select null::text $$;
grant execute on function public."chat_enviar"(p_conversa uuid, p_tipo text, p_texto text, p_arquivo jsonb) to authenticated, anon;
create or replace function public."chat_enviar_como"(p_autor uuid, p_conversa uuid, p_texto text) returns uuid language sql stable as $$ select null::uuid $$;
grant execute on function public."chat_enviar_como"(p_autor uuid, p_conversa uuid, p_texto text) to authenticated, anon;
create or replace function public."chat_lista"() returns table(conversa_id uuid, outro_id uuid, ultima_em timestamp with time zone, ultima jsonb, nao_lidas integer, outro_lida_ate timestamp with time zone, outro_entregue_ate timestamp with time zone) language sql stable as $$ select null::uuid, null::uuid, null::timestamp with time zone, null::jsonb, null::integer, null::timestamp with time zone, null::timestamp with time zone where false $$;
grant execute on function public."chat_lista"() to authenticated, anon;
create or replace function public."chat_marcar_entregue"() returns void language sql stable as $$ select $$;
grant execute on function public."chat_marcar_entregue"() to authenticated, anon;
create or replace function public."chat_marcar_lida"(p_conversa uuid) returns void language sql stable as $$ select $$;
grant execute on function public."chat_marcar_lida"(p_conversa uuid) to authenticated, anon;
create or replace function public."chat_marcar_lida_como"(p_perfil uuid, p_conversa uuid) returns void language sql stable as $$ select $$;
grant execute on function public."chat_marcar_lida_como"(p_perfil uuid, p_conversa uuid) to authenticated, anon;
create or replace function public."chat_participo"(p_conversa uuid) returns boolean language sql stable as $$ select true $$;
grant execute on function public."chat_participo"(p_conversa uuid) to authenticated, anon;
create or replace function public."chat_pode_arquivo"(p_nome text) returns boolean language sql stable as $$ select true $$;
grant execute on function public."chat_pode_arquivo"(p_nome text) to authenticated, anon;
create or replace function public."chat_reagir"(p_mensagem uuid, p_emoji text) returns text language sql stable as $$ select null::text $$;
grant execute on function public."chat_reagir"(p_mensagem uuid, p_emoji text) to authenticated, anon;
create or replace function public."chat_silenciar_como"(p_perfil uuid, p_conversa uuid, p_horas integer) returns void language sql stable as $$ select $$;
grant execute on function public."chat_silenciar_como"(p_perfil uuid, p_conversa uuid, p_horas integer) to authenticated, anon;
create or replace function public."cliente_cadastro"(p_cliente uuid) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."cliente_cadastro"(p_cliente uuid) to authenticated, anon;
create or replace function public."cliente_cadastro_pessoas"() returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."cliente_cadastro_pessoas"() to authenticated, anon;
create or replace function public."cliente_cadastro_pode_puxar"() returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."cliente_cadastro_pode_puxar"() to authenticated, anon;
create or replace function public."cliente_cadastro_salvar"(p_cliente uuid, p_dados jsonb) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."cliente_cadastro_salvar"(p_cliente uuid, p_dados jsonb) to authenticated, anon;
create or replace function public."cliente_definir_papel"(p_client uuid, p_perfil uuid, p_papel text) returns void language sql stable as $$ select $$;
grant execute on function public."cliente_definir_papel"(p_client uuid, p_perfil uuid, p_papel text) to authenticated, anon;
create or replace function public."cliente_gravacao_fixa_salvar"(p_client uuid, p_ativa boolean, p_freq text, p_dia_semana integer, p_dia_mes integer, p_inicio time without time zone, p_fim time without time zone, p_antecedencia integer) returns void language sql stable as $$ select $$;
grant execute on function public."cliente_gravacao_fixa_salvar"(p_client uuid, p_ativa boolean, p_freq text, p_dia_semana integer, p_dia_mes integer, p_inicio time without time zone, p_fim time without time zone, p_antecedencia integer) to authenticated, anon;
create or replace function public."cliente_municipios_definir"(p_client_id uuid, p_ibges text[]) returns void language sql stable as $$ select $$;
grant execute on function public."cliente_municipios_definir"(p_client_id uuid, p_ibges text[]) to authenticated, anon;
create or replace function public."cliente_pacote_efetivo"(p_cliente uuid) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."cliente_pacote_efetivo"(p_cliente uuid) to authenticated, anon;
create or replace function public."cliente_pedido_criar"(p_client uuid, p_tipo text, p_titulo text, p_descricao text, p_para_quando date) returns uuid language sql stable as $$ select null::uuid $$;
grant execute on function public."cliente_pedido_criar"(p_client uuid, p_tipo text, p_titulo text, p_descricao text, p_para_quando date) to authenticated, anon;
create or replace function public."cliente_pedidos_listar"(p_client uuid) returns table(id uuid, tipo text, titulo text, descricao text, para_quando date, situacao text, autor text, created_at timestamp with time zone, updated_at timestamp with time zone, sou_eu boolean) language sql stable as $$ select null::uuid, null::text, null::text, null::text, null::date, null::text, null::text, null::timestamp with time zone, null::timestamp with time zone, null::boolean where false $$;
grant execute on function public."cliente_pedidos_listar"(p_client uuid) to authenticated, anon;
create or replace function public."cliente_pessoas"(p_client uuid) returns table(id uuid, nome text, username text, avatar_url text, papel text, estado text, ultimo_acesso timestamp with time zone, sou_eu boolean, senha_provisoria boolean) language sql stable as $$ select null::uuid, null::text, null::text, null::text, null::text, null::text, null::timestamp with time zone, null::boolean, null::boolean where false $$;
grant execute on function public."cliente_pessoas"(p_client uuid) to authenticated, anon;
create or replace function public."cliente_saude_registrar"() returns integer language sql stable as $$ select null::integer $$;
grant execute on function public."cliente_saude_registrar"() to authenticated, anon;
create or replace function public."cliente_segmentos_definir"(p_client_id uuid, p_temas text[]) returns void language sql stable as $$ select $$;
grant execute on function public."cliente_segmentos_definir"(p_client_id uuid, p_temas text[]) to authenticated, anon;
create or replace function public."cmc_avaliacoes_list"(p_email text, p_senha text, p_limit integer) returns setof public."cmc_avaliacoes" language sql stable as $$ select * from public."cmc_avaliacoes" where false $$;
grant execute on function public."cmc_avaliacoes_list"(p_email text, p_senha text, p_limit integer) to authenticated, anon;
create or replace function public."cmc_avaliacoes_set_status"(p_email text, p_senha text, p_id uuid, p_status text) returns void language sql stable as $$ select $$;
grant execute on function public."cmc_avaliacoes_set_status"(p_email text, p_senha text, p_id uuid, p_status text) to authenticated, anon;
create or replace function public."cmc_dashboard"(p_email text, p_senha text, p_desde timestamp with time zone) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."cmc_dashboard"(p_email text, p_senha text, p_desde timestamp with time zone) to authenticated, anon;
create or replace function public."cmc_dashboard_contatos"(p_email text, p_senha text, p_desde timestamp with time zone) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."cmc_dashboard_contatos"(p_email text, p_senha text, p_desde timestamp with time zone) to authenticated, anon;
create or replace function public."cmc_dashboard_leads"(p_email text, p_senha text, p_desde timestamp with time zone) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."cmc_dashboard_leads"(p_email text, p_senha text, p_desde timestamp with time zone) to authenticated, anon;
create or replace function public."cmc_painel_ok"(p_email text, p_senha text) returns boolean language sql stable as $$ select true $$;
grant execute on function public."cmc_painel_ok"(p_email text, p_senha text) to authenticated, anon;
create or replace function public."cmc_record_avaliacao"(p_nome text, p_email text, p_nota integer, p_depoimento text, p_media_url text, p_media_tipo text, p_visitor_id text, p_utm_source text, p_utm_medium text, p_utm_campaign text, p_origem text, p_gclid text, p_url_params jsonb, p_landing_page text) returns uuid language sql stable as $$ select null::uuid $$;
grant execute on function public."cmc_record_avaliacao"(p_nome text, p_email text, p_nota integer, p_depoimento text, p_media_url text, p_media_tipo text, p_visitor_id text, p_utm_source text, p_utm_medium text, p_utm_campaign text, p_origem text, p_gclid text, p_url_params jsonb, p_landing_page text) to authenticated, anon;
create or replace function public."cmc_record_checkout"(p_visitor_id text, p_charge_id text, p_nome text, p_email text, p_cpf_cnpj text, p_product_id text, p_plano_label text, p_forma text, p_parcelas integer, p_valor numeric, p_status text, p_utm_source text, p_utm_medium text, p_utm_campaign text, p_origem text, p_gclid text, p_url_params jsonb, p_landing_page text, p_telefone text, p_fbp text, p_fbc text, p_user_agent text) returns void language sql stable as $$ select $$;
grant execute on function public."cmc_record_checkout"(p_visitor_id text, p_charge_id text, p_nome text, p_email text, p_cpf_cnpj text, p_product_id text, p_plano_label text, p_forma text, p_parcelas integer, p_valor numeric, p_status text, p_utm_source text, p_utm_medium text, p_utm_campaign text, p_origem text, p_gclid text, p_url_params jsonb, p_landing_page text, p_telefone text, p_fbp text, p_fbc text, p_user_agent text) to authenticated, anon;
create or replace function public."cmc_save_partial"(p_visitor_id text, p_form text, p_nome text, p_email text, p_telefone text, p_cpf_cnpj text, p_product_id text, p_plano_label text, p_forma text, p_dados jsonb, p_utm_source text, p_utm_medium text, p_utm_campaign text, p_url_params jsonb, p_landing_page text) returns void language sql stable as $$ select $$;
grant execute on function public."cmc_save_partial"(p_visitor_id text, p_form text, p_nome text, p_email text, p_telefone text, p_cpf_cnpj text, p_product_id text, p_plano_label text, p_forma text, p_dados jsonb, p_utm_source text, p_utm_medium text, p_utm_campaign text, p_url_params jsonb, p_landing_page text) to authenticated, anon;
create or replace function public."cmc_track_event"(p_event text, p_page text, p_params jsonb, p_visitor_id text, p_utm_source text, p_utm_medium text, p_utm_campaign text, p_referrer text) returns void language sql stable as $$ select $$;
grant execute on function public."cmc_track_event"(p_event text, p_page text, p_params jsonb, p_visitor_id text, p_utm_source text, p_utm_medium text, p_utm_campaign text, p_referrer text) to authenticated, anon;
-- ignorada (assinatura não suportada no esboço): comentarios_assina() returns trigger
create or replace function public."concessao_explicita"(p_modulo text, p_min integer) returns boolean language sql stable as $$ select true $$;
grant execute on function public."concessao_explicita"(p_modulo text, p_min integer) to authenticated, anon;
create or replace function public."conferir_permissoes"() returns table(gravidade text, tipo text, onde text, detalhe text) language sql stable as $$ select null::text, null::text, null::text, null::text where false $$;
grant execute on function public."conferir_permissoes"() to authenticated, anon;
create or replace function public."conteudo_definir_oportunidade"(p_conteudo_id uuid, p_oportunidade_id uuid) returns void language sql stable as $$ select $$;
grant execute on function public."conteudo_definir_oportunidade"(p_conteudo_id uuid, p_oportunidade_id uuid) to authenticated, anon;
-- ignorada (assinatura não suportada no esboço): conteudo_video_so_edicao() returns trigger
create or replace function public."conteudos_publicar_vencidos"() returns integer language sql stable as $$ select null::integer $$;
grant execute on function public."conteudos_publicar_vencidos"() to authenticated, anon;
create or replace function public."creditos_add"(p_email text, p_senha text, p_promo text, p_pacote text, p_creditos integer, p_valor numeric, p_nome text, p_lead_email text, p_telefone text, p_origem text, p_notas text) returns uuid language sql stable as $$ select null::uuid $$;
grant execute on function public."creditos_add"(p_email text, p_senha text, p_promo text, p_pacote text, p_creditos integer, p_valor numeric, p_nome text, p_lead_email text, p_telefone text, p_origem text, p_notas text) to authenticated, anon;
create or replace function public."creditos_list"(p_email text, p_senha text) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."creditos_list"(p_email text, p_senha text) to authenticated, anon;
create or replace function public."creditos_save_lead"(p_visitor_id text, p_promo text, p_pacote text, p_creditos integer, p_valor numeric, p_nome text, p_email text, p_telefone text, p_etapa text, p_utm_source text, p_utm_medium text, p_utm_campaign text, p_url_params jsonb, p_landing_page text) returns void language sql stable as $$ select $$;
grant execute on function public."creditos_save_lead"(p_visitor_id text, p_promo text, p_pacote text, p_creditos integer, p_valor numeric, p_nome text, p_email text, p_telefone text, p_etapa text, p_utm_source text, p_utm_medium text, p_utm_campaign text, p_url_params jsonb, p_landing_page text) to authenticated, anon;
create or replace function public."creditos_update"(p_email text, p_senha text, p_id uuid, p_status text, p_notas text) returns void language sql stable as $$ select $$;
grant execute on function public."creditos_update"(p_email text, p_senha text, p_id uuid, p_status text, p_notas text) to authenticated, anon;
create or replace function public."dashboard_resumo_contagens"() returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."dashboard_resumo_contagens"() to authenticated, anon;
create or replace function public."demandas_lixeira"() returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."demandas_lixeira"() to authenticated, anon;
create or replace function public."demandas_para_lixeira"(p_tipo text, p_ids uuid[]) returns integer language sql stable as $$ select null::integer $$;
grant execute on function public."demandas_para_lixeira"(p_tipo text, p_ids uuid[]) to authenticated, anon;
create or replace function public."demandas_restaurar"(p_tipo text, p_ids uuid[]) returns integer language sql stable as $$ select null::integer $$;
grant execute on function public."demandas_restaurar"(p_tipo text, p_ids uuid[]) to authenticated, anon;
create or replace function public."design_aprovar_interno"(p_versao_id uuid) returns void language sql stable as $$ select $$;
grant execute on function public."design_aprovar_interno"(p_versao_id uuid) to authenticated, anon;
create or replace function public."design_arquivo_de_aprovacao_visivel"(p_caminho text) returns boolean language sql stable as $$ select true $$;
grant execute on function public."design_arquivo_de_aprovacao_visivel"(p_caminho text) to authenticated, anon;
create or replace function public."design_arquivo_registrar"(p_versao_id uuid, p_papel text, p_nome text, p_caminho text, p_mime text, p_tamanho bigint, p_caminho_thumb text, p_parte_tipo text, p_parte_id uuid, p_parte_posicao integer, p_largura integer, p_altura integer) returns uuid language sql stable as $$ select null::uuid $$;
grant execute on function public."design_arquivo_registrar"(p_versao_id uuid, p_papel text, p_nome text, p_caminho text, p_mime text, p_tamanho bigint, p_caminho_thumb text, p_parte_tipo text, p_parte_id uuid, p_parte_posicao integer, p_largura integer, p_altura integer) to authenticated, anon;
create or replace function public."design_arquivo_remover_rascunho"(p_arquivo_id uuid) returns void language sql stable as $$ select $$;
grant execute on function public."design_arquivo_remover_rascunho"(p_arquivo_id uuid) to authenticated, anon;
create or replace function public."design_arquivos_efetivos"(p_deliverable_id uuid) returns setof public."design_arquivos" language sql stable as $$ select * from public."design_arquivos" where false $$;
grant execute on function public."design_arquivos_efetivos"(p_deliverable_id uuid) to authenticated, anon;
create or replace function public."design_assumir_demanda_linha"(p_linha_id uuid) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."design_assumir_demanda_linha"(p_linha_id uuid) to authenticated, anon;
create or replace function public."design_atribuir"(p_deliverable_id uuid, p_designer_id uuid) returns void language sql stable as $$ select $$;
grant execute on function public."design_atribuir"(p_deliverable_id uuid, p_designer_id uuid) to authenticated, anon;
-- ignorada (assinatura não suportada no esboço): design_briefing_so_em_producao() returns trigger
create or replace function public."design_canal_rotulo"(p text) returns text language sql stable as $$ select null::text $$;
grant execute on function public."design_canal_rotulo"(p text) to authenticated, anon;
create or replace function public."design_criar_manual"(p_titulo text, p_client_id uuid, p_tipo text, p_descricao text, p_designer_id uuid, p_prazo date, p_prioridade text) returns uuid language sql stable as $$ select null::uuid $$;
grant execute on function public."design_criar_manual"(p_titulo text, p_client_id uuid, p_tipo text, p_descricao text, p_designer_id uuid, p_prazo date, p_prioridade text) to authenticated, anon;
create or replace function public."design_definir_prazo_prioridade"(p_deliverable_id uuid, p_prazo date, p_prioridade text) returns void language sql stable as $$ select $$;
grant execute on function public."design_definir_prazo_prioridade"(p_deliverable_id uuid, p_prazo date, p_prioridade text) to authenticated, anon;
create or replace function public."design_enviar_cliente"(p_versao_id uuid, p_observacao text) returns uuid language sql stable as $$ select null::uuid $$;
grant execute on function public."design_enviar_cliente"(p_versao_id uuid, p_observacao text) to authenticated, anon;
create or replace function public."design_finalizar"(p_deliverable_id uuid) returns void language sql stable as $$ select $$;
grant execute on function public."design_finalizar"(p_deliverable_id uuid) to authenticated, anon;
create or replace function public."design_gerar_da_linha"(p_linha_id uuid) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."design_gerar_da_linha"(p_linha_id uuid) to authenticated, anon;
create or replace function public."design_gerar_do_conteudo"(p_conteudo_id uuid) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."design_gerar_do_conteudo"(p_conteudo_id uuid) to authenticated, anon;
create or replace function public."design_mover_status"(p_ids uuid[], p_status text) returns integer language sql stable as $$ select null::integer $$;
grant execute on function public."design_mover_status"(p_ids uuid[], p_status text) to authenticated, anon;
create or replace function public."design_parte_revisar"(p_arquivo_id uuid, p_decisao text, p_mensagem text) returns void language sql stable as $$ select $$;
grant execute on function public."design_parte_revisar"(p_arquivo_id uuid, p_decisao text, p_mensagem text) to authenticated, anon;
create or replace function public."design_partes_canonicas"(p_deliverable_id uuid) returns table(parte_tipo text, parte_id uuid, posicao integer, rotulo text) language sql stable as $$ select null::text, null::uuid, null::integer, null::text where false $$;
grant execute on function public."design_partes_canonicas"(p_deliverable_id uuid) to authenticated, anon;
create or replace function public."design_pode_acessar"(p_deliverable_id uuid) returns boolean language sql stable as $$ select true $$;
grant execute on function public."design_pode_acessar"(p_deliverable_id uuid) to authenticated, anon;
create or replace function public."design_processar_evento"(p_evento_id uuid) returns void language sql stable as $$ select $$;
grant execute on function public."design_processar_evento"(p_evento_id uuid) to authenticated, anon;
create or replace function public."design_registrar_decisao_cliente"(p_deliverable_id uuid, p_decisao text, p_canal text, p_observacao text, p_partes jsonb) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."design_registrar_decisao_cliente"(p_deliverable_id uuid, p_decisao text, p_canal text, p_observacao text, p_partes jsonb) to authenticated, anon;
create or replace function public."design_revisao_fechar"(p_versao_id uuid) returns text language sql stable as $$ select null::text $$;
grant execute on function public."design_revisao_fechar"(p_versao_id uuid) to authenticated, anon;
create or replace function public."design_solicitar_ajuste"(p_versao_id uuid, p_mensagem text) returns void language sql stable as $$ select $$;
grant execute on function public."design_solicitar_ajuste"(p_versao_id uuid, p_mensagem text) to authenticated, anon;
-- ignorada (assinatura não suportada no esboço): design_sync_decisao_cliente() returns trigger
create or replace function public."design_tipo_para_conteudo"(p_tipo_conteudo text, p_precisa_capa boolean) returns text language sql stable as $$ select null::text $$;
grant execute on function public."design_tipo_para_conteudo"(p_tipo_conteudo text, p_precisa_capa boolean) to authenticated, anon;
create or replace function public."design_versao_enviar"(p_versao_id uuid, p_observacao text, p_via text, p_canal text) returns void language sql stable as $$ select $$;
grant execute on function public."design_versao_enviar"(p_versao_id uuid, p_observacao text, p_via text, p_canal text) to authenticated, anon;
create or replace function public."design_versao_rascunho"(p_deliverable_id uuid) returns uuid language sql stable as $$ select null::uuid $$;
grant execute on function public."design_versao_rascunho"(p_deliverable_id uuid) to authenticated, anon;
create or replace function public."eh_videomaker_elegivel"(p_id uuid) returns boolean language sql stable as $$ select true $$;
grant execute on function public."eh_videomaker_elegivel"(p_id uuid) to authenticated, anon;
create or replace function public."em_silencio"(p_id uuid, p_em timestamp with time zone) returns boolean language sql stable as $$ select true $$;
grant execute on function public."em_silencio"(p_id uuid, p_em timestamp with time zone) to authenticated, anon;
create or replace function public."equipe_recado_definir"(p_texto text, p_ate date, p_tom text) returns void language sql stable as $$ select $$;
grant execute on function public."equipe_recado_definir"(p_texto text, p_ate date, p_tom text) to authenticated, anon;
create or replace function public."erro_app_registrar"(p_mensagem text, p_origem text, p_tela text, p_versao text, p_plataforma text) returns void language sql stable as $$ select $$;
grant execute on function public."erro_app_registrar"(p_mensagem text, p_origem text, p_tela text, p_versao text, p_plataforma text) to authenticated, anon;
create or replace function public."exigir_nivel"(p_modulo text, p_min integer) returns void language sql stable as $$ select $$;
grant execute on function public."exigir_nivel"(p_modulo text, p_min integer) to authenticated, anon;
create or replace function public."expediente_equipe"() returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."expediente_equipe"() to authenticated, anon;
create or replace function public."expediente_equipe_gravar"(p jsonb) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."expediente_equipe_gravar"(p jsonb) to authenticated, anon;
create or replace function public."funcao_acao_definir"(p_funcao text, p_acao text, p_permitido boolean) returns void language sql stable as $$ select $$;
grant execute on function public."funcao_acao_definir"(p_funcao text, p_acao text, p_permitido boolean) to authenticated, anon;
create or replace function public."funcao_personalizada_excluir"(p_id text) returns void language sql stable as $$ select $$;
grant execute on function public."funcao_personalizada_excluir"(p_id text) to authenticated, anon;
create or replace function public."funcao_personalizada_salvar"(p_id text, p_rotulo text, p_descricao text, p_base text, p_modulos jsonb) returns text language sql stable as $$ select null::text $$;
grant execute on function public."funcao_personalizada_salvar"(p_id text, p_rotulo text, p_descricao text, p_base text, p_modulos jsonb) to authenticated, anon;
create or replace function public."gestao_colaboradores"(p_de date, p_ate date) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."gestao_colaboradores"(p_de date, p_ate date) to authenticated, anon;
create or replace function public."gestao_contratado"(p_ano integer, p_mes integer) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."gestao_contratado"(p_ano integer, p_mes integer) to authenticated, anon;
create or replace function public."gestao_painel"() returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."gestao_painel"() to authenticated, anon;
create or replace function public."gestao_prazos"(p_meses integer) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."gestao_prazos"(p_meses integer) to authenticated, anon;
create or replace function public."gestao_riscos"() returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."gestao_riscos"() to authenticated, anon;
create or replace function public."gravacao_agendar"(p_gravacao_id uuid, p_data date, p_hora_inicio time without time zone, p_hora_fim time without time zone, p_motivo text) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."gravacao_agendar"(p_gravacao_id uuid, p_data date, p_hora_inicio time without time zone, p_hora_fim time without time zone, p_motivo text) to authenticated, anon;
create or replace function public."gravacao_cancelar"(p_gravacao_id uuid, p_motivo text) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."gravacao_cancelar"(p_gravacao_id uuid, p_motivo text) to authenticated, anon;
create or replace function public."gravacao_concluir"(p_gravacao_id uuid) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."gravacao_concluir"(p_gravacao_id uuid) to authenticated, anon;
create or replace function public."gravacao_item_adicionar"(p_gravacao_id uuid, p_tipo text, p_roteiro_id uuid, p_conteudo_id uuid, p_titulo text, p_url text, p_observacao text) returns uuid language sql stable as $$ select null::uuid $$;
grant execute on function public."gravacao_item_adicionar"(p_gravacao_id uuid, p_tipo text, p_roteiro_id uuid, p_conteudo_id uuid, p_titulo text, p_url text, p_observacao text) to authenticated, anon;
create or replace function public."gravacao_item_editar"(p_item_id uuid, p_titulo text, p_url text, p_observacao text) returns void language sql stable as $$ select $$;
grant execute on function public."gravacao_item_editar"(p_item_id uuid, p_titulo text, p_url text, p_observacao text) to authenticated, anon;
create or replace function public."gravacao_item_marcar"(p_item_id uuid, p_gravado boolean) returns void language sql stable as $$ select $$;
grant execute on function public."gravacao_item_marcar"(p_item_id uuid, p_gravado boolean) to authenticated, anon;
create or replace function public."gravacao_item_mover"(p_item_id uuid, p_delta integer) returns void language sql stable as $$ select $$;
grant execute on function public."gravacao_item_mover"(p_item_id uuid, p_delta integer) to authenticated, anon;
create or replace function public."gravacao_item_remover"(p_item_id uuid) returns void language sql stable as $$ select $$;
grant execute on function public."gravacao_item_remover"(p_item_id uuid) to authenticated, anon;
create or replace function public."gravacao_liberar_portal"(p_id uuid, p_visivel boolean) returns void language sql stable as $$ select $$;
grant execute on function public."gravacao_liberar_portal"(p_id uuid, p_visivel boolean) to authenticated, anon;
create or replace function public."gravacao_preparacao"(p_gravacao_id uuid) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."gravacao_preparacao"(p_gravacao_id uuid) to authenticated, anon;
create or replace function public."gravacao_referencias_linha"(p_gravacao_id uuid) returns table(linha_id uuid, conteudo_id uuid, conteudo_titulo text, conteudo_tipo text, origem text, link text, uso text, automatico boolean) language sql stable as $$ select null::uuid, null::uuid, null::text, null::text, null::text, null::text, null::text, null::boolean where false $$;
grant execute on function public."gravacao_referencias_linha"(p_gravacao_id uuid) to authenticated, anon;
create or replace function public."gravacao_videomakers"(g gravacoes) returns uuid[] language sql stable as $$ select null::uuid[] $$;
grant execute on function public."gravacao_videomakers"(g gravacoes) to authenticated, anon;
create or replace function public."gravacoes_fixas_gerar_agora"() returns integer language sql stable as $$ select null::integer $$;
grant execute on function public."gravacoes_fixas_gerar_agora"() to authenticated, anon;
-- ignorada (assinatura não suportada no esboço): gravacoes_historico_depois() returns trigger
-- ignorada (assinatura não suportada no esboço): gravacoes_ocorrencias_sincronizar() returns trigger
-- ignorada (assinatura não suportada no esboço): gravacoes_preparacao_resumo() returns SETOF jsonb
-- ignorada (assinatura não suportada no esboço): gravacoes_regras_antes() returns trigger
create or replace function public."ia_acao_estado"(p_mensagem uuid, p_indice integer, p_estado text) returns boolean language sql stable as $$ select true $$;
grant execute on function public."ia_acao_estado"(p_mensagem uuid, p_indice integer, p_estado text) to authenticated, anon;
create or replace function public."ia_uso_resumo"(p_dias integer) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."ia_uso_resumo"(p_dias integer) to authenticated, anon;
create or replace function public."jogo_ranking"() returns table(nome text, pontos integer) language sql stable as $$ select null::text, null::integer where false $$;
grant execute on function public."jogo_ranking"() to authenticated, anon;
create or replace function public."jogo_ranking_v2"(p_jogo text) returns table(nome text, pontos integer) language sql stable as $$ select null::text, null::integer where false $$;
grant execute on function public."jogo_ranking_v2"(p_jogo text) to authenticated, anon;
create or replace function public."jogo_registrar"(p_pontos integer) returns void language sql stable as $$ select $$;
grant execute on function public."jogo_registrar"(p_pontos integer) to authenticated, anon;
create or replace function public."jogo_registrar_v2"(p_pontos integer, p_jogo text) returns void language sql stable as $$ select $$;
grant execute on function public."jogo_registrar_v2"(p_pontos integer, p_jogo text) to authenticated, anon;
create or replace function public."kanban_mover"(p_id uuid, p_coluna text, p_posicao double precision) returns text language sql stable as $$ select null::text $$;
grant execute on function public."kanban_mover"(p_id uuid, p_coluna text, p_posicao double precision) to authenticated, anon;
-- ignorada (assinatura não suportada no esboço): kanban_reagir_evento() returns trigger
create or replace function public."leads_central"(p_email text, p_senha text, p_desde timestamp with time zone) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."leads_central"(p_email text, p_senha text, p_desde timestamp with time zone) to authenticated, anon;
create or replace function public."legenda_apagar"(p_id uuid) returns void language sql stable as $$ select $$;
grant execute on function public."legenda_apagar"(p_id uuid) to authenticated, anon;
create or replace function public."legenda_salvar"(p_client uuid, p_demanda uuid, p_nome text, p_original text, p_corrigido text, p_total integer, p_alteradas integer) returns uuid language sql stable as $$ select null::uuid $$;
grant execute on function public."legenda_salvar"(p_client uuid, p_demanda uuid, p_nome text, p_original text, p_corrigido text, p_total integer, p_alteradas integer) to authenticated, anon;
create or replace function public."legenda_termo_remover"(p_id uuid) returns void language sql stable as $$ select $$;
grant execute on function public."legenda_termo_remover"(p_id uuid) to authenticated, anon;
create or replace function public."legenda_termo_salvar"(p_client uuid, p_termos text[]) returns integer language sql stable as $$ select null::integer $$;
grant execute on function public."legenda_termo_salvar"(p_client uuid, p_termos text[]) to authenticated, anon;
create or replace function public."limite_admin"(p_acao text) returns text language sql stable as $$ select null::text $$;
grant execute on function public."limite_admin"(p_acao text) to authenticated, anon;
create or replace function public."limites_admin_padrao"() returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."limites_admin_padrao"() to authenticated, anon;
create or replace function public."linha_aplicar_pacote"(p_linha uuid, p_pacote uuid) returns integer language sql stable as $$ select null::integer $$;
grant execute on function public."linha_aplicar_pacote"(p_linha uuid, p_pacote uuid) to authenticated, anon;
create or replace function public."linha_concluir"(p_linha_id uuid, p_responsavel_design_id uuid) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."linha_concluir"(p_linha_id uuid, p_responsavel_design_id uuid) to authenticated, anon;
create or replace function public."linha_montar_snapshot"(p_linha_id uuid) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."linha_montar_snapshot"(p_linha_id uuid) to authenticated, anon;
-- ignorada (assinatura não suportada no esboço): linhas_notificar_status() returns trigger
create or replace function public."manutencao_definir"(p_ativo boolean, p_mensagem text, p_inicio_min integer, p_duracao_min integer, p_portal boolean, p_inicio_em timestamp with time zone) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."manutencao_definir"(p_ativo boolean, p_mensagem text, p_inicio_min integer, p_duracao_min integer, p_portal boolean, p_inicio_em timestamp with time zone) to authenticated, anon;
create or replace function public."mapa_situacao_de_conteudo"(p_status text, p_formato text) returns text language sql stable as $$ select null::text $$;
grant execute on function public."mapa_situacao_de_conteudo"(p_status text, p_formato text) to authenticated, anon;
create or replace function public."medico_achados"() returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."medico_achados"() to authenticated, anon;
create or replace function public."meu_dia"() returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."meu_dia"() to authenticated, anon;
create or replace function public."meu_email_resumo"() returns text language sql stable as $$ select null::text $$;
grant execute on function public."meu_email_resumo"() to authenticated, anon;
create or replace function public."meu_email_resumo_definir"(p_email text) returns void language sql stable as $$ select $$;
grant execute on function public."meu_email_resumo_definir"(p_email text) to authenticated, anon;
create or replace function public."meu_papel"() returns text language sql stable as $$ select null::text $$;
grant execute on function public."meu_papel"() to authenticated, anon;
create or replace function public."meu_papel_cliente"(p_client uuid) returns text language sql stable as $$ select null::text $$;
grant execute on function public."meu_papel_cliente"(p_client uuid) to authenticated, anon;
create or replace function public."meu_status_definir"(p_status text, p_recado text) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."meu_status_definir"(p_status text, p_recado text) to authenticated, anon;
create or replace function public."minha_funcao"() returns text language sql stable as $$ select null::text $$;
grant execute on function public."minha_funcao"() to authenticated, anon;
create or replace function public."minhas_acoes"() returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."minhas_acoes"() to authenticated, anon;
create or replace function public."minhas_empresas"() returns json language sql stable as $$ select null::json $$;
grant execute on function public."minhas_empresas"() to authenticated, anon;
create or replace function public."modulo_desligar"(p_modulo text, p_desligado boolean, p_motivo text) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."modulo_desligar"(p_modulo text, p_desligado boolean, p_motivo text) to authenticated, anon;
create or replace function public."modulos_efetivos"(p_id uuid) returns text[] language sql stable as $$ select null::text[] $$;
grant execute on function public."modulos_efetivos"(p_id uuid) to authenticated, anon;
create or replace function public."modulos_niveis"(p_id uuid) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."modulos_niveis"(p_id uuid) to authenticated, anon;
create or replace function public."municipios_aplicar_lote"(p_itens jsonb, p_erro text, p_disparo text) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."municipios_aplicar_lote"(p_itens jsonb, p_erro text, p_disparo text) to authenticated, anon;
create or replace function public."nivel_modulo"(p_modulo text, p_id uuid) returns integer language sql stable as $$ select null::integer $$;
grant execute on function public."nivel_modulo"(p_modulo text, p_id uuid) to authenticated, anon;
create or replace function public."notif_categoria"(p_tipo text) returns text language sql stable as $$ select null::text $$;
grant execute on function public."notif_categoria"(p_tipo text) to authenticated, anon;
create or replace function public."notif_corta"(t text, n integer) returns text language sql stable as $$ select null::text $$;
grant execute on function public."notif_corta"(t text, n integer) to authenticated, anon;
create or replace function public."notif_destinatarios"(p_diretos uuid[], p_pref_direto text, p_funcoes text[], p_pref_funcao text, p_pref_admin text, p_ator uuid, p_excluir uuid[]) returns table(perfil_id uuid, silenciosa boolean, rota text) language sql stable as $$ select null::uuid, null::boolean, null::text where false $$;
grant execute on function public."notif_destinatarios"(p_diretos uuid[], p_pref_direto text, p_funcoes text[], p_pref_funcao text, p_pref_admin text, p_ator uuid, p_excluir uuid[]) to authenticated, anon;
create or replace function public."notif_deve_receber"(p perfis, p_cat text, p_tipo text) returns boolean language sql stable as $$ select true $$;
grant execute on function public."notif_deve_receber"(p perfis, p_cat text, p_tipo text) to authenticated, anon;
create or replace function public."notif_dia"(p date) returns text language sql stable as $$ select null::text $$;
grant execute on function public."notif_dia"(p date) to authenticated, anon;
create or replace function public."notif_dia_hora"(p timestamp with time zone, p_sem_horario boolean) returns text language sql stable as $$ select null::text $$;
grant execute on function public."notif_dia_hora"(p timestamp with time zone, p_sem_horario boolean) to authenticated, anon;
create or replace function public."notif_entregar"(p_evento uuid, p_tipo text, p_titulo text, p_mensagem text, p_link text, p_client_id uuid, p_diretos uuid[], p_pref_direto text, p_funcoes text[], p_pref_funcao text, p_pref_admin text, p_ator uuid, p_dados jsonb, p_excluir uuid[], p_titulo_geral text) returns integer language sql stable as $$ select null::integer $$;
grant execute on function public."notif_entregar"(p_evento uuid, p_tipo text, p_titulo text, p_mensagem text, p_link text, p_client_id uuid, p_diretos uuid[], p_pref_direto text, p_funcoes text[], p_pref_funcao text, p_pref_admin text, p_ator uuid, p_dados jsonb, p_excluir uuid[], p_titulo_geral text) to authenticated, anon;
create or replace function public."notif_ha_dias"(p integer) returns text language sql stable as $$ select null::text $$;
grant execute on function public."notif_ha_dias"(p integer) to authenticated, anon;
create or replace function public."notif_hoje"() returns date language sql stable as $$ select null::date $$;
grant execute on function public."notif_hoje"() to authenticated, anon;
create or replace function public."notif_marcar_lida"(p_id uuid) returns void language sql stable as $$ select $$;
grant execute on function public."notif_marcar_lida"(p_id uuid) to authenticated, anon;
create or replace function public."notif_marcar_todas"() returns integer language sql stable as $$ select null::integer $$;
grant execute on function public."notif_marcar_todas"() to authenticated, anon;
create or replace function public."notif_mes"(p_mes integer, p_ano integer) returns text language sql stable as $$ select null::text $$;
grant execute on function public."notif_mes"(p_mes integer, p_ano integer) to authenticated, anon;
create or replace function public."notif_pref"(p_prefs jsonb, p_chave text) returns boolean language sql stable as $$ select true $$;
grant execute on function public."notif_pref"(p_prefs jsonb, p_chave text) to authenticated, anon;
create or replace function public."notif_pref_ativa"(p_prefs jsonb, p_chave text) returns boolean language sql stable as $$ select true $$;
grant execute on function public."notif_pref_ativa"(p_prefs jsonb, p_chave text) to authenticated, anon;
create or replace function public."notif_quando"(p timestamp with time zone, p_sem_hora boolean) returns text language sql stable as $$ select null::text $$;
grant execute on function public."notif_quando"(p timestamp with time zone, p_sem_hora boolean) to authenticated, anon;
create or replace function public."notif_rotulo"(p_cat text) returns text language sql stable as $$ select null::text $$;
grant execute on function public."notif_rotulo"(p_cat text) to authenticated, anon;
create or replace function public."notif_verificar_agendados"() returns void language sql stable as $$ select $$;
grant execute on function public."notif_verificar_agendados"() to authenticated, anon;
create or replace function public."notificar_teste"() returns void language sql stable as $$ select $$;
grant execute on function public."notificar_teste"() to authenticated, anon;
create or replace function public."notificar_teste_todos"(p_grupo text) returns integer language sql stable as $$ select null::integer $$;
grant execute on function public."notificar_teste_todos"(p_grupo text) to authenticated, anon;
create or replace function public."novidades_definir"(p_lista jsonb) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."novidades_definir"(p_lista jsonb) to authenticated, anon;
create or replace function public."novidades_ocultar"(p_ids jsonb) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."novidades_ocultar"(p_ids jsonb) to authenticated, anon;
create or replace function public."op_candidato_duplicata"(p_nome text, p_mes integer, p_dia integer, p_fonte text, p_palavras_pt jsonb, p_excluir uuid) returns uuid language sql stable as $$ select null::uuid $$;
grant execute on function public."op_candidato_duplicata"(p_nome text, p_mes integer, p_dia integer, p_fonte text, p_palavras_pt jsonb, p_excluir uuid) to authenticated, anon;
create or replace function public."op_item_valido"(it jsonb) returns boolean language sql stable as $$ select true $$;
grant execute on function public."op_item_valido"(it jsonb) to authenticated, anon;
create or replace function public."op_normalizar"(t text) returns text language sql stable as $$ select null::text $$;
grant execute on function public."op_normalizar"(t text) to authenticated, anon;
create or replace function public."op_palavras"(p text) returns text[] language sql stable as $$ select null::text[] $$;
grant execute on function public."op_palavras"(p text) to authenticated, anon;
create or replace function public."operacoes_marcar"(p_cliente uuid, p_ano integer, p_mes integer, p_coluna text, p_status text, p_nota text) returns void language sql stable as $$ select $$;
grant execute on function public."operacoes_marcar"(p_cliente uuid, p_ano integer, p_mes integer, p_coluna text, p_status text, p_nota text) to authenticated, anon;
create or replace function public."operacoes_mes"(p_ano integer, p_mes integer) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."operacoes_mes"(p_ano integer, p_mes integer) to authenticated, anon;
create or replace function public."oportunidade_ajustar_cliente"(p_oportunidade_id uuid, p_client_id uuid, p_decisao text) returns void language sql stable as $$ select $$;
grant execute on function public."oportunidade_ajustar_cliente"(p_oportunidade_id uuid, p_client_id uuid, p_decisao text) to authenticated, anon;
create or replace function public."oportunidade_cadastrar_manual"(p_nome text, p_tipo_data text, p_mes integer, p_dia integer, p_regra text, p_duracao integer, p_natureza text, p_abrangencia text, p_categorias text[], p_tags text[], p_geral boolean, p_confiabilidade text, p_descricao text, p_fonte_id text, p_fonte_url text, p_fonte_detalhe text, p_aliases text[]) returns uuid language sql stable as $$ select null::uuid $$;
grant execute on function public."oportunidade_cadastrar_manual"(p_nome text, p_tipo_data text, p_mes integer, p_dia integer, p_regra text, p_duracao integer, p_natureza text, p_abrangencia text, p_categorias text[], p_tags text[], p_geral boolean, p_confiabilidade text, p_descricao text, p_fonte_id text, p_fonte_url text, p_fonte_detalhe text, p_aliases text[]) to authenticated, anon;
create or replace function public."oportunidade_definir_estado"(p_id uuid, p_ativo boolean, p_revisao text) returns void language sql stable as $$ select $$;
grant execute on function public."oportunidade_definir_estado"(p_id uuid, p_ativo boolean, p_revisao text) to authenticated, anon;
create or replace function public."oportunidade_desvincular_linha"(p_oportunidade_id uuid, p_linha_id uuid) returns void language sql stable as $$ select $$;
grant execute on function public."oportunidade_desvincular_linha"(p_oportunidade_id uuid, p_linha_id uuid) to authenticated, anon;
create or replace function public."oportunidade_tem_interesse"(p_id uuid) returns boolean language sql stable as $$ select true $$;
grant execute on function public."oportunidade_tem_interesse"(p_id uuid) to authenticated, anon;
create or replace function public."oportunidade_unir"(p_manter uuid, p_duplicata uuid) returns void language sql stable as $$ select $$;
grant execute on function public."oportunidade_unir"(p_manter uuid, p_duplicata uuid) to authenticated, anon;
create or replace function public."oportunidade_vincular_linha"(p_oportunidade_id uuid, p_linha_id uuid, p_data date, p_observacao text) returns void language sql stable as $$ select $$;
grant execute on function public."oportunidade_vincular_linha"(p_oportunidade_id uuid, p_linha_id uuid, p_data date, p_observacao text) to authenticated, anon;
create or replace function public."oportunidades_aplicar_lote"(p_fonte text, p_itens jsonb, p_erro text, p_disparo text) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."oportunidades_aplicar_lote"(p_fonte text, p_itens jsonb, p_erro text, p_disparo text) to authenticated, anon;
create or replace function public."oportunidades_do_dia"(p_dia date) returns table(id uuid, nome text, natureza text, abrangencia text, geral boolean, ordem integer) language sql stable as $$ select null::uuid, null::text, null::text, null::text, null::boolean, null::integer where false $$;
grant execute on function public."oportunidades_do_dia"(p_dia date) to authenticated, anon;
create or replace function public."oportunidades_posso_sincronizar"() returns boolean language sql stable as $$ select true $$;
grant execute on function public."oportunidades_posso_sincronizar"() to authenticated, anon;
create or replace function public."oportunidades_proximas"(p_dias integer) returns table(dia date, nome text, ordem integer) language sql stable as $$ select null::date, null::text, null::integer where false $$;
grant execute on function public."oportunidades_proximas"(p_dias integer) to authenticated, anon;
create or replace function public."otto_acao"(p_perfil uuid, p_acao text, p_dados jsonb) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."otto_acao"(p_perfil uuid, p_acao text, p_dados jsonb) to authenticated, anon;
create or replace function public."pacotes_uso"() returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."pacotes_uso"() to authenticated, anon;
create or replace function public."painel_producao_contagens"(p_de date, p_ate date, p_cliente_id uuid) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."painel_producao_contagens"(p_de date, p_ate date, p_cliente_id uuid) to authenticated, anon;
create or replace function public."panorama_mes"(p_ano integer, p_mes integer) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."panorama_mes"(p_ano integer, p_mes integer) to authenticated, anon;
create or replace function public."perfil_acao_definir"(p_perfil uuid, p_acao text, p_efeito text) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."perfil_acao_definir"(p_perfil uuid, p_acao text, p_efeito text) to authenticated, anon;
create or replace function public."perfil_definir_cargos"(p_id uuid, p_cargos text[]) returns text[] language sql stable as $$ select null::text[] $$;
grant execute on function public."perfil_definir_cargos"(p_id uuid, p_cargos text[]) to authenticated, anon;
create or replace function public."perfil_email_definir"(p_perfil uuid, p_email text) returns text language sql stable as $$ select null::text $$;
grant execute on function public."perfil_email_definir"(p_perfil uuid, p_email text) to authenticated, anon;
create or replace function public."perfil_heartbeat"() returns timestamp with time zone language sql stable as $$ select null::timestamp with time zone $$;
grant execute on function public."perfil_heartbeat"() to authenticated, anon;
create or replace function public."perfil_parceiro_definir"(p_perfil uuid, p_parceiro boolean) returns void language sql stable as $$ select $$;
grant execute on function public."perfil_parceiro_definir"(p_perfil uuid, p_parceiro boolean) to authenticated, anon;
create or replace function public."perfil_preferencias_gravar"(p jsonb) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."perfil_preferencias_gravar"(p jsonb) to authenticated, anon;
create or replace function public."perfis_emails"() returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."perfis_emails"() to authenticated, anon;
-- ignorada (assinatura não suportada no esboço): perfis_presenca_sync() returns trigger
create or replace function public."pode_acao"(p_acao text) returns boolean language sql stable as $$ select true $$;
grant execute on function public."pode_acao"(p_acao text) to authenticated, anon;
create or replace function public."pode_legendas"(p_min integer) returns boolean language sql stable as $$ select true $$;
grant execute on function public."pode_legendas"(p_min integer) to authenticated, anon;
create or replace function public."pode_nivel"(p_modulo text, p_min integer) returns boolean language sql stable as $$ select true $$;
grant execute on function public."pode_nivel"(p_modulo text, p_min integer) to authenticated, anon;
create or replace function public."pode_nivel_acao"(p_acao text) returns boolean language sql stable as $$ select true $$;
grant execute on function public."pode_nivel_acao"(p_acao text) to authenticated, anon;
create or replace function public."pode_ver_wa"() returns boolean language sql stable as $$ select true $$;
grant execute on function public."pode_ver_wa"() to authenticated, anon;
create or replace function public."ponte_usar"(p_jti uuid, p_perfil uuid) returns boolean language sql stable as $$ select true $$;
grant execute on function public."ponte_usar"(p_jti uuid, p_perfil uuid) to authenticated, anon;
create or replace function public."portal_gravacoes_dados"() returns table(id uuid, client_id uuid, nome text, data_gravacao date, situacao text, status_cliente text, visivel_cliente_em timestamp with time zone, updated_at timestamp with time zone, roteiros jsonb) language sql stable as $$ select null::uuid, null::uuid, null::text, null::date, null::text, null::text, null::timestamp with time zone, null::timestamp with time zone, null::jsonb where false $$;
grant execute on function public."portal_gravacoes_dados"() to authenticated, anon;
create or replace function public."portal_status_amigavel"(p_status text, p_aprovacao text) returns text language sql stable as $$ select null::text $$;
grant execute on function public."portal_status_amigavel"(p_status text, p_aprovacao text) to authenticated, anon;
create or replace function public."posso_ver_cliente"(alvo uuid) returns boolean language sql stable as $$ select true $$;
grant execute on function public."posso_ver_cliente"(alvo uuid) to authenticated, anon;
create or replace function public."prazos_em_risco"() returns table(tipo text, id uuid, titulo text, client_id uuid, cliente text, prazo date, responsavel uuid, responsavel_nome text, motivo text, link text) language sql stable as $$ select null::text, null::uuid, null::text, null::uuid, null::text, null::date, null::uuid, null::text, null::text, null::text where false $$;
grant execute on function public."prazos_em_risco"() to authenticated, anon;
create or replace function public."prazos_em_risco_lista"() returns table(tipo text, id uuid, titulo text, client_id uuid, cliente text, prazo date, responsavel uuid, responsavel_nome text, motivo text, link text) language sql stable as $$ select null::text, null::uuid, null::text, null::uuid, null::text, null::date, null::uuid, null::text, null::text, null::text where false $$;
grant execute on function public."prazos_em_risco_lista"() to authenticated, anon;
create or replace function public."projeto_avulso_avancar"(p_id uuid, p_acao text, p_drive text) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."projeto_avulso_avancar"(p_id uuid, p_acao text, p_drive text) to authenticated, anon;
create or replace function public."projeto_avulso_criar"(p_client uuid, p_tipo text, p_nome text, p_qtd integer, p_prazo date, p_drive text, p_obs text, p_videomaker uuid, p_data_gravacao date) returns uuid language sql stable as $$ select null::uuid $$;
grant execute on function public."projeto_avulso_criar"(p_client uuid, p_tipo text, p_nome text, p_qtd integer, p_prazo date, p_drive text, p_obs text, p_videomaker uuid, p_data_gravacao date) to authenticated, anon;
create or replace function public."projetos_avulsos_listar"(p_client uuid, p_abertos boolean) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."projetos_avulsos_listar"(p_client uuid, p_abertos boolean) to authenticated, anon;
create or replace function public."promo1010_recent_leads"(p_token text, p_limit integer) returns setof public."promo1010_leads" language sql stable as $$ select * from public."promo1010_leads" where false $$;
grant execute on function public."promo1010_recent_leads"(p_token text, p_limit integer) to authenticated, anon;
create or replace function public."promo1010_upsert_lead"(p_visitor_id text, p_stage text, p_status text, p_name text, p_email text, p_phone text, p_utm_source text, p_utm_medium text, p_utm_campaign text, p_origem text, p_gclid text, p_attribution jsonb, p_url_params jsonb, p_landing_page text) returns void language sql stable as $$ select $$;
grant execute on function public."promo1010_upsert_lead"(p_visitor_id text, p_stage text, p_status text, p_name text, p_email text, p_phone text, p_utm_source text, p_utm_medium text, p_utm_campaign text, p_origem text, p_gclid text, p_attribution jsonb, p_url_params jsonb, p_landing_page text) to authenticated, anon;
create or replace function public."push_registrar"(p_endpoint text, p_p256dh text, p_auth text, p_user_agent text) returns uuid language sql stable as $$ select null::uuid $$;
grant execute on function public."push_registrar"(p_endpoint text, p_p256dh text, p_auth text, p_user_agent text) to authenticated, anon;
create or replace function public."recado_arquivar"(p_id uuid) returns void language sql stable as $$ select $$;
grant execute on function public."recado_arquivar"(p_id uuid) to authenticated, anon;
create or replace function public."recado_salvar"(p_client uuid, p_tipo text, p_titulo text, p_texto text, p_ate date) returns uuid language sql stable as $$ select null::uuid $$;
grant execute on function public."recado_salvar"(p_client uuid, p_tipo text, p_titulo text, p_texto text, p_ate date) to authenticated, anon;
create or replace function public."redistribuicao_sugestoes"() returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."redistribuicao_sugestoes"() to authenticated, anon;
create or replace function public."ref_uso_decidir"(p_linha_id uuid, p_conteudo_id uuid, p_link text, p_uso text) returns void language sql stable as $$ select $$;
grant execute on function public."ref_uso_decidir"(p_linha_id uuid, p_conteudo_id uuid, p_link text, p_uso text) to authenticated, anon;
create or replace function public."relatorio_mes"(p_ano integer, p_mes integer) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."relatorio_mes"(p_ano integer, p_mes integer) to authenticated, anon;
create or replace function public."resolver_login"(p_username text) returns table(perfil_id uuid, estado text, papel text) language sql stable as $$ select null::uuid, null::text, null::text where false $$;
grant execute on function public."resolver_login"(p_username text) to authenticated, anon;
create or replace function public."resumo_semanal_dados"() returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."resumo_semanal_dados"() to authenticated, anon;
create or replace function public."retrospectiva_mes"(p_ano integer, p_mes integer) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."retrospectiva_mes"(p_ano integer, p_mes integer) to authenticated, anon;
-- ignorada (assinatura não suportada no esboço): roteiros_itens_gravacao() returns trigger
-- ignorada (assinatura não suportada no esboço): roteiros_notificar_status() returns trigger
create or replace function public."saida_resumo"(p_perfil uuid) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."saida_resumo"(p_perfil uuid) to authenticated, anon;
create or replace function public."saida_transferir"(p_de uuid, p_destinos jsonb, p_excluir uuid[]) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."saida_transferir"(p_de uuid, p_destinos jsonb, p_excluir uuid[]) to authenticated, anon;
create or replace function public."satisfacao_pendente"(p_client uuid) returns boolean language sql stable as $$ select true $$;
grant execute on function public."satisfacao_pendente"(p_client uuid) to authenticated, anon;
create or replace function public."satisfacao_responder"(p_client uuid, p_nota integer, p_comentario text) returns void language sql stable as $$ select $$;
grant execute on function public."satisfacao_responder"(p_client uuid, p_nota integer, p_comentario text) to authenticated, anon;
create or replace function public."saude_sistema"() returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."saude_sistema"() to authenticated, anon;
create or replace function public."sessao_encerrar"(p_sessao uuid) returns boolean language sql stable as $$ select true $$;
grant execute on function public."sessao_encerrar"(p_sessao uuid) to authenticated, anon;
create or replace function public."sessao_valida"() returns boolean language sql stable as $$ select true $$;
grant execute on function public."sessao_valida"() to authenticated, anon;
create or replace function public."sessoes_encerrar_pessoa"(p_perfil uuid) returns integer language sql stable as $$ select null::integer $$;
grant execute on function public."sessoes_encerrar_pessoa"(p_perfil uuid) to authenticated, anon;
create or replace function public."sessoes_listar"() returns table(sessao uuid, perfil_id uuid, nome text, papel text, criada_em timestamp with time zone, ativa_em timestamp with time zone, aparelho text, atual boolean) language sql stable as $$ select null::uuid, null::uuid, null::text, null::text, null::timestamp with time zone, null::timestamp with time zone, null::text, null::boolean where false $$;
grant execute on function public."sessoes_listar"() to authenticated, anon;
create or replace function public."silencio_de"(p_id uuid) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."silencio_de"(p_id uuid) to authenticated, anon;
create or replace function public."silencio_gravar"(p jsonb) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."silencio_gravar"(p jsonb) to authenticated, anon;
create or replace function public."sistema_avisos"() returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."sistema_avisos"() to authenticated, anon;
create or replace function public."sistema_config_definir"(p_chave text, p_valor jsonb) returns void language sql stable as $$ select $$;
grant execute on function public."sistema_config_definir"(p_chave text, p_valor jsonb) to authenticated, anon;
create or replace function public."site_agendar"(p_nome text, p_whatsapp text, p_inicio timestamp with time zone, p_empresa text, p_cidade text, p_interesse text, p_mensagem text, p_origem jsonb) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."site_agendar"(p_nome text, p_whatsapp text, p_inicio timestamp with time zone, p_empresa text, p_cidade text, p_interesse text, p_mensagem text, p_origem jsonb) to authenticated, anon;
create or replace function public."site_api_chave_criar"(p_nome text) returns text language sql stable as $$ select null::text $$;
grant execute on function public."site_api_chave_criar"(p_nome text) to authenticated, anon;
create or replace function public."site_api_chave_revogar"(p_id uuid) returns void language sql stable as $$ select $$;
grant execute on function public."site_api_chave_revogar"(p_id uuid) to authenticated, anon;
create or replace function public."site_clientes"() returns table(nome text, logo_url text) language sql stable as $$ select null::text, null::text where false $$;
grant execute on function public."site_clientes"() to authenticated, anon;
create or replace function public."site_evento"(p_sessao text, p_tipo text, p_origem jsonb, p_pagina text, p_dispositivo text) returns void language sql stable as $$ select $$;
grant execute on function public."site_evento"(p_sessao text, p_tipo text, p_origem jsonb, p_pagina text, p_dispositivo text) to authenticated, anon;
create or replace function public."site_horarios"(p_dias integer) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."site_horarios"(p_dias integer) to authenticated, anon;
create or replace function public."site_lead_enviar"(p_nome text, p_whatsapp text, p_empresa text, p_cidade text, p_interesse text, p_mensagem text, p_origem jsonb) returns boolean language sql stable as $$ select true $$;
grant execute on function public."site_lead_enviar"(p_nome text, p_whatsapp text, p_empresa text, p_cidade text, p_interesse text, p_mensagem text, p_origem jsonb) to authenticated, anon;
create or replace function public."site_metricas"(p_dias integer) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."site_metricas"(p_dias integer) to authenticated, anon;
create or replace function public."site_numeros"() returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."site_numeros"() to authenticated, anon;
create or replace function public."sou_admin"() returns boolean language sql stable as $$ select true $$;
grant execute on function public."sou_admin"() to authenticated, anon;
create or replace function public."sou_admin_pleno"() returns boolean language sql stable as $$ select true $$;
grant execute on function public."sou_admin_pleno"() to authenticated, anon;
create or replace function public."sou_designer"() returns boolean language sql stable as $$ select true $$;
grant execute on function public."sou_designer"() to authenticated, anon;
create or replace function public."sou_equipe"() returns boolean language sql stable as $$ select true $$;
grant execute on function public."sou_equipe"() to authenticated, anon;
create or replace function public."sou_equipe_interna"() returns boolean language sql stable as $$ select true $$;
grant execute on function public."sou_equipe_interna"() to authenticated, anon;
create or replace function public."sou_financeiro"() returns boolean language sql stable as $$ select true $$;
grant execute on function public."sou_financeiro"() to authenticated, anon;
create or replace function public."sou_superadmin"() returns boolean language sql stable as $$ select true $$;
grant execute on function public."sou_superadmin"() to authenticated, anon;
create or replace function public."sou_supremo"() returns boolean language sql stable as $$ select true $$;
grant execute on function public."sou_supremo"() to authenticated, anon;
create or replace function public."sou_videomaker"() returns boolean language sql stable as $$ select true $$;
grant execute on function public."sou_videomaker"() to authenticated, anon;
-- ignorada (assinatura não suportada no esboço): status_itens_sync_conteudo() returns trigger
create or replace function public."super_avaliacoes_equipe"(p_dias integer) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."super_avaliacoes_equipe"(p_dias integer) to authenticated, anon;
create or replace function public."super_decidir"(p_id uuid, p_aprovar boolean, p_resposta text) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."super_decidir"(p_id uuid, p_aprovar boolean, p_resposta text) to authenticated, anon;
create or replace function public."super_limites"() returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."super_limites"() to authenticated, anon;
create or replace function public."super_limites_definir"(p jsonb) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."super_limites_definir"(p jsonb) to authenticated, anon;
create or replace function public."super_marcar_execucao"(p_id uuid, p_ok boolean, p_erro text) returns void language sql stable as $$ select $$;
grant execute on function public."super_marcar_execucao"(p_id uuid, p_ok boolean, p_erro text) to authenticated, anon;
create or replace function public."super_painel"() returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."super_painel"() to authenticated, anon;
create or replace function public."super_pedir"(p_acao text, p_alvo_tipo text, p_alvo_id uuid, p_alvo_desc text, p_resumo text, p_motivo text) returns uuid language sql stable as $$ select null::uuid $$;
grant execute on function public."super_pedir"(p_acao text, p_alvo_tipo text, p_alvo_id uuid, p_alvo_desc text, p_resumo text, p_motivo text) to authenticated, anon;
create or replace function public."super_uso"() returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."super_uso"() to authenticated, anon;
create or replace function public."suporte_anexar"(p_id uuid, p_paths text[]) returns void language sql stable as $$ select $$;
grant execute on function public."suporte_anexar"(p_id uuid, p_paths text[]) to authenticated, anon;
create or replace function public."suporte_atendimento_resumo"(p_dias integer) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."suporte_atendimento_resumo"(p_dias integer) to authenticated, anon;
create or replace function public."suporte_autoajuda_registrar"(p_texto text, p_desfecho text, p_faq uuid) returns void language sql stable as $$ select $$;
grant execute on function public."suporte_autoajuda_registrar"(p_texto text, p_desfecho text, p_faq uuid) to authenticated, anon;
create or replace function public."suporte_autoajuda_resumo"(p_dias integer) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."suporte_autoajuda_resumo"(p_dias integer) to authenticated, anon;
create or replace function public."suporte_avaliar"(p_id uuid, p_nota integer, p_comentario text) returns void language sql stable as $$ select $$;
grant execute on function public."suporte_avaliar"(p_id uuid, p_nota integer, p_comentario text) to authenticated, anon;
create or replace function public."suporte_chamar_equipe"(p_id uuid, p_motivo text) returns void language sql stable as $$ select $$;
grant execute on function public."suporte_chamar_equipe"(p_id uuid, p_motivo text) to authenticated, anon;
create or replace function public."suporte_criar"(p_tipo text, p_titulo text, p_descricao text, p_urgente boolean, p_contexto jsonb) returns uuid language sql stable as $$ select null::uuid $$;
grant execute on function public."suporte_criar"(p_tipo text, p_titulo text, p_descricao text, p_urgente boolean, p_contexto jsonb) to authenticated, anon;
create or replace function public."suporte_faq_publico"(p_id uuid, p_publico text) returns void language sql stable as $$ select $$;
grant execute on function public."suporte_faq_publico"(p_id uuid, p_publico text) to authenticated, anon;
create or replace function public."suporte_faq_salvar"(p_id uuid, p_pergunta text, p_resposta text, p_termos text, p_tutorial text, p_ordem integer, p_ativo boolean) returns uuid language sql stable as $$ select null::uuid $$;
grant execute on function public."suporte_faq_salvar"(p_id uuid, p_pergunta text, p_resposta text, p_termos text, p_tutorial text, p_ordem integer, p_ativo boolean) to authenticated, anon;
create or replace function public."suporte_ideias"() returns table(id uuid, numero bigint, titulo text, status text, autor text, created_at timestamp with time zone, votos integer, eu_votei boolean) language sql stable as $$ select null::uuid, null::bigint, null::text, null::text, null::text, null::timestamp with time zone, null::integer, null::boolean where false $$;
grant execute on function public."suporte_ideias"() to authenticated, anon;
create or replace function public."suporte_parados_avisar"() returns integer language sql stable as $$ select null::integer $$;
grant execute on function public."suporte_parados_avisar"() to authenticated, anon;
create or replace function public."suporte_pode_arquivo"(p_nome text) returns boolean language sql stable as $$ select true $$;
grant execute on function public."suporte_pode_arquivo"(p_nome text) to authenticated, anon;
create or replace function public."suporte_reabrir"(p_id uuid, p_motivo text) returns void language sql stable as $$ select $$;
grant execute on function public."suporte_reabrir"(p_id uuid, p_motivo text) to authenticated, anon;
create or replace function public."suporte_resolvi"(p_id uuid) returns void language sql stable as $$ select $$;
grant execute on function public."suporte_resolvi"(p_id uuid) to authenticated, anon;
create or replace function public."suporte_responder"(p_id uuid, p_texto text, p_interno boolean) returns uuid language sql stable as $$ select null::uuid $$;
grant execute on function public."suporte_responder"(p_id uuid, p_texto text, p_interno boolean) to authenticated, anon;
create or replace function public."suporte_status"(p_id uuid, p_status text, p_prioridade text) returns void language sql stable as $$ select $$;
grant execute on function public."suporte_status"(p_id uuid, p_status text, p_prioridade text) to authenticated, anon;
create or replace function public."suporte_votar"(p_id uuid) returns integer language sql stable as $$ select null::integer $$;
grant execute on function public."suporte_votar"(p_id uuid) to authenticated, anon;
create or replace function public."tem_acesso_modulo"(p_modulo text) returns boolean language sql stable as $$ select true $$;
grant execute on function public."tem_acesso_modulo"(p_modulo text) to authenticated, anon;
create or replace function public."tenho_funcao_extra"(p_funcao text, p_id uuid) returns boolean language sql stable as $$ select true $$;
grant execute on function public."tenho_funcao_extra"(p_funcao text, p_id uuid) to authenticated, anon;
create or replace function public."textos_padrao"() returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."textos_padrao"() to authenticated, anon;
-- ignorada (assinatura não suportada no esboço): tocar_gravacao_da_cena() returns trigger
-- ignorada (assinatura não suportada no esboço): tocar_gravacao_do_roteiro() returns trigger
-- ignorada (assinatura não suportada no esboço): tocar_updated_at() returns trigger
create or replace function public."trabalho_parado"(p_dias integer) returns table(pid uuid, nome text, tipo text, id uuid, titulo text, cliente text, dias integer, link text) language sql stable as $$ select null::uuid, null::text, null::text, null::uuid, null::text, null::text, null::integer, null::text where false $$;
grant execute on function public."trabalho_parado"(p_dias integer) to authenticated, anon;
-- ignorada (assinatura não suportada no esboço): trava_nivel_modulo() returns trigger
create or replace function public."tv_config_definir"(p_valor jsonb) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."tv_config_definir"(p_valor jsonb) to authenticated, anon;
create or replace function public."video_achar_videomaker_por_responsavel"(p_responsavel text) returns uuid language sql stable as $$ select null::uuid $$;
grant execute on function public."video_achar_videomaker_por_responsavel"(p_responsavel text) to authenticated, anon;
create or replace function public."video_atribuir"(p_demanda_id uuid, p_videomaker_id uuid) returns void language sql stable as $$ select $$;
grant execute on function public."video_atribuir"(p_demanda_id uuid, p_videomaker_id uuid) to authenticated, anon;
create or replace function public."video_backfill_competencia"() returns table(demanda_id uuid, titulo text, competencia_antiga text, competencia_nova text) language sql stable as $$ select null::uuid, null::text, null::text, null::text where false $$;
grant execute on function public."video_backfill_competencia"() to authenticated, anon;
create or replace function public."video_backfill_prioridade"() returns table(demanda_id uuid, titulo text, prioridade_origem text, prioridade_nova text) language sql stable as $$ select null::uuid, null::text, null::text, null::text where false $$;
grant execute on function public."video_backfill_prioridade"() to authenticated, anon;
create or replace function public."video_backfill_responsavel"() returns table(demanda_id uuid, titulo text, responsavel_planilha text, videomaker_id uuid, videomaker_nome text) language sql stable as $$ select null::uuid, null::text, null::text, null::uuid, null::text where false $$;
grant execute on function public."video_backfill_responsavel"() to authenticated, anon;
create or replace function public."video_carga_equipe"() returns table(videomaker_id uuid, videomaker_nome text, para_iniciar integer, em_edicao integer, correcao integer, aguardando_aprovacao integer, standby integer, atrasadas integer, vence_hoje integer, total_ativo integer) language sql stable as $$ select null::uuid, null::text, null::integer, null::integer, null::integer, null::integer, null::integer, null::integer, null::integer, null::integer where false $$;
grant execute on function public."video_carga_equipe"() to authenticated, anon;
create or replace function public."video_criar_comentario"(p_versao_id uuid, p_timecode_seg integer, p_texto text) returns uuid language sql stable as $$ select null::uuid $$;
grant execute on function public."video_criar_comentario"(p_versao_id uuid, p_timecode_seg integer, p_texto text) to authenticated, anon;
create or replace function public."video_criar_demanda"(p_client_id uuid, p_titulo text, p_codigo text, p_competencia_ano integer, p_competencia_mes integer, p_gravacao_id uuid, p_videomaker_id uuid, p_pacote text, p_prazo date, p_observacoes text, p_prioridade text, p_roteiro_id uuid, p_roteiro_ids uuid[]) returns uuid language sql stable as $$ select null::uuid $$;
grant execute on function public."video_criar_demanda"(p_client_id uuid, p_titulo text, p_codigo text, p_competencia_ano integer, p_competencia_mes integer, p_gravacao_id uuid, p_videomaker_id uuid, p_pacote text, p_prazo date, p_observacoes text, p_prioridade text, p_roteiro_id uuid, p_roteiro_ids uuid[]) to authenticated, anon;
create or replace function public."video_criar_demandas_ia"(p_gravacao_id uuid, p_itens jsonb, p_videomaker_id uuid, p_prazo date) returns table(roteiro_id uuid, demanda_id uuid, codigo text, ja_existia boolean) language sql stable as $$ select null::uuid, null::uuid, null::text, null::boolean where false $$;
grant execute on function public."video_criar_demandas_ia"(p_gravacao_id uuid, p_itens jsonb, p_videomaker_id uuid, p_prazo date) to authenticated, anon;
create or replace function public."video_criar_pacote"(p_nome text) returns uuid language sql stable as $$ select null::uuid $$;
grant execute on function public."video_criar_pacote"(p_nome text) to authenticated, anon;
create or replace function public."video_criar_versao"(p_demanda_id uuid, p_arquivo_url text, p_arquivo_nome text, p_observacao text) returns uuid language sql stable as $$ select null::uuid $$;
grant execute on function public."video_criar_versao"(p_demanda_id uuid, p_arquivo_url text, p_arquivo_nome text, p_observacao text) to authenticated, anon;
create or replace function public."video_definir_link"(p_demanda_id uuid, p_link text) returns void language sql stable as $$ select $$;
grant execute on function public."video_definir_link"(p_demanda_id uuid, p_link text) to authenticated, anon;
create or replace function public."video_definir_quota_pacote"(p_id uuid, p_quantidade integer) returns void language sql stable as $$ select $$;
grant execute on function public."video_definir_quota_pacote"(p_id uuid, p_quantidade integer) to authenticated, anon;
create or replace function public."video_definir_roteiros"(p_demanda_id uuid, p_roteiro_ids uuid[]) returns void language sql stable as $$ select $$;
grant execute on function public."video_definir_roteiros"(p_demanda_id uuid, p_roteiro_ids uuid[]) to authenticated, anon;
create or replace function public."video_definir_standby"(p_demanda_id uuid, p_revisar_em date) returns void language sql stable as $$ select $$;
grant execute on function public."video_definir_standby"(p_demanda_id uuid, p_revisar_em date) to authenticated, anon;
create or replace function public."video_demandas_competencia_nao_confiavel"() returns table(demanda_id uuid, titulo text, cliente_nome text, competencia_atual text) language sql stable as $$ select null::uuid, null::text, null::text, null::text where false $$;
grant execute on function public."video_demandas_competencia_nao_confiavel"() to authenticated, anon;
create or replace function public."video_demandas_responsavel_nao_confiavel"() returns table(demanda_id uuid, titulo text, cliente_nome text, responsavel_planilha text) language sql stable as $$ select null::uuid, null::text, null::text, null::text where false $$;
grant execute on function public."video_demandas_responsavel_nao_confiavel"() to authenticated, anon;
create or replace function public."video_editar_demanda"(p_demanda_id uuid, p_titulo text, p_codigo text, p_pacote text, p_prazo date, p_tem_prazo boolean, p_observacoes text, p_gravacao_id uuid, p_tem_gravacao boolean, p_prioridade text) returns void language sql stable as $$ select $$;
grant execute on function public."video_editar_demanda"(p_demanda_id uuid, p_titulo text, p_codigo text, p_pacote text, p_prazo date, p_tem_prazo boolean, p_observacoes text, p_gravacao_id uuid, p_tem_gravacao boolean, p_prioridade text) to authenticated, anon;
create or replace function public."video_enviar_para_aprovacao"(p_demanda_id uuid, p_versao_id uuid) returns void language sql stable as $$ select $$;
grant execute on function public."video_enviar_para_aprovacao"(p_demanda_id uuid, p_versao_id uuid) to authenticated, anon;
create or replace function public."video_excluir_comentario"(p_comentario_id uuid) returns void language sql stable as $$ select $$;
grant execute on function public."video_excluir_comentario"(p_comentario_id uuid) to authenticated, anon;
create or replace function public."video_excluir_demanda"(p_demanda_id uuid) returns void language sql stable as $$ select $$;
grant execute on function public."video_excluir_demanda"(p_demanda_id uuid) to authenticated, anon;
create or replace function public."video_excluir_pacote"(p_id uuid) returns void language sql stable as $$ select $$;
grant execute on function public."video_excluir_pacote"(p_id uuid) to authenticated, anon;
create or replace function public."video_fechar_mes"(p_ano integer, p_mes integer, p_snapshot jsonb) returns void language sql stable as $$ select $$;
grant execute on function public."video_fechar_mes"(p_ano integer, p_mes integer, p_snapshot jsonb) to authenticated, anon;
create or replace function public."video_gerar_demanda_agrupada"(p_gravacao_id uuid, p_roteiro_ids uuid[], p_titulo text, p_videomaker_id uuid, p_prazo date) returns uuid language sql stable as $$ select null::uuid $$;
grant execute on function public."video_gerar_demanda_agrupada"(p_gravacao_id uuid, p_roteiro_ids uuid[], p_titulo text, p_videomaker_id uuid, p_prazo date) to authenticated, anon;
create or replace function public."video_gerar_demandas_de_gravacao"(p_gravacao_id uuid, p_roteiro_ids uuid[], p_videomaker_id uuid, p_prazo date) returns table(roteiro_id uuid, demanda_id uuid, codigo text, ja_existia boolean) language sql stable as $$ select null::uuid, null::uuid, null::text, null::boolean where false $$;
grant execute on function public."video_gerar_demandas_de_gravacao"(p_gravacao_id uuid, p_roteiro_ids uuid[], p_videomaker_id uuid, p_prazo date) to authenticated, anon;
create or replace function public."video_gerar_demandas_de_itens"(p_gravacao_id uuid, p_item_ids uuid[], p_videomaker_id uuid, p_prazo date) returns table(item_id uuid, demanda_id uuid, codigo text, ja_existia boolean) language sql stable as $$ select null::uuid, null::uuid, null::text, null::boolean where false $$;
grant execute on function public."video_gerar_demandas_de_itens"(p_gravacao_id uuid, p_item_ids uuid[], p_videomaker_id uuid, p_prazo date) to authenticated, anon;
create or replace function public."video_gestao_resumo"(p_ano integer, p_mes integer) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."video_gestao_resumo"(p_ano integer, p_mes integer) to authenticated, anon;
create or replace function public."video_import_confirmar_linha"(p_linha_id uuid) returns uuid language sql stable as $$ select null::uuid $$;
grant execute on function public."video_import_confirmar_linha"(p_linha_id uuid) to authenticated, anon;
create or replace function public."video_import_confirmar_lote"(p_lote_id uuid) returns integer language sql stable as $$ select null::integer $$;
grant execute on function public."video_import_confirmar_lote"(p_lote_id uuid) to authenticated, anon;
create or replace function public."video_import_criar_lote"(p_nome_arquivo text, p_linhas jsonb) returns uuid language sql stable as $$ select null::uuid $$;
grant execute on function public."video_import_criar_lote"(p_nome_arquivo text, p_linhas jsonb) to authenticated, anon;
create or replace function public."video_import_resolver_linha"(p_linha_id uuid, p_cliente_id uuid, p_lembrar_apelido boolean) returns integer language sql stable as $$ select null::integer $$;
grant execute on function public."video_import_resolver_linha"(p_linha_id uuid, p_cliente_id uuid, p_lembrar_apelido boolean) to authenticated, anon;
create or replace function public."video_marcar_conclusao"(p_demanda_id uuid, p_etapa text, p_marcado boolean) returns void language sql stable as $$ select $$;
grant execute on function public."video_marcar_conclusao"(p_demanda_id uuid, p_etapa text, p_marcado boolean) to authenticated, anon;
create or replace function public."video_mes_fechado"(p_ano integer, p_mes integer) returns boolean language sql stable as $$ select true $$;
grant execute on function public."video_mes_fechado"(p_ano integer, p_mes integer) to authenticated, anon;
create or replace function public."video_mudar_status"(p_demanda_id uuid, p_status text, p_mensagem text) returns void language sql stable as $$ select $$;
grant execute on function public."video_mudar_status"(p_demanda_id uuid, p_status text, p_mensagem text) to authenticated, anon;
create or replace function public."video_priorizar"(p_demanda_id uuid, p_prioridade text, p_ordem double precision) returns void language sql stable as $$ select $$;
grant execute on function public."video_priorizar"(p_demanda_id uuid, p_prioridade text, p_ordem double precision) to authenticated, anon;
create or replace function public."video_processar_evento"(p_evento_id uuid) returns void language sql stable as $$ select $$;
grant execute on function public."video_processar_evento"(p_evento_id uuid) to authenticated, anon;
create or replace function public."video_producao_por_cliente"(p_ano integer, p_mes integer) returns table(client_id uuid, client_nome text, pacote text, quantidade_contratada integer, total integer, entregues integer, em_producao integer, aguardando_aprovacao integer, correcao integer) language sql stable as $$ select null::uuid, null::text, null::text, null::integer, null::integer, null::integer, null::integer, null::integer, null::integer where false $$;
grant execute on function public."video_producao_por_cliente"(p_ano integer, p_mes integer) to authenticated, anon;
create or replace function public."video_reabrir_mes"(p_ano integer, p_mes integer) returns void language sql stable as $$ select $$;
grant execute on function public."video_reabrir_mes"(p_ano integer, p_mes integer) to authenticated, anon;
create or replace function public."video_registrar_decisao_cliente"(p_versao_id uuid, p_decisao text, p_canal text, p_observacao text) returns void language sql stable as $$ select $$;
grant execute on function public."video_registrar_decisao_cliente"(p_versao_id uuid, p_decisao text, p_canal text, p_observacao text) to authenticated, anon;
create or replace function public."video_registrar_entrega"(p_demanda_id uuid, p_versao_id uuid, p_mensagem text) returns void language sql stable as $$ select $$;
grant execute on function public."video_registrar_entrega"(p_demanda_id uuid, p_versao_id uuid, p_mensagem text) to authenticated, anon;
create or replace function public."video_relatorio_por_videomaker"(p_ano integer, p_mes integer) returns table(videomaker_id uuid, videomaker_nome text, entregues integer, em_edicao integer, aguardando_aprovacao integer, correcao integer, entregues_com_atraso integer, tempo_medio_producao_dias numeric) language sql stable as $$ select null::uuid, null::text, null::integer, null::integer, null::integer, null::integer, null::integer, null::numeric where false $$;
grant execute on function public."video_relatorio_por_videomaker"(p_ano integer, p_mes integer) to authenticated, anon;
create or replace function public."video_verificar_alertas_prazo"() returns void language sql stable as $$ select $$;
grant execute on function public."video_verificar_alertas_prazo"() to authenticated, anon;
create or replace function public."wa_avisar_espera"(p_jid text, p_esperando timestamp with time zone, p_client uuid, p_titulo text, p_mensagem text, p_link text, p_para uuid[]) returns integer language sql stable as $$ select null::integer $$;
grant execute on function public."wa_avisar_espera"(p_jid text, p_esperando timestamp with time zone, p_client uuid, p_titulo text, p_mensagem text, p_link text, p_para uuid[]) to authenticated, anon;
create or replace function public."wa_conversa_marcar"(p_jid text, p_campo text, p_valor text, p_numero uuid) returns void language sql stable as $$ select $$;
grant execute on function public."wa_conversa_marcar"(p_jid text, p_campo text, p_valor text, p_numero uuid) to authenticated, anon;
create or replace function public."wa_drive_status"() returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."wa_drive_status"() to authenticated, anon;
create or replace function public."wa_grupos_em_comum"(p_jid text, p_telefone text) returns table(numero_id uuid, grupo_jid text, nome text, foto_url text) language sql stable as $$ select null::uuid, null::text, null::text, null::text where false $$;
grant execute on function public."wa_grupos_em_comum"(p_jid text, p_telefone text) to authenticated, anon;
create or replace function public."wa_nomes_aplicar"() returns integer language sql stable as $$ select null::integer $$;
grant execute on function public."wa_nomes_aplicar"() to authenticated, anon;
create or replace function public."wa_nota_interna"(p_jid text, p_texto text, p_numero uuid) returns text language sql stable as $$ select null::text $$;
grant execute on function public."wa_nota_interna"(p_jid text, p_texto text, p_numero uuid) to authenticated, anon;
create or replace function public."wa_numero_padrao"() returns uuid language sql stable as $$ select null::uuid $$;
grant execute on function public."wa_numero_padrao"() to authenticated, anon;
create or replace function public."wa_painel_equipe"(p_jid text) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."wa_painel_equipe"(p_jid text) to authenticated, anon;
create or replace function public."wa_pode_ver_numero"(p_numero uuid) returns boolean language sql stable as $$ select true $$;
grant execute on function public."wa_pode_ver_numero"(p_numero uuid) to authenticated, anon;
-- ignorada (assinatura não suportada no esboço): wa_quem_ve_whatsapp() returns SETOF uuid
create or replace function public."wa_unir_lids"() returns integer language sql stable as $$ select null::integer $$;
grant execute on function public."wa_unir_lids"() to authenticated, anon;
create or replace function public."whatsapp_diagnostico_registrar"(p_etapa text, p_motivo text, p_dados jsonb) returns void language sql stable as $$ select $$;
grant execute on function public."whatsapp_diagnostico_registrar"(p_etapa text, p_motivo text, p_dados jsonb) to authenticated, anon;
create or replace function public."whatsapp_grupo_espera"(p_nome text, p_sem boolean) returns void language sql stable as $$ select $$;
grant execute on function public."whatsapp_grupo_espera"(p_nome text, p_sem boolean) to authenticated, anon;
create or replace function public."whatsapp_grupo_vincular"(p_nome text, p_cliente_id uuid, p_tipo text, p_ignorar boolean) returns void language sql stable as $$ select $$;
grant execute on function public."whatsapp_grupo_vincular"(p_nome text, p_cliente_id uuid, p_tipo text, p_ignorar boolean) to authenticated, anon;
create or replace function public."whatsapp_grupos_sincronizar"(p_itens jsonb) returns integer language sql stable as $$ select null::integer $$;
grant execute on function public."whatsapp_grupos_sincronizar"(p_itens jsonb) to authenticated, anon;
create or replace function public."whatsapp_registrar_envio"(p_tipo text, p_ref_id uuid, p_cliente_id uuid, p_grupo text, p_arquivo text, p_texto text, p_demanda_id uuid) returns uuid language sql stable as $$ select null::uuid $$;
grant execute on function public."whatsapp_registrar_envio"(p_tipo text, p_ref_id uuid, p_cliente_id uuid, p_grupo text, p_arquivo text, p_texto text, p_demanda_id uuid) to authenticated, anon;
create or replace function public."widget_hoje"(p_chave text) returns jsonb language sql stable as $$ select null::jsonb $$;
grant execute on function public."widget_hoje"(p_chave text) to authenticated, anon;
create or replace function public."widget_token_novo"() returns text language sql stable as $$ select null::text $$;
grant execute on function public."widget_token_novo"() to authenticated, anon;
create or replace function public."widget_token_revogar"(p_chave text) returns void language sql stable as $$ select $$;
grant execute on function public."widget_token_revogar"(p_chave text) to authenticated, anon;

-- Políticas (stand-ins using (true), mesmos papéis/comando/tipo das originais)
create policy "acesso_aparelhos_leitura" on public."acesso_aparelhos" as permissive for select to "authenticated" using (true);
create policy "acesso_pedidos_leitura" on public."acesso_pedidos" as permissive for select to "authenticated" using (true);
create policy "acoes_ler" on public."acoes" as permissive for select to "authenticated" using (true);
create policy "aprovacao_notas_internas_leitura" on public."aprovacao_notas_internas" as permissive for select to "authenticated" using (true);
create policy "partes_equipe" on public."aprovacao_partes" as permissive for all to "authenticated" using (true) with check (true);
create policy "partes_leitura" on public."aprovacao_partes" as permissive for select to "authenticated" using (true);
create policy "aprovacoes_equipe" on public."aprovacoes" as permissive for all to "authenticated" using (true) with check (true);
create policy "aprovacoes_leitura" on public."aprovacoes" as permissive for select to "authenticated" using (true);
create policy "atividades_equipe_delete" on public."atividades" as permissive for delete to "authenticated" using (true);
create policy "atividades_equipe_update" on public."atividades" as permissive for update to "authenticated" using (true) with check (true);
create policy "atividades_interna_insert" on public."atividades" as permissive for insert to "authenticated" with check (true);
create policy "atividades_interna_leitura" on public."atividades" as permissive for select to "authenticated" using (true);
create policy "auditoria_leitura" on public."auditoria" as permissive for select to "authenticated" using (true);
create policy "b7_recados_le" on public."b7_recados" as permissive for select to "authenticated" using (true);
create policy "calendario_agendas select" on public."calendario_agendas" as permissive for select to "authenticated" using (true);
create policy "calendario_eventos select" on public."calendario_eventos" as permissive for select to "authenticated" using (true);
create policy "calendario_vinculos select" on public."calendario_vinculos" as permissive for select to "authenticated" using (true);
create policy "cenas_design_leitura" on public."cenas" as permissive for select to "authenticated" using (true);
create policy "cenas_equipe_delete" on public."cenas" as permissive for delete to "authenticated" using (true);
create policy "cenas_equipe_escrita" on public."cenas" as permissive for insert to "authenticated" with check (true);
create policy "cenas_equipe_update" on public."cenas" as permissive for update to "authenticated" using (true) with check (true);
create policy "cenas_interna_leitura" on public."cenas" as permissive for select to "authenticated" using (true);
create policy "chat_comunicados_le" on public."chat_comunicados" as permissive for select to "authenticated" using (true);
create policy "chat_conversas_le" on public."chat_conversas" as permissive for select to "authenticated" using (true);
create policy "chat_mensagens_le" on public."chat_mensagens" as permissive for select to "authenticated" using (true);
create policy "chat_participantes_le" on public."chat_participantes" as permissive for select to "authenticated" using (true);
create policy "cliente_gravacao_fixa_ler" on public."cliente_gravacao_fixa" as permissive for select to public using (true);
create policy "cliente_inteligencia_equipe_delete" on public."cliente_inteligencia" as permissive for delete to "authenticated" using (true);
create policy "cliente_inteligencia_equipe_escrita" on public."cliente_inteligencia" as permissive for insert to "authenticated" with check (true);
create policy "cliente_inteligencia_equipe_update" on public."cliente_inteligencia" as permissive for update to "authenticated" using (true) with check (true);
create policy "cliente_inteligencia_interna_leitura" on public."cliente_inteligencia" as permissive for select to "authenticated" using (true);
create policy "cliente_marca_leitura" on public."cliente_marca" as permissive for select to "authenticated" using (true);
create policy "cliente_municipios_leitura" on public."cliente_municipios" as permissive for select to "authenticated" using (true);
create policy "cliente_pedidos_le" on public."cliente_pedidos" as permissive for select to "authenticated" using (true);
create policy "cliente_responsaveis_leitura" on public."cliente_responsaveis" as permissive for select to "authenticated" using (true);
create policy "cliente_satisfacao_le" on public."cliente_satisfacao" as permissive for select to "authenticated" using (true);
create policy "cliente_saude_hist_ler" on public."cliente_saude_hist" as permissive for select to "authenticated" using (true);
create policy "cliente_segmentos_leitura" on public."cliente_segmentos" as permissive for select to "authenticated" using (true);
create policy "clientes_cliente_leitura" on public."clientes" as permissive for select to "authenticated" using (true);
create policy "clientes_design_leitura" on public."clientes" as permissive for select to "authenticated" using (true);
create policy "clientes_equipe_delete" on public."clientes" as permissive for delete to "authenticated" using (true);
create policy "clientes_equipe_escrita" on public."clientes" as permissive for insert to "authenticated" with check (true);
create policy "clientes_equipe_update" on public."clientes" as permissive for update to "authenticated" using (true) with check (true);
create policy "clientes_interna_leitura" on public."clientes" as permissive for select to "authenticated" using (true);
create policy "clientes_video_leitura" on public."clientes" as permissive for select to "authenticated" using (true);
create policy "clientes_import_aliases select" on public."clientes_import_aliases" as permissive for select to "authenticated" using (true);
create policy "clientes_interno_leitura" on public."clientes_interno" as permissive for select to "authenticated" using (true);
create policy "comentarios_escrita" on public."comentarios" as permissive for insert to "authenticated" with check (true);
create policy "comentarios_leitura" on public."comentarios" as permissive for select to "authenticated" using (true);
create policy "comentarios_resolver" on public."comentarios" as permissive for update to "authenticated" using (true) with check (true);
create policy "conteudos_cliente_leitura" on public."conteudos" as permissive for select to "authenticated" using (true);
create policy "conteudos_design_leitura" on public."conteudos" as permissive for select to "authenticated" using (true);
create policy "conteudos_equipe_delete" on public."conteudos" as permissive for delete to "authenticated" using (true);
create policy "conteudos_equipe_escrita" on public."conteudos" as permissive for insert to "authenticated" with check (true);
create policy "conteudos_equipe_update" on public."conteudos" as permissive for update to "authenticated" using (true) with check (true);
create policy "conteudos_interna_leitura" on public."conteudos" as permissive for select to "authenticated" using (true);
create policy "demandas_edicao select" on public."demandas_edicao" as permissive for select to "authenticated" using (true);
create policy "mod_leitura" on public."demandas_edicao" as restrictive for select to "authenticated" using (true);
create policy "demandas_edicao_eventos select" on public."demandas_edicao_eventos" as permissive for select to "authenticated" using (true);
create policy "mod_leitura" on public."demandas_edicao_eventos" as restrictive for select to "authenticated" using (true);
create policy "demandas_edicao_import_linhas select" on public."demandas_edicao_import_linhas" as permissive for select to "authenticated" using (true);
create policy "mod_leitura" on public."demandas_edicao_import_linhas" as restrictive for select to "authenticated" using (true);
create policy "demandas_edicao_import_lotes select" on public."demandas_edicao_import_lotes" as permissive for select to "authenticated" using (true);
create policy "mod_leitura" on public."demandas_edicao_import_lotes" as restrictive for select to "authenticated" using (true);
create policy "demandas_edicao_roteiros select" on public."demandas_edicao_roteiros" as permissive for select to public using (true);
create policy "mod_leitura" on public."demandas_edicao_roteiros" as restrictive for select to "authenticated" using (true);
create policy "design_arquivo select" on public."design_arquivos" as permissive for select to "authenticated" using (true);
create policy "mod_leitura" on public."design_arquivos" as restrictive for select to "authenticated" using (true);
create policy "design_deliv select" on public."design_deliverables" as permissive for select to "authenticated" using (true);
create policy "mod_leitura" on public."design_deliverables" as restrictive for select to "authenticated" using (true);
create policy "design_versao select" on public."design_versoes" as permissive for select to "authenticated" using (true);
create policy "mod_leitura" on public."design_versoes" as restrictive for select to "authenticated" using (true);
create policy "equipe_aniversarios_cria" on public."equipe_aniversarios" as permissive for insert to "authenticated" with check (true);
create policy "equipe_aniversarios_le" on public."equipe_aniversarios" as permissive for select to "authenticated" using (true);
create policy "equipe_aniversarios_muda" on public."equipe_aniversarios" as permissive for update to "authenticated" using (true) with check (true);
create policy "equipe_ausencias_cria" on public."equipe_ausencias" as permissive for insert to "authenticated" with check (true);
create policy "equipe_ausencias_le" on public."equipe_ausencias" as permissive for select to "authenticated" using (true);
create policy "equipe_ausencias_muda" on public."equipe_ausencias" as permissive for update to "authenticated" using (true) with check (true);
create policy "erros_app_admin_le" on public."erros_app" as permissive for select to "authenticated" using (true);
create policy "eventos_equipe" on public."eventos_dominio" as permissive for select to "authenticated" using (true);
create policy "frames_design_leitura" on public."frames" as permissive for select to "authenticated" using (true);
create policy "frames_equipe_delete" on public."frames" as permissive for delete to "authenticated" using (true);
create policy "frames_equipe_escrita" on public."frames" as permissive for insert to "authenticated" with check (true);
create policy "frames_equipe_update" on public."frames" as permissive for update to "authenticated" using (true) with check (true);
create policy "frames_interna_leitura" on public."frames" as permissive for select to "authenticated" using (true);
create policy "funcao_acoes_ler" on public."funcao_acoes" as permissive for select to "authenticated" using (true);
create policy "funcao_modulos leitura" on public."funcao_modulos" as permissive for select to "authenticated" using (true);
create policy "funcoes_personalizadas_leitura" on public."funcoes_personalizadas" as permissive for select to "authenticated" using (true);
create policy "gravacao_historico select" on public."gravacao_historico" as permissive for select to "authenticated" using (true);
create policy "gravacao_itens select" on public."gravacao_itens" as permissive for select to "authenticated" using (true);
create policy "gravacoes_equipe_delete" on public."gravacoes" as permissive for delete to "authenticated" using (true);
create policy "gravacoes_equipe_escrita" on public."gravacoes" as permissive for insert to "authenticated" with check (true);
create policy "gravacoes_equipe_update" on public."gravacoes" as permissive for update to "authenticated" using (true) with check (true);
create policy "gravacoes_interna_leitura" on public."gravacoes" as permissive for select to "authenticated" using (true);
create policy "gravacoes_video_leitura" on public."gravacoes" as permissive for select to "authenticated" using (true);
create policy "gravacoes_demandas_seq select" on public."gravacoes_demandas_seq" as permissive for select to public using (true);
create policy "gravacoes_ocorrencias select" on public."gravacoes_ocorrencias" as permissive for select to "authenticated" using (true);
create policy "ia_conversas_apaga" on public."ia_conversas" as permissive for delete to "authenticated" using (true);
create policy "ia_conversas_le" on public."ia_conversas" as permissive for select to "authenticated" using (true);
create policy "ia_mensagens_le" on public."ia_mensagens" as permissive for select to "authenticated" using (true);
create policy "ideias_equipe_delete" on public."ideias" as permissive for delete to "authenticated" using (true);
create policy "ideias_equipe_escrita" on public."ideias" as permissive for insert to "authenticated" with check (true);
create policy "ideias_equipe_update" on public."ideias" as permissive for update to "authenticated" using (true) with check (true);
create policy "ideias_interna_leitura" on public."ideias" as permissive for select to "authenticated" using (true);
create policy "kanban_com_apagar" on public."kanban_comentarios" as restrictive for delete to "authenticated" using (true);
create policy "kanban_com_equipe" on public."kanban_comentarios" as permissive for all to "authenticated" using (true) with check (true);
create policy "mod_kanban" on public."kanban_comentarios" as restrictive for all to "authenticated" using (true) with check (true);
create policy "kanban_apagar" on public."kanban_demandas" as restrictive for delete to "authenticated" using (true);
create policy "kanban_equipe" on public."kanban_demandas" as permissive for all to "authenticated" using (true) with check (true);
create policy "mod_kanban" on public."kanban_demandas" as restrictive for all to "authenticated" using (true) with check (true);
create policy "kanban_hist_apagar" on public."kanban_historico" as restrictive for delete to "authenticated" using (true);
create policy "kanban_hist_equipe" on public."kanban_historico" as permissive for all to "authenticated" using (true) with check (true);
create policy "mod_kanban" on public."kanban_historico" as restrictive for all to "authenticated" using (true) with check (true);
create policy "legenda_termos_ler" on public."legenda_termos" as permissive for select to "authenticated" using (true);
create policy "legendas_ler" on public."legendas" as permissive for select to "authenticated" using (true);
create policy "linha_ref_uso_ler" on public."linha_ref_uso" as permissive for select to public using (true);
create policy "linha_versoes select" on public."linha_versoes" as permissive for select to "authenticated" using (true);
create policy "linhas_editoriais_cliente_leitura" on public."linhas_editoriais" as permissive for select to "authenticated" using (true);
create policy "linhas_editoriais_design_leitura" on public."linhas_editoriais" as permissive for select to "authenticated" using (true);
create policy "linhas_editoriais_equipe_delete" on public."linhas_editoriais" as permissive for delete to "authenticated" using (true);
create policy "linhas_editoriais_equipe_escrita" on public."linhas_editoriais" as permissive for insert to "authenticated" with check (true);
create policy "linhas_editoriais_equipe_update" on public."linhas_editoriais" as permissive for update to "authenticated" using (true) with check (true);
create policy "linhas_editoriais_interna_leitura" on public."linhas_editoriais" as permissive for select to "authenticated" using (true);
create policy "modulos leitura" on public."modulos" as permissive for select to "authenticated" using (true);
create policy "municipios_leitura" on public."municipios" as permissive for select to "authenticated" using (true);
create policy "notificacoes_proprias" on public."notificacoes" as permissive for select to "authenticated" using (true);
create policy "onboardings_equipe_delete" on public."onboardings" as permissive for delete to "authenticated" using (true);
create policy "onboardings_equipe_escrita" on public."onboardings" as permissive for insert to "authenticated" with check (true);
create policy "onboardings_equipe_update" on public."onboardings" as permissive for update to "authenticated" using (true) with check (true);
create policy "onboardings_interna_leitura" on public."onboardings" as permissive for select to "authenticated" using (true);
create policy "operacoes_marcas_le" on public."operacoes_marcas" as permissive for select to "authenticated" using (true);
create policy "mod_leitura" on public."oportunidade_cliente_ajustes" as restrictive for select to "authenticated" using (true);
create policy "oportunidade_cliente_ajustes_leitura" on public."oportunidade_cliente_ajustes" as permissive for select to "authenticated" using (true);
create policy "mod_leitura" on public."oportunidade_datas" as restrictive for select to "authenticated" using (true);
create policy "oportunidade_datas_leitura" on public."oportunidade_datas" as permissive for select to "authenticated" using (true);
create policy "mod_leitura" on public."oportunidade_fontes" as restrictive for select to "authenticated" using (true);
create policy "oportunidade_fontes_leitura" on public."oportunidade_fontes" as permissive for select to "authenticated" using (true);
create policy "mod_leitura" on public."oportunidade_linhas" as restrictive for select to "authenticated" using (true);
create policy "oportunidade_linhas_leitura" on public."oportunidade_linhas" as permissive for select to "authenticated" using (true);
create policy "mod_leitura" on public."oportunidade_provas" as restrictive for select to "authenticated" using (true);
create policy "oportunidade_provas_leitura" on public."oportunidade_provas" as permissive for select to "authenticated" using (true);
create policy "mod_leitura" on public."oportunidade_sync_execucoes" as restrictive for select to "authenticated" using (true);
create policy "oportunidade_sync_execucoes_leitura" on public."oportunidade_sync_execucoes" as permissive for select to "authenticated" using (true);
create policy "mod_leitura" on public."oportunidades" as restrictive for select to "authenticated" using (true);
create policy "oportunidades_leitura" on public."oportunidades" as permissive for select to "authenticated" using (true);
create policy "pacotes_alterar" on public."pacotes_producao" as permissive for update to "authenticated" using (true) with check (true);
create policy "pacotes_criar" on public."pacotes_producao" as permissive for insert to "authenticated" with check (true);
create policy "pacotes_excluir" on public."pacotes_producao" as permissive for delete to "authenticated" using (true);
create policy "pacotes_ler" on public."pacotes_producao" as permissive for select to "authenticated" using (true);
create policy "perfil_acoes_ler" on public."perfil_acoes" as permissive for select to "authenticated" using (true);
create policy "perfil_clientes_leitura" on public."perfil_clientes" as permissive for select to "authenticated" using (true);
create policy "perfil_funcoes_secundarias_leitura" on public."perfil_funcoes_secundarias" as permissive for select to "authenticated" using (true);
create policy "perfil_modulos leitura" on public."perfil_modulos" as permissive for select to "authenticated" using (true);
create policy "perfis_leitura" on public."perfis" as permissive for select to "authenticated" using (true);
create policy "perfis_email_leitura" on public."perfis_email" as permissive for select to "authenticated" using (true);
create policy "perfis_funcoes_extra select" on public."perfis_funcoes_extra" as permissive for select to "authenticated" using (true);
create policy "pilares_design_leitura" on public."pilares" as permissive for select to "authenticated" using (true);
create policy "pilares_equipe_delete" on public."pilares" as permissive for delete to "authenticated" using (true);
create policy "pilares_equipe_escrita" on public."pilares" as permissive for insert to "authenticated" with check (true);
create policy "pilares_equipe_update" on public."pilares" as permissive for update to "authenticated" using (true) with check (true);
create policy "pilares_interna_leitura" on public."pilares" as permissive for select to "authenticated" using (true);
create policy "produtos_equipe_delete" on public."produtos" as permissive for delete to "authenticated" using (true);
create policy "produtos_equipe_escrita" on public."produtos" as permissive for insert to "authenticated" with check (true);
create policy "produtos_equipe_update" on public."produtos" as permissive for update to "authenticated" using (true) with check (true);
create policy "produtos_interna_leitura" on public."produtos" as permissive for select to "authenticated" using (true);
create policy "projetos_avulsos_ler" on public."projetos_avulsos" as permissive for select to "authenticated" using (true);
create policy "promo1010_insert_anon" on public."promo1010_leads" as permissive for insert to "anon", "authenticated" with check (true);
create policy "promo1010_visits_insert" on public."promo1010_visits" as permissive for insert to "anon", "authenticated" with check (true);
create policy "provas_equipe_delete" on public."provas" as permissive for delete to "authenticated" using (true);
create policy "provas_equipe_escrita" on public."provas" as permissive for insert to "authenticated" with check (true);
create policy "provas_equipe_update" on public."provas" as permissive for update to "authenticated" using (true) with check (true);
create policy "provas_interna_leitura" on public."provas" as permissive for select to "authenticated" using (true);
create policy "push_proprias" on public."push_subscricoes" as permissive for all to "authenticated" using (true) with check (true);
create policy "roteiros_design_leitura" on public."roteiros" as permissive for select to "authenticated" using (true);
create policy "roteiros_equipe_delete" on public."roteiros" as permissive for delete to "authenticated" using (true);
create policy "roteiros_equipe_escrita" on public."roteiros" as permissive for insert to "authenticated" with check (true);
create policy "roteiros_equipe_update" on public."roteiros" as permissive for update to "authenticated" using (true) with check (true);
create policy "roteiros_interna_leitura" on public."roteiros" as permissive for select to "authenticated" using (true);
create policy "servico_historico_leitura" on public."servico_historico" as permissive for select to "authenticated" using (true);
create policy "sistema_config_le" on public."sistema_config" as permissive for select to "authenticated" using (true);
create policy "sistema_config_le_atualizacao" on public."sistema_config" as permissive for select to "authenticated" using (true);
create policy "site_agendamentos_le" on public."site_agendamentos" as permissive for select to "authenticated" using (true);
create policy "site_agendamentos_upd" on public."site_agendamentos" as permissive for update to "authenticated" using (true) with check (true);
create policy "site_api_chaves_admin_le" on public."site_api_chaves" as permissive for select to "authenticated" using (true);
create policy "site_config_admin" on public."site_config" as permissive for update to "authenticated" using (true) with check (true);
create policy "site_config_publico" on public."site_config" as permissive for select to "anon", "authenticated" using (true);
create policy "site_eventos_admin_le" on public."site_eventos" as permissive for select to "authenticated" using (true);
create policy "site_itens_admin_del" on public."site_itens" as permissive for delete to "authenticated" using (true);
create policy "site_itens_admin_ins" on public."site_itens" as permissive for insert to "authenticated" with check (true);
create policy "site_itens_admin_upd" on public."site_itens" as permissive for update to "authenticated" using (true) with check (true);
create policy "site_itens_publico" on public."site_itens" as permissive for select to "authenticated" using (true);
create policy "site_itens_visitante" on public."site_itens" as permissive for select to "anon" using (true);
create policy "site_leads_admin_le" on public."site_leads" as permissive for select to "authenticated" using (true);
create policy "site_leads_admin_upd" on public."site_leads" as permissive for update to "authenticated" using (true) with check (true);
create policy "slides_design_leitura" on public."slides" as permissive for select to "authenticated" using (true);
create policy "slides_equipe_delete" on public."slides" as permissive for delete to "authenticated" using (true);
create policy "slides_equipe_escrita" on public."slides" as permissive for insert to "authenticated" with check (true);
create policy "slides_equipe_update" on public."slides" as permissive for update to "authenticated" using (true) with check (true);
create policy "slides_interna_leitura" on public."slides" as permissive for select to "authenticated" using (true);
create policy "mod_semanas" on public."status_itens" as restrictive for all to "authenticated" using (true) with check (true);
create policy "status_itens_cliente_leitura" on public."status_itens" as permissive for select to "authenticated" using (true);
create policy "status_itens_equipe_delete" on public."status_itens" as permissive for delete to "authenticated" using (true);
create policy "status_itens_equipe_escrita" on public."status_itens" as permissive for insert to "authenticated" with check (true);
create policy "status_itens_equipe_update" on public."status_itens" as permissive for update to "authenticated" using (true) with check (true);
create policy "status_itens_interna_leitura" on public."status_itens" as permissive for select to "authenticated" using (true);
create policy "mod_semanas" on public."status_semanais" as restrictive for all to "authenticated" using (true) with check (true);
create policy "status_semanais_cliente_leitura" on public."status_semanais" as permissive for select to "authenticated" using (true);
create policy "status_semanais_equipe_delete" on public."status_semanais" as permissive for delete to "authenticated" using (true);
create policy "status_semanais_equipe_escrita" on public."status_semanais" as permissive for insert to "authenticated" with check (true);
create policy "status_semanais_equipe_update" on public."status_semanais" as permissive for update to "authenticated" using (true) with check (true);
create policy "status_semanais_interna_leitura" on public."status_semanais" as permissive for select to "authenticated" using (true);
create policy "mod_semanas" on public."status_versoes" as restrictive for all to "authenticated" using (true) with check (true);
create policy "status_versoes_equipe_delete" on public."status_versoes" as permissive for delete to "authenticated" using (true);
create policy "status_versoes_equipe_escrita" on public."status_versoes" as permissive for insert to "authenticated" with check (true);
create policy "status_versoes_equipe_update" on public."status_versoes" as permissive for update to "authenticated" using (true) with check (true);
create policy "status_versoes_interna_leitura" on public."status_versoes" as permissive for select to "authenticated" using (true);
create policy "super_aprovacoes_leitura" on public."super_aprovacoes" as permissive for select to "authenticated" using (true);
create policy "super_chamados_admin" on public."suporte_chamados" as restrictive for select to "authenticated" using (true);
create policy "suporte_chamados_ler" on public."suporte_chamados" as permissive for select to public using (true);
create policy "suporte_faq_ler" on public."suporte_faq" as permissive for select to "authenticated" using (true);
create policy "suporte_mensagens_ler" on public."suporte_mensagens" as permissive for select to public using (true);
create policy "temas_leitura" on public."temas" as permissive for select to "authenticated" using (true);
create policy "trends_equipe" on public."trends" as permissive for all to public using (true) with check (true);
create policy "mod_leitura" on public."video_comentarios" as restrictive for select to "authenticated" using (true);
create policy "video_comentarios select" on public."video_comentarios" as permissive for select to "authenticated" using (true);
create policy "mod_leitura" on public."video_competencias_fechadas" as restrictive for select to "authenticated" using (true);
create policy "video_competencias_fechadas select" on public."video_competencias_fechadas" as permissive for select to "authenticated" using (true);
create policy "mod_leitura" on public."video_pacotes" as restrictive for select to "authenticated" using (true);
create policy "video_pacotes select" on public."video_pacotes" as permissive for select to "authenticated" using (true);
create policy "mod_leitura" on public."video_versoes" as restrictive for select to "authenticated" using (true);
create policy "video_versoes select" on public."video_versoes" as permissive for select to "authenticated" using (true);
create policy "wa_assistente_adm" on public."wa_assistente" as permissive for all to "authenticated" using (true) with check (true);
create policy "wa_assistente_ap_adm" on public."wa_assistente_aprendizados" as permissive for all to "authenticated" using (true) with check (true);
create policy "wa_assistente_dv_ver" on public."wa_assistente_duvidas" as permissive for select to "authenticated" using (true);
create policy "wa_assistente_reg_ver" on public."wa_assistente_registro" as permissive for select to "authenticated" using (true);
create policy "wa_config_ler" on public."wa_config" as permissive for select to "authenticated" using (true);
create policy "wa_config_mudar" on public."wa_config" as permissive for update to "authenticated" using (true) with check (true);
create policy "wa_contatos_ver" on public."wa_contatos" as permissive for select to "authenticated" using (true);
create policy "wa_conversas_ler" on public."wa_conversas" as permissive for select to "authenticated" using (true);
create policy "wa_figurinhas_admin_le" on public."wa_figurinhas" as permissive for select to "authenticated" using (true);
create policy "wa_grupo_membros_ler" on public."wa_grupo_membros" as permissive for select to "authenticated" using (true);
create policy "wa_mensagens_ler" on public."wa_mensagens" as permissive for select to "authenticated" using (true);
create policy "wa_numeros_ler" on public."wa_numeros" as permissive for select to "authenticated" using (true);
create policy "wa_otto_memoria_admin" on public."wa_otto_memoria" as permissive for all to "authenticated" using (true) with check (true);
create policy "whatsapp_envios_ler" on public."whatsapp_envios" as permissive for select to "authenticated" using (true);
create policy "whatsapp_grupos_ler" on public."whatsapp_grupos" as permissive for select to "authenticated" using (true);
create policy "chat-arquivos delete" on storage.objects as permissive for delete to public using (true);
create policy "chat-arquivos insert" on storage.objects as permissive for insert to public with check (true);
create policy "chat-arquivos select" on storage.objects as permissive for select to public using (true);
create policy "cmc_avaliacoes_anon_upload" on storage.objects as permissive for insert to public with check (true);
create policy "design-files cliente aprovacao" on storage.objects as permissive for select to public using (true);
create policy "design-files delete" on storage.objects as permissive for delete to public using (true);
create policy "design-files insert" on storage.objects as permissive for insert to public with check (true);
create policy "design-files select" on storage.objects as permissive for select to public using (true);
create policy "logos_escrita" on storage.objects as permissive for insert to public with check (true);
create policy "logos_leitura" on storage.objects as permissive for select to public using (true);
create policy "logos_remocao" on storage.objects as permissive for delete to public using (true);
create policy "logos_troca" on storage.objects as permissive for update to public using (true) with check (true);
create policy "site_arquivos_admin_del" on storage.objects as permissive for delete to public using (true);
create policy "site_arquivos_admin_ins" on storage.objects as permissive for insert to public with check (true);
create policy "site_arquivos_admin_upd" on storage.objects as permissive for update to public using (true) with check (true);
create policy "suporte insert" on storage.objects as permissive for insert to public with check (true);
create policy "suporte select" on storage.objects as permissive for select to public using (true);
create policy "wa_midia_ler" on storage.objects as permissive for select to public using (true);
create policy "wa_midia_subir" on storage.objects as permissive for insert to public with check (true);

-- Views (cada uma carregada com tolerância a falha; o .sh confere quantas carregaram)
create temp table _views_pend (nome text primary key, ddl text not null, ok boolean not null default false, erro text);
insert into _views_pend (nome, ddl) values ('agenda_compromissos', $ddl$create view public."agenda_compromissos" with (security_invoker = true) as SELECT 'evento'::text AS origem,
    ev.id,
    ev.titulo,
    ev.inicio,
    ev.fim,
    ev.dia_inteiro,
    ev.local,
    agenda_tipo_compromisso(ev.titulo) AS tipo,
    vi.gravacao_id,
    cl.nome AS cliente_nome,
    g.client_id,
    ag.nome AS agenda_nome,
    g.videomaker_id,
    COALESCE(g.videomakers_extra, '{}'::uuid[]) AS videomakers_extra
   FROM calendario_eventos ev
     JOIN calendario_agendas ag ON ag.id = ev.agenda_id AND ag.ativo AND ag.lembretes
     LEFT JOIN calendario_vinculos vi ON vi.evento_id = ev.id
     LEFT JOIN gravacoes g ON g.id = vi.gravacao_id
     LEFT JOIN clientes cl ON cl.id = g.client_id
  WHERE ev.status_provider <> 'cancelled'::text AND upper(btrim(COALESCE(ev.titulo, ''::text))) <> 'CANCELLED'::text
UNION ALL
 SELECT 'ocorrencia'::text AS origem,
    o.id,
    COALESCE(g.nome, 'Gravação'::text) AS titulo,
    o.inicio,
    o.fim,
    o.sem_horario AS dia_inteiro,
    g.local,
    'gravacao'::text AS tipo,
    o.gravacao_id,
    cl.nome AS cliente_nome,
    g.client_id,
    NULL::text AS agenda_nome,
    g.videomaker_id,
    g.videomakers_extra
   FROM gravacoes_ocorrencias o
     JOIN gravacoes g ON g.id = o.gravacao_id AND g.deleted_at IS NULL
     LEFT JOIN clientes cl ON cl.id = g.client_id
  WHERE o.atual AND o.status = 'marcada'::text AND o.evento_id IS NULL$ddl$);
insert into _views_pend (nome, ddl) values ('aprovacoes_painel', $ddl$create view public."aprovacoes_painel" with (security_invoker = true) as SELECT a.id,
    a.client_id,
    a.tipo,
    a.alvo_id,
    a.versao,
    a.situacao,
    a.motivo,
    a.enviado_por,
    a.enviado_por_nome,
    a.enviado_em,
    a.observacao_envio,
    a.decidido_por,
    a.decidido_por_nome,
    a.decidido_em,
    a.substituida_por,
    a.created_at,
    a.updated_at,
    a.anulada_em,
    a.anulada_por,
    a.anulada_por_nome,
    COALESCE(a.anulacao_motivo, ( SELECT ni.anulacao_motivo
           FROM aprovacao_notas_internas ni
          WHERE ni.aprovacao_id = a.id AND ni.parte_id IS NULL)) AS anulacao_motivo,
    a.anulacao_visivel_cliente,
    a.situacao_anterior,
    a.anulada_em IS NOT NULL AND (a.decidido_em IS NULL OR a.decidido_em <= a.anulada_em) AS decisao_anulada,
    c.nome AS cliente_nome,
    c.logo_url AS cliente_logo_url,
    aprov_titulo(a.*) AS titulo,
    COALESCE(jsonb_array_length(a.snapshot -> 'cenas'::text), 0) AS total_partes,
    ( SELECT count(*) AS count
           FROM aprovacao_partes p
          WHERE p.aprovacao_id = a.id AND p.situacao = 'aprovada'::text) AS partes_aprovadas,
    ( SELECT count(*) AS count
           FROM aprovacao_partes p
          WHERE p.aprovacao_id = a.id AND p.situacao = 'ajustes'::text) AS partes_ajustes,
    ( SELECT count(*) AS count
           FROM aprovacao_partes p
          WHERE p.aprovacao_id = a.id AND p.anulada_em IS NOT NULL) AS partes_anuladas,
    ( SELECT count(*) AS count
           FROM comentarios cm
          WHERE cm.aprovacao_id = a.id AND cm.resolvido = false) AS comentarios_abertos,
    ( SELECT count(*) AS count
           FROM comentarios cm
          WHERE cm.aprovacao_id = a.id) AS comentarios_total,
    ( SELECT max(cm.created_at) AS max
           FROM comentarios cm
          WHERE cm.aprovacao_id = a.id AND cm.autor_papel = 'cliente'::text) AS ultima_resposta_cliente,
    ( SELECT d.id
           FROM kanban_demandas d
          WHERE d.tipo_vinculo = a.tipo AND d.vinculo_id = a.alvo_id AND d.deleted_at IS NULL AND d.arquivada_em IS NULL
          ORDER BY d.updated_at DESC
         LIMIT 1) AS demanda_id,
    ( SELECT d.coluna
           FROM kanban_demandas d
          WHERE d.tipo_vinculo = a.tipo AND d.vinculo_id = a.alvo_id AND d.deleted_at IS NULL AND d.arquivada_em IS NULL
          ORDER BY d.updated_at DESC
         LIMIT 1) AS demanda_coluna,
    ( SELECT d.aviso
           FROM kanban_demandas d
          WHERE d.tipo_vinculo = a.tipo AND d.vinculo_id = a.alvo_id AND d.deleted_at IS NULL AND d.arquivada_em IS NULL
          ORDER BY d.updated_at DESC
         LIMIT 1) AS demanda_aviso,
    a.versao = (( SELECT max(x.versao) AS max
           FROM aprovacoes x
          WHERE x.tipo = a.tipo AND x.alvo_id = a.alvo_id AND x.deleted_at IS NULL)) AS versao_atual,
        CASE a.tipo
            WHEN 'roteiro'::text THEN ( SELECT r.recording_session_id
               FROM roteiros r
              WHERE r.id = a.alvo_id)
            ELSE NULL::uuid
        END AS gravacao_id,
        CASE a.tipo
            WHEN 'conteudo'::text THEN ( SELECT ct.linha_id
               FROM conteudos ct
              WHERE ct.id = a.alvo_id)
            ELSE NULL::uuid
        END AS linha_id
   FROM aprovacoes a
     JOIN clientes c ON c.id = a.client_id
  WHERE a.deleted_at IS NULL$ddl$);
insert into _views_pend (nome, ddl) values ('aprovacoes_pendentes', $ddl$create view public."aprovacoes_pendentes" with (security_invoker = true) as SELECT id,
    client_id,
    tipo,
    alvo_id,
    versao,
    situacao,
    enviado_em,
    observacao_envio,
    cliente_nome,
    titulo,
    comentarios_abertos
   FROM aprovacoes_painel$ddl$);
insert into _views_pend (nome, ddl) values ('calendario_eventos_resumo', $ddl$create view public."calendario_eventos_resumo" with (security_invoker = true) as SELECT ev.id,
    ev.agenda_id,
    ev.external_event_id,
    ev.titulo,
    ev.descricao,
    ev.local,
    ev.responsavel_texto,
    ev.inicio,
    ev.fim,
    ev.dia_inteiro,
    ev.status_provider,
    ag.nome AS agenda_nome,
    ag.cor AS agenda_cor,
    vi.gravacao_id,
    vi.vinculado_em,
    g.nome AS gravacao_nome,
    g.status AS gravacao_status,
    g.client_id AS gravacao_client_id,
    cl.nome AS gravacao_cliente_nome
   FROM calendario_eventos ev
     JOIN calendario_agendas ag ON ag.id = ev.agenda_id AND ag.ativo
     LEFT JOIN calendario_vinculos vi ON vi.evento_id = ev.id
     LEFT JOIN gravacoes g ON g.id = vi.gravacao_id
     LEFT JOIN clientes cl ON cl.id = g.client_id$ddl$);
insert into _views_pend (nome, ddl) values ('calendario_ocorrencias_resumo', $ddl$create view public."calendario_ocorrencias_resumo" with (security_invoker = true) as SELECT o.id,
    o.gravacao_id,
    o.evento_id,
    o.status,
    o.inicio,
    o.fim,
    o.atual,
    o.ocorrencia_anterior_id,
    o.motivo_cancelamento,
    o.erro_sincronizacao,
    o.criado_em,
    o.atualizado_em,
    g.nome AS gravacao_nome,
    g.status AS gravacao_status,
    g.local AS gravacao_local,
    g.client_id AS gravacao_client_id,
    cl.nome AS gravacao_cliente_nome,
    cl.logo_url AS gravacao_cliente_logo_url,
    ev.titulo AS evento_titulo,
    ev.external_event_id,
    ev.status_provider AS evento_status_provider,
    ev.agenda_id,
    ag.nome AS agenda_nome,
    ag.cor AS agenda_cor,
    o.sem_horario,
    g.competencia_ano AS gravacao_competencia_ano,
    g.competencia_mes AS gravacao_competencia_mes,
    g.situacao AS gravacao_situacao,
    g.videomaker_id AS gravacao_videomaker_id
   FROM gravacoes_ocorrencias o
     JOIN gravacoes g ON g.id = o.gravacao_id
     LEFT JOIN clientes cl ON cl.id = g.client_id
     LEFT JOIN calendario_eventos ev ON ev.id = o.evento_id
     LEFT JOIN calendario_agendas ag ON ag.id = ev.agenda_id$ddl$);
insert into _views_pend (nome, ddl) values ('clientes_resumo', $ddl$create view public."clientes_resumo" with (security_invoker = true) as SELECT c.id,
    c.nome,
    COALESCE(ci.observacoes, c.observacoes) AS observacoes,
    c.logo_url,
    c.logo_path,
    c.is_pinned,
    c.deleted_at,
    c.created_at,
    c.updated_at,
    ( SELECT count(*) AS count
           FROM gravacoes g
          WHERE g.client_id = c.id AND g.deleted_at IS NULL AND g.archived_at IS NULL) AS total_gravacoes,
    ( SELECT count(*) AS count
           FROM roteiros r
             JOIN gravacoes g2 ON g2.id = r.recording_session_id
          WHERE g2.client_id = c.id AND r.deleted_at IS NULL AND g2.deleted_at IS NULL) AS total_roteiros,
    GREATEST(c.updated_at, COALESCE(( SELECT max(g3.updated_at) AS max
           FROM gravacoes g3
          WHERE g3.client_id = c.id), c.updated_at)) AS ultima_atividade,
    c.teste,
    c.modo,
    COALESCE(ci.whatsapp_grupo, c.whatsapp_grupo) AS whatsapp_grupo,
    c.contrato
   FROM clientes c
     LEFT JOIN clientes_interno ci ON ci.client_id = c.id$ddl$);
insert into _views_pend (nome, ddl) values ('conteudos_portal', $ddl$create view public."conteudos_portal" as SELECT id,
    client_id,
    linha_id,
    pilar_id,
    script_id,
    produto_id,
    tipo,
    "position",
    titulo,
    objetivo,
    ideia_geral,
    tema,
    canal,
    data_postagem,
    status,
    headline,
    sub_headline,
    cta,
    legenda,
    direcao,
    is_pinned,
    archived_at,
    deleted_at,
    created_at,
    updated_at,
    referencias,
    visivel_cliente,
    precisa_capa,
    oportunidade_id,
    producao_video,
    formato_video,
    referencia_link
   FROM conteudos c
  WHERE deleted_at IS NULL AND (sou_equipe_interna() OR COALESCE(visivel_cliente, false) AND posso_ver_cliente(client_id))$ddl$);
insert into _views_pend (nome, ddl) values ('demandas_edicao_resumo', $ddl$create view public."demandas_edicao_resumo" with (security_invoker = true) as SELECT de.id,
    de.client_id,
    de.gravacao_id,
    de.videomaker_id,
    de.competencia_ano,
    de.competencia_mes,
    de.codigo,
    de.titulo,
    de.pacote,
    de.prazo,
    de.link_material,
    de.editing_status,
    de.observacoes,
    de.origem,
    de.import_lote_id,
    de.criado_por,
    de.created_at,
    de.updated_at,
    de.entregue_em,
    de.deleted_at,
    cl.nome AS cliente_nome,
    COALESCE(cl.servico, 'ativo'::text) AS cliente_servico,
    pf.nome AS videomaker_nome,
    g.situacao AS gravacao_situacao,
    g.nome AS gravacao_nome,
    de.kanban_id,
    de.prioridade,
    de.roteiro_id,
    de.standby_revisar_em,
    cl.logo_url AS cliente_logo_url,
    COALESCE(rot.roteiros_vinculados, '[]'::jsonb) AS roteiros_vinculados,
    de.enviado_grupo_em,
    de.upado_drive_em,
    de.conteudo_id,
    de.formato_video,
    de.referencia_link,
    de.projeto_id,
    pa.nome AS projeto_nome,
    pa.tipo AS projeto_tipo,
    pa.etapa AS projeto_etapa,
    de.prioridade_ordem
   FROM demandas_edicao de
     LEFT JOIN clientes cl ON cl.id = de.client_id
     LEFT JOIN perfis pf ON pf.id = de.videomaker_id
     LEFT JOIN gravacoes g ON g.id = de.gravacao_id
     LEFT JOIN projetos_avulsos pa ON pa.id = de.projeto_id
     LEFT JOIN LATERAL ( SELECT jsonb_agg(jsonb_build_object('id', r.id, 'titulo', r.titulo) ORDER BY r."position", r.created_at) AS roteiros_vinculados
           FROM demandas_edicao_roteiros der
             JOIN roteiros r ON r.id = der.roteiro_id AND r.deleted_at IS NULL
          WHERE der.demanda_id = de.id) rot ON true
  WHERE de.deleted_at IS NULL$ddl$);
insert into _views_pend (nome, ddl) values ('design_producao_linha', $ddl$create view public."design_producao_linha" with (security_invoker = true) as SELECT linha_id,
    count(*) AS total,
    count(*) FILTER (WHERE status = 'aguardando_producao'::text) AS aguardando,
    count(*) FILTER (WHERE status = 'em_criacao'::text) AS em_criacao,
    count(*) FILTER (WHERE status = 'revisao_interna'::text) AS em_revisao,
    count(*) FILTER (WHERE status = 'ajustes'::text) AS em_ajustes,
    count(*) FILTER (WHERE status = ANY (ARRAY['aprovado_interno'::text, 'aprovado_cliente'::text])) AS aprovadas,
    count(*) FILTER (WHERE status = 'finalizado'::text) AS finalizadas
   FROM design_deliverables
  WHERE deleted_at IS NULL AND linha_id IS NOT NULL
  GROUP BY linha_id$ddl$);
insert into _views_pend (nome, ddl) values ('design_resumo', $ddl$create view public."design_resumo" with (security_invoker = true) as SELECT d.id,
    d.client_id,
    cl.nome AS cliente_nome,
    d.linha_id,
    le.nome AS linha_nome,
    d.conteudo_id,
    co.titulo AS conteudo_titulo,
    co.tipo AS conteudo_tipo,
    co.pilar_id,
    d.tipo,
    d.titulo,
    d.designer_id,
    pf.nome AS designer_nome,
    pf.avatar_url AS designer_avatar,
    d.status,
    d.prazo,
    d.prioridade,
    d.origem,
    d.versao_atual,
    d.kanban_id,
    d.created_at,
    d.updated_at,
    d.finalizado_em,
    ( SELECT v.numero
           FROM design_versoes v
          WHERE v.deliverable_id = d.id
          ORDER BY v.numero DESC
         LIMIT 1) AS ultima_versao,
    ( SELECT v.estado
           FROM design_versoes v
          WHERE v.deliverable_id = d.id
          ORDER BY v.numero DESC
         LIMIT 1) AS ultima_versao_estado,
    ( SELECT a.caminho
           FROM design_arquivos a
             JOIN design_versoes v ON v.id = a.versao_id
          WHERE v.deliverable_id = d.id AND a.papel = 'preview'::text
          ORDER BY v.numero DESC, a.posicao
         LIMIT 1) AS ultima_previa,
    d.briefing_desatualizado,
    d.linha_versao_confirmada,
    cl.logo_url AS cliente_logo_url,
    ( SELECT a.caminho_thumb
           FROM design_arquivos a
             JOIN design_versoes v ON v.id = a.versao_id
          WHERE v.deliverable_id = d.id AND a.papel = 'preview'::text
          ORDER BY v.numero DESC, a.posicao
         LIMIT 1) AS ultima_previa_thumb,
    ( SELECT a.mime
           FROM design_arquivos a
             JOIN design_versoes v ON v.id = a.versao_id
          WHERE v.deliverable_id = d.id AND a.papel = 'preview'::text
          ORDER BY v.numero DESC, a.posicao
         LIMIT 1) AS ultima_previa_mime
   FROM design_deliverables d
     LEFT JOIN clientes cl ON cl.id = d.client_id
     LEFT JOIN linhas_editoriais le ON le.id = d.linha_id
     LEFT JOIN conteudos co ON co.id = d.conteudo_id
     LEFT JOIN perfis pf ON pf.id = d.designer_id
  WHERE d.deleted_at IS NULL$ddl$);
insert into _views_pend (nome, ddl) values ('gravacao_itens_resumo', $ddl$create view public."gravacao_itens_resumo" with (security_invoker = true) as SELECT i.id,
    i.gravacao_id,
    i.tipo,
    i.roteiro_id,
    i.conteudo_id,
    i.titulo,
    i.url,
    i.observacao,
    i."position",
    i.gravado,
    i.gravado_em,
    i.gravado_por,
    gp.nome AS gravado_por_nome,
    i.criado_em,
    i.criado_por,
    r.titulo AS roteiro_titulo,
    r.status AS roteiro_status,
    r.recording_session_id AS roteiro_gravacao_id,
    r.deleted_at IS NOT NULL AS roteiro_removido,
    ct.titulo AS conteudo_titulo,
    ct.tipo AS conteudo_tipo,
    ct.data_postagem AS conteudo_data_postagem,
    ct.linha_id AS conteudo_linha_id,
    ct.status AS conteudo_status
   FROM gravacao_itens i
     LEFT JOIN roteiros r ON r.id = i.roteiro_id
     LEFT JOIN conteudos ct ON ct.id = i.conteudo_id
     LEFT JOIN perfis gp ON gp.id = i.gravado_por
  WHERE i.removido_em IS NULL$ddl$);
insert into _views_pend (nome, ddl) values ('gravacoes_resumo', $ddl$create view public."gravacoes_resumo" with (security_invoker = true) as SELECT g.id,
    g.client_id,
    g.nome,
    g.data_gravacao,
    g.local,
    g.responsavel,
    g.videomaker,
    g.observacoes,
    g.status,
    g.created_at,
    g.updated_at,
    g.is_pinned,
    g.archived_at,
    g.deleted_at,
    g.cover_style,
    g.situacao,
    g.gravada_em,
    g.hora_inicio,
    g.hora_fim,
    c.nome AS cliente_nome,
    c.logo_url AS cliente_logo_url,
    ( SELECT count(*) AS count
           FROM roteiros r
          WHERE r.recording_session_id = g.id AND r.deleted_at IS NULL) AS total_roteiros,
    g.competencia_ano,
    g.competencia_mes,
    g.videomaker_id,
    ( SELECT p.nome
           FROM perfis p
          WHERE p.id = g.videomaker_id) AS videomaker_nome,
    ( SELECT count(*) AS count
           FROM gravacao_itens i
             LEFT JOIN roteiros r ON r.id = i.roteiro_id
          WHERE i.gravacao_id = g.id AND i.removido_em IS NULL AND (r.id IS NULL OR r.deleted_at IS NULL)) AS total_itens,
    ( SELECT count(*) AS count
           FROM gravacao_itens i
             LEFT JOIN roteiros r ON r.id = i.roteiro_id
          WHERE i.gravacao_id = g.id AND i.removido_em IS NULL AND i.gravado AND (r.id IS NULL OR r.deleted_at IS NULL)) AS itens_gravados,
    g.concluida_em,
    g.videomakers_extra,
    ( SELECT COALESCE(array_agg(p.nome ORDER BY (array_position(g.videomakers_extra, p.id))), '{}'::text[]) AS "coalesce"
           FROM perfis p
          WHERE p.id = ANY (g.videomakers_extra)) AS videomakers_extra_nomes
   FROM gravacoes g
     JOIN clientes c ON c.id = g.client_id$ddl$);
insert into _views_pend (nome, ddl) values ('kanban_resumo', $ddl$create view public."kanban_resumo" with (security_invoker = true) as SELECT d.id,
    d.titulo,
    d.descricao,
    d.coluna,
    d.posicao,
    d.client_id,
    d.tipo_vinculo,
    d.vinculo_id,
    d.tipo,
    d.responsavel_id,
    d.prazo,
    d.prioridade,
    d.origem_evento,
    d.referencias,
    d.arquivada_em,
    d.concluida_em,
    d.criado_por,
    d.created_at,
    d.updated_at,
    d.deleted_at,
    d.aprovacao_id,
    d.aprovacao_situacao,
    d.automacao_travada,
    d.aviso,
    c.nome AS cliente_nome,
    c.logo_url AS cliente_logo,
    p.nome AS responsavel_nome,
    ( SELECT count(*) AS count
           FROM kanban_comentarios k
          WHERE k.demanda_id = d.id AND k.resolvido_em IS NULL) AS comentarios_abertos
   FROM kanban_demandas d
     LEFT JOIN clientes c ON c.id = d.client_id
     LEFT JOIN perfis p ON p.id = d.responsavel_id$ddl$);
insert into _views_pend (nome, ddl) values ('linhas_resumo', $ddl$create view public."linhas_resumo" with (security_invoker = true) as SELECT l.id,
    l.client_id,
    l.onboarding_id,
    l.nome,
    l.mes,
    l.ano,
    l.periodo_inicio,
    l.periodo_fim,
    l.meta_conteudos,
    l.canais,
    l.objetivo,
    l.objetivo_detalhe,
    l.posicionamento,
    l.tom_voz,
    l.puv,
    l.percepcao,
    l.status,
    l.is_pinned,
    l.archived_at,
    l.deleted_at,
    l.created_at,
    l.updated_at,
    l.finalizada_em,
    l.referencias,
    l.visivel_cliente,
    l.concluida_em,
    l.concluida_por,
    l.versao_design,
    c.nome AS cliente_nome,
    c.logo_url AS cliente_logo_url,
    ( SELECT count(*) AS count
           FROM conteudos ct
          WHERE ct.linha_id = l.id AND ct.deleted_at IS NULL) AS total_conteudos,
    ( SELECT count(*) AS count
           FROM conteudos ct
          WHERE ct.linha_id = l.id AND ct.deleted_at IS NULL AND (ct.status = ANY (ARRAY['Em criação'::text, 'Em revisão'::text, 'Aprovado'::text, 'Programado'::text, 'Publicado'::text]))) AS total_estruturados,
    ( SELECT count(*) AS count
           FROM pilares p
          WHERE p.linha_id = l.id) AS total_pilares,
    ( SELECT COALESCE(sum(p.percentual), 0::numeric) AS "coalesce"
           FROM pilares p
          WHERE p.linha_id = l.id) AS percentual_pilares
   FROM linhas_editoriais l
     JOIN clientes c ON c.id = l.client_id$ddl$);
insert into _views_pend (nome, ddl) values ('minha_sessao', $ddl$create view public."minha_sessao" as SELECT id,
    username,
    nome,
    papel,
    estado,
    pode_aprovar,
    avatar_url,
    COALESCE(preferencias, '{}'::jsonb) AS preferencias,
    last_login_at,
    last_seen_at,
    minhas_empresas() AS empresas,
    COALESCE(( SELECT array_agg(DISTINCT x.f ORDER BY x.f) AS array_agg
           FROM ( SELECT fe.funcao AS f
                   FROM perfis_funcoes_extra fe
                  WHERE fe.perfil_id = p.id
                UNION
                 SELECT unnest(p.funcoes_adicionais) AS unnest) x
          WHERE x.f IS DISTINCT FROM p.papel AND p.papel <> 'cliente'::text), '{}'::text[]) AS funcoes_extra,
    eh_admin,
    funcao,
    modulos_efetivos(id) AS modulos,
    modulos_niveis(id) AS niveis,
    superadmin,
    senha_provisoria,
    minhas_acoes() AS acoes
   FROM perfis p
  WHERE id = auth.uid()$ddl$);
insert into _views_pend (nome, ddl) values ('notificacoes_resumo', $ddl$create view public."notificacoes_resumo" with (security_invoker = true) as SELECT n.id,
    n.evento_id,
    n.destinatario_id,
    n.client_id,
    n.tipo,
    n.titulo,
    n.mensagem,
    n.link,
    n.lida_em,
    n.created_at,
    c.nome AS cliente_nome,
    c.logo_url AS cliente_logo_url,
    n.dados,
    n.push_status,
    n.push_em
   FROM notificacoes n
     LEFT JOIN clientes c ON c.id = n.client_id$ddl$);
insert into _views_pend (nome, ddl) values ('portal_gravacoes', $ddl$create view public."portal_gravacoes" with (security_invoker = true) as SELECT id,
    client_id,
    nome,
    data_gravacao,
    situacao,
    status_cliente,
    visivel_cliente_em,
    updated_at,
    roteiros
   FROM portal_gravacoes_dados() portal_gravacoes_dados(id, client_id, nome, data_gravacao, situacao, status_cliente, visivel_cliente_em, updated_at, roteiros)$ddl$);
insert into _views_pend (nome, ddl) values ('portal_producao', $ddl$create view public."portal_producao" with (security_invoker = true) as SELECT c.id,
    c.client_id,
    c.linha_id,
    c.tipo,
    c.titulo,
    c.data_postagem,
    c.canal,
    c.objetivo,
    c.updated_at,
    ap.id AS aprovacao_id,
    ap.versao AS aprovacao_versao,
    ap.situacao AS aprovacao_situacao,
    ap.tipo AS aprovacao_tipo,
    ap.decidido_em,
    portal_status_amigavel(c.status, ap.situacao) AS status_cliente,
    COALESCE(to_char(c.data_postagem::timestamp with time zone, 'YYYY-MM'::text), to_char(c.updated_at, 'YYYY-MM'::text)) AS periodo
   FROM conteudos c
     LEFT JOIN LATERAL ( SELECT a.id,
            a.versao,
            a.situacao,
            a.tipo,
            a.decidido_em
           FROM aprovacoes a
          WHERE a.deleted_at IS NULL AND (a.situacao <> ALL (ARRAY['substituido'::text, 'cancelado'::text])) AND (a.tipo = 'conteudo'::text AND a.alvo_id = c.id OR a.tipo = 'roteiro'::text AND c.script_id IS NOT NULL AND a.alvo_id = c.script_id)
          ORDER BY a.enviado_em DESC
         LIMIT 1) ap ON true
  WHERE c.deleted_at IS NULL AND COALESCE(c.visivel_cliente, false) = true$ddl$);
insert into _views_pend (nome, ddl) values ('portal_status', $ddl$create view public."portal_status" with (security_invoker = true) as SELECT id,
    client_id,
    linha_id,
    semana_inicio,
    semana_fim,
    titulo,
    publicado_em,
    updated_at,
    ( SELECT count(*) AS count
           FROM status_itens_portal i
          WHERE i.report_id = s.id) AS total_itens
   FROM status_semanais s
  WHERE deleted_at IS NULL AND publicado_em IS NOT NULL$ddl$);
insert into _views_pend (nome, ddl) values ('promo1010_acessos', $ddl$create view public."promo1010_acessos" as SELECT (created_at AT TIME ZONE 'America/Sao_Paulo'::text)::date AS dia,
    stage,
    COALESCE(NULLIF(utm_source, ''::text), '(direto)'::text) AS utm_source,
    COALESCE(NULLIF(utm_campaign, ''::text), '(nenhuma)'::text) AS utm_campaign,
    COALESCE(NULLIF(origem, ''::text), '(nenhuma)'::text) AS origem,
    count(*) AS acessos,
    count(DISTINCT visitor_id) AS visitantes
   FROM promo1010_visits
  GROUP BY ((created_at AT TIME ZONE 'America/Sao_Paulo'::text)::date), stage, (COALESCE(NULLIF(utm_source, ''::text), '(direto)'::text)), (COALESCE(NULLIF(utm_campaign, ''::text), '(nenhuma)'::text)), (COALESCE(NULLIF(origem, ''::text), '(nenhuma)'::text))$ddl$);
insert into _views_pend (nome, ddl) values ('promo1010_funnel', $ddl$create view public."promo1010_funnel" as SELECT (created_at AT TIME ZONE 'America/Sao_Paulo'::text)::date AS dia,
    stage,
    status,
    COALESCE(NULLIF(utm_source, ''::text), '(direto)'::text) AS utm_source,
    COALESCE(NULLIF(utm_medium, ''::text), '(nenhum)'::text) AS utm_medium,
    COALESCE(NULLIF(utm_campaign, ''::text), '(nenhuma)'::text) AS utm_campaign,
    COALESCE(NULLIF(origem, ''::text), '(nenhuma)'::text) AS origem,
    count(*) AS total
   FROM promo1010_leads
  GROUP BY ((created_at AT TIME ZONE 'America/Sao_Paulo'::text)::date), stage, status, (COALESCE(NULLIF(utm_source, ''::text), '(direto)'::text)), (COALESCE(NULLIF(utm_medium, ''::text), '(nenhum)'::text)), (COALESCE(NULLIF(utm_campaign, ''::text), '(nenhuma)'::text)), (COALESCE(NULLIF(origem, ''::text), '(nenhuma)'::text))$ddl$);
insert into _views_pend (nome, ddl) values ('status_itens_portal', $ddl$create view public."status_itens_portal" as SELECT i.id,
    i.report_id,
    i.data,
    i."position",
    i.titulo,
    i.etapa,
    i.situacao,
        CASE
            WHEN COALESCE(s.mostrar_observacoes, false) THEN i.observacao
            ELSE NULL::text
        END AS observacao,
    i.canal,
    i.formato,
    i.content_id,
    i.script_id,
    i.recording_id,
    i.origem,
    i.source_snapshot,
    i.created_at,
    i.updated_at,
    i.deleted_at,
    i.data_postagem,
    i.situacao_cliente,
    i.situacao_auto
   FROM status_itens i
     JOIN status_semanais s ON s.id = i.report_id
  WHERE i.deleted_at IS NULL AND s.deleted_at IS NULL AND (sou_equipe_interna() OR s.publicado_em IS NOT NULL AND posso_ver_cliente(s.client_id))$ddl$);
insert into _views_pend (nome, ddl) values ('status_resumo', $ddl$create view public."status_resumo" with (security_invoker = true) as SELECT r.id,
    r.client_id,
    r.linha_id,
    r.semana_inicio,
    r.semana_fim,
    r.titulo,
    r.observacao_geral,
    r.situacao,
    r.enviado_em,
    r.mostrar_dias_vazios,
    r.mostrar_legenda,
    r.mostrar_observacoes,
    r.preferencias,
    r.created_at,
    r.updated_at,
    r.archived_at,
    r.deleted_at,
    r.publicado_em,
    c.nome AS cliente_nome,
    c.logo_url AS cliente_logo_url,
    ( SELECT count(*) AS count
           FROM status_itens i
          WHERE i.report_id = r.id AND i.deleted_at IS NULL) AS total_itens,
    ( SELECT count(*) AS count
           FROM status_itens i
          WHERE i.report_id = r.id AND i.deleted_at IS NULL AND (i.situacao = ANY (ARRAY['Aguardando cliente'::text, 'Atenção'::text]))) AS total_atencao,
    ( SELECT max(v.versao) AS max
           FROM status_versoes v
          WHERE v.report_id = r.id) AS ultima_versao
   FROM status_semanais r
     JOIN clientes c ON c.id = r.client_id$ddl$);
insert into _views_pend (nome, ddl) values ('video_comentarios_resumo', $ddl$create view public."video_comentarios_resumo" with (security_invoker = true) as SELECT vc.id,
    vc.versao_id,
    vc.demanda_id,
    vc.timecode_seg,
    vc.texto,
    vc.autor_id,
    vc.created_at,
    p.nome AS autor_nome
   FROM video_comentarios vc
     LEFT JOIN perfis p ON p.id = vc.autor_id$ddl$);
insert into _views_pend (nome, ddl) values ('video_versoes_resumo', $ddl$create view public."video_versoes_resumo" with (security_invoker = true) as SELECT vv.id,
    vv.demanda_id,
    vv.numero,
    vv.arquivo_url,
    vv.arquivo_nome,
    vv.observacao,
    vv.criado_por,
    vv.created_at,
    vv.enviada_aprovacao_em,
    vv.decisao_cliente,
    vv.decisao_em,
    vv.decisao_canal,
    vv.decisao_registrado_por,
    vv.decisao_observacao,
    vv.entregue_em,
    pc.nome AS criado_por_nome,
    pd.nome AS decisao_registrado_por_nome
   FROM video_versoes vv
     LEFT JOIN perfis pc ON pc.id = vv.criado_por
     LEFT JOIN perfis pd ON pd.id = vv.decisao_registrado_por$ddl$);
insert into _views_pend (nome, ddl) values ('videomakers_elegiveis', $ddl$create view public."videomakers_elegiveis" with (security_invoker = true) as SELECT p.id,
    p.nome,
    p.avatar_url,
    p.estado,
    p.papel,
    p.papel = 'videomaker'::text AS papel_principal,
    COALESCE(fe.funcoes, '{}'::text[]) AS funcoes_extra
   FROM perfis p
     LEFT JOIN ( SELECT perfis_funcoes_extra.perfil_id,
            array_agg(perfis_funcoes_extra.funcao ORDER BY perfis_funcoes_extra.funcao) AS funcoes
           FROM perfis_funcoes_extra
          GROUP BY perfis_funcoes_extra.perfil_id) fe ON fe.perfil_id = p.id
  WHERE p.estado = 'ativa'::text AND (p.papel = 'videomaker'::text OR tenho_funcao_extra('videomaker'::text, p.id))$ddl$);
do $v$
declare r record; progresso boolean := true;
begin
  while progresso loop
    progresso := false;
    for r in select nome, ddl from _views_pend where not ok order by nome loop
      begin
        execute r.ddl;
        update _views_pend set ok = true where nome = r.nome;
        progresso := true;
      exception when others then
        update _views_pend set erro = sqlerrm where nome = r.nome; -- tenta de novo na próxima passada (dependência de outra view)
      end;
    end loop;
  end loop;
  for r in select nome, erro from _views_pend where not ok order by nome loop
    raise warning 'view % não carregou no esboço: %', r.nome, r.erro;
  end loop;
  for r in select nome from _views_pend where ok order by nome loop
    execute format('grant select on public.%I to authenticated', r.nome);
  end loop;
end $v$;
drop table _views_pend;
