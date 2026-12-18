/* 5.24.0: Agências parceiras — a tela da B7 (Configurações → Agências parceiras), o menu e as
   Configurações de quem é de uma agência parceira. Chromium com o banco simulado; a abertura passa
   pelo B7.Auth.carregar de verdade (minha_sessao + minha_agencia_info). PRINT=1 salva prints em testes/prints-wa/. */
import { chromium } from 'playwright';
import { createServer } from 'node:http';
import { readFile, mkdir } from 'node:fs/promises';
import { extname, join, normalize } from 'node:path';
import { fileURLToPath } from 'node:url';
const RAIZ = fileURLToPath(new URL('..', import.meta.url));
const TIPOS = { '.html': 'text/html', '.js': 'text/javascript', '.css': 'text/css', '.json': 'application/json', '.png': 'image/png', '.svg': 'image/svg+xml', '.woff2': 'font/woff2' };
const srv = createServer(async (req, res) => { try { let p = decodeURIComponent(new URL(req.url, 'http://x').pathname); if (p.endsWith('/')) p += 'index.html';
  const a = normalize(join(RAIZ, p)); if (!a.startsWith(RAIZ)) { res.writeHead(403); return res.end(); } res.writeHead(200, { 'Content-Type': TIPOS[extname(a)] || 'application/octet-stream' }); res.end(await readFile(a)); } catch (e) { res.writeHead(404); res.end(); } });
await new Promise(r => srv.listen(0, r));
let falhas = 0; const ok = (c, m) => { console.log((c ? '✓ ' : '✗ ') + m); if (!c) falhas++; };
const print = async (pg, nome) => { if (!process.env.PRINT) return; await mkdir(new URL('prints-wa/', import.meta.url), { recursive: true }); await pg.screenshot({ path: fileURLToPath(new URL('prints-wa/' + nome + '.png', import.meta.url)) }); };

const TODOS = ['clientes', 'linhas', 'roteiros', 'gravacoes', 'video', 'legendas', 'design', 'publicacoes', 'aprovacoes',
  'semanas', 'kanban', 'calendario', 'oportunidades', 'whatsapp', 'lixeira', 'equipe', 'operacoes', 'site'];
const B7AG = { id: '00000000-0000-0000-0000-0000000000b7', nome: 'B7', parceira: false, modulos: null, recursos: {}, ativa: true };
const SESSOES = {
  admin: { id: 'u1', username: 'bruna', nome: 'Bruna', papel: 'admin', estado: 'ativa', eh_admin: true, superadmin: null, empresas: [], funcao: null, funcoes_extra: [], modulos: TODOS, niveis: null, acoes: null },
  coordenador: { id: 'u2', username: 'cora', nome: 'Cora', papel: 'coordenador', estado: 'ativa', eh_admin: false, superadmin: null, empresas: [], funcao: 'coordenador', funcoes_extra: [],
    modulos: TODOS.filter(m => !['lixeira', 'equipe', 'site'].includes(m)), niveis: null, acoes: null }
};
const nav = await chromium.launch(process.env.CHROMIUM ? { executablePath: process.env.CHROMIUM } : {});

/* abrir({ sessao, agencia, recusar }) — recusar: as leituras globais que o banco pode recusar à parceira (42501) */
let AGS = [], pedidos = [], auth = [], falharDerrubar = false;
/* 5.25.0: com CLI, o banco simulado tem um cliente (lista, página e cadastro); rest guarda as escritas em tabelas */
let CLI = null, CAD = null, rest = [], lidos = [];
/* negar: RPCs (nome) e tabelas ('/rest/v1/x') que a camada recusa à parceira com 42501 "Recurso não liberado para a sua agência." */
async function abrir({ sessao, agencia, recusar = false, negar = [], larg = 1360, alt = 900 }) {
  const ctx = await nav.newContext({ viewport: { width: larg, height: alt }, deviceScaleFactor: process.env.PRINT ? 2 : 1 });
  await ctx.route(/supabase\.co\//, async rota => {
    const req = rota.request(), url = new URL(req.url()), json = (b, s = 200) => rota.fulfill({ status: s, contentType: 'application/json', body: JSON.stringify(b) });
    const obj = /vnd\.pgrst\.object/.test(req.headers().accept || '');
    const negado = () => json({ code: '42501', message: 'permission denied for function', details: null, hint: null }, 403);
    if (url.pathname.includes('/functions/v1/b7-auth')) {
      const c = JSON.parse(req.postData() || '{}'); auth.push(c);
      if (c.acao === 'agencia_primeiro_admin') return json({ ok: true, id: 'p9', username: c.username, senha: 'Prov-1234-xyz', nome: c.nome });
      if (c.acao === 'agencia_derrubar' && falharDerrubar) return json({ erro: 'Falha ao encerrar sessões.' }, 503);
      if (c.acao === 'agencia_derrubar' || c.acao === 'agencia_religar') return json({ ok: true, contas: 2, sessoes: 1 });
      if (c.acao === 'seg_status') return json({ politica: 'ninguem' });
      return json({ ok: true });
    }
    const f = url.pathname.split('/rpc/')[1];
    if (f) { const corpo = JSON.parse(req.postData() || '{}'); pedidos.push([f, corpo]);
      if (f === 'minha_agencia_info') return json(agencia);
      if (negar.includes(f)) return json({ code: '42501', message: 'Recurso não liberado para a sua agência.', details: null, hint: null }, 403);
      if (recusar && ['sistema_avisos', 'textos_padrao', 'minhas_acoes', 'agencias_listar'].includes(f)) return negado();
      if (f === 'agencias_listar') return json(AGS);
      if (f === 'agencia_salvar') {
        let id = corpo.p_id;
        if (!id) { id = 'ag' + (AGS.length + 1); AGS.push({ id, nome: corpo.p_nome, ativa: corpo.p_ativa !== false, modulos: corpo.p_modulos || [], recursos: {}, criada_em: '2026-12-03T12:00:00Z', usuarios: 0, clientes: 0, conteudos: 0 }); }
        else { const a = AGS.find(x => x.id === id); Object.assign(a, { nome: corpo.p_nome, modulos: corpo.p_modulos || [] }); if (corpo.p_ativa !== null && corpo.p_ativa !== undefined) a.ativa = corpo.p_ativa; }
        return json(id);
      }
      if (f === 'sou_financeiro') return json(false);
      if (CLI && f === 'cliente_cadastro') return json(CAD);
      if (CLI && f === 'cliente_cadastro_salvar') { for (const k of ['interno', 'perfil', 'marca']) if (corpo.p_dados[k]) Object.assign(CAD[k], corpo.p_dados[k]); return json(CAD); }
      if (CLI && f === 'cliente_cadastro_pessoas') return json({});
      return json(null);
    }
    if (url.pathname === '/rest/v1/minha_sessao') return json([sessao]);
    if (negar.includes(url.pathname)) return json({ code: '42501', message: 'Recurso não liberado para a sua agência.', details: null, hint: null }, 403);
    if (req.method() === 'GET' && url.pathname.startsWith('/rest/v1/')) lidos.push(url.pathname);
    if (req.method() !== 'GET' && url.pathname.startsWith('/rest/v1/')) rest.push([req.method(), url.pathname, req.postData() || '']);
    if (CLI && url.pathname === '/rest/v1/clientes_resumo') return json(obj ? CLI : [CLI]);
    if (CLI && url.pathname === '/rest/v1/clientes' && req.method() === 'GET') return json(obj ? { servico: 'ativo' } : [{ id: CLI.id, servico: 'ativo' }]);
    if (url.pathname.startsWith('/rest/v1/')) return rota.fulfill({ status: 200, contentType: 'application/json', headers: { 'content-range': '0-0/0' }, body: obj ? 'null' : '[]' });
    return rota.fulfill({ status: 401, contentType: 'application/json', body: '{}' });
  });
  const pg = await ctx.newPage();
  const erros = [];
  pg.on('pageerror', e => { erros.push(e.message); console.log('✗ erro de JavaScript: ' + e.message); falhas++; });
  await pg.goto('http://127.0.0.1:' + srv.address().port + '/index.html'); await pg.waitForTimeout(1200);
  await pg.evaluate(async () => {
    window.__saiu = 0;
    B7.Auth.sair = async () => { window.__saiu++; };
    B7.DB.sessaoSupabase = async () => ({ access_token: 'x' });
    await B7.Auth.carregar();
    document.querySelectorAll('.b7-abertura, .tela-login').forEach(e => e.parentNode && e.parentNode.removeChild(e));
    const n = document.querySelector('.nav'); if (n) delete n.dataset.shell;
    if (B7.montarShellInterno) B7.montarShellInterno();
  });
  await pg.waitForTimeout(600);
  return { ctx, pg, erros };
}
const itensMenu = pg => pg.$$eval('.nav [data-nav]', l => l.map(e => e.dataset.nav));
async function contaItens(pg) {
  await pg.evaluate(() => B7.Topo.pintarConta && B7.Topo.pintarConta());
  await pg.$eval('.tp-conta', b => b.click()).catch(() => null); await pg.waitForSelector('.tc [data-conta]', { timeout: 4000 }).catch(() => null);
  const l = await pg.$$eval('.tc [data-conta]', l => l.map(e => e.dataset.conta).filter(Boolean));
  await pg.keyboard.press('Escape'); await pg.waitForTimeout(200);
  return l;
}
/* a novidade da 5.24.0 (só administrador da B7) está na lista de novidades desta pessoa? */
async function temNovidadeAgencias(pg) {
  await pg.evaluate(() => B7.Novidades.abrir()); await pg.waitForTimeout(500);
  const t = await pg.evaluate(() => document.body.innerText);
  await pg.keyboard.press('Escape'); await pg.waitForTimeout(300);
  return /cadastre uma agência que usa o sistema/.test(t);
}
/* 5.25.0: a novidade "Clientes liberado para a sua agência" (só agência parceira com Clientes) */
async function temNovidadeClientes(pg) {
  await pg.evaluate(() => B7.Novidades.abrir()); await pg.waitForTimeout(500);
  const t = await pg.evaluate(() => document.body.innerText);
  await pg.keyboard.press('Escape'); await pg.waitForTimeout(300);
  return /Clientes liberado para a sua agência/.test(t);
}
/* botões de apagar novidade (🗑) na janela de novidades */
async function lixeirasNovidade(pg) {
  await pg.evaluate(() => B7.Novidades.abrir()); await pg.waitForTimeout(500);
  const n = (await pg.$$('[data-apagar-nv]')).length;
  await pg.keyboard.press('Escape'); await pg.waitForTimeout(300);
  return n;
}
/* B7.Push.manter com um app nativo de mentira: conta quantas vezes ele chegou a verificar */
const manterPush = pg => pg.evaluate(async () => { let n = 0; const antes = B7.AppNativo;
  B7.AppNativo = { ativo: true, push: { verificar: async () => { n++; }, garantir: async () => {} } };
  try { await B7.Push.manter(); } catch (e) {} B7.AppNativo = antes; return n; });
