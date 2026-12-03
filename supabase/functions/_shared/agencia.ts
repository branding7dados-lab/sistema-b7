// =====================================================================
// Agências parceiras (etapa 1): as funções que a parceira ainda não usa
// recusam quem não é da B7. Só vale para chamadas com sessão de usuário;
// webhooks e crons não passam por aqui.
// =====================================================================
import { cors } from './cors.ts';

export const AGENCIA_B7 = '00000000-0000-0000-0000-0000000000b7';

/** Marca de "não deu para saber a agência": recusaParceira devolve 503 (nunca deixa passar). */
export const AGENCIA_DESCONHECIDA = '?';

/** Coluna inexistente: perfis.agencia_id ainda não existe (antes da zzz396). */
// deno-lint-ignore no-explicit-any
function colunaAusente(error: any): boolean {
  const code = String(error?.code || '');
  const msg = String(error?.message || '');
  return code === '42703' || code === 'PGRST204'
    || /column .* does not exist/i.test(msg) || /could not find the .* column/i.test(msg);
}

/** Agência do perfil (perfis.agencia_id). Só a coluna ausente (antes da zzz396) dá null (passa, como antes).
 *  Qualquer outro erro, exceção ou perfil inexistente => AGENCIA_DESCONHECIDA (recusa com 503). */
// deno-lint-ignore no-explicit-any
export async function agenciaDe(sb: any, userId: string): Promise<string | null> {
  try {
    const { data, error } = await sb.from('perfis').select('agencia_id').eq('id', userId).maybeSingle();
    if (error) return colunaAusente(error) ? null : AGENCIA_DESCONHECIDA;
    if (!data || typeof data.agencia_id !== 'string' || !data.agencia_id) return AGENCIA_DESCONHECIDA;
    return data.agencia_id;
  } catch (_e) { return AGENCIA_DESCONHECIDA; }
}

function resposta(status: number, erro: string, categoria = 'agencia'): Response {
  return new Response(
    JSON.stringify({ ok: false, categoria, erro }),
    { status, headers: { ...cors(new Request('https://b7.local/')), 'Content-Type': 'application/json' } }
  );
}

/** null para a B7 (ou coluna ainda ausente); 503 se a agência não pôde ser confirmada; 403 para qualquer outra. */
export function recusaParceira(agenciaId: string | null): Response | null {
  if (!agenciaId || agenciaId === AGENCIA_B7) return null;
  if (agenciaId === AGENCIA_DESCONHECIDA) return resposta(503, 'Não foi possível confirmar a sua agência. Tente de novo.');
  return resposta(403, 'Recurso não liberado para a sua agência.');
}

// ---- Regras puras (etapa 2): usadas pelo b7-auth para separar agências ----

/** Falso se qualquer lado for nulo: sem agência conhecida nunca é "a mesma". */
export function mesmaAgencia(a: string | null, b: string | null): boolean {
  return !!a && !!b && a !== AGENCIA_DESCONHECIDA && b !== AGENCIA_DESCONHECIDA && a === b;
}

export function ehB7(agenciaId: string | null): boolean {
  return agenciaId === AGENCIA_B7;
}

/** null se autor e alvo são da mesma agência; 503 se algum lado é AGENCIA_DESCONHECIDA; senão 403 (mesmo corpo/CORS de recusaParceira). */
export function recusaCruzada(autorAg: string | null, alvoAg: string | null): Response | null {
  if (autorAg === AGENCIA_DESCONHECIDA || alvoAg === AGENCIA_DESCONHECIDA) return resposta(503, 'Não foi possível confirmar a sua agência. Tente de novo.');
  if (mesmaAgencia(autorAg, alvoAg)) return null;
  return resposta(403, 'Recurso não liberado para a sua agência.');
}

export type LimiteAgencia = 'livre' | 'aprovacao' | 'bloqueado';

/** Parceira (agência conhecida e não B7) => 'livre'. B7, nula ou desconhecida => o limite recebido (lado mais estrito). */
export function limiteParaAgencia(autorAg: string | null, limite: LimiteAgencia): LimiteAgencia {
  if (!autorAg || autorAg === AGENCIA_DESCONHECIDA || autorAg === AGENCIA_B7) return limite;
  return 'livre';
}


// ---- b7-auth (etapa 2, tarefa 4) ----

/** Login de quem é de agência suspensa. `ativa` = agencias.ativa lida com o service role (null = não deu para ler).
 *  null para a B7 ou coluna ausente; 503 se a agência ou a linha dela não puderam ser confirmadas; 403 se suspensa. */
export function recusaSuspensa(agenciaId: string | null, ativa: boolean | null): Response | null {
  if (!agenciaId || agenciaId === AGENCIA_B7) return null;
  if (agenciaId === AGENCIA_DESCONHECIDA || ativa === null) return resposta(503, 'Não foi possível confirmar a sua agência. Tente de novo.');
  if (ativa === false) return resposta(403, 'Esta agência está suspensa. Fale com a B7.', 'agencia_suspensa');
  return null;
}

/** agencia_primeiro_admin / agencia_derrubar: só o administrador pleno da B7. */
// deno-lint-ignore no-explicit-any
export function podeGerenciarAgencias(autor: any, autorAg: string | null): boolean {
  return !!autor && autor.papel === 'admin' && !!autor.eh_admin && !autor.financeiro && autorAg === AGENCIA_B7;
}

/** A agência escolhida numa ação de agência: precisa existir e não ser a B7; `exigirAtiva` só no primeiro admin. */
export function validarAgenciaAlvo(ag: { id: string; ativa: boolean } | null, exigirAtiva: boolean): { status: number; erro: string } | null {
  if (!ag) return { status: 404, erro: 'Agência não encontrada.' };
  if (ag.id === AGENCIA_B7) return { status: 400, erro: 'A B7 não é agência parceira.' };
  if (exigirAtiva && ag.ativa !== true) return { status: 400, erro: 'Esta agência está suspensa.' };
  return null;
}

/** Vínculos de uma conta com empresas: toda empresa precisa ser da agência de quem vincula.
 *  `agenciaPorCliente` = clientes.agencia_id lido com o service role; empresa ausente => recusa. */
export function recusaVinculos(autorAg: string | null, ids: string[], agenciaPorCliente: Record<string, string>): Response | null {
  for (const id of ids) {
    const r = recusaCruzada(autorAg, agenciaPorCliente[id] || null);
    if (r) return r;
  }
  return null;
}
