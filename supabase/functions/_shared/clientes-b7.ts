// =====================================================================
// Agências parceiras (etapa 3): o service_role ignora RLS, então toda consulta
// que enumera clientes (ou linhas de vários clientes) para a B7 precisa se
// limitar aos clientes da B7. Use uma vez por requisição e reaproveite a lista.
// =====================================================================
import { AGENCIA_B7 } from './agencia.ts';

const LIMITE = 5000;

/** Cláusula .or() para colunas de cliente que aceitam NULL (registro interno da B7): sem cliente ou de um cliente da B7. */
export const ouSemCliente = (ids: string[], coluna = 'client_id') => coluna + '.is.null,' + coluna + '.in.(' + ids.join(',') + ')';

/** Ids dos clientes da B7. Erro de leitura vira exceção: nunca devolve lista vazia por engano. */
// deno-lint-ignore no-explicit-any
export async function idsClientesB7(sb: any): Promise<string[]> {
  const { data, error } = await sb.from('clientes').select('id').eq('agencia_id', AGENCIA_B7).range(0, LIMITE - 1);
  if (error) throw new Error('idsClientesB7: ' + (error.message || error.code || 'falha ao ler clientes'));
  if ((data || []).length >= LIMITE) throw new Error('idsClientesB7: ' + LIMITE + ' clientes ou mais; a lista seria cortada');
  // deno-lint-ignore no-explicit-any
  return (data || []).map((c: any) => c.id as string);
}

/** 5.27.1: só os clientes da B7 ATIVOS (servico 'ativo' ou vazio). Cliente desativado (pausado/cancelado) não gera
 *  prazo, atraso nem cobrança nos avisos e resumos — nada dele é apagado; reativou, volta a contar. */
// deno-lint-ignore no-explicit-any
export async function idsClientesB7Ativos(sb: any): Promise<string[]> {
  const { data, error } = await sb.from('clientes').select('id').eq('agencia_id', AGENCIA_B7).or('servico.is.null,servico.eq.ativo').range(0, LIMITE - 1);
  if (error) throw new Error('idsClientesB7Ativos: ' + (error.message || error.code || 'falha ao ler clientes'));
  if ((data || []).length >= LIMITE) throw new Error('idsClientesB7Ativos: ' + LIMITE + ' clientes ou mais; a lista seria cortada');
  // deno-lint-ignore no-explicit-any
  return (data || []).map((c: any) => c.id as string);
}
