/* Etapa 1 (agências parceiras): as funções que a parceira não usa recusam com 403.
   Rodar com: node --experimental-strip-types --no-warnings testes/agencia-funcoes.test.mjs */
globalThis.Deno = { env: { get: () => undefined } }; // cors.ts lê secrets via Deno.env
const { AGENCIA_B7, AGENCIA_DESCONHECIDA, agenciaDe, recusaParceira, mesmaAgencia, ehB7, recusaCruzada, limiteParaAgencia,
  recusaSuspensa, podeGerenciarAgencias, validarAgenciaAlvo, recusaVinculos } = await import('../supabase/functions/_shared/agencia.ts');

let falhas = 0;
const ok = (c, m) => { console.log((c ? '✓ ' : '✗ ') + m); if (!c) falhas++; };

ok(AGENCIA_B7 === '00000000-0000-0000-0000-0000000000b7', 'id da B7');
ok(recusaParceira(AGENCIA_B7) === null, 'B7 passa');
ok(recusaParceira(null) === null, 'perfil sem coluna ainda (null) passa');
const r = recusaParceira('outra');
ok(r instanceof Response && r.status === 403, 'parceira recebe 403');
const corpo = r ? await r.json() : {};
ok(corpo.ok === false && corpo.categoria === 'agencia' && corpo.erro === 'Recurso não liberado para a sua agência.', 'corpo com categoria agencia e mensagem');
ok(!!(r && r.headers.get('Access-Control-Allow-Origin')), 'header CORS presente');
const d = recusaParceira(AGENCIA_DESCONHECIDA);
ok(d instanceof Response && d.status === 503, 'agência desconhecida recebe 503');
const corpoD = d ? await d.json() : {};
ok(corpoD.ok === false && corpoD.categoria === 'agencia' && corpoD.erro === 'Não foi possível confirmar a sua agência. Tente de novo.', 'corpo do 503');
ok(!!(d && d.headers.get('Access-Control-Allow-Origin')), 'header CORS no 503');

const fake = (res) => ({ from: (t) => ({ select: (c) => ({ eq: (k, v) => ({ maybeSingle: async () => { fake.visto = [t, c, k, v]; return res; } }) }) }) });
ok(await agenciaDe(fake({ data: { agencia_id: 'abc' }, error: null }), 'u1') === 'abc', 'agenciaDe devolve o valor lido');
ok(fake.visto.join('|') === 'perfis|agencia_id|id|u1', 'lê perfis.agencia_id pelo id');
// só coluna inexistente (antes da zzz396) dá null ("passa"); qualquer outra falha recusa (503)
ok(await agenciaDe(fake({ data: null, error: { code: '42703', message: 'column perfis.agencia_id does not exist' } }), 'u1') === null, 'coluna ausente (42703) => null');
ok(await agenciaDe(fake({ data: null, error: { message: 'column perfis.agencia_id does not exist' } }), 'u1') === null, 'coluna ausente (só mensagem) => null');
ok(await agenciaDe(fake({ data: null, error: { code: 'PGRST204', message: "Could not find the 'agencia_id' column of 'perfis' in the schema cache" } }), 'u1') === null, 'coluna ausente (PGRST204) => null');
ok(await agenciaDe(fake({ data: null, error: { code: '57014', message: 'canceling statement due to statement timeout' } }), 'u1') === AGENCIA_DESCONHECIDA, 'outro erro => desconhecida');
ok(await agenciaDe(fake({ data: null, error: { code: '42501', message: 'permission denied for table perfis' } }), 'u1') === AGENCIA_DESCONHECIDA, 'permissão negada => desconhecida');
ok(await agenciaDe(fake({ data: null, error: null }), 'u1') === AGENCIA_DESCONHECIDA, 'sem perfil => desconhecida');
ok(await agenciaDe(fake({ data: { agencia_id: null }, error: null }), 'u1') === AGENCIA_DESCONHECIDA, 'agencia_id vazio => desconhecida');
ok(await agenciaDe({ from: () => { throw new Error('x'); } }, 'u1') === AGENCIA_DESCONHECIDA, 'exceção => desconhecida');
ok(recusaParceira(await agenciaDe(fake({ data: null, error: null }), 'u1'))?.status === 503, 'chamada como nas funções: sem perfil => 503');

