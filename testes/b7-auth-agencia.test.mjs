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
ok(!!ag && /\.eq\('agencia_id', agId\)/.test(ag.corpo) && /encerrarSessoes\(ids\)/.test(ag.corpo) && /seguranca_aparelhos/.test(ag.corpo), 'agencia_derrubar: derruba as sessões dos perfis da agência');

// ---- fix round 1
/* super_*: toda escrita cujo alvo vem do corpo passa antes por recusaCruzada (ou pelo filtro só-B7) */
const ESCRITA = /\.update\(|signOut\(|deleteUser\(|DF\.transferir(Iniciar|Confirmar)\(/;
const subSuper = B.filter((b) => /acao === 'super_/.test(b.cab) && /corpo\.(perfil_id|para)|DF\.transferirConfirmar/.test(b.corpo) && ESCRITA.test(b.corpo));
ok(subSuper.length >= 4, 'super_*: blocos com alvo do corpo encontrados (' + subSuper.length + ')');
for (const b of subSuper) {
  const iW = b.corpo.search(ESCRITA);
  const iG = Math.min(...[b.corpo.indexOf('recusaCruzada('), b.corpo.indexOf(".eq('agencia_id', AGENCIA_B7)")].filter((i) => i >= 0));
  ok(Number.isFinite(iG) && iG < iW, 'super_*: agência do alvo conferida antes da escrita (' + b.cab.trim().slice(0, 60) + ')');
}
const tc = corpoDe('super_transferir_confirmar');
ok(/finalidade', 'transferir_supremo'/.test(tc) && tc.indexOf('recusaCruzada(AGENCIA_B7') < tc.indexOf('DF.transferirConfirmar'), 'super_transferir_confirmar: alvo guardado conferido antes de concluir');
/* ordem em cliente_* e seg_resetar */
const dono = B.find((b) => b.cab.trim() === 'ACOES_DONO.includes(acao)')?.corpo || '';
const cn = dono.indexOf("acao === 'cliente_nova_senha' || acao === 'cliente_remover'");
ok(cn > 0 && /recusaCruzada\(autorAg, cli\.agencia_id\) \|\| recusaCruzada\(autorAg, await agenciaDe\(sb, perfilId\)\)/.test(dono), 'cliente_nova_senha/remover: empresa e pessoa da agência do autor');
ok(cn > 0 && cn < dono.indexOf('updateUserById(perfilId') && cn < dono.indexOf("from('perfil_clientes').delete()"), 'cliente_*: recusa antes de qualquer escrita');
const cc = blocoDe('cliente_convidar')[0]?.corpo || '';
ok(cc.indexOf('recusaCruzada(') >= 0 && cc.indexOf('recusaCruzada(') < cc.indexOf('criarConta('), 'cliente_convidar: recusa antes de criar a conta');
/* etapa 3 (zzz406): na Equipe da empresa, o teste de agência vem antes de tudo; empresa inexistente dá a MESMA recusa 403
   (o corpo não diz se o id existe em outra agência) e o "Empresa não encontrada" só sai depois, também 403 */
const iAgEmp = dono.indexOf('recusaCruzada(autorAg, cli ? cli.agencia_id : null)');
const iNaoAchou = dono.indexOf("'Empresa não encontrada.'");
ok(iAgEmp > 0 && iNaoAchou > iAgEmp, 'equipe da empresa: "Empresa não encontrada" depois do teste de agência');
ok(/if \(!cli\) return json\(\{ erro: 'Empresa não encontrada\.' \}, 403\);/.test(dono) && !/Empresa não encontrada\.' \}, 404/.test(src),
  'equipe da empresa: "Empresa não encontrada" com a mesma resposta 403');
ok(iAgEmp > 0 && iAgEmp < dono.indexOf("from('perfil_clientes')") && iAgEmp < dono.indexOf('const avisarB7'),
  'equipe da empresa: teste de agência antes de ler vínculos e de avisar');
/* falha ao ler a empresa não vira "não existe": 503 como as outras leituras de agência; id fora do formato = não achou */
ok(/const \{ data: cli, error: erroCli \} = \/\^\[0-9a-f-\]\{36\}\$\/i\.test\(clientId\)/.test(dono),
  'equipe da empresa: id fora do formato não consulta (fica "não achou", 403)');
ok(/const recusaEmp = erroCli \? recusaCruzada\(AGENCIA_DESCONHECIDA, AGENCIA_DESCONHECIDA\) : recusaCruzada\(autorAg, cli \? cli\.agencia_id : null\);/.test(dono),
  'equipe da empresa: erro ao ler a empresa = 503 (agência não confirmada), não 403');
/* _cliente_avisar_b7 avisa os eh_admin da agência do cliente (zzz406): a edge só passa o cliente */
const av = dono.slice(dono.indexOf('const avisarB7'), dono.indexOf('const PAPEL_NOME'));
ok(/sb\.rpc\('_cliente_avisar_b7', \{ p_client: clientId, /.test(av) && !/eh_admin|agencia_id/.test(av),
  'avisarB7: a RPC acha a agência do cliente pelo p_client (sem lista de admins na edge)');
const sa = B.find((b) => b.cab.includes('DF.ACOES_SEG_ADMIN.includes(acao)'))?.corpo || '';
const iSR = sa.indexOf("if (acao === 'seg_resetar') {");
ok(iSR > 0 && iSR < sa.indexOf('nivelSuper(') && iSR < sa.indexOf('DF.acaoAdmin('), 'seg_resetar: recusa antes da checagem de super e do reset');
/* caminho autenticado: agência suspensa barrada logo depois do autorAg */
const iAut = src.indexOf('const autorAg = await agenciaDe(sb, autor.id)');
const iSusp = src.indexOf('agenciaSuspensa(admin(), autor.id, autorAg)');
ok(iSusp > iAut && iSusp < src.indexOf("if (acao === 'meu_avatar') {"), 'sessão de agência suspensa barrada antes de qualquer ação autenticada');
ok(!/agenciaDe\(/.test(src.slice(iAut + 'const autorAg = await agenciaDe(sb, autor.id)'.length, iSusp)), 'a suspensão reusa o autorAg (uma leitura de perfis só)');
const fnSusp = src.slice(src.indexOf('async function agenciaSuspensa('), src.indexOf('async function auditar('));
ok(/agLida === undefined \? await agenciaDe\(sb, perfilId\) : agLida/.test(fnSusp) && /recusaSuspensa\(ag, ativa\)/.test(fnSusp),
  'agenciaSuspensa: usa a agência já lida e continua fechando (503) quando ela é desconhecida');
/* fix round 3: TODO ramo que chama quemChamou confere a suspensão logo depois (service role) */
const chamadasQC = [...src.matchAll(/const (\w+) = await quemChamou\(req\);/g)];
ok(chamadasQC.length >= 4, 'ramos com quemChamou encontrados (' + chamadasQC.length + ')');
for (const m of chamadasQC) {
  const depois = src.slice(m.index, m.index + 700);
  const re = new RegExp('agenciaSuspensa\\(admin\\(\\), ' + m[1] + '\\.id(, \\w+Ag)?\\)');
  ok(re.test(depois), 'suspensão conferida depois de quemChamou (' + m[1] + ' @' + src.slice(0, m.index).split('\n').length + ')');
}
ok((src.match(/if \(acao === 'meu_perfil'\) \{/g) || []).length === 1, 'meu_perfil: um ramo só (o duplicado morto saiu)');
/* login: só a sessão nova cai (local, pelo token), nunca signOut global pelo id */
ok(/signOut\(sessao\.session\.access_token, 'local'\)/.test(lg) && !/signOut\(perfil\.perfil_id/.test(lg), 'login: recusa derruba só a sessão nova');
const l2 = blocoDe('login_2fa')[0]?.corpo || '';
ok(/erroDes \|\| !des \? recusaCruzada\(AGENCIA_DESCONHECIDA/.test(l2), 'login_2fa*: falha ao ler o desafio fecha com 503');
ok(!!ag && /limiteParaAgencia\(autorAg, await limiteDe\(sb, autor\.id, 'acessos'\)/.test(ag.corpo) && ag.corpo.indexOf("'acessos'") < ag.corpo.indexOf('criarConta('), 'agencia_primeiro_admin: limite de acessos da B7 vale');

// ---- fix round 2: sessões encerradas de verdade (zzz403) e banimento na suspensão
const helper = src.slice(src.indexOf('async function encerrarSessoes('), src.indexOf('async function encerrarSessoes(') + 500);
ok(/admin\(\)\.rpc\('auth_encerrar_sessoes', \{ p_ids: ids \}\)/.test(helper), 'encerrarSessoes chama a RPC auth_encerrar_sessoes (cliente de serviço próprio)');
const argsSignOut = [...src.matchAll(/signOut\(([^,)]+)/g)].map((m) => m[1].trim());
ok(argsSignOut.every((a) => ['sessao.session.access_token', 'meuToken'].includes(a)), 'nenhum signOut( com id de perfil (só JWT): ' + argsSignOut.join(', '));
ok(/const meuToken = \(req\.headers\.get\('authorization'\)/.test(corpoDe('minha_senha') || src), 'minha_senha: others com o próprio JWT');
const dt = B.find((b) => b.cab.includes("acao === 'super_derrubar_todos' || acao === 'super_derrubar'"))?.corpo || '';
ok(/const n = await encerrarSessoes\(ids\)/.test(dt) && /contas: n/.test(dt), 'super_derrubar(_todos): usa a RPC e conta o que ela devolve');
ok(/acao === 'agencia_primeiro_admin' \|\| acao === 'agencia_derrubar' \|\| acao === 'agencia_religar'/.test(src) && /'agencia_derrubar', 'agencia_religar'\]/.test(src), 'agencia_religar: listada e no mesmo portão (admin pleno da B7)');
const dr = B.find((b) => b.cab.trim() === "acao === 'agencia_derrubar' || acao === 'agencia_religar'")?.corpo || '';
ok(/ban_duration: banir \? '876000h' : 'none'/.test(dr) && /const banir = acao === 'agencia_derrubar'/.test(dr), 'derrubar bane / religar tira o banimento de cada conta da agência');
ok(dr.indexOf('updateUserById(') < dr.indexOf('encerrarSessoes(ids)'), 'derrubar: bane antes de apagar as sessões');
ok(/validarAgenciaAlvo\(agencia, acao !== 'agencia_derrubar'\)/.test(src), 'religar e primeiro admin exigem agência ativa; derrubar não');
ok(!/user_banned/.test(lg) && /if \(error \|\| !sessao\.session\) \{[\s\S]{0,300}registrarFalha\(chave\);\s*return json\(\{ erro: ACESSO_NEGADO \}, 401\)/.test(lg), 'login de conta banida: resposta genérica e conta a falha');
ok(/const suspensa = await agenciaSuspensa\(admin\(\), perfil\.perfil_id\)/.test(lg), 'login: suspensão lida com o service role (o sb fala como a pessoa depois do signIn)');

// ---- revisão final (M1): ações da Equipe do portal feitas por gente de parceira não vão para a auditoria da B7
for (const acao of ['cliente_convidar', 'cliente_nova_senha', 'cliente_remover']) {
  const re = new RegExp("await auditar\\(sb, autor, '" + acao + "'", 'g');
  const todas = [...dono.matchAll(re)];
  const guardadas = [...dono.matchAll(new RegExp("if \\(autorAg === AGENCIA_B7\\) await auditar\\(sb, autor, '" + acao + "'", 'g'))];
  ok(todas.length === 1 && guardadas.length === 1, acao + ': auditoria só quando o autor é da B7');
}

if (falhas) { console.log('\n' + falhas + ' falha(s)'); process.exit(1); }
console.log('\nOK');
