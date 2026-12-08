/* Configurações — redesenho (tarefa 1): grupos novos, seções juntadas, apelidos dos ids antigos
   e grupos que fecham. Chromium com o banco simulado (mesmo jeito de agencias-tela.test.mjs).
   CAPTURAR=1 só imprime a contagem de linhas (.cfg-l) por papel — foi assim que os números de
   ANTES foram tirados do código de 5.24.12, antes da mudança. */
import { chromium } from 'playwright';
import { createServer } from 'node:http';
import { readFile } from 'node:fs/promises';
import { extname, join, normalize } from 'node:path';
import { fileURLToPath } from 'node:url';
const RAIZ = fileURLToPath(new URL('..', import.meta.url));
const TIPOS = { '.html': 'text/html', '.js': 'text/javascript', '.css': 'text/css', '.json': 'application/json', '.png': 'image/png', '.svg': 'image/svg+xml', '.woff2': 'font/woff2' };
const srv = createServer(async (req, res) => { try { let p = decodeURIComponent(new URL(req.url, 'http://x').pathname); if (p.endsWith('/')) p += 'index.html';
  const a = normalize(join(RAIZ, p)); if (!a.startsWith(RAIZ)) { res.writeHead(403); return res.end(); } res.writeHead(200, { 'Content-Type': TIPOS[extname(a)] || 'application/octet-stream' }); res.end(await readFile(a)); } catch (e) { res.writeHead(404); res.end(); } });
await new Promise(r => srv.listen(0, r));
let falhas = 0; const ok = (c, m) => { console.log((c ? '✓ ' : '✗ ') + m); if (!c) falhas++; };
const igual = (a, b) => JSON.stringify(a) === JSON.stringify(b);

const TODOS = ['clientes', 'linhas', 'roteiros', 'gravacoes', 'video', 'legendas', 'design', 'publicacoes', 'aprovacoes',
  'semanas', 'kanban', 'calendario', 'oportunidades', 'whatsapp', 'lixeira', 'equipe', 'operacoes', 'site'];
const B7AG = { id: '00000000-0000-0000-0000-0000000000b7', nome: 'B7', parceira: false, modulos: null, recursos: {}, ativa: true };
const PARC = { id: 'ag1', nome: 'Agência Alfa', parceira: true, modulos: ['equipe'], recursos: {}, ativa: true };
const SESSOES = {
  /* administrador pleno da B7, super admin (não programador) */
  admin: { id: 'u1', username: 'bruna', nome: 'Bruna', papel: 'admin', estado: 'ativa', eh_admin: true, superadmin: 'super', empresas: [], funcao: null, funcoes_extra: [], modulos: TODOS, niveis: null, acoes: null },
  equipe: { id: 'u3', username: 'davi', nome: 'Davi', papel: 'designer', estado: 'ativa', eh_admin: false, superadmin: null, empresas: [], funcao: 'designer', funcoes_extra: [],
    modulos: ['clientes', 'design', 'calendario', 'kanban'], niveis: null, acoes: null },
  parceira: { id: 'p1', username: 'ana', nome: 'Ana', papel: 'admin', estado: 'ativa', eh_admin: true, superadmin: 'super', empresas: [], funcao: null, funcoes_extra: [], modulos: [], niveis: null, acoes: null }
};
const AGENCIA = { admin: B7AG, equipe: B7AG, parceira: PARC };
const nav = await chromium.launch(process.env.CHROMIUM ? { executablePath: process.env.CHROMIUM } : {});

