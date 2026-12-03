/* Etapa 3 (agências parceiras), tarefa 2b: o service_role ignora RLS, então a B7 só enxerga os próprios clientes
   se o código das edge functions filtrar. Teste de FONTE (não executa as funções):
   - todo .from('clientes') tem .eq('agencia_id', ...) no mesmo encadeamento;
   - toda consulta de tabela/view com cliente que não filtra por um id já conhecido (.eq/.in de client_id, cliente_id ou id,
     ou por jid, a chave de uma conversa do WhatsApp) tem .in('client_id', ...) (ou .or('client_id.is.null,client_id.in.(...)'), ou passa por filtra(...) de ia/chat.ts) ou um comentário "// agencias: <motivo>" na linha anterior.
   Também: .from('perfis') (equipe) precisa de .eq('agencia_id', ...) ou ser busca por id; e em coluna de cliente que aceita NULL
   (registro interno da B7, conforme inventario.json) um .in('client_id') sozinho NÃO vale: usar .or(ouSemCliente(ids)) (ou .not(..., 'is', null) de propósito).
   Limites do teste (é só leitura de texto): qualquer lista passa em .in(...) (não confere que é a da B7); a instrução vai até 25 linhas;
   não vê rpc() nem .from() com nome dinâmico; um comentário "// agencias:" vale como motivo sem checar se é verdade.
   Fora: b7-auth/index.ts (já conhece a agência de quem chama; revisado à parte).
   Rodar com: node --experimental-strip-types --no-warnings testes/b7-edge-agencia.test.mjs */
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
process.chdir(fileURLToPath(new URL('..', import.meta.url))); // raiz do repositório (o npm test roda em testes/)

const inv = JSON.parse(fs.readFileSync('docs/agencias/inventario.json', 'utf8'));
const raiz = Array.isArray(inv) ? (inv[0].inventario ?? inv[0]) : (inv.inventario ?? inv);
const COL = ['client_id', 'cliente_id'];
const tabelas = new Set(raiz.tabelas.filter((t) => t.colunas.some((c) => COL.includes(c.nome) && c.tipo === 'uuid')).map((t) => t.nome));
// views (invoker ou não) que expõem o cliente: o service_role também as lê sem RLS
for (const v of raiz.views) if (v.colunas.some((c) => COL.includes(c))) tabelas.add(v.nome);
tabelas.add('clientes_resumo'); // sem client_id (a chave é o próprio id do cliente)
tabelas.add('clientes');
tabelas.add('perfis'); // equipe: enumerar perfis para a B7 exige .eq('agencia_id', ...) (ou busca por id)
// colunas de cliente que aceitam NULL (registro interno da B7): .in('client_id') sozinho as esconderia
const nulas = new Set(raiz.tabelas.filter((t) => t.colunas.some((c) => COL.includes(c.nome) && c.nulo)).map((t) => t.nome));
nulas.add('design_resumo'); // view sobre design_deliverables (client_id nulo)

const EXCECAO = new Set(['supabase/functions/b7-auth/index.ts']);
function arquivos(dir) {
  return fs.readdirSync(dir, { withFileTypes: true }).flatMap((e) => {
    const p = path.join(dir, e.name);
    return e.isDirectory() ? arquivos(p) : /\.(ts|js|mjs)$/.test(p) ? [p] : [];
  });
}
/* a instrução encadeada vai do .from( até o ';', a vírgula ou o parêntese que a fecha (no mesmo nível; um wrapper como filtra(...)/doNum(...) não corta a cadeia); ignora texto entre aspas */
function instrucao(texto, ini) {
  let prof = 0, linhas = 0, aspa = '', envolvido = 0;
  for (let i = ini; i < texto.length; i++) {
    const c = texto[i];
    if (aspa) { if (c === '\\') i++; else if (c === aspa) aspa = ''; continue; }
    if (c === '\n' && ++linhas > 25) return texto.slice(ini, i);
    if ("'\"`".includes(c)) aspa = c;
    else if ('([{'.includes(c)) prof++;
    else if (c === ')' && prof === 0) { if (envolvido++) return texto.slice(ini, i); } // fecha o filtra(...)/doNum(...) que envolve: segue na cadeia de fora, uma vez
    else if (')]}'.includes(c)) { if (--prof < 0) return texto.slice(ini, i); }
    else if (c === ';' && prof === 0) return texto.slice(ini, i);
    else if (c === ',' && prof === 0 && !/^,\s*\w+\s*\)/.test(texto.slice(i, i + 40))) return texto.slice(ini, i); // ", n)" = último argumento do wrapper
  }
  return texto.slice(ini);
}

