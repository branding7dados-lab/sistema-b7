// Varredura LOCAL das edge functions: chamadas .from('clientes') e .from('<tabela com cliente>') em supabase/functions/**/*.ts
// e se "agencia_id" aparece na mesma instrução encadeada. Só arquivo:linha e nomes. Uso: node testes/varredura-edge.mjs > docs/agencias/varredura-edge.md
// Tabelas com cliente: colunas client_id/cliente_id uuid em docs/agencias/inventario.json (mais "clientes").
import fs from 'node:fs';
import path from 'node:path';

const inv = JSON.parse(fs.readFileSync('docs/agencias/inventario.json', 'utf8'));
const raiz = Array.isArray(inv) ? (inv[0].inventario ?? inv[0]) : (inv.inventario ?? inv);
const tabelas = new Set(['clientes']);
for (const t of raiz.tabelas) {
  if (t.colunas.some((c) => ['client_id', 'cliente_id'].includes(c.nome) && c.tipo === 'uuid')) tabelas.add(t.nome);
}

function arquivos(dir) {
  return fs.readdirSync(dir, { withFileTypes: true }).flatMap((e) => {
    const p = path.join(dir, e.name);
    return e.isDirectory() ? arquivos(p) : p.endsWith('.ts') ? [p] : [];
  });
}

// instrução encadeada: do .from( até o ';' no mesmo nível (ou até fechar o parêntese que a contém), no máximo 20 linhas
function instrucao(texto, ini) {
  let prof = 0, linhas = 0;
  for (let i = ini; i < texto.length; i++) {
    const c = texto[i];
    if (c === '\n' && ++linhas > 20) return texto.slice(ini, i);
    if ('([{'.includes(c)) prof++;
    else if (')]}'.includes(c)) { if (--prof < 0) return texto.slice(ini, i); }
    else if (c === ';' && prof === 0) return texto.slice(ini, i);
  }
  return texto.slice(ini);
}

const achados = [];
for (const arq of arquivos('supabase/functions').sort()) {
  const texto = fs.readFileSync(arq, 'utf8');
  for (const m of texto.matchAll(/\.from\(\s*['"`]([a-z_0-9]+)['"`]\s*\)/g)) {
    if (!tabelas.has(m[1])) continue;
    const linha = texto.slice(0, m.index).split('\n').length;
    achados.push({ arq, linha, tabela: m[1], filtro: /agencia_id/.test(instrucao(texto, m.index)) });
  }
}

const sem = achados.filter((a) => !a.filtro);
const out = [];
out.push('# Varredura das edge functions (gerada por testes/varredura-edge.mjs)', '');
out.push('Chamadas `.from(\'clientes\')` e `.from(\'<tabela com client_id/cliente_id>\')` em `supabase/functions/**/*.ts`.',
  '"agencia_id na instrução" = o texto `agencia_id` aparece na mesma instrução encadeada. Só nomes e arquivo:linha.', '');
out.push(`Tabelas com cliente consideradas (${tabelas.size}): ${[...tabelas].sort().map((t) => '`' + t + '`').join(', ')}`, '');
out.push(`Total: ${achados.length} chamadas; **${sem.length} sem agencia_id na instrução**; ${achados.length - sem.length} com.`, '');
out.push('## Sem filtro de agência', '', '| arquivo:linha | tabela |', '|---|---|');
for (const a of sem) out.push(`| ${a.arq}:${a.linha} | ${a.tabela} |`);
out.push('', '## Com agencia_id na instrução', '', '| arquivo:linha | tabela |', '|---|---|');
for (const a of achados.filter((x) => x.filtro)) out.push(`| ${a.arq}:${a.linha} | ${a.tabela} |`);
console.log(out.join('\n'));
