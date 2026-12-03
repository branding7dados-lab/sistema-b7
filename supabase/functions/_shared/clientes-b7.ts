// =====================================================================
// Agências parceiras (etapa 3): o service_role ignora RLS, então toda consulta
// que enumera clientes (ou linhas de vários clientes) para a B7 precisa se
// limitar aos clientes da B7. Use uma vez por requisição e reaproveite a lista.
// =====================================================================
import { AGENCIA_B7 } from './agencia.ts';

/** Ids dos clientes da B7. Erro de leitura vira exceção: nunca devolve lista vazia por engano. */
// deno-lint-ignore no-explicit-any
export async function idsClientesB7(sb: any): Promise<string[]> {
  const { data, error } = await sb.from('clientes').select('id').eq('agencia_id', AGENCIA_B7);
  if (error) throw new Error('idsClientesB7: ' + (error.message || error.code || 'falha ao ler clientes'));
  // deno-lint-ignore no-explicit-any
  return (data || []).map((c: any) => c.id as string);
}