const falhas = [];
const problemas = [];
let total = 0;
for (const arq of arquivos('supabase/functions').sort()) {
  if (EXCECAO.has(arq)) continue;
  const texto = fs.readFileSync(arq, 'utf8');
  const linhasTxt = texto.split('\n');
  for (const m of texto.matchAll(/\.from\(\s*['"`]([a-z_0-9]+)['"`]\s*\)/g)) {
    if (!tabelas.has(m[1])) continue;
    total++;
    const ins = instrucao(texto, m.index);
    const linha = texto.slice(0, m.index).split('\n').length;
    const anterior = (linhasTxt[linha - 2] || '').trim();
    let ok;
    if (m[1] === 'perfis') ok = /\.eq\(\s*['"]agencia_id['"]/.test(ins) || /\.(eq|in)\(\s*['"]id['"]/.test(ins) || /^\/\/ agencias: \S/.test(anterior);
    else if (m[1] === 'clientes') ok = /\.eq\(\s*['"]agencia_id['"]/.test(ins) || /^\/\/ agencias: \S/.test(anterior);
    else ok = /\bfiltra\(\s*\w+$/.test(texto.slice(Math.max(0, m.index - 40), m.index)) // filtra(...) de ia/chat.ts: .eq do cliente escolhido ou .in dos clientes da B7
      || /\.or\(await memoriaDaB7\(/.test(ins) // wa_otto_memoria: sem cliente ou de um cliente da B7 (otto-extras.ts)
      || /\.or\(\s*['"](client_id|cliente_id)\.is\.null,\1\.in\./.test(ins) // sem cliente ou de um cliente da B7
      || /\.(eq|in)\(\s*['"](id|jid)['"]/.test(ins) || /\.eq\(\s*['"](client_id|cliente_id)['"]/.test(ins)
      || /\.in\(\s*['"](client_id|cliente_id)['"]/.test(ins) && (!nulas.has(m[1]) || /\.not\(\s*['"](client_id|cliente_id)['"],\s*'is',\s*null/.test(ins)) // coluna que aceita NULL: só com .not(..., 'is', null) (exclusão de propósito)
      || /\.or\(ouSemCliente\(/.test(ins) // sem cliente ou de um cliente da B7 (clientes-b7.ts)
      || /^\/\/ agencias: \S/.test(anterior);
    // filtra(...) de ia/chat.ts em tabela que aceita NULL precisa do segundo argumento true (aceita sem cliente)
    if (ok && nulas.has(m[1]) && /\bfiltra\(\s*\w+$/.test(texto.slice(Math.max(0, m.index - 40), m.index)) && !/,\s*true\s*\)/.test(ins)) ok = false;
    if (!ok) falhas.push(arq + ':' + linha + ' ' + m[1]);
  }
}

// waPadrao(sb).conversas() é o wa_conversas sem .from(): conversa de cliente exige .in('cliente_id', ...) (ou jid / comentário)
for (const arq of arquivos('supabase/functions').sort()) {
  if (EXCECAO.has(arq)) continue;
  const texto = fs.readFileSync(arq, 'utf8');
  const linhasTxt = texto.split('\n');
  for (const m of texto.matchAll(/\.conversas\(\)\.(select|update)\(/g)) {
    total++;
    const ins = instrucao(texto, m.index);
    const linha = texto.slice(0, m.index).split('\n').length;
    const ok = /\.(eq|in)\(\s*['"](cliente_id|jid)['"]/.test(ins) || /^\/\/ agencias: \S/.test((linhasTxt[linha - 2] || '').trim());
    if (!ok) falhas.push(arq + ':' + linha + ' conversas()');
  }
}

// o helper: lê só a B7 e não engole erro (roda de verdade, com um banco de mentira)
globalThis.Deno = { env: { get: () => undefined } };
const { idsClientesB7 } = await import('../supabase/functions/_shared/clientes-b7.ts');
const fake = (res) => ({ from: (t) => ({ select: (c) => ({ eq: (k, v) => { fake.visto = [t, c, k, v].join('|'); return { range: async (a, b) => { fake.faixa = a + '-' + b; return res; } }; } }) }) });
const ids = await idsClientesB7(fake({ data: [{ id: 'a' }, { id: 'b' }], error: null }));
if (fake.visto !== 'clientes|id|agencia_id|00000000-0000-0000-0000-0000000000b7' || ids.join() !== 'a,b') problemas.push('idsClientesB7 não leu clientes da B7: ' + fake.visto + ' / ' + ids);
try { await idsClientesB7(fake({ data: null, error: { message: 'boom' } })); problemas.push('idsClientesB7 engoliu o erro'); } catch (e) { if (!/boom/.test(String(e))) problemas.push('erro de idsClientesB7 sem a causa'); }
if (fake.faixa !== '0-4999') problemas.push('idsClientesB7 sem .range(0, 4999): ' + fake.faixa);
try { await idsClientesB7(fake({ data: Array.from({ length: 5000 }, (_, i) => ({ id: 'x' + i })), error: null })); problemas.push('idsClientesB7 cortou a lista em silêncio'); } catch (_e) { /* esperado */ }
if ((await idsClientesB7(fake({ data: [], error: null }))).length !== 0) problemas.push('lista vazia legítima deveria voltar vazia');

// a ajuda: idsClientesB7 existe, lê só a B7 e não engole erro
const helper = fs.readFileSync('supabase/functions/_shared/clientes-b7.ts', 'utf8');
if (!/export async function idsClientesB7\(/.test(helper)) problemas.push('idsClientesB7 não exportada');
if (!/\.from\('clientes'\)[\s\S]*\.eq\('agencia_id', AGENCIA_B7\)/.test(helper)) problemas.push('idsClientesB7 não filtra por AGENCIA_B7');
if (!/if \(error\) throw/.test(helper)) problemas.push('idsClientesB7 não lança no erro');

for (const f of falhas) console.log('✗ sem filtro de agência: ' + f);
for (const p of problemas) console.log('✗ ' + p);
if (falhas.length || problemas.length) { console.log(`\n${falhas.length} de ${total} consultas sem filtro`); process.exit(1); }
console.log(`✓ ${total} consultas de edge functions com filtro de agência (ou motivo anotado)`);
