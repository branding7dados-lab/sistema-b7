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
  parceira: { id: 'p1', username: 'ana', nome: 'Ana', papel: 'admin', estado: 'ativa', eh_admin: true, superadmin: 'super', empresas: [], funcao: null, funcoes_extra: [], modulos: [], niveis: null, acoes: null },
  /* os mesmos de agencias-tela.test.mjs: administrador da B7 sem Super admin e coordenador */
  adminB7: { id: 'u1', username: 'bruna', nome: 'Bruna', papel: 'admin', estado: 'ativa', eh_admin: true, superadmin: null, empresas: [], funcao: null, funcoes_extra: [], modulos: TODOS, niveis: null, acoes: null },
  coordenador: { id: 'u2', username: 'cora', nome: 'Cora', papel: 'coordenador', estado: 'ativa', eh_admin: false, superadmin: null, empresas: [], funcao: 'coordenador', funcoes_extra: [],
    modulos: TODOS.filter(m => !['lixeira', 'equipe', 'site'].includes(m)), niveis: null, acoes: null }
};
const AGENCIA = { admin: B7AG, equipe: B7AG, parceira: PARC, adminB7: B7AG, coordenador: B7AG };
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

/* ================================================================ tarefa 2: visual */
const visivel = (pg, sel) => pg.$eval(sel, e => !!e.offsetParent).catch(() => false);
const rolador = pg => pg.evaluate(() => document.getElementById('painel-dashboard').scrollTop);
/* o campo vem readonly (contra o preenchimento automático) até ganhar foco: escreve como a pessoa */
const buscar = (pg, v) => pg.evaluate(t => { const i = document.querySelector('#cfg-q'); i.value = t; i.dispatchEvent(new Event('input', { bubbles: true })); }, v);

/* ------------------------------------------------------------ 2a. destaques no topo da seção */
{ const { ctx, pg } = await abrir('admin', { larg: 1600, alt: 1000 });
  await irCfg(pg, 'equipe');
  const pri = await pg.$eval('[data-painel="equipe"] .cfg-painel-corpo', c => c.firstElementChild && c.firstElementChild.className).catch(() => '');
  ok(/cfg-destaque/.test(pri), '2a. equipe começa com os destaques (' + pri + ')');
  ok(!!(await pg.$('[data-painel="equipe"] .cfg-destaque .cfg-dest [data-recado]')) && !!(await pg.$('[data-painel="equipe"] .cfg-destaque .cfg-dest [data-comunicado]')),
    '2a. Recado fixo e Enviar comunicado estão nos cartões de destaque');
  await pg.click('[data-painel="equipe"] .cfg-destaque [data-recado]', { timeout: 3000 }).catch(() => null); await pg.waitForTimeout(600);
  const modal = await pg.$eval('.fundo-modal:not(.saindo)', m => m.textContent).catch(() => '');
  ok(/[Rr]ecado/.test(modal), '2a. "Escrever" abre a janela do recado como antes');

  /* ------------------------------------------------------------ 2b. nada de segurança em Mais opções */
  const mais = await pg.$$eval('.cfg-mais .cfg-l', l => l.map(e => e.textContent));
  const nMais = await pg.$$eval('.cfg-mais', l => l.length);
  ok(nMais > 0, '2b. há seções com "Mais opções" (' + nMais + ')');
  const ruins = mais.filter(t => /senha|2 etapas|sess(õ|o)es|permiss|manuten/i.test(t));
  ok(!ruins.length, '2b. nenhum ajuste de segurança em "Mais opções" (' + ruins.join(' | ') + ')');
  await ctx.close(); }

/* ------------------------------------------------------------ 2c. largura máxima: o botão perto do texto */
{ const { ctx, pg } = await abrir('admin', { larg: 1600, alt: 1000 });
  await irCfg(pg, 'equipe');
  const larg = await pg.$eval('[data-painel="equipe"]', e => e.getBoundingClientRect().width);
  ok(larg <= 720, '2c. a seção tem no máximo 720px numa janela de 1600px (' + Math.round(larg) + ')');
  const dist = await pg.$eval('[data-painel="equipe"] [data-sessoes]', l => {
    const fim = Math.max(...Array.from(l.querySelectorAll('.cfg-l-tx b, .cfg-l-tx small')).map(e => { const r = document.createRange(); r.selectNodeContents(e); return r.getBoundingClientRect().right; }));
    return l.querySelector('.cfg-acao').getBoundingClientRect().left - fim;
  });
  ok(dist < 400, '2c. do fim do texto ao botão: ' + Math.round(dist) + 'px (< 400)');
  await ctx.close(); }

