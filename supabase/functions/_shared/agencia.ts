// =====================================================================
// Agências parceiras (etapa 1): as funções que a parceira ainda não usa
// recusam quem não é da B7. Só vale para chamadas com sessão de usuário;
// webhooks e crons não passam por aqui.
// =====================================================================
import { cors } from './cors.ts';

export const AGENCIA_B7 = '00000000-0000-0000-0000-0000000000b7';

/** Agência do perfil (perfis.agencia_id). Coluna ausente (antes da zzz396),
 *  erro de leitura ou perfil inexistente => null ("desconhecida", não recusa). */
// deno-lint-ignore no-explicit-any
export async function agenciaDe(sb: any, userId: string): Promise<string | null> {
  try {
    const { data, error } = await sb.from('perfis').select('agencia_id').eq('id', userId).maybeSingle();
    if (error || !data) return null;
    return typeof data.agencia_id === 'string' ? data.agencia_id : null;
  } catch (_e) { return null; }
}

/** null para a B7 (ou agência desconhecida); 403 para qualquer outra. */
export function recusaParceira(agenciaId: string | null): Response | null {
  if (!agenciaId || agenciaId === AGENCIA_B7) return null;
  return new Response(
    JSON.stringify({ ok: false, categoria: 'agencia', erro: 'Recurso não liberado para a sua agência.' }),
    { status: 403, headers: { ...cors(new Request('https://b7.local/')), 'Content-Type': 'application/json' } }
  );
}