/* o modal de desativar cliente (aberto pelo cartão) */
async function textoDesativar(pg) {
  await ir(pg, '#/clientes', '.clx-card');
  await pg.$eval('.clx-card [data-desativar-cli]', b => b.click()); await pg.waitForSelector('.dc-modal', { timeout: 4000 }).catch(() => null);
  const t = await texto(pg, '.dc-modal'); await pg.keyboard.press('Escape'); await pg.waitForTimeout(300); return t;
}
const texto = (pg, s) => pg.$eval(s, e => e.innerText.replace(/\s+/g, ' ')).catch(() => '');

if (process.env.CAPTURAR) {
  for (const p of ['admin', 'coordenador']) { const { ctx, pg } = await abrir({ sessao: SESSOES[p], agencia: B7AG }); console.log(p, JSON.stringify(await itensMenu(pg)));
    await pg.evaluate(() => { location.hash = '#/config'; }); await pg.waitForSelector('.cfg-nav', { timeout: 8000 }).catch(() => null);
    console.log(p, 'cfg', JSON.stringify(await pg.$$eval('.cfg-nav [data-secao]', l => l.map(e => e.dataset.secao))));
    console.log(p, 'conta', JSON.stringify(await contaItens(pg))); await ctx.close(); }
  await nav.close(); srv.close(); process.exit(0);
}

/* o que a equipe B7 via ANTES desta versão (lista tirada do código de 5.23.9, CAPTURAR=1) */
const ANTES = {
  admin: { menu: ['central', 'gestao', 'whatsapp', 'operacoes', 'clientes', 'publicacoes', 'aprovacoes', 'kanban', 'design', 'video', 'legendas', 'gravacoes', 'calendario', 'oportunidades', 'roteiros', 'trends', 'linhas', 'semanas', 'site', 'arquivados', 'lixeira', 'config'],
    /* redesenho das Configurações: seções juntadas (Perfil e segurança, Aparência e sons, Apps e aparelho,
       Pessoas e acessos com Funções, Equipe com Ausências) — mesmas partes, ids novos */
    cfg: ['conta', 'notificacoes', 'preferencias', 'aparencia', 'teleprompter', 'apps', 'pessoas', 'equipe', 'pacotes', 'sis-equipe', 'saude'],
    conta: ['conversas', 'novidades', 'perfil', 'config', 'usuarios', 'ajuda', 'suporte', 'atalhos', 'vercomo', 'sair'] },
  coordenador: { menu: ['painel', 'whatsapp', 'linhas', 'publicacoes', 'roteiros', 'gravacoes', 'aprovacoes', 'central', 'operacoes', 'clientes', 'kanban', 'design', 'video', 'legendas', 'calendario', 'oportunidades', 'trends', 'semanas', 'arquivados'],
    cfg: ['conta', 'notificacoes', 'preferencias', 'aparencia', 'teleprompter', 'apps', 'pacotes'],
    conta: ['conversas', 'novidades', 'perfil', 'config', 'ajuda', 'suporte', 'atalhos', 'sair'] }
};
const NAV_MODULOS = ['clientes', 'projetos', 'publicacoes', 'aprovacoes', 'kanban', 'design', 'legendas', 'video', 'gravacoes', 'calendario', 'oportunidades',
  'whatsapp', 'trends', 'roteiros', 'linhas', 'semanas', 'lixeira', 'operacoes', 'site'];
const igual = (a, b) => JSON.stringify(a) === JSON.stringify(b);
async function secoesCfg(pg, s) {
  await pg.evaluate(q => { location.hash = '#/config' + (q ? '?s=' + q : ''); }, s || '');
  await pg.waitForSelector('.cfg-nav', { timeout: 8000 }).catch(() => null); await pg.waitForTimeout(300);
  return pg.$$eval('.cfg-nav [data-secao]', l => l.map(e => e.dataset.secao));
}