/* ------------------------------------------------------------ 2d. busca */
{ const { ctx, pg } = await abrir('admin', { larg: 1600, alt: 1000 });
  await pg.evaluate(() => localStorage.removeItem('b7_pref_cfg_grupos'));
  await irCfg(pg, 'conta');
  ok(!(await visivel(pg, '.cfg-nav [data-secao="super-uso"]')), '2d. Super admin começa fechado');
  await buscar(pg, 'backup'); await pg.waitForTimeout(300);
  ok(await visivel(pg, '[data-exportar]'), '2d. "backup" com Super admin fechado mostra Exportar backup');
  ok(await visivel(pg, '.cfg-nav [data-secao="super-uso"]'), '2d. o grupo fechado abre enquanto há termo');
  await buscar(pg, ''); await pg.waitForTimeout(300);
  ok(!(await visivel(pg, '.cfg-nav [data-secao="super-uso"]')), '2d. sem termo, o grupo volta a fechar');
  await buscar(pg, 'comunicado'); await pg.waitForTimeout(300);
  ok(await visivel(pg, '[data-comunicado]') && !(await visivel(pg, '[data-sessoes]')), '2d. os destaques entram na busca como qualquer linha');
  await buscar(pg, 'banco de dados'); await pg.waitForTimeout(300);
  ok(await pg.$eval('[data-painel="saude"] .cfg-mais', d => d.open).catch(() => null) === true && await visivel(pg, '[data-verificar-banco]'),
    '2d. "Mais opções" abre sozinho onde há resultado');
  await buscar(pg, ''); await pg.waitForTimeout(300);
  ok(await pg.$eval('[data-painel="saude"] .cfg-mais', d => d.open).catch(() => null) === false, '2d. sem termo, "Mais opções" fecha de novo');
  await buscar(pg, 'zzzz'); await pg.waitForTimeout(300);
  ok(await visivel(pg, '.cfg-nada') && /Nenhum ajuste com esse nome\./.test(await pg.$eval('.cfg-nada', e => e.textContent)), '2d. "zzzz" mostra "Nenhum ajuste com esse nome."');
  await ctx.close(); }

/* ------------------------------------------------------------ 2e/2f. celular: lista → seção → voltar, sem corte no topo */
{ const { ctx, pg } = await abrir('admin', { larg: 390, alt: 844 });
  await irCfg(pg);
  ok(await visivel(pg, '.cfg-nav [data-secao="equipe"]'), '2e. celular abre na lista');
  await pg.evaluate(() => { document.getElementById('painel-dashboard').scrollTop = 400; });
  await pg.click('.cfg-nav [data-secao="equipe"]'); await pg.waitForTimeout(900);
  ok(igual(await painelVisivel(pg), ['equipe']) && await visivel(pg, '[data-painel="equipe"]'), '2e. abrir Equipe');
  ok(await pg.evaluate(() => document.documentElement.scrollWidth <= 390), '2e. a seção cabe em 390px');
  const cab = await pg.$eval('[data-painel="equipe"] .cfg-painel-cab', e => e.getBoundingClientRect().top);
  ok(cab >= 0, '2f. o cabeçalho da seção aparece inteiro ao abrir, mesmo vindo de uma lista rolada (' + Math.round(cab) + ')');
  await pg.evaluate(() => { document.getElementById('painel-dashboard').scrollTop = 99999; });
  await pg.click('[data-cfg-voltar]'); await pg.waitForTimeout(900);
  ok(await visivel(pg, '.cfg-nav [data-secao="equipe"]'), '2e. voltar leva à lista');
  const tit = await pg.$eval('.cfg-titulo', e => e.getBoundingClientRect().top);
  ok(tit >= 0, '2f. o título "Configurações" aparece inteiro ao voltar (' + Math.round(tit) + ')');
  ok(await pg.evaluate(() => document.documentElement.scrollWidth <= 390), '2e. a lista cabe em 390px');
  /* de novo, agora vindo da lista rolada até o fim */
  await pg.evaluate(() => { document.getElementById('painel-dashboard').scrollTop = 99999; });
  await pg.click('.cfg-nav [data-secao="saude"]'); await pg.waitForTimeout(900);
  const cab2 = await pg.$eval('[data-painel="saude"] .cfg-painel-cab', e => e.getBoundingClientRect().top);
  ok(cab2 >= 0, '2f. o cabeçalho de outra seção também aparece inteiro (' + Math.round(cab2) + ')');
  await ctx.close(); }
{ const { ctx, pg } = await abrir('admin', { larg: 1600, alt: 900 });
  await irCfg(pg, 'equipe');
  await pg.evaluate(() => { document.getElementById('painel-dashboard').scrollTop = 2000; });
  await pg.click('.cfg-nav [data-secao="preferencias"]'); await pg.waitForTimeout(500);
  const t = await pg.evaluate(() => [document.querySelector('.cfg-titulo').getBoundingClientRect().top, document.querySelector('[data-painel="preferencias"]').getBoundingClientRect().top]);
  ok(t[0] >= 0 && t[1] >= 0, '2f. computador: trocar de seção rolado mostra o título e o primeiro cartão inteiros (' + t.map(Math.round) + ')');
  await ctx.close(); }

