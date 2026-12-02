-- Asserções da zzz396 (agencias, colunas e helpers)
\set ON_ERROR_STOP 1
create or replace function pg_temp.sou(p uuid) returns void language sql as $$ select set_config('teste.uid', p::text, false) $$;
create or replace function pg_temp.recusa(p_sql text, p_como text) returns void language plpgsql as $$
begin
  begin execute p_sql; exception when others then
    if p_como = '42501' and sqlstate <> '42501' then raise exception 'esperava 42501 em: % (veio %: %)', p_sql, sqlstate, sqlerrm; end if;
    if p_como <> '42501' and position(p_como in sqlerrm) = 0 then raise exception 'esperava "%" em: % (veio: %)', p_como, p_sql, sqlerrm; end if;
    return;
  end;
  raise exception 'deveria ter recusado: %', p_sql;
end $$;

-- cenário (como superusuário): perfis anteriores à agência, parceira P1 e clientes
insert into perfis (id, nome, username, papel) values
  ('00000000-0000-0000-0000-0000000000a1', 'Yury', 'yury', 'admin'),
  ('00000000-0000-0000-0000-0000000000c1', 'Cli', 'cli', 'cliente');
insert into agencias (id, nome, modulos) values ('00000000-0000-0000-0000-0000000000e1', 'P1', array['clientes','linhas']);
insert into perfis (id, nome, username, papel, agencia_id) values
  ('00000000-0000-0000-0000-0000000000a2', 'Admin P1', 'adminp1', 'admin', '00000000-0000-0000-0000-0000000000e1');
insert into perfis (id, nome, username, papel, estado) values
  ('00000000-0000-0000-0000-0000000000a3', 'Inativo B7', 'inab7', 'admin', 'inativa');
insert into perfis (id, nome, username, papel, estado, agencia_id) values
  ('00000000-0000-0000-0000-0000000000a4', 'Inativo P1', 'inap1', 'admin', 'inativa', '00000000-0000-0000-0000-0000000000e1');
insert into clientes (id, nome) values ('00000000-0000-0000-0000-00000000c0b7', 'Cliente B7');
insert into clientes (id, nome, agencia_id) values ('00000000-0000-0000-0000-00000000c0e1', 'Cliente P1', '00000000-0000-0000-0000-0000000000e1');

do $$ begin
  assert (select agencia_id from perfis where id = '00000000-0000-0000-0000-0000000000a1') = '00000000-0000-0000-0000-0000000000b7', 'perfil sem agência ganha a B7';
  assert (select agencia_id from clientes where id = '00000000-0000-0000-0000-00000000c0b7') = '00000000-0000-0000-0000-0000000000b7', 'cliente novo ganha a B7';
  assert (select nome from agencias where id = '00000000-0000-0000-0000-0000000000b7') = 'B7', 'linha da B7';
  assert (select count(*) from agencias where id = '00000000-0000-0000-0000-0000000000b7') = 1, 'uma só B7';
  assert (select modulos from agencias where id = '00000000-0000-0000-0000-0000000000b7') @> array['clientes','whatsapp','site','operacoes','lixeira'], 'B7 tem todos os módulos';
  assert cardinality((select modulos from agencias where id = '00000000-0000-0000-0000-0000000000b7')) = 18, 'B7 tem 18 módulos';
end $$;

set role authenticated;

select pg_temp.sou('00000000-0000-0000-0000-0000000000a1');
do $$ begin
  assert minha_agencia() = '00000000-0000-0000-0000-0000000000b7', 'minha_agencia B7';
  assert not sou_parceira(), 'B7 não é parceira';
  assert cliente_da_minha_agencia('00000000-0000-0000-0000-00000000c0b7'), 'B7 vê cliente da B7';
  assert not cliente_da_minha_agencia('00000000-0000-0000-0000-00000000c0e1'), 'B7 não vê cliente de P1';
  assert cliente_da_minha_agencia(null), 'B7 com nulo = verdadeiro';
  assert agencia_tem_modulo('whatsapp'), 'B7 tem qualquer módulo';
  assert sou_admin_pleno(), 'admin da B7 é pleno';
  perform exige_nao_parceira();
  assert (select count(*) from agencias) = 1, 'B7 vê só a própria linha';
end $$;

select pg_temp.sou('00000000-0000-0000-0000-0000000000a2');
do $$ begin
  assert minha_agencia() = '00000000-0000-0000-0000-0000000000e1', 'minha_agencia P1';
  assert sou_parceira(), 'admin de P1 é parceira';
  assert not cliente_da_minha_agencia('00000000-0000-0000-0000-00000000c0b7'), 'P1 não vê cliente da B7';
  assert cliente_da_minha_agencia('00000000-0000-0000-0000-00000000c0e1'), 'P1 vê o próprio cliente';
  assert not cliente_da_minha_agencia(null), 'P1 com nulo = falso';
  assert agencia_tem_modulo('clientes') and not agencia_tem_modulo('whatsapp'), 'módulos da P1';
  assert not sou_admin_pleno(), 'admin de P1 não é pleno';
  assert (select count(*) from agencias) = 1 and (select nome from agencias) = 'P1', 'P1 vê só a própria linha';
end $$;
select pg_temp.recusa($$select exige_nao_parceira()$$, '42501');
select pg_temp.recusa($$select exige_nao_parceira()$$, 'Recurso não liberado para a sua agência.');

select pg_temp.recusa($$insert into agencias (id, nome) values (gen_random_uuid(), 'X')$$, '42501');
select pg_temp.recusa($$update agencias set nome = 'X'$$, '42501');

-- perfil inativo de parceira continua parceira (não cai para B7)
select pg_temp.sou('00000000-0000-0000-0000-0000000000a4');
do $$ begin
  assert sou_parceira(), 'inativo de P1 segue parceira';
  assert not cliente_da_minha_agencia(null), 'inativo de P1 com nulo = falso';
  assert not cliente_da_minha_agencia('00000000-0000-0000-0000-00000000c0b7'), 'inativo de P1 não vê cliente da B7';
end $$;
select pg_temp.recusa($$select exige_nao_parceira()$$, '42501');
select pg_temp.sou('00000000-0000-0000-0000-0000000000a3');
do $$ begin assert not sou_parceira(), 'inativo da B7 não é parceira'; end $$;

-- autenticado sem linha em perfis: não é parceira, sem agência
select pg_temp.sou('00000000-0000-0000-0000-0000000000f9');
do $$ begin
  assert not sou_parceira(), 'sem perfil não é parceira';
  assert minha_agencia() is null, 'sem perfil sem agência';
end $$;

select pg_temp.sou('00000000-0000-0000-0000-0000000000c1');
do $$ begin
  assert cliente_da_minha_agencia('00000000-0000-0000-0000-00000000c0b7'), 'portal: verdadeiro (b7)';
  assert cliente_da_minha_agencia('00000000-0000-0000-0000-00000000c0e1'), 'portal: verdadeiro (P1)';
  assert cliente_da_minha_agencia(null), 'portal: verdadeiro (nulo)';
end $$;

select set_config('teste.uid', '', false);
set role anon;
do $$ begin
  assert minha_agencia() is null, 'anon sem agência';
  assert not sou_parceira(), 'anon não é parceira';
  assert cliente_da_minha_agencia('00000000-0000-0000-0000-00000000c0e1'), 'anon: verdadeiro';
  assert agencia_tem_modulo('whatsapp'), 'anon: módulo liberado';
end $$;
reset role;
