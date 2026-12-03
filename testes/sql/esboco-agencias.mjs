#!/usr/bin/env node
// Gera o esboço SQL local (Postgres de teste) a partir do inventário do banco real.
// Uso: node testes/sql/esboco-agencias.mjs docs/agencias/inventario.json > testes/sql/esbocos-agencias.sql
// Aceita o JSON como a API de gestão devolve ([{"inventario": {...}}]) ou o objeto puro.
// Saída determinística (tudo ordenado por nome). Sem dependências.
import { readFileSync } from 'node:fs';

const arquivo = process.argv[2];
if (!arquivo) { console.error('uso: esboco-agencias.mjs <inventario.json>'); process.exit(1); }

let dados = JSON.parse(readFileSync(arquivo, 'utf8'));
if (Array.isArray(dados)) dados = dados[0];
if (dados && dados.inventario) dados = dados.inventario;
for (const k of ['tabelas', 'politicas', 'views', 'funcoes', 'storage_politicas']) {
  if (!Array.isArray(dados?.[k])) { console.error(`inventário sem a chave "${k}"`); process.exit(1); }
}

const ord = (a, b) => (a < b ? -1 : a > b ? 1 : 0);
const por = (...chaves) => (a, b) => { for (const c of chaves) { const r = ord(String(a[c] ?? ''), String(b[c] ?? '')); if (r) return r; } return 0; };
const id = (s) => '"' + String(s).replace(/"/g, '""') + '"';
const lit = (s) => "'" + String(s).replace(/'/g, "''") + "'";

// Tipos que existem num Postgres limpo; enum/domínio/extensão do banco real viram text no esboço.
const TIPO_BASE = /^(smallint|integer|bigint|numeric(\(\d+(,\d+)?\))?|real|double precision|boolean|text|uuid|date|jsonb?|bytea|interval|inet|time(\(\d\))?( with(out)? time zone)?|timestamp(\(\d\))?( with(out)? time zone)?|character varying(\(\d+\))?|character(\(\d+\))?)(\[\])*$/;
const tipo = (t) => (TIPO_BASE.test(t) ? t : /\[\]$/.test(t) ? 'text[]' : 'text');
// Padrões simples (sem função de usuário/sequência); o resto é descartado no esboço.
const PADRAO_OK = /^(now\(\)|gen_random_uuid\(\)|CURRENT_TIMESTAMP|CURRENT_DATE|true|false|-?[0-9.]+|'[^']*')$/;
// Padrão com cast (ex.: 'x'::text) só vale se o tipo do cast for nativo; e coluna que virou text por tipo desconhecido fica sem padrão.
const padraoOk = (c) => {
  if (!c.padrao || tipo(c.tipo) !== c.tipo) return false;
  const m = /^('[^']*')::(.+)$/.exec(c.padrao);
  return m ? TIPO_BASE.test(m[2]) : PADRAO_OK.test(c.padrao);
};
// Argumentos de função: cada um (com ou sem nome) precisa ser de tipo nativo.
const argsOk = (args) => {
  if (!args) return true;
  const partes = []; let prof = 0, ini = 0;
  for (let i = 0; i < args.length; i++) {
    if (args[i] === '(') prof++; else if (args[i] === ')') prof--;
    else if (args[i] === ',' && prof === 0) { partes.push(args.slice(ini, i).trim()); ini = i + 1; }
  }
  partes.push(args.slice(ini).trim());
  const tipoTab = (t) => { const m = /^(?:public\.)?"?([A-Za-z0-9_]+)"?$/.exec(t); return !!m && nomesTab.has(m[1]); };
  const tipoOk = (t) => TIPO_BASE.test(t) || tipoTab(t);
  return partes.every((a) => tipoOk(a) || tipoOk(a.replace(/^\S+\s+/, '')));
};

const out = [];
const L = (s = '') => out.push(s);
const tabelas = [...dados.tabelas].sort(por('nome'));
const nomesTab = new Set(tabelas.map((t) => t.nome));
const politicas = [...dados.politicas].sort(por('tabela', 'nome'));
const views = [...dados.views].sort(por('nome'));
const funcoes = [...dados.funcoes].sort(por('nome', 'args'));
const storagePol = [...dados.storage_politicas].sort(por('nome'));

L('-- GERADO por testes/sql/esboco-agencias.mjs a partir do inventário do banco real. NÃO editar à mão.');
L('-- Esboço local: políticas permissivas viram using (true); funções de política viram stubs (corpos NÃO copiados).');
L('create schema if not exists auth;');
L('create schema if not exists storage;');
const papeis = new Set(['authenticated', 'anon', 'service_role']);
for (const p of politicas) for (const r of p.papeis || []) if (r !== 'public') papeis.add(r);
for (const r of [...papeis].sort()) L(`do $$ begin create role ${id(r)} nologin; exception when duplicate_object then null; end $$;`);
L('grant usage on schema public, auth, storage to authenticated, anon;');
L("create or replace function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('teste.uid', true), '')::uuid $$;");
L('grant execute on function auth.uid() to authenticated, anon;');
L('create table if not exists storage.objects (id uuid primary key default gen_random_uuid(), bucket_id text, name text, owner uuid);');
L('alter table storage.objects enable row level security;');
L('grant select, insert, update, delete on storage.objects to authenticated;');
L();

L('-- Tabelas');
for (const t of tabelas) {
  const cols = [...t.colunas].sort(por('nome')).map((c) => {
    let d = `  ${id(c.nome)} ${tipo(c.tipo)}`;
    if (!c.nulo) d += ' not null';
    if (padraoOk(c)) d += ` default ${c.padrao}`;
    return d;
  });
  L(`create table public.${id(t.nome)} (\n${cols.join(',\n')}\n);`);
  if (t.rls) L(`alter table public.${id(t.nome)} enable row level security;`);
  L(`grant select, insert, update, delete on public.${id(t.nome)} to authenticated;`);
}
L();

L('-- Funções do inventário (stubs: booleanas retornam true; corpos reais não são copiados)');
for (const f of funcoes) {
  const ret = f.retorno || '';
  const sof = /^setof\s+(?:public\.)?"?([A-Za-z0-9_]+)"?$/i.exec(ret);
  if (sof && nomesTab.has(sof[1]) && argsOk(f.args) && !/(^|, )(out|inout|variadic) /i.test(f.args || '')) {
    L(`create or replace function public.${id(f.nome)}(${f.args || ''}) returns setof public.${id(sof[1])} language sql stable as $$ select * from public.${id(sof[1])} where false $$;`);
    L(`grant execute on function public.${id(f.nome)}(${f.args || ''}) to authenticated, anon;`);
    continue;
  }
  const tab = /^table\((.*)\)$/is.exec(ret);
  if (tab && argsOk(f.args) && !/(^|, )(out|inout|variadic) /i.test(f.args || '')) {
    const cols = []; let prof = 0, ini = 0; const T = tab[1];
    for (let i = 0; i <= T.length; i++) {
      if (T[i] === '(') prof++; else if (T[i] === ')') prof--;
      else if ((T[i] === ',' && prof === 0) || i === T.length) { cols.push(T.slice(ini, i).trim()); ini = i + 1; }
    }
    const def = cols.map((c) => { const m = /^(\S+)\s+(.+)$/s.exec(c); return { n: m[1], t: tipo(m[2]) }; });
    L(`create or replace function public.${id(f.nome)}(${f.args || ''}) returns table(${def.map((c) => `${c.n} ${c.t}`).join(', ')}) language sql stable as $$ select ${def.map((c) => `null::${c.t}`).join(', ')} where false $$;`);
    L(`grant execute on function public.${id(f.nome)}(${f.args || ''}) to authenticated, anon;`);
    continue;
  }
  if (/^(setof|table|trigger|record)/i.test(ret) || /(^|, )(out|inout|variadic) /i.test(f.args || '') || !argsOk(f.args)) {
    L(`-- ignorada (assinatura não suportada no esboço): ${f.nome}(${f.args}) returns ${ret}`);
    continue;
  }
  const corpo = ret === 'boolean' ? 'select true' : ret === 'void' ? 'select' : `select null::${tipo(ret)}`;
  const rt = ret === 'void' ? 'void' : tipo(ret);
  L(`create or replace function public.${id(f.nome)}(${f.args || ''}) returns ${rt} language sql stable as $$ ${corpo} $$;`);
  L(`grant execute on function public.${id(f.nome)}(${f.args || ''}) to authenticated, anon;`);
}
L();

const cmdSql = (c) => (['ALL', 'SELECT', 'INSERT', 'UPDATE', 'DELETE'].includes(c) ? c.toLowerCase() : 'all');
const politica = (nomeTab, p, permissiva, papeisLista) => {
  const cmd = cmdSql(p.comando);
  const quem = (papeisLista && papeisLista.length ? papeisLista : ['public']).map((r) => (r === 'public' ? 'public' : id(r))).join(', ');
  const usa = cmd === 'insert' ? '' : ' using (true)';
  const check = cmd === 'insert' || cmd === 'update' || cmd === 'all' ? ' with check (true)' : '';
  return `create policy ${id(p.nome)} on ${nomeTab} as ${permissiva ? 'permissive' : 'restrictive'} for ${cmd} to ${quem}${usa}${check};`;
};
L('-- Políticas (stand-ins using (true), mesmos papéis/comando/tipo das originais)');
for (const p of politicas) {
  if (!nomesTab.has(p.tabela)) { L(`-- ignorada (tabela fora do inventário): ${p.tabela}.${p.nome}`); continue; }
  L(politica(`public.${id(p.tabela)}`, p, p.permissiva, p.papeis));
}
for (const p of storagePol) L(politica('storage.objects', p, true, ['public']));
L();

L('-- Views (cada uma carregada com tolerância a falha; o .sh confere quantas carregaram)');
if (views.length) {
  L('create temp table _views_pend (nome text primary key, ddl text not null, ok boolean not null default false, erro text);');
  for (const v of views) {
    const opc = v.invoker ? ' with (security_invoker = true)' : '';
    let corpo;
    if (v.definicao) corpo = String(v.definicao).trim().replace(/;+\s*$/, '');
    else corpo = 'select ' + ((v.colunas && v.colunas.length) ? v.colunas.map((c) => `null::text as ${id(c)}`).join(', ') : 'null::text as x');
    const ddl = `create view public.${id(v.nome)}${opc} as ${corpo}`;
    let tag = 'ddl'; while (ddl.includes(`$${tag}$`)) tag += 'x';
    L(`insert into _views_pend (nome, ddl) values (${lit(v.nome)}, $${tag}$${ddl}$${tag}$);`);
  }
  L(`do $v$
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
end $v$;`);
  L('drop table _views_pend;');
}
process.stdout.write(out.join('\n') + '\n');