// regras puras de agência (etapa 2)
const PA = 'parceira-a', PB = 'parceira-b';
ok(mesmaAgencia(AGENCIA_B7, AGENCIA_B7) === true, 'mesmaAgencia: B7 x B7');
ok(mesmaAgencia(PA, PA) === true, 'mesmaAgencia: parceira A x A');
ok(mesmaAgencia(PA, PB) === false, 'mesmaAgencia: A x B falso');
ok(mesmaAgencia(PA, AGENCIA_B7) === false, 'mesmaAgencia: parceira x B7 falso');
ok(mesmaAgencia(null, null) === false, 'mesmaAgencia: null x null falso');
ok(mesmaAgencia(null, PA) === false && mesmaAgencia(PA, null) === false, 'mesmaAgencia: um nulo falso');
ok(ehB7(AGENCIA_B7) === true && ehB7(PA) === false && ehB7(null) === false, 'ehB7');
ok(recusaCruzada(PA, PA) === null && recusaCruzada(AGENCIA_B7, AGENCIA_B7) === null, 'recusaCruzada: mesma agência passa');
for (const [a, b, n] of [[PA, PB, 'A x B'], [PA, AGENCIA_B7, 'parceira x B7'], [AGENCIA_B7, PA, 'B7 x parceira'], [null, null, 'nulos'], [PA, null, 'alvo nulo']]) {
  const rc = recusaCruzada(a, b);
  const cc = rc ? await rc.json() : {};
  ok(rc instanceof Response && rc.status === 403 && cc.ok === false && cc.categoria === 'agencia' && cc.erro === 'Recurso não liberado para a sua agência.' && !!rc.headers.get('Access-Control-Allow-Origin'), 'recusaCruzada 403 (' + n + ')');
}
ok(mesmaAgencia(AGENCIA_DESCONHECIDA, AGENCIA_DESCONHECIDA) === false, 'mesmaAgencia: ? x ? falso');
ok(mesmaAgencia(AGENCIA_DESCONHECIDA, AGENCIA_B7) === false, 'mesmaAgencia: ? x B7 falso');
for (const [a, b, n2] of [[AGENCIA_DESCONHECIDA, AGENCIA_DESCONHECIDA, '? x ?'], [AGENCIA_B7, AGENCIA_DESCONHECIDA, 'B7 x ?'], [AGENCIA_DESCONHECIDA, PA, '? x parceira']]) {
  const r5 = recusaCruzada(a, b);
  const c5 = r5 ? await r5.json() : {};
  ok(r5 instanceof Response && r5.status === 503 && c5.categoria === 'agencia' && c5.erro === 'Não foi possível confirmar a sua agência. Tente de novo.' && !!r5.headers.get('Access-Control-Allow-Origin'), 'recusaCruzada 503 (' + n2 + ')');
}
ok(recusaCruzada(AGENCIA_B7, PA)?.status === 403, 'recusaCruzada B7 x parceira 403');
for (const l of ['livre', 'aprovacao', 'bloqueado']) {
  ok(limiteParaAgencia(PA, l) === 'livre', 'limite parceira => livre (' + l + ')');
  ok(limiteParaAgencia(AGENCIA_B7, l) === l, 'limite B7 mantém (' + l + ')');
  ok(limiteParaAgencia(null, l) === l, 'limite agência nula mantém (' + l + ')');
  ok(limiteParaAgencia(AGENCIA_DESCONHECIDA, l) === l, 'limite agência desconhecida mantém (' + l + ')');
}