async function entrar(pg) {
  await pg.goto('http://127.0.0.1:' + srv.address().port + '/index.html'); await pg.waitForTimeout(1200);
  await pg.evaluate(async () => {
    B7.Auth.sair = async () => {};
    B7.DB.sessaoSupabase = async () => ({ access_token: 'x' });
    await B7.Auth.carregar();
    document.querySelectorAll('.b7-abertura, .tela-login').forEach(e => e.parentNode && e.parentNode.removeChild(e));
    const n = document.querySelector('.nav'); if (n) delete n.dataset.shell;
    if (B7.montarShellInterno) B7.montarShellInterno();
  });
  await pg.waitForTimeout(600);
}
async function abrir(papel, { larg = 1360, alt = 900 } = {}) {
  const sessao = SESSOES[papel], agencia = AGENCIA[papel];
  const ctx = await nav.newContext({ viewport: { width: larg, height: alt } });
  await ctx.route(/supabase\.co\//, async rota => {
    const req = rota.request(), url = new URL(req.url()), json = (b, s = 200) => rota.fulfill({ status: s, contentType: 'application/json', body: JSON.stringify(b) });
    const obj = /vnd\.pgrst\.object/.test(req.headers().accept || '');
    if (url.pathname.includes('/functions/v1/')) {
      const c = JSON.parse(req.postData() || '{}');
      if (c.acao === 'seg_status') return json({ politica: 'ninguem' });
      return json({ ok: true });
    }
    const f = url.pathname.split('/rpc/')[1];
    if (f) {
      if (f === 'minha_agencia_info') return json(agencia);
      if (f === 'agencias_listar') return json([]);
      if (f === 'sou_financeiro') return json(false);
      if (f === 'acoes_painel') return json({ catalogo: [], efetivo: {} });
      return json(null);
    }
    if (url.pathname === '/rest/v1/minha_sessao') return json([sessao]);
    if (url.pathname.startsWith('/rest/v1/')) return rota.fulfill({ status: 200, contentType: 'application/json', headers: { 'content-range': '0-0/0' }, body: obj ? 'null' : '[]' });
    return rota.fulfill({ status: 401, contentType: 'application/json', body: '{}' });
  });
  const pg = await ctx.newPage();
  pg.on('pageerror', e => { console.log('✗ erro de JavaScript (' + papel + '): ' + e.message); falhas++; });
  await entrar(pg);
  return { ctx, pg };
}
async function irCfg(pg, s) {
  await pg.evaluate(q => { location.hash = '#/config' + (q ? '?s=' + q : ''); }, s || '');
  await pg.waitForSelector('.cfg-nav', { timeout: 8000 }).catch(() => null); await pg.waitForTimeout(400);
}
const painelVisivel = pg => pg.$$eval('[data-painel]', l => l.filter(e => !e.hidden).map(e => e.dataset.painel));
/* linhas de ajuste da tela inteira, fora do miolo das áreas hospedadas (Pessoas, Super admin) */
const contarLinhas = async pg => { await irCfg(pg, 'notificacoes'); await pg.waitForTimeout(800);
  return pg.$$eval('.cfg-main .cfg-l', l => l.filter(e => !e.closest('.cfg-hospede')).length); };

if (process.env.CAPTURAR) {
  for (const p of ['admin', 'equipe', 'parceira']) { const { ctx, pg } = await abrir(p); console.log(p, await contarLinhas(pg)); await ctx.close(); }
  await nav.close(); srv.close(); process.exit(0);
}

/* contagem de .cfg-l tirada do código de 5.24.12 (CAPTURAR=1, antes do redesenho) */
const ANTES = { admin: 89, equipe: 22, parceira: 43 };

const GRUPOS = [
  ['Sua conta', ['conta', 'notificacoes', 'preferencias', 'aparencia', 'teleprompter', 'apps']],
  ['Equipe', ['pessoas', 'equipe', 'pacotes', 'sis-equipe']],
  ['Sistema', ['saude', 'agencias']],
  ['Super admin', ['super-painel', 'super-limites', 'super-uso', 'super-avaliacoes']]
];
const APELIDOS = { seguranca: 'conta', abertura: 'aparencia', aparelho: 'apps', funcoes: 'pessoas', 'agenda-equipe': 'equipe', 'super-aprovacoes': 'super-painel', 'super-seguranca': 'super-limites' };

