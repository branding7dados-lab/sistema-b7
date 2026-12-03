/* Agências parceiras, etapa 2 (tarefa 4): o b7-auth separa as agências.
   O handler não dá para importar no Node (Deno.serve + esm.sh), então este teste lê
   o fonte e confere que cada ação passa pela regra certa; as regras em si são
   testadas em agencia-funcoes.test.mjs. Rodar com: node testes/b7-auth-agencia.test.mjs */
import { readFile } from 'node:fs/promises';
const src = await readFile(new URL('../supabase/functions/b7-auth/index.ts', import.meta.url), 'utf8');

let falhas = 0;
const ok = (c, m) => { console.log((c ? '✓ ' : '✗ ') + m); if (!c) falhas++; };

/* blocos `if (...) { ... }` cuja condição fala de `acao` (cabeçalho + corpo por contagem de chaves) */
function blocos() {
  const lista = [];
  const re = /\bif \(([^\n]*\bacao\b[^\n]*)\)\s*\{/g;
  let m;
  while ((m = re.exec(src))) {
    let i = m.index + m[0].length, n = 1;
    while (i < src.length && n > 0) { if (src[i] === '{') n++; else if (src[i] === '}') n--; i++; }
    lista.push({ cab: m[1], corpo: src.slice(m.index + m[0].length, i) });
  }
  return lista;
}
const B = blocos();
const blocoDe = (acao, f) => B.filter((b) => b.cab.includes("'" + acao + "'") && (!f || f(b)));
/* corpo dos blocos `if (acao === 'x')` exatos (pode haver mais de um: limites + ação) */
const corpoDe = (acao) => B.filter((x) => x.cab.trim() === "acao === '" + acao + "'").map((b) => b.corpo).join('\n');

// ---- ações que mexem na conta de outra pessoa: recusaCruzada antes de qualquer mudança
for (const acao of ['alterar_conta', 'redefinir_senha', 'excluir_conta', 'entrar_como', 'avatar_de',
  'cliente_nova_senha', 'cliente_remover', 'cliente_convidar', 'seg_resetar']) {
  ok(blocoDe(acao, (b) => /recusaCruzada\(/.test(b.corpo)).length > 0, acao + ': passa por recusaCruzada');
}
/* a checagem das ações de Pessoas vem antes dos limites/aprovação e da proteção do super admin */
const iCruz = src.search(/\['alterar_conta', 'redefinir_senha', 'excluir_conta', 'entrar_como', 'avatar_de'\]\.includes\(acao\)[^\n]*\{\s*\n[^\n]*recusaCruzada/);
ok(iCruz > 0 && iCruz < src.indexOf("acao.startsWith('super_')") && iCruz < src.indexOf("await limiteDe(sb, autor.id, 'excluir_conta')"),
  'checagem cruzada vem antes de super_*, limites e pedirAprovacao');
ok(/const autorAg = await agenciaDe\(sb, autor\.id\)/.test(src), 'autorAg lido logo depois de quemChamou');
ok(src.indexOf('const autorAg = await agenciaDe(sb, autor.id)') > src.indexOf('const autor = await quemChamou(req)'), 'autorAg depois de quemChamou');

// ---- contas novas nascem na agência certa
const fnCriar = src.slice(src.indexOf('async function criarConta('));
ok(/agenciaId: string;/.test(fnCriar.slice(0, 400)), 'criarConta exige agenciaId (sem padrão)');
ok(/agencia_id: dados\.agenciaId/.test(fnCriar.slice(0, 2000)), 'INSERT de perfis grava agencia_id');
const chamadas = [...src.matchAll(/await criarConta\(sb, \{([\s\S]*?)\}\);/g)].map((m) => m[1]);
ok(chamadas.length >= 4 && chamadas.every((c) => /agenciaId:/.test(c)), 'toda chamada de criarConta passa agenciaId (' + chamadas.length + ')');
ok(/agenciaId: autorAg/.test(corpoDe('criar_usuario')), 'criar_usuario: conta nova na agência do autor');
ok(/agenciaId: autorAg/.test(blocoDe('cliente_convidar')[0]?.corpo || ''), 'cliente_convidar: conta nova na agência do autor');
ok(/agenciaId: AGENCIA_B7/.test(corpoDe('bootstrap')), 'bootstrap: conta na B7');
ok(/recusaCruzada\(autorAg, cli\.agencia_id\)/.test(blocoDe('cliente_convidar')[0]?.corpo || ''), 'cliente_convidar: empresa precisa ser da agência do autor');
ok(/recusaVinculos\(/.test(src) && /\['criar_usuario', 'alterar_conta'\]\.includes\(acao\) && Array\.isArray\(corpo\.empresas\)/.test(src), 'criar_usuario/alterar_conta: empresas só da própria agência');

// ---- listar_usuarios só da agência
const lu = corpoDe('listar_usuarios');
ok(/\.eq\('agencia_id', autorAg\)/.test(lu), 'listar_usuarios: perfis filtrados por agencia_id');
for (const v of ['vinculos', 'funcoesExtra', 'excecoes', 'secundarias']) {
  ok(new RegExp('doAg\\(' + v + '\\)').test(lu), 'listar_usuarios: ' + v + ' só dos perfis da agência');
}

// ---- último administrador por agência
ok(/\.eq\('papel', 'admin'\)\.eq\('estado', 'ativa'\)\.eq\('agencia_id', autorAg\)/.test(corpoDe('excluir_conta')), 'excluir_conta: último admin contado por agência');

// ---- super_* e preset global: só B7
const sup = B.find((b) => b.cab.includes("acao.startsWith('super_')"));
ok(!!sup && /recusaParceira\(autorAg\)/.test(sup.corpo.slice(0, 300)), 'super_*: recusado para parceira');
ok(!!sup && /\.eq\('agencia_id', AGENCIA_B7\)/.test(sup.corpo), 'super_derrubar_todos: só perfis da B7');
ok(blocoDe('salvar_preset', (b) => /recusaParceira\(autorAg\)/.test(b.corpo)).length > 0, 'salvar_preset (funcao_modulos global): recusado para parceira');
ok(blocoDe('seg_politica', (b) => /recusaParceira\(euAg\)/.test(b.corpo)).length > 0, 'seg_politica (sistema_config global): recusado para parceira');

// ---- limites: parceira nunca vai para pedirAprovacao
const limites = [...src.matchAll(/await limiteDe\(/g)].length;
const embrulhados = [...src.matchAll(/limiteParaAgencia\((?:autorAg|euAg), await limiteDe\(/g)].length;
ok(limites > 0 && limites === embrulhados, 'todo limiteDe passa por limiteParaAgencia (' + embrulhados + '/' + limites + ')');

// ---- ações por token de bootstrap / anônimas: só B7
ok(/\.eq\('agencia_id', AGENCIA_B7\)/.test(corpoDe('ping')), 'ping: conta só admins da B7');
ok(/\.eq\('agencia_id', AGENCIA_B7\)/.test(corpoDe('bootstrap')), 'bootstrap: conta só admins da B7');
ok(/\.eq\('agencia_id', AGENCIA_B7\)/.test(corpoDe('recuperar_admin')), 'recuperar_admin: só admins da B7');
ok(/recusaCruzada\(AGENCIA_B7, /.test(corpoDe('remover_admin')), 'remover_admin: só conta da B7');

// ---- login: agência suspensa não entra (antes de devolver sessão)
const lg = corpoDe('login');
ok(/agenciaSuspensa\(/.test(lg) && lg.indexOf('agenciaSuspensa(') < lg.indexOf('access_token'), 'login: confere suspensão antes da sessão');
const pt = corpoDe('ponte');
ok(/agenciaSuspensa\(/.test(pt) && pt.indexOf('agenciaSuspensa(') < pt.indexOf('ponte_usar'), 'ponte: confere suspensão antes de abrir a conta');
ok(blocoDe('login_2fa', (b) => /agenciaSuspensa\(/.test(b.corpo) && b.corpo.indexOf('agenciaSuspensa(') < b.corpo.indexOf('DF.acaoLogin')).length > 0, 'login_2fa*: confere suspensão antes de concluir');

// ---- ações novas
for (const acao of ['agencia_primeiro_admin', 'agencia_derrubar']) {
  ok(src.includes("'" + acao + "'") && /ACOES_ADMIN = \[[^\]]*'agencia_primeiro_admin', 'agencia_derrubar'/.test(src), acao + ': listada nas ações de administrador');
}
const ag = blocoDe('agencia_primeiro_admin').find((b) => b.cab.includes("'agencia_derrubar'"));
ok(!!ag && /podeGerenciarAgencias\(autor, autorAg\)/.test(ag.corpo), 'ações de agência: só admin pleno da B7');
ok(!!ag && /validarAgenciaAlvo\(/.test(ag.corpo) && /from\('agencias'\)/.test(ag.corpo), 'ações de agência: confere a agência escolhida');
ok(!!ag && /papel: 'admin'/.test(ag.corpo) && /eh_admin: true/.test(ag.corpo) && /agenciaId: agId/.test(ag.corpo) && /senhaProvisoria\(\)/.test(ag.corpo), 'agencia_primeiro_admin: cria admin na agência com senha provisória');
ok(!!ag && /\.eq\('agencia_id', agId\)/.test(ag.corpo) && /signOut\(/.test(ag.corpo) && /seguranca_aparelhos/.test(ag.corpo), 'agencia_derrubar: derruba as sessões dos perfis da agência');

if (falhas) { console.log('\n' + falhas + ' falha(s)'); process.exit(1); }
console.log('\nOK');