// b7-auth (tarefa 4): agência suspensa não entra
ok(recusaSuspensa(AGENCIA_B7, null) === null, 'suspensa: B7 passa sem ler agencias');
ok(recusaSuspensa(null, null) === null, 'suspensa: coluna ausente (null) passa');
ok(recusaSuspensa(PA, true) === null, 'suspensa: parceira ativa passa');
{
  const rs = recusaSuspensa(PA, false); const cs = rs ? await rs.json() : {};
  ok(rs instanceof Response && rs.status === 403 && cs.ok === false && cs.categoria === 'agencia_suspensa' && cs.erro === 'Esta agência está suspensa. Fale com a B7.' && !!rs.headers.get('Access-Control-Allow-Origin'), 'suspensa: parceira inativa 403 agencia_suspensa');
  ok(recusaSuspensa(AGENCIA_DESCONHECIDA, null)?.status === 503, 'suspensa: agência desconhecida 503');
  ok(recusaSuspensa(PA, null)?.status === 503, 'suspensa: não deu para ler agencias 503');
}
// b7-auth (tarefa 4): agencia_primeiro_admin / agencia_derrubar só para admin pleno da B7
const pleno = { papel: 'admin', eh_admin: true, financeiro: false };
ok(podeGerenciarAgencias(pleno, AGENCIA_B7) === true, 'gerenciar: admin pleno da B7 pode');
ok(podeGerenciarAgencias(pleno, PA) === false, 'gerenciar: admin de parceira não pode');
ok(podeGerenciarAgencias(pleno, AGENCIA_DESCONHECIDA) === false && podeGerenciarAgencias(pleno, null) === false, 'gerenciar: agência desconhecida/nula não pode');
ok(podeGerenciarAgencias({ ...pleno, financeiro: true }, AGENCIA_B7) === false, 'gerenciar: Financeiro da B7 não pode');
ok(podeGerenciarAgencias({ ...pleno, eh_admin: false }, AGENCIA_B7) === false, 'gerenciar: sem eh_admin não pode');
ok(podeGerenciarAgencias({ ...pleno, papel: 'coordenador' }, AGENCIA_B7) === false, 'gerenciar: não admin não pode');
ok(podeGerenciarAgencias(null, AGENCIA_B7) === false, 'gerenciar: sem autor não pode');
ok(validarAgenciaAlvo({ id: PA, ativa: true }, true) === null, 'alvo: parceira ativa ok');
ok(validarAgenciaAlvo(null, true)?.status === 404, 'alvo: inexistente 404');
ok(validarAgenciaAlvo({ id: AGENCIA_B7, ativa: true }, true)?.status === 400, 'alvo: B7 recusada (primeiro admin)');
ok(validarAgenciaAlvo({ id: AGENCIA_B7, ativa: true }, false)?.status === 400, 'alvo: B7 recusada (derrubar)');
ok(validarAgenciaAlvo({ id: PA, ativa: false }, true)?.status === 400, 'alvo: inativa recusada no primeiro admin');
ok(validarAgenciaAlvo({ id: PA, ativa: false }, false) === null, 'alvo: inativa aceita no derrubar (chamado ao suspender)');
// b7-auth (tarefa 4): vínculo com empresa só da própria agência (criar_usuario / alterar_conta)
ok(recusaVinculos(PA, [], {}) === null, 'vínculos: lista vazia passa');
ok(recusaVinculos(AGENCIA_B7, ['c1', 'c2'], { c1: AGENCIA_B7, c2: AGENCIA_B7 }) === null, 'vínculos: B7 com empresas da B7 passa');
ok(recusaVinculos(PA, ['c1'], { c1: PA }) === null, 'vínculos: parceira com empresa dela passa');
ok(recusaVinculos(PA, ['c1', 'c2'], { c1: PA, c2: AGENCIA_B7 })?.status === 403, 'vínculos: parceira com empresa da B7 403');
ok(recusaVinculos(AGENCIA_B7, ['c1'], { c1: PA })?.status === 403, 'vínculos: B7 com empresa de parceira 403');
ok(recusaVinculos(PA, ['cx'], {})?.status === 403, 'vínculos: empresa inexistente 403');
ok(recusaVinculos(AGENCIA_DESCONHECIDA, ['c1'], { c1: PA })?.status === 503, 'vínculos: autor desconhecido 503');

if (falhas) { console.log('\n' + falhas + ' falha(s)'); process.exit(1); }
console.log('\nOK');