/* ------------------------------------------------------------ B7: o que já existia não muda */
for (const p of ['admin', 'coordenador']) {
  AGS = []; const { ctx, pg } = await abrir({ sessao: SESSOES[p], agencia: B7AG });
  ok(await pg.evaluate(() => B7.Auth.ehParceira() === false && B7.Auth.agencia() && B7.Auth.agencia().parceira === false), p + ' B7: B7.Auth.agencia() carregada, não é parceira');
  const menu = await itensMenu(pg);
  ok(igual(menu, ANTES[p].menu), p + ' B7: o menu é o mesmo de antes (' + menu.join(',') + ')');
  const conta = await contaItens(pg);
  ok(igual(conta, ANTES[p].conta), p + ' B7: o menu da conta é o mesmo de antes (' + conta.join(',') + ')');
  const cfg = await secoesCfg(pg);
  const esperado = p === 'admin' ? ANTES.admin.cfg.slice(0, ANTES.admin.cfg.indexOf('saude') + 1).concat(['agencias']) : ANTES[p].cfg;
  ok(igual(cfg.filter(x => x !== 'agencias'), ANTES[p].cfg) && (p === 'admin') === cfg.includes('agencias'),
    p + ' B7: Configurações iguais' + (p === 'admin' ? ', mais "Agências parceiras"' : ', sem "Agências parceiras"') + ' (' + cfg.join(',') + ')');
  ok(p !== 'admin' || igual(cfg, esperado), p + ' B7: "Agências parceiras" fica no grupo Sistema, depois de Saúde');
  ok(await temNovidadeAgencias(pg) === (p === 'admin'), p + ' B7: a novidade "Agências parceiras" ' + (p === 'admin' ? 'aparece' : 'não aparece'));
  await ctx.close();
}

/* ------------------------------------------------------------ B7 admin: a tela Agências parceiras */
{ AGS = [{ id: 'ag1', nome: 'Agência Alfa', ativa: true, modulos: ['clientes', 'linhas'], recursos: {}, criada_em: '2026-12-01T12:00:00Z', usuarios: 3, clientes: 5, conteudos: 40 },
    { id: 'ag9', nome: 'Agência Sem Ninguém', ativa: true, modulos: [], recursos: {}, criada_em: '2026-12-01T13:00:00Z', usuarios: 0, clientes: 0, conteudos: 0 }];
  pedidos = []; auth = [];
  const { ctx, pg } = await abrir({ sessao: SESSOES.admin, agencia: B7AG });
  await secoesCfg(pg, 'agencias');
  await pg.waitForSelector('[data-ag-lista] [data-ag="ag1"]', { timeout: 6000 }).catch(() => null);
  const linha = await texto(pg, '[data-ag="ag1"]');
  ok(/Agência Alfa/.test(linha) && /Ativa/.test(linha) && /Clientes/.test(linha) && /Linhas editoriais/.test(linha), 'lista: nome, situação e módulos (' + linha.slice(0, 140) + ')');
  ok(/3 usuários/.test(linha) && /5 clientes/.test(linha) && /40 conteúdos/.test(linha), 'lista: os totais de usuários, clientes e conteúdos');
  await print(pg, 'agencias-lista');

  /* agência sem nenhuma conta (o administrador falhou): "Criar administrador" no cartão */
  ok(!(await pg.$('[data-ag="ag1"] [data-ag-admin]')) && !!(await pg.$('[data-ag="ag9"] [data-ag-admin]')), '"Criar administrador" só no cartão da agência sem nenhuma conta');
  await pg.click('[data-ag="ag9"] [data-ag-admin]'); await pg.waitForSelector('.ag-janela #ag-adm-usuario', { timeout: 4000 }).catch(() => null);
  ok(!(await pg.$('.ag-janela #ag-nome')) && !(await pg.$('.ag-janela [data-ag-mod]')), 'a janela pede só o administrador');
  await pg.fill('#ag-adm-nome', 'Bia Lima'); await pg.fill('#ag-adm-usuario', 'bia');
  const nSalv = pedidos.filter(p => p[0] === 'agencia_salvar').length;
  await pg.click('.ag-janela [data-ag-salvar]'); await pg.waitForSelector('.se-modal', { timeout: 6000 }).catch(() => null);
  const pa9 = auth.find(a => a.acao === 'agencia_primeiro_admin');
  ok(pa9 && pa9.agencia_id === 'ag9' && pa9.nome === 'Bia Lima' && pa9.username === 'bia' && pedidos.filter(p => p[0] === 'agencia_salvar').length === nSalv,
    'chama agencia_primeiro_admin na agência (sem regravar a agência)');
  ok(/Prov-1234-xyz/.test(await texto(pg, '.se-modal')) && /Copiar/.test(await texto(pg, '.se-modal')), 'e mostra a senha provisória uma vez, com "Copiar"');
  await pg.click('.se-modal [data-fecha]'); await pg.waitForTimeout(700);
  ok(!(await pg.evaluate(() => document.body.innerText.includes('Prov-1234-xyz'))), 'fechou: a senha some');
  auth = [];

  /* nova agência: 18 módulos desmarcados; salva, cria o administrador e mostra a senha uma vez */
  await pg.click('[data-ag-nova]'); await pg.waitForSelector('.ag-janela #ag-nome', { timeout: 4000 }).catch(() => null);
  const caixas = await pg.$$eval('.ag-janela [data-ag-mod]', l => l.map(e => e.checked));
  ok(caixas.length === 18 && caixas.every(c => !c), 'nova agência: as 18 caixas de módulo vêm desmarcadas');
  ok(/Liberação por etapas/.test(await texto(pg, '.ag-janela [data-ag-etapas]')), 'nova agência: avisa da liberação por etapas');
  ok(!!(await pg.$('.ag-janela #ag-adm-nome')) && !!(await pg.$('.ag-janela #ag-adm-usuario')), 'nova agência: pede o primeiro administrador (nome e usuário)');
  await print(pg, 'agencias-nova');
  await pg.click('.ag-janela [data-ag-salvar]'); await pg.waitForTimeout(300);
  ok(!pedidos.some(p => p[0] === 'agencia_salvar'), 'sem nome não salva');
  await pg.fill('#ag-nome', 'Agência Beta'); await pg.fill('#ag-adm-nome', 'Ana Souza'); await pg.fill('#ag-adm-usuario', 'ana.beta');
  await pg.click('.ag-janela [data-ag-salvar]'); await pg.waitForSelector('.se-modal', { timeout: 6000 }).catch(() => null);
  const salvo = pedidos.filter(p => p[0] === 'agencia_salvar').pop();
  ok(salvo && salvo[1].p_id === null && salvo[1].p_nome === 'Agência Beta' && igual(salvo[1].p_modulos, []) && salvo[1].p_ativa === true, 'salvar chama agencia_salvar com 0 módulos (' + JSON.stringify(salvo && salvo[1]) + ')');
  const pa = auth.find(a => a.acao === 'agencia_primeiro_admin');
  ok(pa && pa.agencia_id === 'ag3' && pa.nome === 'Ana Souza' && pa.username === 'ana.beta', 'depois cria o primeiro administrador na agência nova');
  const janela = await texto(pg, '.se-modal');
  ok(/ana\.beta/.test(janela) && /Prov-1234-xyz/.test(janela) && /Copiar/.test(janela) && /não aparece de novo/.test(janela), 'mostra o usuário e a senha provisória, com "Copiar"');
  await print(pg, 'agencias-senha');
  await pg.click('.se-modal [data-fecha]'); await pg.waitForTimeout(700);
  ok(!(await pg.evaluate(() => document.body.innerText.includes('Prov-1234-xyz'))), 'fechou: a senha não aparece mais em lugar nenhum');
  ok(/Agência Beta/.test(await texto(pg, '[data-ag-lista]')), 'a agência nova entra na lista');

  /* editar: nome e módulos, sem o administrador */
  await pg.click('[data-ag="ag1"] [data-ag-editar]'); await pg.waitForSelector('.ag-janela #ag-nome', { timeout: 4000 }).catch(() => null);
  ok(await pg.$eval('#ag-nome', e => e.value) === 'Agência Alfa' && await pg.$eval('[data-ag-mod="clientes"]', e => e.checked) && await pg.$eval('[data-ag-mod="linhas"]', e => e.checked) &&
    !(await pg.$eval('[data-ag-mod="roteiros"]', e => e.checked)) && !(await pg.$('.ag-janela #ag-adm-nome')), 'editar abre o nome e os módulos marcados, sem o administrador');
  ok(/valem quando a equipe da agência abrir o sistema de novo/.test(await texto(pg, '.ag-janela')), 'editar avisa quando os módulos novos passam a valer');
  ok(/Liberação por etapas/.test(await texto(pg, '.ag-janela [data-ag-etapas]')) && (await pg.$$('.ag-janela [data-ag-mod]')).length === 18,
    'editar avisa da liberação por etapas e mantém as 18 caixas');
  await pg.check('[data-ag-mod="roteiros"]'); await pg.click('.ag-janela [data-ag-salvar]'); await pg.waitForTimeout(600);
  const ed = pedidos.filter(p => p[0] === 'agencia_salvar').pop()[1];
  ok(ed.p_id === 'ag1' && igual(ed.p_modulos, ['clientes', 'linhas', 'roteiros']) && ed.p_nome === 'Agência Alfa', 'editar salva os módulos novos (' + JSON.stringify(ed) + ')');

  /* suspender: pede confirmação; confirmar salva ativa=false e DEPOIS derruba as sessões */
  const nS = pedidos.length, nA = auth.length;
  await pg.click('[data-ag="ag1"] [data-ag-suspender]'); await pg.waitForTimeout(400);
  ok(/Suspender/.test(await texto(pg, '.fundo-modal:last-of-type')), 'suspender pede confirmação');
  await pg.keyboard.press('Escape'); await pg.waitForTimeout(400);
  ok(pedidos.length === nS && auth.length === nA, 'desistir não muda nada');
  await pg.click('[data-ag="ag1"] [data-ag-suspender]'); await pg.waitForTimeout(400);
  await print(pg, 'agencias-suspender');
  await pg.$$eval('.fundo-modal .acoes .b.pri, .fundo-modal .acoes .b.perigo', l => l[l.length - 1].click()); await pg.waitForTimeout(800);
  const sus = pedidos.slice(nS).filter(p => p[0] === 'agencia_salvar');
  const der = auth.slice(nA).find(a => a.acao === 'agencia_derrubar');
  ok(sus.length === 1 && sus[0][1].p_id === 'ag1' && sus[0][1].p_ativa === false && igual(sus[0][1].p_modulos, ['clientes', 'linhas', 'roteiros']) && sus[0][1].p_nome === 'Agência Alfa',
    'confirmar: agencia_salvar com ativa=false, mantendo nome e módulos');
  ok(der && der.agencia_id === 'ag1', 'e depois agencia_derrubar da agência');
  ok(/Suspensa/.test(await texto(pg, '[data-ag="ag1"]')) && !!(await pg.$('[data-ag="ag1"] [data-ag-reativar]')), 'a linha mostra "Suspensa" e o botão "Reativar"');
  ok(!!(await pg.$('[data-ag="ag1"] [data-ag-encerrar]')) && !(await pg.$('[data-ag="ag3"] [data-ag-encerrar]')), '"Encerrar sessões" só na linha suspensa');
  /* encerrar sessões de novo: agencia_derrubar (idempotente), aviso de sucesso e de falha */
  const nE = auth.length;
  await pg.click('[data-ag="ag1"] [data-ag-encerrar]'); await pg.waitForTimeout(500);
  ok(auth.slice(nE).filter(a => a.acao === 'agencia_derrubar' && a.agencia_id === 'ag1').length === 1 && /Sessões da agência encerradas/.test(await texto(pg, '#toasts')),
    'encerrar sessões chama agencia_derrubar e avisa');
  falharDerrubar = true;
  await pg.click('[data-ag="ag1"] [data-ag-encerrar]'); await pg.waitForTimeout(500);
  falharDerrubar = false;
  ok(/Não foi possível encerrar as sessões\. Falha ao encerrar sessões/.test(await texto(pg, '#toasts .toast.erro')) && /Suspensa/.test(await texto(pg, '[data-ag="ag1"]')),
    'falha ao encerrar: aviso de erro com o motivo, a agência continua suspensa');
  const nA2 = auth.length;
  await pg.click('[data-ag="ag1"] [data-ag-reativar]'); await pg.waitForTimeout(400);
  await pg.$$eval('.fundo-modal .acoes .b.pri, .fundo-modal .acoes .b.perigo', l => l.length && l[l.length - 1].click()); await pg.waitForTimeout(800);
  ok(pedidos.filter(p => p[0] === 'agencia_salvar').pop()[1].p_ativa === true && auth.slice(nA2).some(a => a.acao === 'agencia_religar' && a.agencia_id === 'ag1'), 'reativar: agencia_salvar com ativa=true e depois agencia_religar');
  ok(/Ativa/.test(await texto(pg, '[data-ag="ag1"]')), 'a linha volta a "Ativa"');
  await ctx.close(); }