/* ------------------------------------------------------------ a. grupos e seções */
{ const { ctx, pg } = await abrir('admin');
  await irCfg(pg);
  const g = await pg.$$eval('.cfg-nav .cfg-nav-g', l => l.map(e => [e.textContent.trim(), Array.from((e.nextElementSibling || document.createElement('i')).querySelectorAll('[data-secao]')).map(b => b.dataset.secao)]));
  ok(igual(g, GRUPOS), 'a. os 4 grupos com as seções na ordem (' + JSON.stringify(g) + ')');
  const rot = await pg.$$eval('.cfg-nav [data-secao]', l => Object.fromEntries(l.map(b => [b.dataset.secao, b.querySelector('b').textContent])));
  ok(rot.conta === 'Perfil e segurança' && rot.aparencia === 'Aparência e sons' && rot.apps === 'Apps e aparelho' && rot.pessoas === 'Pessoas e acessos' &&
    rot.equipe === 'Equipe' && rot['super-painel'] === 'Painel e pedidos' && rot['super-limites'] === 'Limites e segurança', 'a. rótulos das seções juntadas (' + JSON.stringify(rot) + ')');
  const desc = await pg.$eval('.cfg-nav [data-secao="conta"] small', e => e.textContent);
  ok(/Perfil/.test(desc) && /[Ss]enha/.test(desc), 'a. a descrição da seção juntada mostra as partes (' + desc + ')');

  /* ------------------------------------------------------------ b. apelidos */
  for (const [velho, novo] of Object.entries(APELIDOS)) {
    await irCfg(pg, velho);
    const v = await painelVisivel(pg);
    ok(igual(v, [novo]), 'b. ?s=' + velho + ' abre ' + novo + ' (' + v.join(',') + ')');
  }
  await irCfg(pg, 'funcoes');
  ok(!!(await pg.$('[data-painel="pessoas"] .cfg-hospede[data-hospede="matriz"][data-montado]')), 'b. ?s=funcoes abre Pessoas e acessos já em Funções');
  await irCfg(pg, 'super-aprovacoes');
  ok(!!(await pg.$('[data-painel="super-painel"] .cfg-hospede[data-hospede="super:aprovacoes"][data-montado]')), 'b. ?s=super-aprovacoes abre Painel e pedidos já na aba Pedidos');
  await irCfg(pg, 'super');
  ok(igual(await painelVisivel(pg), ['super-painel']), 'b. ?s=super continua abrindo o painel do super admin');
  await pg.evaluate(() => { localStorage.setItem('b7_pref_cfg_aba', JSON.stringify('funcoes')); location.hash = '#/'; }); await pg.waitForTimeout(500);
  await irCfg(pg);
  ok(igual(await painelVisivel(pg), ['pessoas']), "b. cfg_aba='funcoes' guardado abre pessoas");

  /* ------------------------------------------------------------ d. seletor Pessoas/Funções */
  await irCfg(pg, 'pessoas');
  const montados = () => pg.$$eval('.cfg-hospede[data-montado]', l => l.map(e => e.dataset.hospede));
  ok(!!(await pg.$('[data-painel="pessoas"] .cfg-seg [data-v="pessoas"]')) && !!(await pg.$('[data-painel="pessoas"] .cfg-seg [data-v="funcoes"]')), 'd. pessoas tem o seletor Pessoas | Funções');
  ok(igual(await montados(), ['usuarios']), 'd. abre com Pessoas montada (' + (await montados()).join(',') + ')');
  await pg.click('[data-painel="pessoas"] .cfg-seg [data-v="funcoes"]'); await pg.waitForTimeout(500);
  ok(igual(await montados(), ['matriz']), 'd. Funções: só a matriz montada (' + (await montados()).join(',') + ')');
  await pg.click('[data-painel="pessoas"] .cfg-seg [data-v="pessoas"]'); await pg.waitForTimeout(500);
  ok(igual(await montados(), ['usuarios']), 'd. de volta a Pessoas: só Pessoas montada');
  await ctx.close(); }

/* ------------------------------------------------------------ c. Super admin fecha */
{ const { ctx, pg } = await abrir('admin');
  await irCfg(pg, 'conta');
  const aberto = () => pg.$eval('.cfg-nav [data-secao="super-painel"]', e => !!e.offsetParent).catch(() => null);
  ok(await aberto() === false, 'c. Super admin começa fechado');
  await pg.click('.cfg-nav-g [data-cfg-grupo="super"]'); await pg.waitForTimeout(300);
  ok(await aberto() === true, 'c. clicar no rótulo abre');
  await entrar(pg); await irCfg(pg, 'conta');
  ok(await aberto() === true, 'c. recarregar mantém aberto');
  await pg.click('.cfg-nav-g [data-cfg-grupo="conta"]'); await pg.waitForTimeout(300);
  ok(await pg.$eval('.cfg-nav [data-secao="notificacoes"]', e => !!e.offsetParent) === false, 'c. Sua conta também fecha');
  await pg.evaluate(() => localStorage.removeItem('b7_pref_cfg_grupos'));
  await irCfg(pg, 'super-uso');
  ok(await aberto() === true, 'c. o grupo da seção atual abre sozinho');
  await ctx.close(); }

/* ------------------------------------------------------------ celular: o link antigo entra na seção nova, na área certa */
{ const { ctx, pg } = await abrir('admin', { larg: 390, alt: 844 });
  await irCfg(pg, 'super-seguranca');
  ok(igual(await painelVisivel(pg), ['super-limites']) && !!(await pg.$('[data-painel="super-limites"] .cfg-hospede[data-hospede="super:seguranca"][data-montado]')),
    'celular: ?s=super-seguranca abre Limites e segurança já em Segurança');
  ok(await pg.evaluate(() => document.documentElement.scrollWidth <= window.innerWidth + 1), 'celular: a seção cabe na tela');
  await ctx.close(); }

/* ------------------------------------------------------------ e. nenhum ajuste some */
for (const p of ['admin', 'equipe', 'parceira']) {
  const { ctx, pg } = await abrir(p);
  const n = await contarLinhas(pg);
  ok(n === ANTES[p], 'e. ' + p + ': ' + n + ' linhas de ajuste (antes: ' + ANTES[p] + ')');
  await ctx.close();
}

await nav.close(); srv.close();
if (falhas) process.exit(1);
console.log('Configurações (redesenho): ok');