/* ------------------------------------------------------------ revisão 1: link antigo de uma parte rola até ela */
for (const [larg, alt] of [[1360, 900], [390, 844]]) {
  const { ctx, pg } = await abrir('admin', { larg, alt });
  for (const [velho, novo] of [['seguranca', 'conta'], ['abertura', 'aparencia'], ['aparelho', 'apps'], ['agenda-equipe', 'equipe']]) {
    if (larg < 700 && velho !== 'seguranca') continue;
    /* trocar de seção dentro das Configurações passa pela troca suave (até 0,9 s) */
    await irCfg(pg, velho); await pg.waitForTimeout(1300);
    const r = await pg.evaluate(([n, v]) => { const a = document.querySelector('[data-painel="' + n + '"] [data-ancora="' + v + '"]'), sc = document.getElementById('painel-dashboard');
      return a ? { top: a.getBoundingClientRect().top, alt: innerHeight, rol: sc.scrollTop, fim: sc.scrollTop + sc.clientHeight >= sc.scrollHeight - 2 } : null; }, [novo, velho]);
    ok(!!r && r.rol > 0 && r.top >= 0 && (r.top < r.alt * 0.4 || r.fim), larg + 'px: ?s=' + velho + ' abre ' + novo + ' rolado até a parte (' + JSON.stringify(r) + ')');
  }
  await ctx.close();
}

/* ------------------------------------------------------------ revisão 2: Funções e a agenda onde estavam antes */
for (const [p, tem] of [['adminB7', true], ['coordenador', false]]) {
  const { ctx, pg } = await abrir(p);
  await irCfg(pg);
  const f = !!(await pg.$('[data-painel="pessoas"] .cfg-hospede[data-parte="funcoes"]')), a = !!(await pg.$('[data-painel="equipe"] [data-eq-agenda]'));
  ok(f === tem && a === tem, p + ': Funções em Pessoas e acessos e a agenda em Equipe ' + (tem ? 'continuam' : 'continuam ausentes, como antes') + ' (funções ' + f + ', agenda ' + a + ')');
  await ctx.close();
}

/* ------------------------------------------------------------ revisão 3: celular, lista segue cfg_grupos */
{ const { ctx, pg } = await abrir('admin', { larg: 390, alt: 844 });
  await pg.evaluate(() => { localStorage.removeItem('b7_pref_cfg_grupos'); localStorage.setItem('b7_pref_cfg_aba', JSON.stringify('super-uso')); });
  await irCfg(pg);
  ok(!(await visivel(pg, '.cfg-nav [data-secao="super-uso"]')) && await visivel(pg, '.cfg-nav [data-secao="notificacoes"]'),
    'revisão 3: celular, lista com Super admin fechado (padrão), mesmo com a última seção sendo de lá');
  await pg.evaluate(() => { localStorage.setItem('b7_pref_cfg_grupos', JSON.stringify({ conta: false })); localStorage.setItem('b7_pref_cfg_aba', JSON.stringify('notificacoes')); location.hash = '#/'; });
  await pg.waitForTimeout(400); await irCfg(pg);
  ok(!(await visivel(pg, '.cfg-nav [data-secao="notificacoes"]')), 'revisão 3: celular, Sua conta fechado como guardado, mesmo sendo o grupo da última seção');
  await ctx.close(); }