/* ------------------------------------------------------------ celular */
{ AGS = [{ id: 'ag1', nome: 'Agência Alfa', ativa: false, modulos: ['clientes'], recursos: {}, criada_em: '2026-12-01T12:00:00Z', usuarios: 1, clientes: 0, conteudos: 0 }];
  const { ctx, pg } = await abrir({ sessao: SESSOES.admin, agencia: B7AG, larg: 390, alt: 844 });
  await secoesCfg(pg, 'agencias'); await pg.waitForSelector('[data-ag="ag1"]', { timeout: 6000 }).catch(() => null);
  ok(await pg.evaluate(() => document.documentElement.scrollWidth <= window.innerWidth + 1), 'no celular a lista cabe na tela');
  await print(pg, 'agencias-celular');
  await ctx.close(); }

/* ------------------------------------------------------------ parceira sem módulo nenhum, com as leituras globais recusadas */
const PARC = { id: 'ag1', nome: 'Agência Alfa', parceira: true, modulos: [], recursos: {}, ativa: true };
const sessaoParc = Object.assign({}, SESSOES.admin, { id: 'p1', username: 'ana', nome: 'Ana', modulos: [], superadmin: 'super' });
{ const { ctx, pg, erros } = await abrir({ sessao: sessaoParc, agencia: PARC, recusar: true });
  await pg.evaluate(() => B7.Manutencao && B7.Manutencao.conferir()); await pg.waitForTimeout(2500);
  ok(erros.length === 0 && await pg.evaluate(() => window.__saiu) === 0 && await pg.evaluate(() => !!B7.Auth.usuario()), 'parceira abre sem erro de JavaScript e sem sair da conta, mesmo com sistema_avisos e textos_padrao recusados');
  ok(await pg.evaluate(() => B7.Auth.ehParceira() === true && B7.Auth.agencia().nome === 'Agência Alfa'), 'B7.Auth.ehParceira() e B7.Auth.agencia()');
  ok(await pg.evaluate(() => B7.Perm.modulosEfetivos().length === 0 && !B7.Perm.podeRota('clientes') && !B7.Perm.podeRota('gestao') && !B7.Perm.podeRota('site') && B7.Perm.podeRota('config')),
    'o administrador da parceira não "vê tudo": sem módulo, sem Gestão, Configurações abre');
  const menu = await itensMenu(pg);
  ok(!menu.some(m => NAV_MODULOS.includes(m) || m === 'gestao'), 'o menu não tem módulo de trabalho nem Gestão (' + menu.join(',') + ')');
  const conta = await contaItens(pg);
  ok(!conta.includes('super') && !(await pg.$('.tc-super')), 'sem "Super admin" no menu da conta (' + conta.join(',') + ')');
  const cfg = await secoesCfg(pg);
  ok(['conta', 'pessoas'].every(s => cfg.includes(s)) && !cfg.some(s => ['sis-equipe', 'saude', 'pacotes', 'agencias'].includes(s) || /^super-/.test(s)),
    'Configurações: Você, Pessoas e Funções; sem Sistema da equipe, Saúde, Serviços, Agências e Super admin (' + cfg.join(',') + ')');
  ok(!!(await pg.$('[data-painel="pessoas"] .cfg-hospede[data-parte="funcoes"]')), 'Funções e permissões continua, dentro de Pessoas e acessos');
  await secoesCfg(pg, 'conta');
  ok(await pg.$eval('[data-painel="conta"]', e => !e.hidden).catch(() => false), 'Configurações → Você abre');
  ok(!cfg.includes('equipe') && !(await pg.$('[data-eq-agenda]')), 'sem o módulo "equipe": sem Equipe e Ausências nas Configurações');
  ok(await pg.evaluate(() => B7.Auth.superadmin() === null), 'B7.Auth.superadmin() é nulo para a parceira');
  ok(await pg.evaluate(() => ['', 'tv', 'arquivados', 'diaria', 'previa', 'pedidos', 'gestao', 'super', 'cliente', 'gravacao', 'projetos'].every(r => !B7.Perm.podeRota(r)) &&
    ['config', 'usuarios', 'suporte', 'conversa', 'ajuda'].every(r => B7.Perm.podeRota(r))), 'rotas da agência inteira e do cliente fechadas; equipe, suporte e conversas abertas');
  ok(!(await itensMenu(pg)).some(m => ['central', 'arquivados'].includes(m)), 'o menu não tem Panorama nem Arquivados');
  await pg.evaluate(() => { location.hash = '#/'; }); await pg.waitForTimeout(1200);
  ok((await pg.evaluate(() => location.hash)) === '#/config?s=conta' && await pg.$eval('[data-painel="conta"]', e => !e.hidden).catch(() => false), 'a casa dela é Configurações → Você ("#/" leva para lá)');
  ok(!(await temNovidadeAgencias(pg)), 'a novidade "Agências parceiras" não aparece para a parceira');
  ok(erros.length === 0 && await pg.evaluate(() => window.__saiu) === 0, 'e continua sem erro e logada depois de andar pelas telas');
  await print(pg, 'agencias-parceira-config');
  await ctx.close(); }

