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
async function abrir({ sessao, agencia, recusar = false, larg = 1360, alt = 900 }) {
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
      if (recusar && ['sistema_avisos', 'textos_padrao', 'minhas_acoes', 'agencias_listar'].includes(f)) return negado();
      if (f === 'agencias_listar') return json(AGS);
      if (f === 'agencia_salvar') {
        let id = corpo.p_id;
        if (!id) { id = 'ag' + (AGS.length + 1); AGS.push({ id, nome: corpo.p_nome, ativa: corpo.p_ativa !== false, modulos: corpo.p_modulos || [], recursos: {}, criada_em: '2026-12-03T12:00:00Z', usuarios: 0, clientes: 0, conteudos: 0 }); }
        else { const a = AGS.find(x => x.id === id); Object.assign(a, { nome: corpo.p_nome, modulos: corpo.p_modulos || [] }); if (corpo.p_ativa !== null && corpo.p_ativa !== undefined) a.ativa = corpo.p_ativa; }
        return json(id);
      }
      if (f === 'sou_financeiro') return json(false);
      return json(null);
    }
    if (url.pathname === '/rest/v1/minha_sessao') return json([sessao]);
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
  await pg.$eval('.tp-conta', b => b.click()).catch(() => null); await pg.waitForSelector('[data-conta]', { timeout: 4000 }).catch(() => null);
  const l = await pg.$$eval('[data-conta]', l => l.map(e => e.dataset.conta).filter(Boolean));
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
  ok(await pg.evaluate(() => ['', 'tv', 'arquivados', 'diaria', 'previa', 'pedidos', 'gestao', 'super'].every(r => !B7.Perm.podeRota(r)) &&
    ['config', 'usuarios', 'suporte', 'conversa', 'cliente', 'ajuda'].every(r => B7.Perm.podeRota(r))), 'rotas da agência inteira fechadas; equipe, suporte e conversas abertas');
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

await nav.close(); srv.close();
if (falhas) process.exit(1);
console.log('Agências parceiras (tela): ok');
