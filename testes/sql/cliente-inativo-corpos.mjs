// Imprime (na saída padrão) as definições do REPO, de antes da zzz413, das 10 funções que ela remenda — a última
// "create or replace function public.<nome>(" de cada arquivo de origem — para o teste montar o "banco no ar".
// Uso: node testes/sql/cliente-inativo-corpos.mjs [--invoker] > corpos.sql
//   --invoker: sem "security definer" (como as funções do esboço das agências, testes/sql/esbocos-agencias.sql, que são
//   stubs invoker): testes/sql/agencias.sh troca os stubs por estas para a zzz413 achar as âncoras.
import { readFileSync } from 'node:fs';
const invoker = process.argv.includes('--invoker');
const origem = [
  ['prazos_em_risco', 'migration_prazos_em_risco.sql'],
  ['meu_dia', 'migration_perfil_status.sql'],
  ['gestao_prazos', 'zzz388_gestao_contratado_riscos_prazos.sql'],
  ['gestao_colaboradores', 'migration_gestao_colaboradores.sql'],
  ['relatorio_mes', 'migration_relatorio_mes.sql'],
  ['widget_hoje', 'migration_widget_hoje.sql'],
  ['_notif_resumo_diario', 'migration_notificacoes_inteligentes.sql'],
  ['agencia_semana_dados', 'migration_admin_ia_semana_redistribuicao.sql'],
  ['_producao_alertas_lembretes', 'migration_lembretes_producao.sql'],
  ['_design_alertas_parados', 'migration_design_parados.sql'],
];
for (const [nome, arq] of origem) {
  const t = readFileSync(new URL(`../../supabase/sql/${arq}`, import.meta.url), 'utf8');
  const re = new RegExp(`create or replace function public\\.${nome}\\(`, 'gi');
  let ini = -1, m;
  while ((m = re.exec(t))) ini = m.index;
  if (ini < 0) throw new Error(`${nome}: não achei em ${arq}`);
  const tag = /\$[A-Za-z_]*\$/.exec(t.slice(ini));
  const a = ini + tag.index + tag[0].length;
  const fim = t.indexOf(tag[0], a) + tag[0].length;
  let cab = t.slice(ini, a);
  if (invoker) cab = cab.replace(/\bsecurity definer\b/i, '');
  process.stdout.write(`-- public.${nome} (de ${arq})\n${cab}${t.slice(a, fim)};\n\n`);
}