/* ------------------------------------------------------------ parceira com o módulo "equipe" */
{ const { ctx, pg, erros } = await abrir({ sessao: sessaoParc, agencia: Object.assign({}, PARC, { modulos: ['equipe'] }), recusar: true });
  const cfg = await secoesCfg(pg);
  ok(cfg.includes('equipe') && !!(await pg.$('[data-painel="equipe"] [data-eq-agenda]')), 'com o módulo "equipe": Equipe e Ausências aparecem');
  await secoesCfg(pg, 'equipe');
  ok(!(await pg.$('[data-eq-2fa]')) && !(await pg.$('[data-recado]')), 'sem a regra de 2 etapas e o recado da equipe (são da B7 inteira)');
  ok(erros.length === 0 && await pg.evaluate(() => window.__saiu) === 0, 'sem erro e logada');
  await ctx.close(); }

/* ------------------------------------------------------------ parceira com Clientes liberado */
{ const { ctx, pg } = await abrir({ sessao: sessaoParc, agencia: Object.assign({}, PARC, { modulos: ['clientes'] }) });
  const menu = await itensMenu(pg);
  ok(menu.includes('clientes') && !menu.some(m => m !== 'clientes' && NAV_MODULOS.includes(m)), 'com Clientes liberado, Clientes aparece no menu (e só ele) (' + menu.join(',') + ')');
  ok(menu.includes('central') && await pg.evaluate(() => B7.Perm.podeRota('') && B7.Perm.podeRota('previa') && B7.Perm.inicio() === '#/'), 'e o Panorama volta a ser a casa dela');
  ok(!(await temNovidadeAgencias(pg)), 'a novidade "Agências parceiras" também não aparece aqui');
  await print(pg, 'agencias-parceira-menu');
  await ctx.close(); }

/* ============================================================ 5.25.0: Clientes liberado para a parceira */
const CLIENTE = { id: 'c1', nome: 'Clínica Teste', contrato: 'mensal', modo: 'linha', logo_url: null, logo_path: null, total_gravacoes: 0, total_roteiros: 0,
  is_pinned: false, ultima_atividade: null, created_at: '2026-12-01T12:00:00Z' };
const cadVazio = () => ({ cliente: Object.assign({}, CLIENTE), interno: { contrato_meses: null, cnpj: '', cidade: '', resp_nome: '', resp_cargo: '', resp_whatsapp: '', resp_email: '', combinado: '', inicio_servico: null, observacoes: '' },
  perfil: { nicho: '', site: '', instagram: '' }, marca: { cores: [], fonte_titulo: '', fonte_texto: '', link: '', estilo: '' },
  pacote: { pacote_id: null, nome: null, arquivado: false, ajustado: false, desde: null, itens: [], padrao: [] },
  equipe: { coordenador: null, designer: null, videomaker: null }, pode_editar: true });
const ir = async (pg, h, sel) => { await pg.evaluate(x => { location.hash = x; }, h); if (sel) await pg.waitForSelector(sel, { timeout: 8000 }).catch(() => null); await pg.waitForTimeout(500); };
const visiveis = (pg, s) => pg.$$eval(s, l => l.filter(e => e.offsetParent !== null || getComputedStyle(e).position === 'fixed').map(e => e.textContent.replace(/\s+/g, ' ').trim()));
const todos = (pg, s) => pg.$$eval(s, l => l.map(e => e.textContent.replace(/\s+/g, ' ').trim()));
/* o que a tela mostra no módulo Clientes: botões da lista e do cartão, abas e ações do cliente, blocos do cadastro */
async function telaCliente(pg) {
  const t = {};
  await ir(pg, '#/clientes', '.clx-card');
  t.lista = await todos(pg, '.clx-acoes button'); t.cartao = await todos(pg, '.clx-card .lista button');
  t.listaVis = await visiveis(pg, '.clx-acoes button');
  await ir(pg, '#/cliente/c1', '.cli-secoes');
  t.abas = await todos(pg, '.cli-secoes a'); t.acoes = await todos(pg, '.cli-acoes button');
  t.geral = await pg.$$eval('.cli-corpo > *', l => l.map(e => e.className || e.id));
  await ir(pg, '#/cliente/c1/cadastro', '.cd-ficha');
  t.blocos = await pg.$$eval('[data-cd-bloco]', l => l.map(e => e.dataset.cdBloco)); t.n7 = !!(await pg.$('[data-cd-n7]'));
  t.prog = await todos(pg, '.cd-prog li');
  return t;
}
if (process.env.CAPTURAR_CLI) {
  CLI = CLIENTE; CAD = cadVazio();
  const { ctx, pg } = await abrir({ sessao: SESSOES.admin, agencia: B7AG }); console.log(JSON.stringify(await telaCliente(pg))); await ctx.close();
  await nav.close(); srv.close(); process.exit(0);
}
/* o que o administrador da B7 via no módulo Clientes ANTES desta versão (código de 5.24.0, CAPTURAR_CLI=1) */
const ANTES_CLI = {"lista":["Puxar cadastros do Núcleo 7","Novo cliente"],"cartao":["Abrir workspace","Nova gravação","Editar cliente","Fixar no topo","Desativar cliente","Excluir cliente"],"listaVis":["Puxar cadastros do Núcleo 7","Novo cliente"],"abas":["Visão geral","Cadastro","Editorial","Gravações","Roteiros","Vídeos","Design","Ideias","Projetos","Inteligência","Arquivados"],"acoes":["Ver como cliente","Nova gravação","Resumo do mês","⋯","Nova gravação","Novo projeto avulso","Resumo do mês","Editar cliente","Visualizar como cliente","Desativar cliente","Excluir cliente"],"geral":["vg-numeros","vg-atalhos","vg-planos","cartao vazio vg-vazio","cli-oportunidades"],"blocos":["cliente","obs","pacote","equipe","marca","fixa"],"n7":true,"prog":["Cliente","Marca","Serviços contratados","Equipe","Observações"]};