/* ================================================================ tarefa 2, rodada de correções 1 */
const recarregarCfg = async pg => { await pg.evaluate(() => B7.Dashboard.abrirConfig()); await pg.waitForTimeout(500); };
/* 1. as notas dos grupos esvaziados pelos destaques continuam na seção */
{ const { ctx, pg } = await abrir('admin', { larg: 1600, alt: 1000 });
  await irCfg(pg, 'equipe');
  const NOTAS = [['equipe', 'O recado fica fixo no alto'], ['equipe', 'Só para conferir'], ['saude', 'Só números'], ['saude', 'Só leitura'],
    ['preferencias', 'Um link direto continua abrindo'], ['sis-equipe', 'As mensagens prontas'], ['sis-equipe', 'As novidades de cada versão chegam sozinhas']];
  for (const [sec, nota] of NOTAS)
    ok(await pg.$eval('[data-painel="' + sec + '"]', (pn, t) => pn.textContent.includes(t), nota), 'r1.1 ' + sec + ': a nota "' + nota + '…" continua');
  ok(await pg.$eval('[data-ver-como]', l => { const c = l.closest('.cfg-dest, .cfg-g'); return !!c && c.textContent.includes('Só para conferir') && !c.closest('.cfg-mais'); }),
    'r1.1 a nota "Só para conferir" fica junto de "Visualizar como outra pessoa"');
  ok(await pg.$eval('[data-ir="#/ajuda"]', l => { const g = l.closest('.cfg-g'); return !l.closest('.cfg-mais') && !!g && !!g.querySelector('[data-ver-como]'); }),
    'r1.1 "Ajuda da administração" continua no grupo de "Ver como a equipe vê", fora de "Mais opções"');

  /* 2. apps: a grade de apps desenhada continua inteira */
  ok(!(await pg.$('[data-painel="apps"] .cfg-destaque')), 'r1.2 Apps e aparelho sem destaques');
  const vers = await pg.$eval('[data-painel="apps"] .cfg-versao', e => getComputedStyle(e).borderRadius + '|' + getComputedStyle(e).height).catch(() => null);
  ok(vers && /^(999|99999|\d{3,}).*px\|24px$/.test(vers), 'r1.2 a versão em Apps e aparelho tem o estilo de etiqueta (' + vers + ')');
  ok(!!(await pg.$('[data-painel="apps"] .cfg-app-nov [data-novidades]')) && !!(await pg.$('[data-painel="apps"] .cfg-app-tv [data-ir="#/tv"]')),
    'r1.2 o cartão Novidades e "Abrir o Painel de TV" dentro do cartão da TV');
  /* rodada 2: em 720px a grade de apps tem no máximo 2 cartões por linha e "App para Windows" cabe numa linha */
  await irCfg(pg, 'apps');
  const linhasApps = await pg.$$eval('[data-painel="apps"] .cfg-apps > .cfg-g', l => { const n = {}; l.forEach(e => { n[e.offsetTop] = (n[e.offsetTop] || 0) + 1; }); return Object.values(n); });
  ok(linhasApps.length && Math.max(...linhasApps) <= 2, 'r2 grade de apps com no máximo 2 cartões por linha (' + JSON.stringify(linhasApps) + ')');
  const win = await pg.$eval('[data-painel="apps"] [data-baixar-windows] .cfg-l-tx b', b => b.getClientRects().length === 1 && b.getBoundingClientRect().height < 30).catch(() => null);
  ok(win === true, 'r2 "App para Windows" numa linha só');
  /* rodada 3: a TV ocupa duas linhas na coluna da direita; Novidades sobe para baixo de Aplicativos */
  const ap = await pg.evaluate(() => { const r = s => { const e = document.querySelector('[data-painel="apps"] .cfg-apps > ' + s); return e && e.getBoundingClientRect(); };
    const pc = r('.cfg-app-pc'), tv = r('.cfg-app-tv'), nv = r('.cfg-app-nov'); return pc && tv && nv ? { pc: pc.left, nv: nv.left, nvTop: nv.top, tvFim: tv.bottom } : null; });
  ok(!!ap && Math.abs(ap.nv - ap.pc) < 1 && ap.nvTop < ap.tvFim, 'r3 Novidades embaixo de Aplicativos, ao lado da TV (' + JSON.stringify(ap) + ')');

  /* 10. cada parte juntada tem uma marca só */
  const marcas = await pg.$$eval('[data-ancora]', l => l.map(e => e.closest('[data-painel]').dataset.painel + ':' + e.dataset.ancora));
  ok(marcas.length && new Set(marcas).size === marcas.length, 'r1.10 cada parte juntada tem uma marca só (' + marcas.join(',') + ')');

  /* 6. a busca acha pelo título do grupo que saiu */
  await buscar(pg, 'recado e comunicado'); await pg.waitForTimeout(300);
  ok(await visivel(pg, '[data-recado]') && await visivel(pg, '[data-comunicado]'), 'r1.6 "recado e comunicado" acha os dois cartões');
  await buscar(pg, 'cuidar do sistema'); await pg.waitForTimeout(300);
  ok(await visivel(pg, '[data-saude]') && await visivel(pg, '[data-medico]'), 'r1.6 "cuidar do sistema" acha Saúde e Médico');
  await buscar(pg, ''); await pg.waitForTimeout(300);

  /* 7. trilha sem repetir o grupo */
  await irCfg(pg, 'equipe');
  const tr = await pg.$eval('[data-cfg-trilha]', e => e.textContent);
  ok(!/Equipe › Equipe/.test(tr), 'r1.7 sem "Equipe › Equipe" na trilha (' + tr + ')');
  await irCfg(pg, 'preferencias');
  ok(/Sua conta › Preferências/.test(await pg.$eval('[data-cfg-trilha]', e => e.textContent)), 'r1.7 as outras seções mantêm "Sua conta › Preferências"');

  /* 9. no máximo 2 colunas de destaques */
  await irCfg(pg, 'saude');
  const cols = await pg.$$eval('[data-painel="saude"] .cfg-dest', l => new Set(l.map(e => Math.round(e.getBoundingClientRect().left))).size);
  ok(cols >= 1 && cols <= 2, 'r1.9 destaques em no máximo 2 colunas (' + cols + ')');

  /* 5. "Mais opções" aberto continua aberto ao redesenhar */
  await pg.click('[data-painel="saude"] .cfg-mais summary'); await pg.waitForTimeout(200);
  await recarregarCfg(pg);
  ok(await pg.$eval('[data-painel="saude"] .cfg-mais', d => d.open) === true, 'r1.5 "Mais opções" aberto continua aberto depois de redesenhar');
  await ctx.close(); }