/* ------------------------------------------------------------ d. B7 admin: as mesmas abas e botões de antes */
{ CLI = CLIENTE; CAD = cadVazio();
  const { ctx, pg, erros } = await abrir({ sessao: SESSOES.admin, agencia: B7AG });
  const t = await telaCliente(pg);
  for (const k of Object.keys(ANTES_CLI)) ok(igual(t[k], ANTES_CLI[k]), 'B7 admin: ' + k + ' igual a antes (' + JSON.stringify(t[k]) + ')');
  ok(!(await temNovidadeClientes(pg)), 'B7 admin: a novidade da 5.25.0 (só da parceira) não aparece');
  /* fix 1 (M-3): para a B7 o cadastro manda tudo, o Novo cliente tem 5 etapas e a atividade sem cliente é gravada */
  pedidos = []; rest = [];
  await pg.evaluate(() => B7.DB.salvarCadastro('c1', { pacote: { pacote_id: 'p1' }, interno: { cidade: 'X', n7_cliente_id: 'n' } }));
  ok(igual(pedidos.filter(p => p[0] === 'cliente_cadastro_salvar').pop()[1].p_dados, { pacote: { pacote_id: 'p1' }, interno: { cidade: 'X', n7_cliente_id: 'n' } }), 'B7 admin: salvarCadastro manda pacote e n7_cliente_id como antes');
  await ir(pg, '#/clientes', '.clx-card');
  await pg.click('[data-novo-cliente]'); await pg.waitForSelector('.cd-janela #cd-nome', { timeout: 4000 }).catch(() => null);
  ok((await todos(pg, '.cd-passos li b')).join('|') === 'Cliente|Marca|Serviços contratados|Equipe|Observações', 'B7 admin: Novo cliente com as 5 etapas');
  await pg.keyboard.press('Escape'); await pg.waitForTimeout(400);
  await pg.evaluate(() => B7.DB.registrar({ tipo: 'lixeira', entidade: 'clientes', id: 'c1', texto: 'x' })); await pg.waitForTimeout(300);
  ok(rest.some(r => r[1] === '/rest/v1/atividades'), 'B7 admin: atividade sem cliente continua sendo gravada');
  ok(await lixeirasNovidade(pg) > 0, 'B7 admin: a lixeira das novidades continua');
  ok(/Encerrou o contrato com a B7\./.test(await textoDesativar(pg)), 'B7 admin: o desativar fala da B7 como antes');
  ok(await manterPush(pg) === 1, 'B7 admin: B7.Push.manter continua rodando');
  await secoesCfg(pg, 'notificacoes'); await pg.waitForSelector('#pf-testar-notif', { timeout: 6000 }).catch(() => null);
  ok(await pg.$eval('#pf-testar-notif', e => e.offsetParent !== null).catch(() => false), 'B7 admin: o teste de push continua nas notificações');
  ok(erros.length === 0, 'B7 admin: sem erro de JavaScript no módulo Clientes');
  await ctx.close(); }

/* ------------------------------------------------------------ a. parceira com Clientes */
{ CLI = CLIENTE; CAD = cadVazio(); pedidos = []; rest = [];
  const { ctx, pg, erros } = await abrir({ sessao: sessaoParc, agencia: Object.assign({}, PARC, { modulos: ['clientes'] }) });
  ok((await itensMenu(pg)).includes('clientes'), 'parceira com Clientes: Clientes no menu');
  ok(await pg.evaluate(() => B7.Perm.podeRota('cliente') && !B7.Perm.podeRota('gravacao') && !B7.Perm.podeRota('projetos')), 'parceira com Clientes: abre o cliente; gravação e projetos fechados');
  const t = await telaCliente(pg);
  await ir(pg, '#/clientes', '.clx-card');
  ok(!(await pg.$('[data-n7-todos]')) && t.listaVis.includes('Novo cliente'), '#/clientes sem "Puxar do Núcleo 7", com "Novo cliente" (' + t.listaVis.join(',') + ')');
  ok((await visiveis(pg, '[data-nova-gravacao]')).length === 0 && await pg.evaluate(() => document.body.classList.contains('sem-gravacao-criar') && !B7.Perm.pode('gravacao.criar')),
    '#/clientes sem "Nova gravação" (a ação gravacao.criar fica fechada e o botão some)');
  ok(igual(t.abas, ['Visão geral', 'Cadastro']), '#/cliente/<id> só com as abas Visão geral e Cadastro (' + t.abas.join(',') + ')');
  await ir(pg, '#/cliente/c1', '.cli-secoes');
  ok(!t.acoes.some(a => /Novo projeto|Resumo do mês|Puxar/.test(a)) && (await visiveis(pg, '[data-nova-gravacao]')).length === 0,
    'cliente: sem Nova gravação, Novo projeto e Resumo do mês (' + t.acoes.join(',') + ')');
  ok(!t.geral.some(c => /vg-numeros|vg-planos|vg-colunas|vg-vazio|cli-oportunidades|cli-projetos/.test(c)), 'visão geral só com os blocos de Clientes (' + t.geral.join(',') + ')');
  ok(!t.blocos.includes('pacote') && !t.blocos.includes('fixa') && !t.n7 && !t.prog.includes('Serviços contratados'),
    'cadastro sem Serviços contratados, gravação fixa e Núcleo 7 (' + t.blocos.join(',') + ' | ' + t.prog.join(',') + ')');
  /* salvar um bloco não manda as chaves que o banco recusa à parceira */
  await ir(pg, '#/cliente/c1/cadastro', '.cd-ficha');
  await pg.click('.cd-b-cliente [data-cd-editar="cliente"]'); await pg.waitForSelector('#cd-cidade', { timeout: 4000 }).catch(() => null);
  await pg.fill('#cd-cidade', 'Salvador - BA'); await pg.click('[data-cd-salvar]'); await pg.waitForTimeout(800);
  const sv = pedidos.filter(p => p[0] === 'cliente_cadastro_salvar').map(p => p[1].p_dados);
  const chaves = JSON.stringify(sv);
  ok(sv.length === 1 && sv[0].interno && sv[0].interno.cidade === 'Salvador - BA' && !/"pacote|"pacote_id|"logo_n7|"n7_cliente_id/.test(chaves), 'salvar o cadastro sem pacote, pacote_id, logo_n7 e n7_cliente_id (' + chaves + ')');
  ok(await pg.evaluate(() => { const x = { pacote: { pacote_id: 'p1' }, pacote_id: 'p1', logo_n7: 'u', n7_cliente_id: 'n', interno: { cidade: 'X', n7_cliente_id: 'n', pacote_id: 'p', logo_n7: 'u' }, marca: { link: '' } };
    return B7.DB.salvarCadastro('c1', x).then(() => true); }) && (() => { const d = pedidos.filter(p => p[0] === 'cliente_cadastro_salvar').pop()[1].p_dados;
    return igual(d, { interno: { cidade: 'X' }, marca: { link: '' } }); })(), 'B7.DB.salvarCadastro tira as chaves recusadas (em cima e dentro de interno)');
  /* seções dos outros módulos, digitadas à mão, caem na visão geral */
  for (const s of ['ideias', 'linhas', 'inteligencia', 'projetos', 'gravacoes']) {
    await ir(pg, '#/cliente/c1/' + s, '.cli-secoes');
    ok((await pg.evaluate(() => location.hash)) === '#/cliente/c1', '#/cliente/<id>/' + s + ' volta para a visão geral');
  }
  /* Novo cliente: sem a etapa Serviços contratados */
  await ir(pg, '#/clientes', '.clx-card');
  await pg.click('[data-novo-cliente]'); await pg.waitForSelector('.cd-janela #cd-nome', { timeout: 4000 }).catch(() => null);
  ok((await todos(pg, '.cd-passos li b')).join('|') === 'Cliente|Marca|Equipe|Observações', 'Novo cliente: etapas sem Serviços contratados');
  await pg.keyboard.press('Escape'); await pg.waitForTimeout(400);
  /* atividade sem cliente: a camada recusa à parceira, a tela nem tenta */
  rest = [];
  await pg.evaluate(() => B7.DB.registrar({ tipo: 'lixeira', entidade: 'clientes', id: 'c1', texto: 'x' })); await pg.waitForTimeout(300);
  ok(!rest.some(r => r[1] === '/rest/v1/atividades'), 'atividade sem cliente não é gravada para a parceira');
  await pg.evaluate(() => B7.DB.registrar({ tipo: 'editar', entidade: 'cliente', id: 'c1', cliente: 'c1', texto: 'x' })); await pg.waitForTimeout(300);
  ok(rest.some(r => r[1] === '/rest/v1/atividades'), 'atividade com cliente continua sendo gravada');
  ok(await temNovidadeClientes(pg), 'parceira com Clientes: a novidade "Clientes liberado para a sua agência" aparece');
  ok(await lixeirasNovidade(pg) === 0, 'parceira: sem a lixeira das novidades (vale para a B7 inteira)');
  const dt = await textoDesativar(pg);
  ok(/Contrato cancelado/.test(dt) && !/B7|Operações/.test(dt), 'parceira: o desativar não fala da B7 nem de Operações (' + dt.slice(0, 200) + ')');
  ok(await manterPush(pg) === 0, 'parceira: B7.Push.manter não roda (push fechado nesta etapa)');
  await secoesCfg(pg, 'notificacoes'); await pg.waitForSelector('#pf-resumo', { timeout: 6000 }).catch(() => null);
  ok(!(await pg.$eval('#pf-testar-notif', e => e.offsetParent !== null).catch(() => false)) && !(await pg.$eval('[data-opcao="push"]', e => e.offsetParent !== null).catch(() => false)),
    'parceira: sem push e sem teste de push nas notificações');
  ok(erros.length === 0 && await pg.evaluate(() => window.__saiu) === 0, 'parceira com Clientes: sem erro de JavaScript e logada');
  await print(pg, 'agencias-parceira-clientes');
  await ctx.close(); }

/* ------------------------------------------------------------ fix 1 (M-4/M-1): a camada recusa (42501) o que não foi liberado */
{ CLI = CLIENTE; CAD = cadVazio(); pedidos = [];
  const negar = ['limite_admin', 'novidades_ocultar', 'cliente_cadastro_pessoas', 'super_pedir', 'gravacao_fixa_do_cliente', 'demandas_lixeira',
    '/rest/v1/gravacoes_resumo', '/rest/v1/roteiros', '/rest/v1/linhas_editoriais', '/rest/v1/status_semanais', '/rest/v1/pacotes_producao', '/rest/v1/servico_historico'];
  const { ctx, pg, erros } = await abrir({ sessao: sessaoParc, agencia: Object.assign({}, PARC, { modulos: ['clientes'] }), negar });
  await telaCliente(pg);
  await ir(pg, '#/cliente/c1/cadastro', '.cd-ficha');
  await pg.click('.cd-b-equipe [data-cd-editar="equipe"]'); await pg.waitForTimeout(600);
  ok(!!(await pg.$('#cd-eq-coordenador')), 'equipe do cadastro abre mesmo com cliente_cadastro_pessoas recusado');
  await pg.click('[data-cd-cancelar]').catch(() => null);
  await ir(pg, '#/clientes', '.clx-card');
  await pg.$eval('.clx-card [data-excluir-cli]', b => b.click()); await pg.waitForTimeout(800);
  ok(/Excluir Clínica Teste/.test(await texto(pg, '.fundo-modal:last-of-type')) && !pedidos.some(p => p[0] === 'limite_admin'), 'excluir cliente: a parceira não consulta limite_admin e a confirmação abre');
  await pg.keyboard.press('Escape'); await pg.waitForTimeout(300);
  await pg.evaluate(() => B7.DB.rpc('novidades_ocultar', { p_ids: [] }).catch(() => null));
  await textoDesativar(pg);
  ok(erros.length === 0 && await pg.evaluate(() => window.__saiu) === 0 && await pg.evaluate(() => !!B7.Auth.usuario()), 'com 42501 nas telas de Clientes: sem erro de JavaScript e logada');
  await ctx.close(); }

/* ------------------------------------------------------------ b. parceira sem Clientes */
{ CLI = CLIENTE; CAD = cadVazio();
  const { ctx, pg, erros } = await abrir({ sessao: sessaoParc, agencia: PARC });
  await ir(pg, '#/cliente/c1'); await pg.waitForTimeout(600);
  ok((await pg.evaluate(() => location.hash)) === '#/config?s=conta', 'parceira sem Clientes: #/cliente/<id> redireciona para a casa (' + await pg.evaluate(() => location.hash) + ')');
  ok(!(await temNovidadeClientes(pg)), 'parceira sem Clientes: a novidade da 5.25.0 não aparece');
  ok(erros.length === 0, 'sem erro de JavaScript');
  await ctx.close(); }

/* ------------------------------------------------------------ c. portal de cliente da parceira */
const sessaoPortal = { id: 'pc1', username: 'dona', nome: 'Dona Teste', papel: 'cliente', estado: 'ativa', eh_admin: false, superadmin: null,
  empresas: [{ id: 'c1', nome: 'Clínica Teste', papel: 'dono', servico: 'ativo' }], funcao: null, funcoes_extra: [], modulos: [], niveis: null, acoes: null, preferencias: {} };