/* 3. redesenhar não rola de novo até a parte; 4. voltar às Configurações abre do alto */
{ const { ctx, pg } = await abrir('admin', { larg: 1360, alt: 900 });
  await irCfg(pg, 'abertura'); await pg.waitForTimeout(1300);
  await pg.evaluate(() => { document.getElementById('painel-dashboard').scrollTop = 0; });
  await recarregarCfg(pg); await pg.waitForTimeout(300);
  ok(await rolador(pg) === 0, 'r1.3 redesenhar (salvar) não rola de novo até a parte (' + await rolador(pg) + ')');
  await irCfg(pg, 'equipe'); await pg.waitForTimeout(1300);
  await pg.evaluate(() => { location.hash = '#/'; }); await pg.waitForTimeout(800);
  await pg.evaluate(() => { const s = document.getElementById('painel-dashboard'); s.style.minHeight = '0'; const f = document.createElement('div'); f.style.height = '5000px'; s.appendChild(f); s.scrollTop = 3000; });
  await pg.evaluate(() => { location.hash = '#/config?s=equipe'; }); await pg.waitForTimeout(1300);
  const t = await pg.$eval('.cfg-titulo', e => e.getBoundingClientRect().top);
  ok(t >= 0, 'r1.4 sair e voltar à mesma seção abre do alto (' + Math.round(t) + ')');
  await ctx.close(); }

/* 8. celular: destaques compactos, Segurança da equipe já na primeira tela */
{ const { ctx, pg } = await abrir('admin', { larg: 390, alt: 844 });
  await irCfg(pg, 'equipe'); await pg.waitForTimeout(600);
  const r = await pg.evaluate(() => { const g = Array.from(document.querySelectorAll('[data-painel="equipe"] .cfg-g')).find(x => /Segurança da equipe/.test(x.textContent));
    return { seg: g && g.getBoundingClientRect().top, alt: Math.max(...Array.from(document.querySelectorAll('[data-painel="equipe"] .cfg-dest')).map(c => c.getBoundingClientRect().height)) }; });
  ok(r.seg < 844, 'r1.8 Segurança da equipe começa na primeira tela em 390×844 (' + Math.round(r.seg) + ')');
  ok(r.alt < 120, 'r1.8 cartões de destaque compactos no celular (' + Math.round(r.alt) + 'px)');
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