async function portal(agencia) {
  CLI = CLIENTE; CAD = cadVazio(); pedidos = []; lidos = [];
  const r = await abrir({ sessao: sessaoPortal, agencia });
  r.boas = await r.pg.evaluate(async () => { try { localStorage.removeItem('b7-portal-boasvindas-pc1'); } catch (e) {} B7.PortalEquipe.boasVindas(); await new Promise(x => setTimeout(x, 300));
    const l = [...document.querySelectorAll('.pt-bv li b')].map(e => e.textContent); document.querySelectorAll('.fundo-modal').forEach(e => e.remove()); return l; });
  await r.pg.evaluate(() => { try { localStorage.setItem('b7-portal-boasvindas-pc1', '1'); } catch (e) {} B7.Portal.montarLayout(); });
  await ir(r.pg, '#/perfil'); await ir(r.pg, '#/', '.nav [data-ir]'); await r.pg.waitForTimeout(800);
  r.nav = await todos(r.pg, '.nav [data-ir] span');
  r.barra = await todos(r.pg, '#pt-barra a span');
  r.conta = await contaItens(r.pg);
  r.rpcs = pedidos.map(p => p[0]).concat(lidos);
  return r;
}
let rpcsB7 = [];
/* o portal da B7 continua com Pedidos e Suporte */
{ const { ctx, pg, erros, nav: itens, conta, barra, boas } = await portal(B7AG);
  ok(igual(barra, ['Início', 'Aprovar', 'Linha', 'Gravações']) && igual(boas, ['Aprovações', 'Calendário', 'Pedidos', 'Linha editorial e produção', 'Gravações', 'Equipe', 'Suporte']),
    'portal da B7: barra do celular e boas-vindas como antes (' + barra.join(',') + ' | ' + boas.join(',') + ')');
  await ir(pg, '#/perfil'); await pg.waitForTimeout(600); rpcsB7 = pedidos.map(p => p[0]).concat(lidos);
  ok(itens.includes('Pedidos') && itens.includes('Suporte') && itens.includes('Equipe') && conta.includes('suporte'), 'portal da B7: Pedidos, Suporte e Equipe como antes (' + itens.join(',') + ')');
  ok(erros.length === 0, 'portal da B7: sem erro de JavaScript');
  await ctx.close(); }
/* fix 1 (I-1): fechado por padrão — o portal da parceira só mostra o que a agência tem liberado */
const SEC_FECHADAS = ['aprovacoes', 'meu-calendario', 'minha-linha', 'minha-producao', 'minhas-gravacoes', 'meus-status', 'historico'];
{ const { ctx, pg, erros, nav: itens, barra, boas, rpcs } = await portal(Object.assign({}, PARC, { modulos: ['clientes'] }));
  ok(igual(itens, ['Início', 'Equipe', 'Meu perfil']), 'portal da parceira só com Clientes: menu Início, Equipe e Meu perfil (' + itens.join(',') + ')');
  ok(igual(barra, ['Início']), 'portal da parceira: a barra do celular só com Início (' + barra.join(',') + ')');
  ok(igual(boas, ['Equipe']), 'portal da parceira: as boas-vindas só falam do que existe (' + boas.join(',') + ')');
  ok(!rpcs.some(f => /aprovacoes_painel|portal_producao|portal_gravacoes|portal_status|linhas_editoriais/.test(f)), 'portal da parceira: a casa não busca aprovações, produção, gravações, status nem linha (' + [...new Set(rpcs)].join(',') + ')');
  ok(!(await pg.$('#ph-atencao')) && !(await pg.$('.ph-duplo > *')), 'portal da parceira: a casa sem os blocos de aprovação, linha, gravação e status');
  for (const r of SEC_FECHADAS) { await ir(pg, '#/' + r); await pg.waitForTimeout(300);
    ok((await pg.evaluate(() => location.hash)) === '#/', 'portal da parceira: #/' + r + ' volta para o início'); }
  ok(erros.length === 0, 'portal da parceira só com Clientes: sem erro de JavaScript');
  await ctx.close(); }
{ const { ctx, pg, erros, nav: itens, barra, boas, rpcs } = await portal(Object.assign({}, PARC, { modulos: ['clientes', 'aprovacoes'] }));
  ok(igual(itens, ['Início', 'Aprovações', 'Histórico', 'Equipe', 'Meu perfil']) && igual(barra, ['Início', 'Aprovar']) && igual(boas, ['Aprovações', 'Equipe']),
    'portal da parceira com Aprovações: a seção aparece (' + itens.join(',') + ' | ' + barra.join(',') + ' | ' + boas.join(',') + ')');
  ok(rpcs.some(f => /aprovacoes_painel/.test(f)) && !!(await pg.$('#ph-atencao')), 'portal da parceira com Aprovações: a casa mostra o que espera aprovação');
  await ir(pg, '#/aprovacoes'); await pg.waitForTimeout(400);
  ok((await pg.evaluate(() => location.hash)) === '#/aprovacoes', 'portal da parceira com Aprovações: #/aprovacoes abre');
  ok(erros.length === 0, 'portal da parceira com Aprovações: sem erro de JavaScript');
  await ctx.close(); }
/* prévia do administrador da parceira: o mesmo filtro */
{ CLI = CLIENTE; CAD = cadVazio();
  const { ctx, pg, erros } = await abrir({ sessao: sessaoParc, agencia: Object.assign({}, PARC, { modulos: ['clientes'] }) });
  await ir(pg, '#/previa/c1', '#pt-barra'); await pg.waitForTimeout(600);
  const itens = await todos(pg, '.nav [data-ir] span');
  ok(!itens.some(x => ['Aprovações', 'Calendário', 'Pedidos', 'Linha Editorial', 'Produção', 'Gravações', 'Status Semanal', 'Histórico', 'Suporte'].includes(x)) && itens.includes('Início'),
    'prévia da parceira: o menu só com o que a agência tem (' + itens.join(',') + ')');
  ok(erros.length === 0, 'prévia da parceira: sem erro de JavaScript');
  await ctx.close(); }
{ const { ctx, pg, erros, nav: itens, conta, rpcs } = await portal(Object.assign({}, PARC, { modulos: ['clientes'] }));
  ok(itens.includes('Equipe') && !itens.some(x => ['Pedidos', 'Suporte'].includes(x)), 'portal da parceira: Equipe presente; sem Pedidos e Suporte (' + itens.join(',') + ')');
  ok(!conta.includes('suporte'), 'portal da parceira: sem Suporte no menu da conta (' + conta.join(',') + ')');
  ok(rpcsB7.some(f => /satisfacao_pendente/.test(f)) && rpcsB7.some(f => /b7_recados/.test(f)) && rpcsB7.some(f => /meu_email_resumo/.test(f)), 'portal da B7: busca satisfação, recados e resumo por e-mail (' + [...new Set(rpcsB7)].join(',') + ')');
  ok(!rpcs.some(f => /satisf|pesquisa|recado|email_resumo|comunic/i.test(f)), 'portal da parceira: não busca satisfação nem comunicação (' + [...new Set(rpcs)].join(',') + ')');
  ok(!(await pg.$('#ph-pesquisa > *')) && !(await pg.$('#ph-recados > *')), 'portal da parceira: sem pesquisa de satisfação e sem recados na casa');
  await ir(pg, '#/perfil'); await pg.waitForTimeout(600);
  ok(!(await pg.$('#pt-resumo-email > *')), 'portal da parceira: sem o resumo por e-mail no perfil');
  for (const r of ['pedidos', 'suporte']) { await ir(pg, '#/' + r); await pg.waitForTimeout(400);
    ok((await pg.evaluate(() => location.hash)) === '#/', 'portal da parceira: #/' + r + ' volta para o início'); }
  ok(erros.length === 0, 'portal da parceira: sem erro de JavaScript');
  await print(pg, 'agencias-portal-parceira');
  await ctx.close(); }
CLI = null;

await nav.close(); srv.close();
if (falhas) process.exit(1);
console.log('Agências parceiras (tela): ok');
